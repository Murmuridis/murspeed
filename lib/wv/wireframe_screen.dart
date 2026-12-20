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
  static bool _clockMode = false;
  Color _edgeCol = WvTheme.cyan; // время: false — поездки, true — текущее (по нажатию)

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
    final tgt = _alertColor ?? WvTheme.cyan;
    _edgeCol = Color.lerp(_edgeCol, tgt, 1 - math.exp(-s * 4))!;
    _frame.value++;
  }

  /// 0 — чисто, 1 — камера впереди, 2 — камера ближе 300 м.
  int get _alertLevel {
    final d = widget.d;
    if (_lost || d.camLabel == null || d.camDist == null) return 0;
    return d.camDist! <= 300 ? 2 : 1;
  }

  Color? get _alertColor => switch (_alertLevel) { 1 => WvTheme.warn, 2 => WvTheme.danger, _ => null };

  /// Быстрее лимита камеры.
  bool get _overCam {
    final m = widget.d.camMax;
    return _alertLevel > 0 && m != null && _speed > m + 2;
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
        alert: _alertColor,
        camLimit: _alertLevel > 0 ? widget.d.camMax : null,
        speedRed: _overCam,
        speedDim: (_time * 3).floor().isEven,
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
          // плашка камеры — слева над панелью, где не мешает радару
          Positioned(
            left: 18,
            bottom: panelH + 18,
            child: ValueListenableBuilder<int>(
                valueListenable: _frame, builder: (context, _, __) => _noteView(b.maxHeight * 0.8, b.maxWidth * 0.36)),
          ),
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
          final sceneH = mh * 0.74; // дорога с радаром
          return ValueListenableBuilder<int>(
            valueListenable: _frame,
            builder: (context, _, __) => Stack(children: [
              Positioned(left: 0, right: 0, bottom: 0, height: sceneH, child: _roadStack(mw, sceneH)),
              Positioned(left: 0, right: 0, top: 8, child: Center(child: _noteView(mh, mw - 16))),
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

  /// Плашка приближения к камере: тип, расстояние, лимит, полоска до камеры.
  Widget _camBanner(double h, double maxW) {
    final d = widget.d;
    final col = _alertColor;
    if (col == null) return const SizedBox.shrink();
    final dist = d.camDist!;
    final dt = dist >= 1000 ? '${(dist / 1000).toStringAsFixed(1)} км' : '${(dist / 10).round() * 10} м';
    final fs = (h * 0.075).clamp(16.0, 34.0);
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxW),
      child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Container(
        padding: EdgeInsets.fromLTRB(fs * 0.5, fs * 0.3, fs * 0.6, fs * 0.3),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(fs * 0.7),
          color: const Color(0xFF05101C).withValues(alpha: 0.9),
          border: Border.all(color: col, width: 2),
          boxShadow: [BoxShadow(color: col.withValues(alpha: 0.4), blurRadius: 16)],
        ),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Row(mainAxisSize: MainAxisSize.min, children: [
            Container(
              padding: EdgeInsets.all(fs * 0.22),
              decoration: BoxDecoration(shape: BoxShape.circle, color: col),
              child: Icon(d.camPolice ? Icons.local_police : Icons.photo_camera, color: Colors.black, size: fs * 0.9),
            ),
            SizedBox(width: fs * 0.4),
            Text(d.camLabel!, style: TextStyle(fontFamily: 'Roboto', color: WvTheme.text, fontSize: fs * 0.62, fontWeight: FontWeight.w500)),
            SizedBox(width: fs * 0.5),
            Text(dt, style: TextStyle(fontFamily: 'Roboto', color: col, fontSize: fs * 1.15, fontWeight: FontWeight.w700, height: 1.0)),
            if (d.camMax != null) ...[SizedBox(width: fs * 0.5), limitSign(d.camMax, fs * 1.5)],
          ]),
          SizedBox(height: fs * 0.25),
          SizedBox(
            width: fs * 9,
            height: fs * 0.18,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(fs),
              child: Stack(children: [
                Positioned.fill(child: Container(color: Colors.white.withValues(alpha: 0.12))),
                FractionallySizedBox(widthFactor: (1 - d.camFrac).clamp(0.02, 1.0), child: Container(color: col)),
              ]),
            ),
          ),
        ]),
      ),
    ));
  }

  /// Плашка состояния GPS (скорость теперь в нижней панели).
  Widget _noteView(double h, double maxW) {
    if (_alertLevel > 0) return _camBanner(h, maxW);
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
      Positioned.fill(
          child: CustomPaint(
              painter: WvRoadPainter(_phase,
                  edge: _edgeCol, edge2: _alertLevel == 0 ? WvTheme.blue : Color.lerp(_edgeCol, Colors.black, 0.25)!))),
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
          Positioned.fill(child: _roadStack(w, h)),
          Positioned(left: w * 0.886 - cs / 2, top: h * 0.04, width: cs, height: cs, child: WvCompass(heading: _heading)),
        ]);
      });
}
