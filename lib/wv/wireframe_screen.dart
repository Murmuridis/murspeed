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
  static bool _clockMode = false; // время: false — поездки, true — текущее (по нажатию)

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

  Widget _panel({required bool grid}) => ValueListenableBuilder<int>(
      valueListenable: _frame,
      builder: (context, _, __) => WvTripPanel(
        speed: _speed,
        stats: widget.stats,
        d: widget.d,
        protection: widget.status.protection,
        showClock: _clockMode,
        grid: grid,
        onTimeTap: () => setState(() => _clockMode = !_clockMode),
      ));

  @override
  Widget build(BuildContext context) {
    return Container(
      color: widget.alarm ? const Color(0xFF1A0000) : WvTheme.bg,
      child: LayoutBuilder(builder: (context, b) {
        if (b.maxHeight > b.maxWidth) return _portrait(b);
        final panelH = (b.maxHeight * 0.17).clamp(60.0, 108.0);
        return Stack(children: [
          Positioned(
            left: 0,
            right: 0,
            top: 46,
            bottom: 0,
            child: ValueListenableBuilder<int>(valueListenable: _frame, builder: (context, _, __) => _scene()),
          ),
          Positioned(left: 14, right: 14, top: 6, height: 40, child: radarStatusBar(widget.status, camIcon: true)),
          Positioned(left: 14, right: 14, bottom: 8, height: panelH, child: _panel(grid: false)),
        ]);
      }),
    );
  }

  /// Портрет: сверху скорость с компасом, в середине дорога с радаром, внизу панель 2×2.
  Widget _portrait(BoxConstraints b) {
    final w = b.maxWidth, h = b.maxHeight;
    final panelH = (h * 0.2).clamp(118.0, 170.0);
    final cs = w * 0.21;
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(14, 6, 14, 0),
        child: SizedBox(height: 40, child: radarStatusBar(widget.status, camIcon: true)),
      ),
      Expanded(
        child: LayoutBuilder(builder: (context, bb) {
          final mw = bb.maxWidth, mh = bb.maxHeight;
          final sceneH = mh; // дорога с радаром на всю высоту
          return ValueListenableBuilder<int>(
            valueListenable: _frame,
            builder: (context, _, __) => Stack(children: [
              Positioned(left: 0, right: 0, bottom: 0, height: sceneH, child: _roadStack(mw, sceneH)),
              Positioned(left: 0, right: 0, top: 8, child: _noteView(mh)),
              Positioned(right: 6, top: 4, width: cs, height: cs, child: WvCompass(heading: _heading)),
            ]),
          );
        }),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
        child: SizedBox(height: panelH, child: _panel(grid: true)),
      ),
    ]);
  }

  /// Плашка состояния GPS (скорость теперь в нижней панели).
  Widget _noteView(double h) {
    final st = widget.status;
    String? note;
    Color col = WvTheme.warn;
    if (_lost) {
      note = 'GPS Lost';
      col = WvTheme.danger;
    } else if (!st.gpsOk) {
      note = st.gpsText.contains('слаб') ? 'Слабый GPS' : 'Поиск GPS';
    }
    if (note == null) return const SizedBox.shrink();
    return Center(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), color: Colors.black.withValues(alpha: 0.7), border: Border.all(color: col, width: 1.4)),
        child: Text(note, style: TextStyle(fontFamily: 'Roboto', color: col, fontSize: 15, fontWeight: FontWeight.w600)),
      ),
    );
  }

  // ignore: unused_element
  Widget _speedView() {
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
    return WvSpeedWidget(
        speed: _speed, unit: widget.d.unit, over: widget.d.over, limit: widget.d.limit, note: note, noteColor: noteCol);
  }

  /// Дорога, радар, машина и маркеры; [middle] вставляется между дугами и машиной.
  Widget _roadStack(double w, double h, {Widget? middle}) {
    final blips = _lost ? const <RadarBlip>[] : widget.blips;
    final cw = h * 0.34, ch = h * 0.24;
    return Stack(clipBehavior: Clip.hardEdge, children: [
      Positioned.fill(child: CustomPaint(painter: WvRoadPainter(_phase))),
      Positioned.fill(
          child: CustomPaint(painter: WvRadarPainter(layer: 0, range: widget.range, t: _time, blips: blips, pulse: widget.animate))),
      if (middle != null) middle,
      Positioned(left: w / 2 - cw / 2, top: h * 0.515, width: cw, height: ch, child: CustomPaint(painter: WvCarPainter())),
      Positioned.fill(
          child: CustomPaint(painter: WvRadarPainter(layer: 1, range: widget.range, t: _time, blips: blips, pulse: widget.animate))),
    ]);
  }

  Widget _scene() => LayoutBuilder(builder: (context, b) {
        final w = b.maxWidth, h = b.maxHeight;
        final cs = h * 0.36;
        return Stack(clipBehavior: Clip.hardEdge, children: [
          Positioned.fill(child: _roadStack(w, h, middle: Positioned(left: 0, right: 0, top: h * 0.04, child: _noteView(h)))),
          Positioned(left: w * 0.886 - cs / 2, top: h * 0.04, width: cs, height: cs, child: WvCompass(heading: _heading)),
        ]);
      });
}
