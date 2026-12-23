import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:flutter/scheduler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../designs.dart';
import '../section_panel.dart';
import '../fuel_api.dart';
import '../fuel_nav.dart';
import '../weather.dart';
import '../xv/compass_tape.dart';
import '../xv/road_badge.dart';
import '../xv/nordic.dart';
import '../radar_family.dart';
import 'car_painter.dart';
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
  Color _edgeCol = WvTheme.cyan;
  static String _navPref = 'ask'; // время: false — поездки, true — текущее (по нажатию)

  bool get _lost {
    final s = widget.status;
    if (s.gpsLost) return true;
    final f = s.lastFix;
    return f != null && DateTime.now().difference(f).inSeconds > 6;
  }

  @override
  void initState() {
    super.initState();
    _loadNav();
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

  void _loadNav() {
    SharedPreferences.getInstance().then((p) => _navPref = p.getString('fuel_nav') ?? 'ask').catchError((_) => 'ask');
  }

  void _go(RadarBlip b) {
    final st = b.ref;
    if (st is Station) Nav.byPref(context, st, _navPref);
  }

  /// Ближайшая заправка впереди (до 2 км) — для плашки.
  RadarBlip? get _fuelAhead {
    if (_lost) return null;
    RadarBlip? best;
    for (final b in widget.blips) {
      if (!b.fuel || b.dist > 2000) continue;
      if (math.cos(b.rel * math.pi / 180) < 0.64) continue; // ±50° от курса
      if (best == null || b.dist < best.dist) best = b;
    }
    return best;
  }

  @override
  void dispose() {
    _ticker?.dispose();
    _frame.dispose();
    super.dispose();
  }

  Widget _panel({required bool grid}) => ValueListenableBuilder<int>(
      valueListenable: _frame,
      builder: (context, _, __) => NordicCamAlert.active(widget.d, _lost)
          // ближе 500 м: вся панель мигает и показывает камеру, отсчёт и скорость
          ? LayoutBuilder(
              builder: (context, c) => Container(
                decoration: NordicCamAlert.deco(grid ? 22 : c.maxHeight * 0.3, alert: true, on: (_time * 3).floor().isEven),
                child: NordicCamAlert.content(widget.d, c.maxHeight, compact: grid, speed: _speed),
              ),
            )
          : widget.d.section != null && !_lost
          ? SectionPanel(v: widget.d.section!, unit: widget.d.unit, tall: grid, speed: _speed)
          : WvTripPanel(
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
              Positioned(left: mw * 0.16, right: mw * 0.16, top: mh * 0.16, height: mw * 0.115, child: CompassTape(heading: widget.d.heading == null ? null : _heading)),
              Positioned(left: mw * 0.1, right: mw * 0.1, top: mh * 0.16 + mw * 0.125, height: mw * 0.055, child: RoadBadge(road: widget.d.road)),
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

  /// Плашка опасной погоды по курсу: «Гололёд через 30 км».
  Widget _wxBanner(WxPoint p, double h, double maxW) {
    const col = Color(0xFF7FD4FF);
    final fs = (h * 0.075).clamp(16.0, 34.0);
    final where = p.km == 0 ? 'здесь' : 'через ${p.km} км';
    return GestureDetector(
      onTap: () => showWeatherSheet(context, widget.status.weather!),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxW),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Container(
            padding: EdgeInsets.fromLTRB(fs * 0.5, fs * 0.35, fs * 0.7, fs * 0.35),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(fs * 0.7),
              color: const Color(0xFF05101C).withValues(alpha: 0.9),
              border: Border.all(color: col, width: 2),
              boxShadow: [BoxShadow(color: col.withValues(alpha: 0.35), blurRadius: 14)],
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Container(
                padding: EdgeInsets.all(fs * 0.22),
                decoration: const BoxDecoration(shape: BoxShape.circle, color: col),
                child: Icon(p.icon, color: Colors.black, size: fs * 0.9),
              ),
              SizedBox(width: fs * 0.45),
              Text(p.hazard!, style: TextStyle(fontFamily: 'Roboto', color: col, fontSize: fs * 0.95, fontWeight: FontWeight.w700)),
              SizedBox(width: fs * 0.4),
              Text(where, style: TextStyle(fontFamily: 'Roboto', color: WvTheme.text, fontSize: fs * 0.8)),
              SizedBox(width: fs * 0.5),
              Text(p.tempText, style: TextStyle(fontFamily: 'Roboto', color: WvTheme.text, fontSize: fs * 0.95, fontWeight: FontWeight.w600)),
            ]),
          ),
        ),
      ),
    );
  }

  /// Плашка заправки впереди (когда нет камеры): марка, цена, расстояние; нажатие — навигация.
  Widget _fuelBanner(RadarBlip b, double h, double maxW) {
    const col = RadarBlip.fuelColor;
    final dist = b.dist;
    final dt = dist >= 1000 ? '${(dist / 1000).toStringAsFixed(1)} км' : '${(dist / 10).round() * 10} м';
    final fs = (h * 0.075).clamp(16.0, 34.0);
    final name = (b.label ?? 'Заправка').split(' · ').first;
    return GestureDetector(
      onTap: () => _go(b),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxW),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Container(
            padding: EdgeInsets.fromLTRB(fs * 0.5, fs * 0.3, fs * 0.6, fs * 0.3),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(fs * 0.7),
              color: const Color(0xFF05101C).withValues(alpha: 0.9),
              border: Border.all(color: col, width: 2),
              boxShadow: [BoxShadow(color: col.withValues(alpha: 0.35), blurRadius: 14)],
            ),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Row(mainAxisSize: MainAxisSize.min, children: [
                Container(
                  padding: EdgeInsets.all(fs * 0.22),
                  decoration: const BoxDecoration(shape: BoxShape.circle, color: col),
                  child: Icon(Icons.local_gas_station, color: Colors.white, size: fs * 0.9),
                ),
                if (b.best) Padding(padding: EdgeInsets.only(left: fs * 0.2), child: Icon(Icons.star, color: const Color(0xFFFFD54F), size: fs * 0.8)),
                SizedBox(width: fs * 0.4),
                Text(name, style: TextStyle(fontFamily: 'Roboto', color: WvTheme.text, fontSize: fs * 0.62, fontWeight: FontWeight.w500)),
                SizedBox(width: fs * 0.5),
                Text(dt, style: TextStyle(fontFamily: 'Roboto', color: col, fontSize: fs * 1.15, fontWeight: FontWeight.w700, height: 1.0)),
                if (b.priceText != null) ...[
                  SizedBox(width: fs * 0.5),
                  Text(b.priceText!, style: TextStyle(fontFamily: 'Roboto', color: RadarBlip.tierColor(b.tier), fontSize: fs * 0.9, fontWeight: FontWeight.w700)),
                ],
                SizedBox(width: fs * 0.4),
                Icon(Icons.navigation, color: WvTheme.text2, size: fs * 0.8),
              ]),
              SizedBox(height: fs * 0.25),
              SizedBox(
                width: fs * 9,
                height: fs * 0.18,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(fs),
                  child: Stack(children: [
                    Positioned.fill(child: Container(color: Colors.white.withValues(alpha: 0.12))),
                    FractionallySizedBox(widthFactor: (dist / 2000).clamp(0.02, 1.0), child: Container(color: col)),
                  ]),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  /// Плашка состояния GPS (скорость теперь в нижней панели).
  Widget _noteView(double h, double maxW) {
    // ближе 500 м камера уже в нижней панели — плашку не дублируем
    if (_alertLevel > 0 && !NordicCamAlert.active(widget.d, _lost)) return _camBanner(h, maxW);
    final camNear = NordicCamAlert.active(widget.d, _lost);
    final wd = widget.status.weather?.danger;
    if (wd != null && !_lost && !camNear) return _wxBanner(wd, h, maxW);
    final fa = camNear ? null : _fuelAhead;
    if (fa != null && !_lost && widget.status.gpsOk) return _fuelBanner(fa, h, maxW);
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
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTapUp: (e) {
        RadarBlip? hit;
        var bestD = h * 0.09;
        for (final b in blips) {
          if (!b.fuel) continue;
          final m = WvRadarPainter.markerAt(b, Size(w, h), widget.range);
          if (m == null) continue;
          final d = (m - e.localPosition).distance;
          if (d < bestD) {
            bestD = d;
            hit = b;
          }
        }
        if (hit != null) _go(hit);
      },
      child: Stack(clipBehavior: Clip.hardEdge, children: [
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
    ]));
  }

  Widget _scene() => LayoutBuilder(builder: (context, b) {
        final w = b.maxWidth, h = b.maxHeight;
        return Stack(clipBehavior: Clip.hardEdge, children: [
          Positioned.fill(child: _roadStack(w, h)),
          Positioned(left: w * 0.69, top: h * 0.07, width: w * 0.28, height: h * 0.14, child: CompassTape(heading: widget.d.heading == null ? null : _heading)),
          Positioned(left: w * 0.69, top: h * 0.225, width: w * 0.28, height: h * 0.07, child: RoadBadge(road: widget.d.road)),
        ]);
      });
}
