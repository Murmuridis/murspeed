import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import 'alerts.dart';
import 'drive.dart';
import 'models.dart';
import 'settings.dart';
import 'sources.dart';
import 'widgets.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  await WakelockPlus.enable();
  final settings = Settings();
  await settings.load();
  final osm = OsmSource();
  await osm.loadCache(settings.prefs);
  final alerts = AlertService(settings);
  await alerts.init();
  final ctrl = DriveController(settings, osm, alerts);
  runApp(MurSpeedApp(ctrl: ctrl, settings: settings));
}

class MurSpeedApp extends StatelessWidget {
  const MurSpeedApp({super.key, required this.ctrl, required this.settings});
  final DriveController ctrl;
  final Settings settings;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'МурСкорость',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(useMaterial3: true).copyWith(
        scaffoldBackgroundColor: Colors.black,
      ),
      home: DriveScreen(ctrl: ctrl, settings: settings),
    );
  }
}

class DriveScreen extends StatefulWidget {
  const DriveScreen({super.key, required this.ctrl, required this.settings});
  final DriveController ctrl;
  final Settings settings;

  @override
  State<DriveScreen> createState() => _DriveScreenState();
}

class _DriveScreenState extends State<DriveScreen> {
  @override
  void initState() {
    super.initState();
    _boot();
  }

  Future<void> _boot() async {
    // Android 13+: без разрешения на уведомления не видно, что слежение идёт
    await Permission.notification.request();
    await widget.ctrl.start();
  }

  void _openSettings() {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF14181C),
      isScrollControlled: true,
      builder: (_) => SettingsSheet(ctrl: widget.ctrl, settings: widget.settings),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ListenableBuilder(
          listenable: Listenable.merge([widget.ctrl, widget.settings]),
          builder: (context, _) {
            final c = widget.ctrl;
            if (c.fatal != null) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Text(c.fatal!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 22)),
                ),
              );
            }
            final landscape =
                MediaQuery.of(context).orientation == Orientation.landscape;
            final speed = _speedBlock(c);
            final side = _hazardBlock(c);
            final radar = RadarView(
              blips: c.blips,
              range: c.radarRange,
              heading: c.heading ?? 0,
              targetId: c.target?.id,
            );
            return Container(
              color: c.overLimit ? const Color(0xFF3A0A0A) : Colors.black,
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  _statusRow(c),
                  const SizedBox(height: 8),
                  Expanded(
                    child: landscape
                        ? Row(children: [
                            Expanded(flex: 4, child: speed),
                            const SizedBox(width: 8),
                            Expanded(flex: 3, child: radar),
                            const SizedBox(width: 12),
                            Expanded(flex: 3, child: side),
                          ])
                        : Column(children: [
                            Expanded(
                              flex: 3,
                              child: Row(children: [
                                Expanded(flex: 5, child: speed),
                                const SizedBox(width: 8),
                                Expanded(flex: 4, child: radar),
                              ]),
                            ),
                            const SizedBox(height: 12),
                            Expanded(flex: 2, child: side),
                          ]),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _statusRow(DriveController c) {
    Widget chip(String t) => Padding(
          padding: const EdgeInsets.only(right: 8),
          child: Text(t,
              style: const TextStyle(fontSize: 13, color: Colors.white54)),
        );
    return Row(
      children: [
        Expanded(
          child: Wrap(children: [
            chip(c.gpsStatus),
            chip(c.osm.status),
          ]),
        ),
        IconButton(
          onPressed: _openSettings,
          icon: const Icon(Icons.settings, color: Colors.white70),
        ),
      ],
    );
  }

  Widget _speedBlock(DriveController c) {
    final lim = c.limit;
    return Stack(
      children: [
        if (widget.settings.analog)
          SpeedometerView(
              speed: c.speedKmh, limit: c.limit, over: c.overLimit)
        else
        Center(
          child: FittedBox(
            fit: BoxFit.contain,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  c.speedKmh.round().toString(),
                  style: TextStyle(
                    fontSize: 260,
                    height: 1.0,
                    fontWeight: FontWeight.w800,
                    color: c.overLimit ? const Color(0xFFFF5252) : Colors.white,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                const Text('км/ч',
                    style: TextStyle(fontSize: 56, color: Colors.white60)),
              ],
            ),
          ),
        ),
        if (lim != null)
          Positioned(
            right: 0,
            top: 0,
            child: Container(
              width: 84,
              height: 84,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                border: Border.all(color: const Color(0xFFD32F2F), width: 9),
              ),
              child: Text('$lim',
                  style: const TextStyle(
                      color: Colors.black,
                      fontSize: 34,
                      fontWeight: FontWeight.w800)),
            ),
          ),
      ],
    );
  }

  Widget _hazardBlock(DriveController c) {
    final h = c.target;
    final d = c.targetDist;
    if (h == null || d == null) {
      return Container(
        decoration: BoxDecoration(
          color: const Color(0xFF0E1A12),
          borderRadius: BorderRadius.circular(20),
        ),
        alignment: Alignment.center,
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.check_circle, color: Color(0xFF4CAF50), size: 36),
            SizedBox(width: 12),
            Text('Впереди чисто',
                style: TextStyle(fontSize: 26, color: Color(0xFF81C784))),
          ],
        ),
      );
    }
    final frac = (1 - d / c.warnDist).clamp(0.0, 1.0);
    final police = h.kind == HazardKind.police;
    final color = police ? const Color(0xFF42A5F5) : const Color(0xFFFFB300);
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        border: Border.all(color: color, width: 3),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(police ? Icons.local_police : Icons.camera_alt,
                  color: color, size: 40),
              const SizedBox(width: 12),
              Flexible(
                child: Text(c.labelOf(h),
                    style: const TextStyle(
                        fontSize: 26, fontWeight: FontWeight.w600)),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text('${d.round()} м',
              style: TextStyle(
                  fontSize: 64, fontWeight: FontWeight.w800, color: color)),
          if (h.maxspeed != null)
            Text('ограничение ${h.maxspeed}',
                style: const TextStyle(fontSize: 20, color: Colors.white70)),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: frac,
              minHeight: 12,
              color: color,
              backgroundColor: Colors.white12,
            ),
          ),
        ],
      ),
    );
  }
}

class SettingsSheet extends StatelessWidget {
  const SettingsSheet({super.key, required this.ctrl, required this.settings});
  final DriveController ctrl;
  final Settings settings;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SwitchListTile(
                  title: const Text('Голосовое оповещение'),
                  value: settings.voice,
                  onChanged: (v) => settings.update(voice: v),
                ),
                SwitchListTile(
                  title: const Text('Звуковой сигнал'),
                  value: settings.beep,
                  onChanged: (v) => settings.update(beep: v),
                ),
                SwitchListTile(
                  title: const Text('Аналоговый спидометр'),
                  value: settings.analog,
                  onChanged: (v) => settings.update(analog: v),
                ),
                SwitchListTile(
                  title: const Text('Режим Франции'),
                  subtitle: const Text('Говорить «зона опасности», а не «камера»'),
                  value: settings.franceMode,
                  onChanged: (v) => settings.update(franceMode: v),
                ),
                ListTile(
                  title: Text('Предупреждать за ${settings.warnMeters} м'),
                  subtitle: Slider(
                    min: 200,
                    max: 1000,
                    divisions: 8,
                    value: settings.warnMeters.toDouble(),
                    onChanged: (v) => settings.update(warnMeters: v.round()),
                  ),
                ),
                const SizedBox(height: 4),
                FilledButton.icon(
                  onPressed: ctrl.testAlert,
                  icon: const Icon(Icons.volume_up),
                  label: const Text('Проверить оповещение'),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Данные OpenStreetMap © участники OSM (ODbL). '
                  'Приложение — подсказка, а не замена внимания: '
                  'соблюдай ограничения скорости.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: Colors.white54),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
