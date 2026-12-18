import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'designs.dart';
import 'radar_family.dart';

/// «Wireframe Vision»: чёрный фон, голубая 3D-дорога в перспективе, машина снизу,
/// радарные дуги 500/1000/1500 м, большая скорость, компас, нижняя панель.
/// Всё рисуется кодом; дорога движется со скоростью GPS.

class WvTheme {
  static const bg = Color(0xFF000000);
  static const text = Color(0xFFFFFFFF);
  static const text2 = Color(0xFF8996A5);
  static const inactive = Color(0xFF26323C);
  static const road = Color(0xFF007FAF);
  static const cyan = Color(0xFF00CFFF);
  static const blue = Color(0xFF008CFF);
  static const radar = Color(0xFF00BFFF);
  static const warn = Color(0xFFFFC400);
  static const danger = Color(0xFFFF3030);
  static const ok = Color(0xFF00E600);
}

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

  @override
  void initState() {
    super.initState();
    _speed = widget.d.speed;
    _heading = widget.d.heading ?? 0;
    if (widget.animate) _ticker = createTicker(_tick)..start();
  }

  void _tick(Duration el) {
    final dt = (el - _last).inMicroseconds / 1e6;
    if (dt < 0.03) return; // ~30 кадров/с: экономим батарею
    _last = el;
    final s = math.min(dt, 0.1);
    _speed += (widget.d.speed - _speed) * (1 - math.exp(-s * 5));
    final target = widget.d.heading;
    if (target != null) {
      final diff = ((target - _heading + 540) % 360) - 180;
      _heading = (_heading + diff * (1 - math.exp(-s * 4)) + 360) % 360;
    }
    _phase += _speed / 20 * s; // на 90 км/ч — 4,5 клетки сетки в секунду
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
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 8),
      child: LayoutBuilder(builder: (context, b) {
        final panelH = math.min(b.maxHeight * 0.17, 96.0);
        return Column(children: [
          radarStatusBar(widget.status),
          const SizedBox(height: 4),
          Expanded(
            child: ValueListenableBuilder<int>(
              valueListenable: _frame,
              builder: (context, _, __) => _scene(),
            ),
          ),
          const SizedBox(height: 6),
          SizedBox(height: panelH, child: _bottom(panelH)),
        ]);
      }),
    );
  }

  // ---------- сцена ----------

  Widget _scene() => LayoutBuilder(builder: (context, b) {
        final w = b.maxWidth, h = b.maxHeight;
        final car = h * 0.34;
        final sz = h * 0.48;
        final cs = h * 0.34;
        final d = widget.d;
        return Stack(clipBehavior: Clip.hardEdge, children: [
          Positioned.fill(child: CustomPaint(painter: _RoadPainter(_phase))),
          Positioned.fill(
              child: CustomPaint(painter: _RadarPainter(layer: 0, range: widget.range, t: _time, blips: widget.blips, pulse: widget.animate))),
          Positioned(
            left: w / 2 - car * 0.68,
            bottom: 0,
            width: car * 1.36,
            height: car,
            child: CustomPaint(painter: _CarPainter()),
          ),
          Positioned.fill(
              child: CustomPaint(painter: _RadarPainter(layer: 1, range: widget.range, t: _time, blips: widget.blips, pulse: widget.animate))),
          Positioned(left: w / 2 - sz / 2, top: h * 0.01, width: sz, height: sz, child: _speedo(sz)),
          if (d.limit != null)
            Positioned(left: w / 2 - sz / 2 - h * 0.2, top: h * 0.14, child: limitSign(d.limit, h * 0.17)),
          Positioned(right: 2, top: h * 0.02, width: cs, child: _compass(cs)),
        ]);
      });

  Widget _speedo(double sz) {
    final d = widget.d;
    final maxV = d.unit == 'mph' ? 155.0 : 250.0;
    final frac = (_speed / maxV).clamp(0.0, 1.0);
    return Stack(alignment: Alignment.center, children: [
      Positioned.fill(child: CustomPaint(painter: _SpeedRingPainter(frac, d.over))),
      Column(mainAxisSize: MainAxisSize.min, children: [
        Text('${_speed.round()}',
            style: TextStyle(
                fontFamily: 'Roboto',
                color: d.over ? WvTheme.danger : WvTheme.text,
                fontSize: sz * 0.44,
                fontWeight: FontWeight.w700,
                height: 1.0)),
        Text(d.unit == 'mph' ? 'MPH' : 'KM/H',
            style: TextStyle(
                fontFamily: 'Roboto', color: WvTheme.text2, fontSize: sz * 0.1, fontWeight: FontWeight.w500, letterSpacing: 1.5, height: 1.2)),
      ]),
    ]);
  }

  Widget _compass(double cs) => Column(mainAxisSize: MainAxisSize.min, children: [
        SizedBox(width: cs, height: cs, child: CustomPaint(painter: _CompassPainter(_heading))),
        Text(widget.d.heading == null ? '—' : '${_heading.round() % 360}°',
            style: TextStyle(fontFamily: 'Roboto', color: WvTheme.text, fontSize: cs * 0.2, fontWeight: FontWeight.w500, height: 1.2)),
      ]);

  // ---------- нижняя панель ----------

  Widget _bottom(double h) {
    final s = widget.stats;
    Widget div() => Container(width: 1, height: h * 0.55, color: WvTheme.radar.withValues(alpha: 0.35));
    Widget stat(int flex, IconData icon, String label, String value) => Expanded(
          flex: flex,
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(icon, color: WvTheme.cyan, size: h * 0.44),
                SizedBox(width: h * 0.1),
                Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Text(label, style: TextStyle(fontFamily: 'Roboto', color: WvTheme.text2, fontSize: h * 0.17, height: 1.1)),
                  Text(value,
                      style: TextStyle(
                          fontFamily: 'Roboto', color: WvTheme.text, fontSize: h * 0.4, fontWeight: FontWeight.w700, height: 1.05)),
                ]),
              ]),
            ),
          ),
        );
    final active = widget.d.camLabel != null;
    final err = widget.status.camError;
    final shield = err ? WvTheme.warn : WvTheme.ok;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(h * 0.22),
        border: Border.all(color: WvTheme.radar.withValues(alpha: 0.55), width: 1),
        color: Colors.black.withValues(alpha: 0.6),
      ),
      child: Row(children: [
        stat(10, Icons.speed, 'Средняя скорость', s.avg),
        div(),
        stat(8, Icons.route, 'Путь', s.path),
        div(),
        stat(8, Icons.access_time, 'Время', s.time),
        div(),
        Expanded(
          flex: active ? 7 : 8,
          child: Center(
            child: active
                ? Padding(padding: const EdgeInsets.all(4), child: CameraStrip(d: widget.d))
                : FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(err ? Icons.gpp_maybe_outlined : Icons.gpp_good_outlined, color: shield, size: h * 0.6),
                      SizedBox(width: h * 0.1),
                      Text(err ? 'Нет данных\nкамер' : 'Защита\nактивна',
                          style: TextStyle(fontFamily: 'Roboto', color: WvTheme.text, fontSize: h * 0.22, height: 1.15)),
                    ]),
                  ),
          ),
        ),
      ]),
    );
  }
}

// ---------------------------------------------------------------------------
// 3D-дорога в перспективе

class _RoadPainter extends CustomPainter {
  _RoadPainter(this.phase);
  final double phase;

  static const _far = 34.0;

  @override
  void paint(Canvas c, Size s) {
    final w = s.width, h = s.height;
    final cx = w / 2, hy = h * 0.36;
    final dy = h - hy;
    final halfW = w * 0.30;
    c.save();
    c.clipRect(Offset.zero & s);

    // лёгкое свечение у горизонта
    final glow = Rect.fromCenter(center: Offset(cx, hy), width: w * 0.95, height: h * 0.24);
    c.drawOval(glow,
        Paint()..shader = RadialGradient(colors: [WvTheme.cyan.withValues(alpha: 0.2), Colors.transparent]).createShader(glow));

    double sy(double d, [double hh = 0]) => hy + (dy - hh * dy * 0.42) / d;
    double sx(double x, double d) => cx + x * halfW / d;
    double hill(double x, double z) {
      final ax = x.abs();
      final e = ((ax - 1.0) / 2.2).clamp(0.0, 1.0);
      final k = e * e * (3 - 2 * e);
      return k * 0.9 * (math.sin(x * 0.9 + z * 0.55) + 0.7 * math.sin(x * 0.35 - z * 0.9 + 1.3) + 0.4);
    }

    final fade = Rect.fromLTWH(0, hy, w, dy);
    Shader vfade(Color col, double a0, double a1) =>
        LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [col.withValues(alpha: a0), col.withValues(alpha: a1)])
            .createShader(fade);

    final f = phase - phase.floorToDouble();
    final zBase = phase.floorToDouble();

    // поперечные линии: дорога и холмы по бокам
    for (var n = 0; n <= _far.toInt() + 1; n++) {
      final d = n - f + 1;
      if (d < 0.55 || d > _far) continue;
      final a = math.pow(1 - d / _far, 1.2).toDouble();
      final zAbs = n + zBase;
      c.drawLine(Offset(sx(-1, d), sy(d)), Offset(sx(1, d), sy(d)),
          Paint()..color = WvTheme.cyan.withValues(alpha: 0.75 * a)..strokeWidth = 1.3);
      for (final side in const [-1.0, 1.0]) {
        final p = Path();
        var first = true;
        for (var x = 1.0; x <= 9.01; x += 0.5) {
          final xx = side * x;
          final pt = Offset(sx(xx, d), sy(d, hill(xx, zAbs)));
          if (first) {
            p.moveTo(pt.dx, pt.dy);
            first = false;
          } else {
            p.lineTo(pt.dx, pt.dy);
          }
        }
        c.drawPath(
            p,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.0
              ..color = WvTheme.road.withValues(alpha: 0.55 * a));
      }
    }

    // продольные линии рельефа
    final terr = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0
      ..shader = vfade(WvTheme.road, 0.0, 0.5);
    for (final side in const [-1.0, 1.0]) {
      for (var x = 1.5; x <= 9.01; x += 0.75) {
        final xx = side * x;
        final p = Path();
        var first = true;
        for (var z = -0.4; z <= _far; z += z < 6 ? 0.4 : 1.0) {
          final d = z + 1;
          if (d < 0.55) continue;
          final pt = Offset(sx(xx, d), sy(d, hill(xx, z + phase)));
          if (first) {
            p.moveTo(pt.dx, pt.dy);
            first = false;
          } else {
            p.lineTo(pt.dx, pt.dy);
          }
        }
        c.drawPath(p, terr);
      }
    }

    // границы дороги и полосы
    void lane(double x, Paint p) =>
        c.drawLine(Offset(sx(x, _far), sy(_far)), Offset(sx(x, 0.4), sy(0.4)), p);
    for (final x in const [-1.0, 1.0]) {
      lane(x, Paint()..strokeWidth = 5..shader = vfade(WvTheme.cyan, 0.0, 0.16));
      lane(x, Paint()..strokeWidth = 2..shader = vfade(WvTheme.cyan, 0.0, 0.95));
    }
    for (final x in const [-0.34, 0.34]) {
      lane(x, Paint()..strokeWidth = 1.6..shader = vfade(const Color(0xFF9FE9FF), 0.0, 0.6));
    }
    // осевая пунктирная линия движется вместе с дорогой
    const period = 1.2, dash = 0.6;
    final off = phase % period;
    for (var k = -1; k * period < _far; k++) {
      final z0 = k * period - off, z1 = z0 + dash;
      final d0 = math.max(z0 + 1, 0.4), d1 = z1 + 1;
      if (d1 <= 0.4 || d0 >= _far) continue;
      final a = (1 - d0 / _far).clamp(0.0, 1.0);
      c.drawLine(Offset(sx(0, d0), sy(d0)), Offset(sx(0, d1), sy(d1)),
          Paint()..strokeWidth = 2.4 / math.sqrt(d0)..color = const Color(0xFF9FE9FF).withValues(alpha: 0.7 * a));
    }
    c.restore();
  }

  @override
  bool shouldRepaint(_RoadPainter o) => o.phase != phase;
}

// ---------------------------------------------------------------------------
// радарные дуги, развёртка и маркеры камер

class _RadarPainter extends CustomPainter {
  _RadarPainter({required this.layer, required this.range, required this.t, required this.blips, required this.pulse});
  final int layer; // 0 — дуги под машиной, 1 — маркеры над ней
  final double range, t;
  final List<RadarBlip> blips;
  final bool pulse;

  @override
  void paint(Canvas c, Size s) {
    final w = s.width, h = s.height;
    final ctr = Offset(w / 2, h * 0.86);
    final rx = math.min(w * 0.40, h * 1.5), ry = h * 0.40;

    Offset at(double ang, double frac) =>
        ctr + Offset(math.sin(ang) * rx * frac, -math.cos(ang) * ry * frac);

    if (layer == 0) {
      // развёртка
      final sw = math.sin(t * 1.1) * 80 * math.pi / 180;
      final trail = 22 * math.pi / 180;
      final dir = math.cos(t * 1.1) >= 0 ? 1.0 : -1.0;
      final path = Path()..moveTo(ctr.dx, ctr.dy);
      for (var i = 0; i <= 12; i++) {
        final a = sw - dir * trail * i / 12;
        final p = at(a, 1.0);
        path.lineTo(p.dx, p.dy);
      }
      path.close();
      c.drawPath(path, Paint()..color = WvTheme.radar.withValues(alpha: 0.09));
      final tip = at(sw, 1.0);
      c.drawLine(ctr, tip, Paint()..color = WvTheme.radar.withValues(alpha: 0.5)..strokeWidth = 1.2);

      // дуги 500 / 1000 / 1500 (по настроенной дальности)
      final arc = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.3
        ..color = WvTheme.radar.withValues(alpha: 0.42);
      for (var i = 1; i <= 3; i++) {
        final r = Rect.fromCenter(center: ctr, width: 2 * rx * i / 3, height: 2 * ry * i / 3);
        c.drawArc(r, math.pi * 1.04, math.pi * 0.92, false, arc);
        final tp = TextPainter(
          text: TextSpan(
              text: '${(range * i / 3).round()} м',
              style: const TextStyle(fontFamily: 'Roboto', color: WvTheme.text2, fontSize: 11, fontWeight: FontWeight.w500)),
          textDirection: TextDirection.ltr,
        )..layout();
        final p = at(-52 * math.pi / 180, i / 3);
        c.drawRRect(
            RRect.fromRectAndRadius(Rect.fromCenter(center: p, width: tp.width + 8, height: tp.height + 2), const Radius.circular(4)),
            Paint()..color = Colors.black.withValues(alpha: 0.7));
        tp.paint(c, p - Offset(tp.width / 2, tp.height / 2));
      }
      return;
    }

    // маркеры: по расстоянию и относительному курсу; камеры позади не показываем
    for (final b in blips) {
      if (b.dist > range) continue;
      final a = b.rel * math.pi / 180;
      if (math.cos(a) < -0.05) continue;
      final frac = (b.dist / range).clamp(0.0, 1.0);
      final g = at(a, frac); // точка на земле
      final col = b.target ? WvTheme.danger : WvTheme.warn;
      final rad = h * (0.03 + 0.03 * (1 - frac)) * (b.target ? 1.2 : 1.0);
      final m = g - Offset(0, rad * 2.5);
      // кольцо на земле и стойка
      c.drawOval(Rect.fromCenter(center: g, width: rad * 3, height: rad * 1.1),
          Paint()..style = PaintingStyle.stroke..strokeWidth = 1.2..color = col.withValues(alpha: 0.6));
      c.drawLine(g, m + Offset(0, rad), Paint()..strokeWidth = 1.2..color = col.withValues(alpha: 0.6));
      if (b.target && pulse) {
        final k = (t * 1.4) % 1.0;
        c.drawCircle(m, rad * (1.1 + 0.9 * k),
            Paint()..style = PaintingStyle.stroke..strokeWidth = 1.5..color = col.withValues(alpha: 0.55 * (1 - k)));
      }
      c.drawCircle(m, rad, Paint()..color = Colors.black);
      c.drawCircle(m, rad, Paint()..color = col.withValues(alpha: 0.22));
      c.drawCircle(m, rad, Paint()..style = PaintingStyle.stroke..strokeWidth = 2..color = col);
      final tp = TextPainter(
        text: TextSpan(
            text: String.fromCharCode(Icons.videocam.codePoint),
            style: TextStyle(fontFamily: 'MaterialIcons', fontSize: rad * 1.3, color: col)),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(c, m - Offset(tp.width / 2, tp.height / 2));
    }
  }

  @override
  bool shouldRepaint(_RadarPainter o) => true;
}

// ---------------------------------------------------------------------------
// машина сзади (контур)

class _CarPainter extends CustomPainter {
  @override
  void paint(Canvas c, Size s) {
    final w = s.width, h = s.height;
    Offset p(double x, double y) => Offset(x * w, y * h);
    final body = Path()
      ..moveTo(p(0.03, 0.9).dx, p(0.03, 0.9).dy)
      ..lineTo(p(0.03, 0.62).dx, p(0.03, 0.62).dy)
      ..quadraticBezierTo(p(0.03, 0.52).dx, p(0.03, 0.52).dy, p(0.14, 0.5).dx, p(0.14, 0.5).dy)
      ..lineTo(p(0.24, 0.16).dx, p(0.24, 0.16).dy)
      ..quadraticBezierTo(p(0.26, 0.08).dx, p(0.26, 0.08).dy, p(0.36, 0.08).dx, p(0.36, 0.08).dy)
      ..lineTo(p(0.64, 0.08).dx, p(0.64, 0.08).dy)
      ..quadraticBezierTo(p(0.74, 0.08).dx, p(0.74, 0.08).dy, p(0.76, 0.16).dx, p(0.76, 0.16).dy)
      ..lineTo(p(0.86, 0.5).dx, p(0.86, 0.5).dy)
      ..quadraticBezierTo(p(0.97, 0.52).dx, p(0.97, 0.52).dy, p(0.97, 0.62).dx, p(0.97, 0.62).dy)
      ..lineTo(p(0.97, 0.9).dx, p(0.97, 0.9).dy)
      ..close();
    c.drawPath(body, Paint()..color = const Color(0xFF020A10));
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeJoin = StrokeJoin.round
      ..color = WvTheme.cyan.withValues(alpha: 0.9);
    c.drawPath(body, line);

    // заднее стекло
    final glass = Path()
      ..moveTo(p(0.2, 0.46).dx, p(0.2, 0.46).dy)
      ..lineTo(p(0.29, 0.17).dx, p(0.29, 0.17).dy)
      ..lineTo(p(0.71, 0.17).dx, p(0.71, 0.17).dy)
      ..lineTo(p(0.8, 0.46).dx, p(0.8, 0.46).dy)
      ..close();
    c.drawPath(glass, Paint()..color = WvTheme.blue.withValues(alpha: 0.12));
    c.drawPath(glass, line..strokeWidth = 1.3);
    // сетка на стекле
    final thin = Paint()..style = PaintingStyle.stroke..strokeWidth = 0.8..color = WvTheme.road.withValues(alpha: 0.7);
    c.drawLine(p(0.5, 0.17), p(0.5, 0.46), thin);
    c.drawLine(p(0.245, 0.31), p(0.755, 0.31), thin);

    // задние фонари
    for (final m in const [false, true]) {
      double x(double v) => m ? 1 - v : v;
      final lamp = Path()
        ..moveTo(p(x(0.06), 0.56).dx, p(x(0.06), 0.56).dy)
        ..lineTo(p(x(0.3), 0.56).dx, p(x(0.3), 0.56).dy)
        ..lineTo(p(x(0.27), 0.66).dx, p(x(0.27), 0.66).dy)
        ..lineTo(p(x(0.06), 0.66).dx, p(x(0.06), 0.66).dy)
        ..close();
      c.drawPath(lamp, Paint()..color = const Color(0xFFFF4040).withValues(alpha: 0.3));
      c.drawPath(lamp, Paint()..style = PaintingStyle.stroke..strokeWidth = 1.6..color = const Color(0xFFFF4A4A));
    }

    // знак по центру и световая полоса
    final cc = p(0.5, 0.68);
    c.drawCircle(cc, h * 0.075, Paint()..color = WvTheme.cyan.withValues(alpha: 0.15));
    c.drawCircle(cc, h * 0.075, Paint()..style = PaintingStyle.stroke..strokeWidth = 2..color = WvTheme.cyan);
    c.drawLine(p(0.27, 0.84), p(0.73, 0.84),
        Paint()..strokeWidth = 3.2..strokeCap = StrokeCap.round..color = WvTheme.cyan.withValues(alpha: 0.95));
    // низ бампера и колёса
    c.drawLine(p(0.03, 0.9), p(0.97, 0.9), line..strokeWidth = 1.2);
    for (final x in const [0.1, 0.9]) {
      c.drawLine(p(x - 0.06, 0.9), p(x - 0.06, 0.99), thin..strokeWidth = 1.4);
      c.drawLine(p(x + 0.06, 0.9), p(x + 0.06, 0.99), thin);
    }
  }

  @override
  bool shouldRepaint(_CarPainter o) => false;
}

// ---------------------------------------------------------------------------
// кольцо скорости

class _SpeedRingPainter extends CustomPainter {
  _SpeedRingPainter(this.frac, this.over);
  final double frac;
  final bool over;

  @override
  void paint(Canvas c, Size s) {
    final r = math.min(s.width, s.height) / 2 - 6;
    if (r < 20) return;
    final ctr = s.center(Offset.zero);
    final rect = Rect.fromCircle(center: ctr, radius: r);
    const start = 150 * math.pi / 180, sweep = 240 * math.pi / 180;
    final sw = math.max(4.0, r * 0.07);
    c.drawArc(rect, start, sweep, false,
        Paint()..style = PaintingStyle.stroke..strokeWidth = sw..strokeCap = StrokeCap.round..color = WvTheme.inactive);
    if (frac > 0.003) {
      final p = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = sw
        ..strokeCap = StrokeCap.round;
      if (over) {
        p.color = WvTheme.danger;
      } else {
        p.shader = SweepGradient(
          startAngle: start,
          endAngle: start + 2 * math.pi,
          colors: const [WvTheme.blue, WvTheme.cyan, WvTheme.cyan],
          stops: [0.0, (sweep / (2 * math.pi)), 1.0],
        ).createShader(rect);
      }
      c.drawArc(rect, start, sweep * frac, false, p);
    }
    // тонкие деления
    final tick = Paint()..strokeWidth = 1..color = WvTheme.text2.withValues(alpha: 0.5);
    for (var i = 0; i <= 10; i++) {
      final a = start + sweep * i / 10;
      final r0 = r - sw * 1.2, r1 = r - sw * (i % 5 == 0 ? 2.4 : 1.9);
      c.drawLine(ctr + Offset(math.cos(a), math.sin(a)) * r0, ctr + Offset(math.cos(a), math.sin(a)) * r1, tick);
    }
  }

  @override
  bool shouldRepaint(_SpeedRingPainter o) => o.frac != frac || o.over != over;
}

// ---------------------------------------------------------------------------
// компас: шкала вращается, указатель сверху неподвижен

class _CompassPainter extends CustomPainter {
  _CompassPainter(this.heading);
  final double heading;

  @override
  void paint(Canvas c, Size s) {
    final r = math.min(s.width, s.height) / 2 - 4;
    final ctr = s.center(Offset.zero);
    c.drawCircle(ctr, r, Paint()..color = Colors.black.withValues(alpha: 0.55));
    c.drawCircle(ctr, r, Paint()..style = PaintingStyle.stroke..strokeWidth = 1.4..color = WvTheme.radar.withValues(alpha: 0.7));
    const names = {0: 'С', 90: 'В', 180: 'Ю', 270: 'З'};
    for (var deg = 0; deg < 360; deg += 10) {
      final a = (deg - heading) * math.pi / 180 - math.pi / 2;
      final dir = Offset(math.cos(a), math.sin(a));
      final major = deg % 90 == 0;
      final len = major ? 0.0 : (deg % 30 == 0 ? r * 0.12 : r * 0.07);
      if (!major) {
        c.drawLine(ctr + dir * (r - 2), ctr + dir * (r - 2 - len),
            Paint()..strokeWidth = 1..color = WvTheme.text2.withValues(alpha: 0.8));
      } else {
        final tp = TextPainter(
          text: TextSpan(
              text: names[deg],
              style: TextStyle(
                  fontFamily: 'Roboto',
                  color: deg == 0 ? WvTheme.cyan : WvTheme.text,
                  fontSize: r * 0.26,
                  fontWeight: FontWeight.w600)),
          textDirection: TextDirection.ltr,
        )..layout();
        final p = ctr + dir * (r * 0.78);
        tp.paint(c, p - Offset(tp.width / 2, tp.height / 2));
      }
    }
    // неподвижный указатель курса
    c.drawPath(
        Path()
          ..moveTo(ctr.dx, ctr.dy - r + 1)
          ..lineTo(ctr.dx - r * 0.09, ctr.dy - r * 0.78)
          ..lineTo(ctr.dx + r * 0.09, ctr.dy - r * 0.78)
          ..close(),
        Paint()..color = WvTheme.cyan);
    // стрелка машины в центре
    c.drawPath(
        Path()
          ..moveTo(ctr.dx, ctr.dy - r * 0.22)
          ..lineTo(ctr.dx - r * 0.13, ctr.dy + r * 0.14)
          ..lineTo(ctr.dx, ctr.dy + r * 0.07)
          ..lineTo(ctr.dx + r * 0.13, ctr.dy + r * 0.14)
          ..close(),
        Paint()..color = WvTheme.text);
  }

  @override
  bool shouldRepaint(_CompassPainter o) => o.heading != heading;
}
