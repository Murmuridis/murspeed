import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../designs.dart';
import '../radar_family.dart';
import 'car_painter.dart';
import 'compass_widget.dart';
import 'radar_overlay.dart';
import 'road_renderer.dart';
import 'speed_widget.dart';
import 'trip_panel.dart';
import 'wv_theme.dart';

/// Экран «Wireframe Vision». Только рисует: данные (скорость, курс, камеры,
/// статистика) приходят готовыми из DriveController.
class WireframeVision extends StatefulWidget {
  const WireframeVision({
    super.key,
    required this.d,
    required this.blips,
    required this.range,
    required this.stats,
    required this.status,
    required this.alarm,
    this.animate = true,
  });
  final DesignData d;
  final List<RadarBlip> blips;
  final double range;
  final RadarStats stats;
  final RadarStatus status;
  final bool alarm;
  final bool animate;

  @override
  State<WireframeVision> createState() => _WvState();
}

class _WvState extends State<WireframeVision> with SingleTickerProviderStateMixin {
  Ticker? _ticker;
  final _frame = ValueNotifier<int>(0);
  double _speed = 0, _heading = 0, _phase = 0.35, _time = 0.9;
  Duration _last = Duration.zero;
  bool _lostNow = false;

  bool get _lost {
    final s = widget.status;
    if (s.gpsLost) return true;
    final f = s.lastFix;
    return f != null && DateTime.now().difference(f).inSeconds > 6;
  }

  @override
  void initState() {
    super.initState();
    _speed = widget.d.speed;
    _heading = widget.d.heading ?? 0;
    if (widget.animate) _ticker = createTicker(_tick)..start();
  }

  void _tick(Duration el) {
    final dt = (el - _last).inMicroseconds / 1e6;
    if (dt < 0.03) return; // ~30 кадров/с, экономим батарею
    _last = el;
    final s = math.min(dt, 0.1);
    _lostNow = _lost;
    final target = _lostNow ? 0.0 : widget.d.speed;
    _speed += (target - _speed) * (1 - math.exp(-s * 5));
    if (_speed < 0.3 && target == 0) _speed = 0;
    final hd = widget.d.heading;
    if (hd != null) {
      final diff = ((hd - _heading + 540) % 360) - 180; // кратчайший путь, без скачка 359°→0°
      _heading = (_heading + diff * (1 - math.exp(-s * 4)) + 360) % 360;
    }
    _phase += _speed / 20 * s; // на 90 км/ч ≈ 4,5 клетки сетки в секунду; на стоянке дорога стоит
    _time += s;
    _frame.value++;
  }

  @override
  void dispose() {
    _ticker?.dispose();
    _frame.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: widget.alarm ? const Color(0xFF1A0000) : WvTheme.bg,
      child: LayoutBuilder(builder: (context, b) {
        final panelH = (b.maxHeight * 0.17).clamp(60.0, 108.0);
        return Stack(children: [
          Positioned(
            left: 0,
            right: 0,
            top: 46,
            bottom: 0,
            child: ValueListenableBuilder<int>(valueListenable: _frame, builder: (context, _, __) => _scene()),
          ),
          Positioned(left: 14, right: 14, top: 6, height: 40, child: radarStatusBar(widget.status)),
          Positioned(
            left: 14,
            right: 14,
            bottom: 8,
            height: panelH,
            child: WvTripPanel(
              stats: widget.stats,
              trip: widget.stats.trip ?? widget.stats.time,
              d: widget.d,
              protection: widget.status.protection,
            ),
          ),
        ]);
      }),
    );
  }

  Widget _scene() => LayoutBuilder(builder: (context, b) {
        final w = b.maxWidth, h = b.maxHeight;
        final lost = _lost;
        final st = widget.status;
        String? note;
        Color? noteCol;
        if (lost) {
          note = 'GPS Lost';
          noteCol = WvTheme.danger;
        } else if (!st.gpsOk) {
          note = st.gpsText.contains('слаб') ? 'Слабый GPS' : 'Поиск GPS';
          noteCol = WvTheme.warn;
        }
        final cw = h * 0.34, ch = h * 0.24;
        final cs = h * 0.42;
        final blips = lost ? const <RadarBlip>[] : widget.blips;
        return Stack(clipBehavior: Clip.hardEdge, children: [
          Positioned.fill(child: CustomPaint(painter: WvRoadPainter(_phase))),
          Positioned.fill(
              child: CustomPaint(painter: WvRadarPainter(layer: 0, range: widget.range, t: _time, blips: blips, pulse: widget.animate))),
          Positioned.fill(
              child: WvSpeedWidget(
                  speed: _speed,
                  unit: widget.d.unit,
                  over: widget.d.over,
                  limit: widget.d.limit,
                  note: note,
                  noteColor: noteCol)),
          Positioned(left: w / 2 - cw / 2, top: h * 0.515, width: cw, height: ch, child: CustomPaint(painter: WvCarPainter())),
          Positioned.fill(
              child: CustomPaint(painter: WvRadarPainter(layer: 1, range: widget.range, t: _time, blips: blips, pulse: widget.animate))),
          Positioned(
              left: w * 0.886 - cs / 2,
              top: h * 0.01,
              width: cs,
              height: cs,
              child: WvCompass(heading: _heading, known: widget.d.heading != null)),
        ]);
      });
}
