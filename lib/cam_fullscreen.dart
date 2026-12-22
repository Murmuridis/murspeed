import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'designs.dart';
import 'drive.dart';
import 'models.dart';

/// Решает, показывать ли предупреждение на весь экран.
/// Показ — ближе [showM] до камеры; касание убирает его до следующей камеры.
class CamGate {
  static const showM = 500.0;
  static const sameM = 150.0; // ближе — та же камера (бывает в двух источниках)
  static const forget = Duration(minutes: 3); // потом та же камера предупредит снова

  double? _lat, _lon;
  DateTime _seen = DateTime(2000);

  bool show(Hazard? h, double? dist, DateTime now) {
    if (h == null || dist == null || dist > showM) return false;
    if (_lat == null) return true;
    final same = distanceM(_lat!, _lon!, h.lat, h.lon) <= sameM && now.difference(_seen) < forget;
    if (same) {
      _seen = now;
      return false;
    }
    _lat = _lon = null;
    return true;
  }

  void dismiss(Hazard h, DateTime now) {
    _lat = h.lat;
    _lon = h.lon;
    _seen = now;
  }
}

/// Слой поверх экрана скорости во всех интерфейсах.
class CamFullscreen extends StatefulWidget {
  const CamFullscreen({super.key, required this.ctrl, required this.data, required this.hideType, required this.wrap});
  final DriveController ctrl;
  final DesignData Function() data;
  final bool hideType; // режим Франции: без значка камеры
  final Widget Function(Widget) wrap; // зеркало HUD

  @override
  State<CamFullscreen> createState() => _CamFullscreenState();
}

class _CamFullscreenState extends State<CamFullscreen> {
  final _gate = CamGate();
  Timer? _t;

  @override
  void initState() {
    super.initState();
    // если GPS пропал, новых точек нет — убрать экран по времени
    _t = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.ctrl, now = DateTime.now();
    final fix = c.lastFixAt;
    final lost = c.gpsStatus.contains('ошибка') || (fix != null && now.difference(fix).inSeconds > 6);
    final h = c.target;
    if (c.fatal != null || lost || !_gate.show(h, c.targetDist, now)) return const SizedBox.shrink();
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => setState(() => _gate.dismiss(h!, DateTime.now())),
      child: widget.wrap(CamFullView(d: widget.data(), hideType: widget.hideType)),
    );
  }
}

/// Тёмный экран: метры до камеры, знак ограничения, своя скорость и полоса отсчёта 500 → 0 м.
class CamFullView extends StatelessWidget {
  const CamFullView({super.key, required this.d, this.hideType = false});
  final DesignData d;
  final bool hideType;

  static const bg = Color(0xFF070B12), red = Color(0xFFFF3B45), grey = Color(0xFFA9B6C5);

  static TextStyle _t(double s, Color c, [FontWeight w = FontWeight.w700]) => TextStyle(
      fontFamily: 'Roboto', fontSize: s, color: c, fontWeight: w, height: 1.1, fontFeatures: const [FontFeature.tabularFigures()]);

  @override
  Widget build(BuildContext context) {
    final dist = d.camDist ?? 0;
    final over = d.camMax != null && d.speed > d.camMax! + 2;
    final v = '${d.speed.round()}';
    final icon = hideType
        ? Icons.warning_amber_rounded
        : (d.camPolice ? Icons.local_police_outlined : Icons.photo_camera_outlined);

    Widget fit(Widget w) => FittedBox(fit: BoxFit.contain, child: w);
    final meters = fit(Column(mainAxisSize: MainAxisSize.min, children: [
      Text('${(dist / 10).round() * 10}', style: _t(250, Colors.white).copyWith(height: 1.0)),
      Text('метров', style: _t(46, grey, FontWeight.w400)),
    ]));
    // предел камеры известен не всегда: тогда вместо знака крупно своя скорость
    final right = d.camMax != null
        ? fit(Column(mainAxisSize: MainAxisSize.min, children: [
            limitSign(d.camMax, 250),
            const SizedBox(height: 24),
            Text('Вы едете $v', style: _t(46, over ? red : Colors.white)),
          ]))
        : fit(Column(mainAxisSize: MainAxisSize.min, children: [
            Text('Вы едете', style: _t(46, grey, FontWeight.w400)),
            Text(v, style: _t(170, Colors.white)),
            Text(d.unit, style: _t(46, grey, FontWeight.w400)),
          ]));

    return ColoredBox(
      color: bg,
      child: SafeArea(
        child: LayoutBuilder(builder: (context, b) {
          final w = b.maxWidth, h = b.maxHeight, m = math.min(w, h);
          final head = SizedBox(
            height: m * 0.15,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(icon, color: red, size: m * 0.15),
                SizedBox(width: m * 0.04),
                Text(d.camLabel ?? '', style: _t(m * 0.075, Colors.white, FontWeight.w500)),
              ]),
            ),
          );
          final bar = ClipRRect(
            borderRadius: BorderRadius.circular(m),
            child: SizedBox(
              height: m * 0.05,
              child: Stack(children: [
                const Positioned.fill(child: ColoredBox(color: Color(0xFF1C2430))),
                AnimatedFractionallySizedBox(
                  duration: const Duration(milliseconds: 900),
                  widthFactor: (dist / CamGate.showM).clamp(0.0, 1.0),
                  heightFactor: 1,
                  alignment: Alignment.centerLeft,
                  child: const ColoredBox(color: red),
                ),
              ]),
            ),
          );
          final gap = SizedBox(height: m * 0.05, width: m * 0.08);
          return Padding(
            padding: EdgeInsets.all(m * 0.06),
            child: w > h
                ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Expanded(
                      child: Row(children: [
                        Expanded(
                          flex: 3,
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            head,
                            Expanded(child: Center(child: meters)),
                          ]),
                        ),
                        gap,
                        Expanded(flex: 2, child: Center(child: right)),
                      ]),
                    ),
                    gap,
                    bar,
                  ])
                : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Center(child: head),
                    gap,
                    Expanded(flex: 5, child: meters),
                    gap,
                    Expanded(flex: 5, child: right),
                    gap,
                    gap,
                    bar,
                  ]),
          );
        }),
      ),
    );
  }
}
