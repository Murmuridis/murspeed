import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_overlay_window/flutter_overlay_window.dart';

import 'drive.dart';
import 'layouts.dart';
import 'settings.dart';

/// Пузырь поверх других приложений (Waze, Google Maps…):
/// знак ограничения, скорость и ближайшая камера.
class BubbleBridge {
  BubbleBridge(this.ctrl, this.settings);
  final DriveController ctrl;
  final Settings settings;
  bool _shown = false;
  DateTime _lastSend = DateTime.fromMillisecondsSinceEpoch(0);

  static Future<bool> ensurePermission() async {
    try {
      if (await FlutterOverlayWindow.isPermissionGranted()) return true;
      return await FlutterOverlayWindow.requestPermission() ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Приложение ушло в фон — показываем пузырь.
  Future<void> onBackground() async {
    if (!settings.bubble || _shown) return;
    try {
      if (!await FlutterOverlayWindow.isPermissionGranted()) return;
      if (await FlutterOverlayWindow.isActive()) {
        _shown = true;
        return;
      }
      await FlutterOverlayWindow.showOverlay(
        height: 170,
        width: 330,
        alignment: OverlayAlignment.centerLeft,
        enableDrag: true,
        flag: OverlayFlag.defaultFlag,
        positionGravity: PositionGravity.none,
        overlayTitle: 'Бродячие артисты',
        overlayContent: 'Скорость и камеры поверх навигатора',
      );
      _shown = true;
      _send(force: true);
    } catch (_) {}
  }

  /// Вернулись в приложение — убираем пузырь.
  Future<void> onForeground() async {
    if (!_shown) return;
    _shown = false;
    try {
      await FlutterOverlayWindow.closeOverlay();
    } catch (_) {}
  }

  void tick() => _send();

  void _send({bool force = false}) {
    if (!_shown) return;
    final now = DateTime.now();
    if (!force && now.difference(_lastSend).inMilliseconds < 400) return;
    _lastSend = now;
    final c = ctrl;
    final k = settings.mph ? 0.621371 : 1.0;
    final t = c.target;
    final d = c.targetDist;
    unawaited(FlutterOverlayWindow.shareData({
      's': (c.speedKmh * k).round(),
      'l': c.limit == null ? null : (c.limit! * k).round(),
      'lvl': c.overLevel,
      'cam': t == null || d == null ? null : fmtDist(d),
      'kind': t?.kind.index,
    }).catchError((_) => false));
  }
}

/// Отдельная точка входа: Android запускает её в окне поверх других приложений.
@pragma('vm:entry-point')
void bubbleMain() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MaterialApp(
    debugShowCheckedModeBanner: false,
    home: _Bubble(),
  ));
}

class _Bubble extends StatefulWidget {
  const _Bubble();
  @override
  State<_Bubble> createState() => _BubbleState();
}

class _BubbleState extends State<_Bubble> {
  Map<String, dynamic> d = const {};
  StreamSubscription<dynamic>? _sub;

  @override
  void initState() {
    super.initState();
    _sub = FlutterOverlayWindow.overlayListener.listen((e) {
      if (e is Map) setState(() => d = e.cast<String, dynamic>());
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final speed = d['s'] ?? 0;
    final limit = d['l'];
    final lvl = (d['lvl'] ?? 0) as int;
    final cam = d['cam'] as String?;
    final speedBg = lvl >= 2 ? const Color(0xFFD61F1F) : const Color(0xFF1B1F24);
    final speedFg = lvl == 1 ? const Color(0xFFFF5252) : Colors.white;
    return Material(
      color: Colors.transparent,
      child: FittedBox(
        fit: BoxFit.contain,
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: const Color(0xEE0B0D10),
            borderRadius: BorderRadius.circular(60),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (limit != null)
                Container(
                  width: 92,
                  height: 92,
                  margin: const EdgeInsets.only(right: 8),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                    border: Border.all(color: const Color(0xFFE02424), width: 10),
                  ),
                  alignment: Alignment.center,
                  child: Text('$limit',
                      style: const TextStyle(
                          fontSize: 34,
                          fontWeight: FontWeight.w900,
                          color: Colors.black)),
                ),
              Container(
                width: 104,
                height: 104,
                decoration: BoxDecoration(color: speedBg, shape: BoxShape.circle),
                alignment: Alignment.center,
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text('$speed',
                      style: TextStyle(
                          fontSize: 44,
                          height: 1,
                          fontWeight: FontWeight.w900,
                          color: speedFg)),
                  const Text('км/ч',
                      style: TextStyle(fontSize: 12, color: Colors.white70)),
                ]),
              ),
              if (cam != null)
                Container(
                  margin: const EdgeInsets.only(left: 8, right: 6),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                      color: const Color(0xFFFF9F1C),
                      borderRadius: BorderRadius.circular(30)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(Icons.camera_alt, color: Colors.black, size: 24),
                    const SizedBox(width: 6),
                    Text(cam,
                        style: const TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            color: Colors.black)),
                  ]),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
