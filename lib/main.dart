import 'designs.dart';
import 'radar_family.dart';
import 'skins.dart';
import 'dart:async';
import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import 'alerts.dart';
import 'battery_chip.dart';
import 'cam_fullscreen.dart';
import 'camera_store.dart';
import 'bubble.dart';
import 'drive.dart';
import 'fuel_home.dart';
import 'fuel_state.dart';
import 'layouts.dart';
import 'models.dart';
import 'pages.dart';
import 'settings.dart';
import 'sources.dart';
import 'updater.dart';
import 'widgets.dart';

/// Точка входа окна поверх других приложений (её ищет flutter_overlay_window).
@pragma('vm:entry-point')
void overlayMain() => bubbleMain();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  await WakelockPlus.enable();
  final settings = Settings();
  await settings.load();
  final store = CameraStore(settings.prefs);
  await store.init();
  final alerts = AlertService(settings);
  await alerts.init();
  final ctrl = DriveController(settings, store, SpeedLimitSource(), alerts);
  final upd = UpdateService(settings.prefs);
  final fuel = FuelState(settings.prefs);
  runApp(MurSpeedApp(
      ctrl: ctrl, settings: settings, store: store, upd: upd, fuel: fuel));
  unawaited(upd.init());
}

class MurSpeedApp extends StatelessWidget {
  const MurSpeedApp(
      {super.key,
      required this.ctrl,
      required this.settings,
      required this.store,
      required this.upd,
      required this.fuel});
  final DriveController ctrl;
  final Settings settings;
  final CameraStore store;
  final UpdateService upd;
  final FuelState fuel;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Бродячие артисты',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(useMaterial3: true).copyWith(
        scaffoldBackgroundColor: Colors.black,
      ),
      home: HomeShell(
          ctrl: ctrl, settings: settings, store: store, upd: upd, fuel: fuel),
    );
  }
}

/// Две вкладки внизу: экран скорости с камерами и раздел «Бензин».
class HomeShell extends StatefulWidget {
  const HomeShell(
      {super.key,
      required this.ctrl,
      required this.settings,
      required this.store,
      required this.upd,
      required this.fuel});
  final DriveController ctrl;
  final Settings settings;
  final CameraStore store;
  final UpdateService upd;
  final FuelState fuel;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: IndexedStack(
        index: _tab,
        children: [
          DriveScreen(
              ctrl: widget.ctrl,
              settings: widget.settings,
              store: widget.store,
              upd: widget.upd,
              onFuel: () => setState(() => _tab = 1)),
          FuelHome(st: widget.fuel, active: _tab == 1, upd: widget.upd),
        ],
      ),
      bottomNavigationBar: _tab == 0
          ? null
          : NavigationBar(
        height: 52,
        backgroundColor: const Color(0xFF101010),
        selectedIndex: _tab,
        labelBehavior: NavigationDestinationLabelBehavior.onlyShowSelected,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(
              icon: Icon(Icons.speed_outlined),
              selectedIcon: Icon(Icons.speed),
              label: 'Скорость'),
          NavigationDestination(
              icon: Icon(Icons.local_gas_station_outlined),
              selectedIcon: Icon(Icons.local_gas_station),
              label: 'Бензин'),
        ],
      ),
    );
  }
}

class DriveScreen extends StatefulWidget {
  const DriveScreen(
      {super.key,
      required this.ctrl,
      required this.settings,
      required this.store,
      required this.upd,
      this.onFuel});
  final DriveController ctrl;
  final Settings settings;
  final CameraStore store;
  final UpdateService upd;
  final VoidCallback? onFuel;

  @override
  State<DriveScreen> createState() => _DriveScreenState();
}

class _DriveScreenState extends State<DriveScreen> with WidgetsBindingObserver {
  late final BubbleBridge _bubble = BubbleBridge(widget.ctrl, widget.settings);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.ctrl.addListener(_bubble.tick);
    _boot();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.ctrl.removeListener(_bubble.tick);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      _bubble.onBackground();
    } else if (state == AppLifecycleState.resumed) {
      _bubble.onForeground();
    }
  }

  Future<void> _boot() async {
    // Android 13+: без разрешения на уведомления не видно, что слежение идёт
    await Permission.notification.request();
    await widget.ctrl.start();
  }

  void _openSettings() {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => SettingsPage(
          ctrl: widget.ctrl,
          settings: widget.settings,
          store: widget.store,
          upd: widget.upd),
    ));
  }

  /// Время поездки: ММ:СС, а после часа Ч:ММ:СС.
  String _tripText(int sec) {
    String two(int v) => v.toString().padLeft(2, '0');
    final h = sec ~/ 3600, m = (sec % 3600) ~/ 60;
    return h > 0 ? '$h:${two(m)}:${two(sec % 60)}' : '${two(m)}:${two(sec % 60)}';
  }

  /// Статус защиты отражает реальное состояние: нет GPS или пустая база — не работает,
  /// слабый GPS или ошибка источника — ограничена.
  int _protection(DriveController c, dynamic st) {
    final lost = c.gpsStatus.contains('ошибка') ||
        (c.lastFixAt != null && DateTime.now().difference(c.lastFixAt!).inSeconds > 6);
    if (lost || st.all.isEmpty) return 2;
    if (st.anyError || !c.gpsStatus.toLowerCase().contains('ок')) return 1;
    return 0;
  }

  void _openSources() {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => SourcesPage(store: widget.store, settings: widget.settings),
    ));
  }

  Widget _hud(Widget child) {
    final m = switch (widget.settings.hud) {
      1 => Matrix4.diagonal3Values(-1, 1, 1),
      2 => Matrix4.diagonal3Values(1, -1, 1),
      _ => Matrix4.identity(),
    };
    return Transform(alignment: Alignment.center, transform: m, child: child);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(fit: StackFit.expand, children: [
        SafeArea(
        child: ListenableBuilder(
          listenable:
              Listenable.merge(
                  [widget.ctrl, widget.settings, widget.store, widget.upd]),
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
            final layout = widget.settings.layout;
            final radarFam = layout >= 6;
            const glass = false;
            const flat = false;
            if ((landscape && radarFam) || layout >= 10) {
              final st = widget.store;
              final camText = st.busy.isNotEmpty
                  ? 'Камеры: обновляю…'
                  : 'Камеры: ${st.all.length}${st.anyError ? ' ⚠' : ''}';
              final k = widget.settings.mph ? 0.621371 : 1.0;
              final now = DateTime.now();
              String two(int v) => v.toString().padLeft(2, '0');
              return GestureDetector(
                behavior: HitTestBehavior.translucent,
                onDoubleTap: () => widget.settings
                    .put('layout', (layout + 1) % kLayoutNames.length),
                child: RadarScreen(
                  variant: layout - 6,
                  d: _designData(c),
                  alarm: c.overMajor,
                  range: c.radarRange,
                  blips: [
                    for (final b in c.blips)
                      RadarBlip(b.rel, b.dist, kindColor(b.hazard.kind),
                          b.hazard.id == c.target?.id, id: b.hazard.id),
                    ..._fuelBlips(c),
                  ],
                  stats: RadarStats(
                    avg:
                        '${(c.tripAvg * k).round()} ${widget.settings.mph ? 'mph' : 'км/ч'}',
                    path:
                        '${(c.tripKm * k).toStringAsFixed(1)} ${widget.settings.mph ? 'ми' : 'км'}',
                    dangers: '${st.all.length}',
                    time: '${two(now.hour)}:${two(now.minute)}',
                    trip: _tripText(c.tripElapsed),
                  ),
                  status: RadarStatus(
                    gpsOk: c.gpsStatus.toLowerCase().contains('ок'),
                    gpsText: c.gpsStatus.replaceFirst('ок', 'OK'),
                    camText: camText,
                    camError: st.anyError,
                    update: widget.upd.available,
                    gpsLost: c.gpsStatus.contains('ошибка') ||
                        (c.lastFixAt != null &&
                            now.difference(c.lastFixAt!).inSeconds > 6),
                    lastFix: c.lastFixAt,
                    protection: _protection(c, st),
                    weather: c.wx,
                    battery: const BatteryChip(),
                    onSources: _openSources,
                    onUpdate: () => Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => UpdatePage(upd: widget.upd))),
                    onFuel: widget.onFuel,
                    onSettings: _openSettings,
                  ),
                  garland: widget.settings.garlandNow
                      ? GarlandView(alarm: c.overLimit)
                      : null,
                ),
              );
            }
            final body = switch (layout) {
              1 => _horizon(c, landscape),
              2 => _cockpit(c, landscape),
              3 => _feed(c, landscape),
              4 => GlassDesign(d: _designData(c), landscape: landscape),
              5 => TilesDesign(d: _designData(c), landscape: landscape),
              6 || 7 || 8 || 9 || 10 || 11 => _radarDesign(c, landscape, layout > 9 ? 3 : layout - 6),
              _ => _classic(c, landscape),
            };
            return GestureDetector(
              behavior: HitTestBehavior.translucent,
              onDoubleTap: () =>
                  widget.settings.put('layout', (layout + 1) % kLayoutNames.length),
              child: Container(
                decoration: glass
                    ? BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: c.overMajor
                              ? const [Color(0xFF2A0A12), Color(0xFF4A1020)]
                              : const [Color(0xFF0B1030), Color(0xFF241A5C), Color(0xFF6B2F7A), Color(0xFF0F1A44)],
                          stops: c.overMajor ? null : const [0.0, 0.45, 0.62, 1.0],
                        ),
                      )
                    : BoxDecoration(
                        color: c.overMajor && layout != 1 && !widget.settings.garlandNow
                            ? const Color(0xFF3A0A0A)
                            : Colors.black),
                padding: const EdgeInsets.all(12),
                child: Column(
                  children: [
                    _statusRow(c, glass: glass || flat, flat: flat),
                    if (widget.settings.garlandNow)
                      GarlandView(alarm: c.overLimit)
                    else
                      const SizedBox(height: 8),
                    Expanded(child: _hud(body)),
                    if (widget.settings.showTrip && !radarFam)
                      layout == 0
                          ? TripTiles(
                              c: c,
                              mph: widget.settings.mph,
                              onReset: c.resetTrip)
                          : _tripRow(c),
                  ],
                ),
              ),
            );
          },
        ),
      ),
        // камера ближе 500 м — предупреждение на весь экран, во всех интерфейсах
        ListenableBuilder(
          listenable: Listenable.merge([widget.ctrl, widget.settings]),
          builder: (context, _) {
            final l = widget.settings.layout;
            final land = MediaQuery.of(context).orientation == Orientation.landscape;
            final mirrored = !((land && l >= 6) || l >= 10);
            return CamFullscreen(
              ctrl: widget.ctrl,
              data: () => _designData(widget.ctrl),
              hideType: widget.settings.franceMode,
              wrap: (w) => mirrored ? _hud(w) : w,
            );
          },
        ),
      ]),
    );
  }

  DesignData _designData(DriveController c) {
    final s = widget.settings;
    final k = s.mph ? 0.621371 : 1.0;
    final h = c.target;
    final d = c.targetDist;
    final has = h != null && d != null;
    return DesignData(
      speed: c.speedKmh * k,
      unit: s.mph ? 'mph' : 'км/ч',
      limit: c.limit == null ? null : (c.limit! * k).round(),
      over: c.overLimit,
      heading: c.heading,
      camLabel: has ? c.labelOf(h) : null,
      camDist: has ? d.round() : null,
      camColor: has ? kindColor(h.kind) : Colors.transparent,
      camPolice: has && h.kind == HazardKind.police,
      camMax: has && h.maxspeed != null ? (h.maxspeed! * k).round() : null,
      road: c.road,
      town: c.town,
      magnetic: c.headingSource == 'compass',
      fuelInfo: _fuelInfo(c),
      cams: [
        for (final (hz, m) in c.camsAhead)
          CamAhead(
              m,
              c.labelOf(hz),
              s.franceMode
                  ? Icons.warning_amber_rounded
                  : switch (hz.kind) {
                      HazardKind.police => Icons.local_police_outlined,
                      HazardKind.redLight => Icons.traffic_outlined,
                      _ => Icons.photo_camera_outlined,
                    }),
      ],
      section: c.sectionView(k),
      camFrac: has ? (1 - d / c.warnDist).clamp(0.0, 1.0) : 0,
    );
  }

  Widget _radarDesign(DriveController c, bool landscape, int variant) {
    final s = widget.settings;
    final k = s.mph ? 0.621371 : 1.0;
    final now = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    return RadarDesign(
      variant: variant,
      d: _designData(c),
      landscape: landscape,
      range: c.radarRange,
      blips: [
        for (final b in c.blips)
          RadarBlip(b.rel, b.dist, kindColor(b.hazard.kind), b.hazard.id == c.target?.id, id: b.hazard.id),
        ..._fuelBlips(c),
      ],
      stats: RadarStats(
        avg: '${(c.tripAvg * k).round()} ${s.mph ? 'mph' : 'км/ч'}',
        path: '${(c.tripKm * k).toStringAsFixed(1)} ${s.mph ? 'ми' : 'км'}',
        dangers: '${widget.store.all.length}',
        time: '${two(now.hour)}:${two(now.minute)}',
      ),
    );
  }

  /// Заправки для радаров: синие метки с колонкой; подпись — марка и цена.
  List<RadarBlip> _fuelBlips(DriveController c) => [
        for (final f in c.fuelBlips)
          RadarBlip(f.rel, f.dist, RadarBlip.fuelColor, false,
              fuel: true, label: _fuelLabel(f.station), price: f.station.price, tier: f.tier, best: f.best, ref: f.station),
      ];

  FuelInfo _fuelInfo(DriveController c) {
    if (!widget.settings.fuelOnRoad) return const FuelInfo(note: 'выключены');
    final f = c.fuelNext;
    if (f == null) return FuelInfo(note: c.fuelKnown ? 'нет рядом' : 'нет данных');
    final s = f.station;
    return FuelInfo(name: s.brand.isNotEmpty ? s.brand : s.name, dist: f.dist, price: s.price, tier: f.tier, ref: s);
  }

  String _fuelLabel(dynamic s) {
    final name = (s.brand as String).isNotEmpty ? s.brand as String : s.name as String;
    final p = s.price as double?;
    return p == null ? name : '$name · €${p.toStringAsFixed(2).replaceAll('.', ',')}';
  }

  RadarView _radar(DriveController c) => RadarView(
        blips: c.blips,
        range: c.radarRange,
        heading: c.heading ?? 0,
        targetId: c.target?.id,
        northUp: widget.settings.northUp,
        source: c.headingSource,
      );

  /// 1 · Классика: крупная скорость и знак, под ними карточка камеры.
  Widget _classic(DriveController c, bool landscape) {
    final speed = _speedBlock(c);
    final side = _hazardBlock(c);
    if (landscape) {
      return Row(children: [
        Expanded(flex: 5, child: speed),
        const SizedBox(width: 12),
        Expanded(flex: 4, child: side),
      ]);
    }
    return Column(children: [
      Expanded(flex: 5, child: speed),
      const SizedBox(height: 12),
      Expanded(flex: 3, child: side),
    ]);
  }

  /// 2 · Горизонт: скорость и знак, цветная полоса, дорога с камерами.
  Widget _horizon(DriveController c, bool landscape) {
    final bar = AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      height: 10,
      decoration: BoxDecoration(
        color: horizonColor(c),
        borderRadius: BorderRadius.circular(5),
      ),
    );
    final road = ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: Stack(children: [
        Positioned.fill(
          child: RoadView(
              blips: c.blips, range: c.radarRange, targetId: c.target?.id),
        ),
        Positioned(
          left: 10,
          right: 10,
          bottom: 10,
          child: SizedBox(height: 150, child: _hazardBlock(c)),
        ),
      ]),
    );
    if (landscape) {
      return Row(children: [
        Expanded(
          flex: 4,
          child: Column(children: [
            Expanded(child: _speedBlock(c)),
            const SizedBox(height: 8),
            bar,
          ]),
        ),
        const SizedBox(width: 12),
        Expanded(flex: 5, child: road),
      ]);
    }
    return Column(children: [
      Expanded(flex: 2, child: _speedBlock(c)),
      const SizedBox(height: 10),
      bar,
      const SizedBox(height: 10),
      Expanded(flex: 4, child: road),
    ]);
  }

  /// 9 · Лента: скорость сверху, ниже ближайшие опасности списком.
  Widget _feed(DriveController c, bool landscape) {
    final list = FeedList(c: c, mph: widget.settings.mph);
    if (landscape) {
      return Row(children: [
        Expanded(flex: 4, child: _speedBlock(c)),
        const SizedBox(width: 12),
        Expanded(flex: 5, child: list),
      ]);
    }
    return Column(children: [
      Expanded(flex: 2, child: _speedBlock(c)),
      const SizedBox(height: 10),
      Expanded(flex: 4, child: list),
    ]);
  }

  /// 6 · Кокпит: скорость сверху, большой радар, карточка камеры.
  Widget _cockpit(DriveController c, bool landscape) {
    if (landscape) {
      return Row(children: [
        Expanded(flex: 4, child: _speedBlock(c)),
        const SizedBox(width: 8),
        Expanded(flex: 4, child: _radar(c)),
        const SizedBox(width: 12),
        Expanded(flex: 3, child: _hazardBlock(c)),
      ]);
    }
    return Column(children: [
      Expanded(flex: 2, child: _speedBlock(c)),
      const SizedBox(height: 8),
      Expanded(flex: 5, child: _radar(c)),
      const SizedBox(height: 10),
      SizedBox(height: 140, child: _hazardBlock(c)),
    ]);
  }

  Widget _statusRow(DriveController c, {bool glass = false, bool flat = false}) {
    Widget chip(String t, {Color? color, VoidCallback? onTap}) => Padding(
          padding: const EdgeInsets.only(right: 10),
          child: GestureDetector(
            onTap: onTap,
            child: Text(t,
                style: TextStyle(fontSize: 13, color: color ?? Colors.white54)),
          ),
        );
    final st = widget.store;
    final loading = st.busy.isNotEmpty;
    final camText = loading
        ? 'Камеры: обновляю…'
        : 'Камеры: ${st.all.length}${st.anyError ? ' ⚠' : ''}';
    Widget pill(Widget w) => flat
        ? w
        : glass
        ? Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(30),
              color: const Color(0xFF1B2A6B).withValues(alpha: 0.45),
              border: Border.all(color: const Color(0xFF9CB4FF).withValues(alpha: 0.5)),
            ),
            child: w)
        : w;
    if (glass) {
      final gpsOk = c.gpsStatus.toLowerCase().contains('ок');
      return Row(children: [
        pill(Row(mainAxisSize: MainAxisSize.min, children: [
          if (flat)
            Container(
              padding: const EdgeInsets.all(2),
              margin: const EdgeInsets.only(right: 0),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.white70, width: 1.4),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.asset('assets/icon/ic_launcher_xxhdpi.png', width: 32, height: 32),
              ),
            )
          else
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Image.asset('assets/icon/ic_launcher_xxhdpi.png',
                width: 34, height: 34, filterQuality: FilterQuality.medium),
          ),
          if (flat) Container(width: 1, height: 26, margin: const EdgeInsets.symmetric(horizontal: 14), color: Colors.white54) else const SizedBox(width: 12),
          Icon(Icons.circle, size: 12, color: gpsOk ? const Color(0xFF39FF7A) : Colors.orangeAccent),
          const SizedBox(width: 8),
          Text(c.gpsStatus.replaceFirst('ок', 'OK'),
              style: const TextStyle(fontSize: 17, color: Colors.white)),
          Container(width: 1, height: 22, margin: const EdgeInsets.symmetric(horizontal: 14), color: Colors.white24),
          GestureDetector(
            onTap: _openSources,
            child: Text(camText,
                style: TextStyle(fontSize: 17, color: st.anyError ? Colors.orangeAccent : Colors.white)),
          ),
          if (widget.upd.available) ...[
            const SizedBox(width: 12),
            GestureDetector(
              onTap: () => Navigator.of(context)
                  .push(MaterialPageRoute(builder: (_) => UpdatePage(upd: widget.upd))),
              child: const Text('⬆', style: TextStyle(fontSize: 17, color: Colors.lightGreenAccent)),
            ),
          ],
        ])),
        const Spacer(),
        pill(Row(mainAxisSize: MainAxisSize.min, children: [
          if (flat) Container(width: 1, height: 26, margin: const EdgeInsets.only(right: 14), color: Colors.white54),
          const BatteryChip(),
          if (widget.onFuel != null)
            IconButton(
              tooltip: 'Бензин',
              onPressed: widget.onFuel,
              icon: const Icon(Icons.local_gas_station, color: Colors.white),
            ),
          IconButton(
            onPressed: _openSettings,
            icon: const Icon(Icons.settings, color: Colors.white),
          ),
        ])),
      ]);
    }
    return Row(
      children: [
        Padding(
          padding: const EdgeInsets.only(right: 10),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: Image.asset('assets/icon/ic_launcher_xxhdpi.png',
                width: 24, height: 24, filterQuality: FilterQuality.medium),
          ),
        ),
        Expanded(
          child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
            chip(c.gpsStatus),
            chip(camText,
                color: st.anyError ? Colors.orangeAccent : null,
                onTap: _openSources),
            if (c.muted) const Icon(Icons.volume_off, color: Colors.white54, size: 16),
            if (widget.upd.available)
              chip('Обновление ⬆',
                  color: Colors.lightGreenAccent,
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => UpdatePage(upd: widget.upd)))),
          ]),
        ),
        const BatteryChip(),
        if (widget.onFuel != null)
          IconButton(
            tooltip: 'Бензин',
            onPressed: widget.onFuel,
            icon: const Icon(Icons.local_gas_station, color: Colors.white70),
          ),
        IconButton(
          onPressed: _openSettings,
          icon: const Icon(Icons.settings, color: Colors.white70),
        ),
      ],
    );
  }

  Widget _tripRow(DriveController c) {
    final s = widget.settings;
    final k = s.mph ? 0.621371 : 1.0;
    final u = s.mph ? 'ми' : 'км';
    return GestureDetector(
      onLongPress: c.resetTrip,
      child: Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Text(
          'Поездка ${(c.tripKm * k).toStringAsFixed(1)} $u · '
          'макс ${(c.tripMax * k).round()} · средняя ${(c.tripAvg * k).round()}',
          style: const TextStyle(fontSize: 13, color: Colors.white54),
        ),
      ),
    );
  }

  Widget _speedBlock(DriveController c) {
    final s = widget.settings;
    final k = s.mph ? 0.621371 : 1.0;
    final shown = c.speedKmh * k;
    final lim = c.limit == null ? null : (c.limit! * k).round();
    final unit = s.mph ? 'mph' : 'км/ч';
    final color = c.overLimit ? const Color(0xFFFF5252) : themeColor(s.theme);
    // режим «ограничение вместо скорости»: крупно лимит, скорость — в малом кружке
    final swap = s.limitBig && !s.analog && lim != null && s.skin == 0;
    final big = swap ? lim! : shown.round();
    if (s.skin != 0) {
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onLongPress: c.toggleMute,
        child: SkinView(
          skin: s.skin,
          speed: shown,
          limit: lim,
          over: c.overLimit,
          unit: unit,
          maxV: s.mph ? 140 : 220,
          heading: c.heading,
        ),
      );
    }
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onLongPress: c.toggleMute,
      child: Stack(
        children: [
          if (s.analog)
            SpeedometerView(
              speed: shown,
              limit: lim,
              over: c.overLimit,
              maxV: s.mph ? 140 : 220,
              unit: unit,
            )
          else
            Center(
              child: FittedBox(
                fit: BoxFit.contain,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      big.toString(),
                      style: TextStyle(
                        fontSize: 260,
                        height: 1.0,
                        fontWeight: FontWeight.w800,
                        color: color,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    Text(unit,
                        style: const TextStyle(
                            fontSize: 56, color: Colors.white60)),
                    if (s.limitBig && lim == null)
                      const Text('ограничение неизвестно',
                          style: TextStyle(fontSize: 40, color: Colors.white38)),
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
                  color: swap ? const Color(0xFF14201A) : Colors.white,
                  shape: BoxShape.circle,
                  border: Border.all(
                      color: swap ? color : const Color(0xFFD32F2F), width: 9),
                ),
                child: Text(swap ? '${shown.round()}' : '$lim',
                    style: TextStyle(
                        color: swap ? color : Colors.black,
                        fontSize: 34,
                        fontWeight: FontWeight.w800)),
              ),
            ),
        ],
      ),
    );
  }

  Widget _hazardBlock(DriveController c) {
    final h = c.target;
    final d = c.targetDist;
    if ((h == null || d == null) && c.fuel != null && c.fuelDist != null) {
      final fd = c.fuelDist!;
      const fc = RadarBlip.fuelColor;
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: fc.withValues(alpha: 0.12),
          border: Border.all(color: fc, width: 3),
          borderRadius: BorderRadius.circular(20),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.local_gas_station, color: fc, size: 30),
              SizedBox(width: 8),
              Text('Заправка', style: TextStyle(fontSize: 22, color: fc, fontWeight: FontWeight.w600)),
            ]),
            const SizedBox(height: 6),
            Text(fd >= 1000 ? '${(fd / 1000).toStringAsFixed(1)} км' : '${(fd / 10).round() * 10} м',
                style: const TextStyle(fontSize: 44, fontWeight: FontWeight.w700, color: Colors.white)),
            Text(_fuelLabel(c.fuel), style: const TextStyle(fontSize: 18, color: Colors.white70)),
          ]),
        ),
      );
    }
    if (h == null || d == null) {
      return Container(
        decoration: BoxDecoration(
          color: const Color(0xFF0E1A12),
          borderRadius: BorderRadius.circular(20),
        ),
        alignment: Alignment.center,
        padding: const EdgeInsets.all(12),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.check_circle, color: Color(0xFF4CAF50), size: 36),
            SizedBox(width: 12),
            Flexible(
              child: Text('Впереди чисто',
                  style: TextStyle(fontSize: 26, color: Color(0xFF81C784))),
            ),
          ],
        ),
      );
    }
    final frac = (1 - d / c.warnDist).clamp(0.0, 1.0);
    final color = kindColor(h.kind);
    final mph = widget.settings.mph;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        border: Border.all(color: color, width: 3),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        children: [
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                          h.kind == HazardKind.police
                              ? Icons.local_police
                              : Icons.camera_alt,
                          color: color,
                          size: 40),
                      const SizedBox(width: 12),
                      Text(c.labelOf(h),
                          style: const TextStyle(
                              fontSize: 22, fontWeight: FontWeight.w600)),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text('${d.round()} м',
                      style: TextStyle(
                          fontSize: 60,
                          fontWeight: FontWeight.w800,
                          color: color)),
                  if (h.maxspeed != null)
                    Text(
                        'ограничение ${mph ? (h.maxspeed! * 0.621371).round() : h.maxspeed}',
                        style: const TextStyle(
                            fontSize: 20, color: Colors.white70)),
                ],
              ),
            ),
          ),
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
