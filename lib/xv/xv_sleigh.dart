import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'xv_theme.dart';

/// Упряжка оленей впереди (вид сзади) и поводья.
class XvReindeerPainter extends CustomPainter {
  XvReindeerPainter({required this.t, required this.speed, required this.lights, required this.motion});
  final double t, speed;
  final bool lights, motion;

  @override
  void paint(Canvas c, Size s) {
    final g = XvGeom(s);
    final u = g.u;
    // (x, z, масштаб, фаза бега) — три оленя, средний дальше
    final team = [(-1.55, 7.2, 1.0, 0.0), (1.55, 7.2, 1.0, math.pi), (0.0, 9.0, 0.82, math.pi / 2)];
    final gait = motion ? math.min(speed / 30.0, 3.0) : 0.0;
    for (final r in team.reversed) {
      _deer(c, g, r.$1, r.$2, r.$3, r.$4, gait);
    }
    // поводья от рук к оленям
    final hand1 = g.p(6.6, 7.25), hand2 = g.p(9.4, 7.25);
    final reinPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = u * 0.035
      ..color = const Color(0xFF7A1F25);
    for (final e in [(hand1, -1.55), (hand2, 1.55)]) {
      final to = g.at(e.$2 * 0.9, 1.9, 7.2);
      c.drawPath(Path()..moveTo(e.$1.dx, e.$1.dy)..quadraticBezierTo((e.$1.dx + to.dx) / 2, e.$1.dy - u * 0.2, to.dx, to.dy), reinPaint);
    }
    final mid = g.at(0, 1.9, 9.0);
    for (final h in [hand1, hand2]) {
      c.drawPath(Path()..moveTo(h.dx, h.dy)..quadraticBezierTo((h.dx + mid.dx) / 2, h.dy - u * 0.5, mid.dx, mid.dy), reinPaint..strokeWidth = u * 0.025);
    }
  }

  void _deer(Canvas c, XvGeom g, double x, double z, double k, double ph, double gait) {
    final bob = motion ? math.sin(t * 6 * (0.5 + gait * 0.5) + ph) * 0.05 * (gait > 0 ? 1 : 0.2) : 0.0;
    final base = g.ground(x, z);
    final sc = g.u * 3.1 / z; // пикселей на метр
    final body = const Color(0xFF3A2A22), dark = const Color(0xFF1C130F);
    final yb = base.dy + bob * sc;
    // тень
    c.drawOval(Rect.fromCenter(center: base.translate(0, sc * 0.05), width: sc * 1.4, height: sc * 0.35), Paint()..color = Colors.black.withValues(alpha: 0.35));
    // ноги
    for (final dx in const [-0.28, 0.28]) {
      final sw = motion ? math.sin(t * 6 * (0.5 + gait * 0.5) + ph + (dx > 0 ? math.pi : 0)) * 0.15 * math.min(gait, 1) : 0.0;
      c.drawLine(Offset(base.dx + dx * sc, yb - sc * 0.85), Offset(base.dx + (dx + sw) * sc, base.dy), Paint()..strokeWidth = sc * 0.14..strokeCap = StrokeCap.round..color = dark);
    }
    // корпус и круп
    c.drawOval(Rect.fromCenter(center: Offset(base.dx, yb - sc * 1.15), width: sc * 1.0, height: sc * 0.95), Paint()..color = body);
    c.drawOval(Rect.fromCenter(center: Offset(base.dx, yb - sc * 1.25), width: sc * 0.85, height: sc * 0.55), Paint()..color = const Color(0xFF5B4435));
    // хвост
    c.drawCircle(Offset(base.dx, yb - sc * 1.05), sc * 0.07, Paint()..color = XvTheme.snow);
    // шея и голова поверх (смотрит вперёд, видим затылок)
    c.drawOval(Rect.fromCenter(center: Offset(base.dx, yb - sc * 1.75), width: sc * 0.34, height: sc * 0.5), Paint()..color = body);
    c.drawCircle(Offset(base.dx, yb - sc * 2.0), sc * 0.17, Paint()..color = body);
    // рога
    final ant = Paint()..style = PaintingStyle.stroke..strokeWidth = sc * 0.06..strokeCap = StrokeCap.round..color = const Color(0xFF4A382C);
    for (final sd in const [-1.0, 1.0]) {
      final p0 = Offset(base.dx + sd * sc * 0.1, yb - sc * 2.1);
      final p1 = Offset(base.dx + sd * sc * 0.45, yb - sc * 2.55);
      c.drawPath(Path()..moveTo(p0.dx, p0.dy)..quadraticBezierTo(p0.dx + sd * sc * 0.3, p0.dy - sc * 0.15, p1.dx, p1.dy), ant);
      c.drawLine(Offset(p0.dx + sd * sc * 0.2, p0.dy - sc * 0.15), Offset(p1.dx - sd * sc * 0.1, p1.dy + sc * 0.15), ant);
      c.drawLine(p1, Offset(p1.dx + sd * sc * 0.12, p1.dy - sc * 0.25), ant);
    }
    // упряжь: золотой хомут с колокольчиками
    final col = Offset(base.dx, yb - sc * 1.55);
    c.drawArc(Rect.fromCenter(center: col, width: sc * 0.7, height: sc * 0.3), 0, math.pi, false,
        Paint()..style = PaintingStyle.stroke..strokeWidth = sc * 0.05..color = XvTheme.gold);
    for (final dx in const [-0.3, 0, 0.3]) {
      final bp = Offset(col.dx + dx * sc, col.dy + sc * 0.16);
      if (lights) c.drawCircle(bp, sc * 0.12, Paint()..color = XvTheme.gold.withValues(alpha: 0.35));
      c.drawCircle(bp, sc * 0.05, Paint()..color = const Color(0xFFFFE2A8));
    }
    // красный нос у переднего среднего не виден; подсветка спины снегом
    c.drawOval(Rect.fromCenter(center: Offset(base.dx, yb - sc * 1.5), width: sc * 0.7, height: sc * 0.16), Paint()..color = XvTheme.snow.withValues(alpha: 0.5));
  }

  @override
  bool shouldRepaint(XvReindeerPainter o) => true;
}

/// Борт саней, руки в белых перчатках и фонарь — передний план у нижнего края.
class XvSleighPainter extends CustomPainter {
  XvSleighPainter({required this.t, required this.lights, required this.sway});
  final double t;
  final bool lights;
  final double sway;

  @override
  void paint(Canvas c, Size s) {
    final g = XvGeom(s);
    final u = g.u;
    final dy = math.sin(t * 2.2) * u * 0.02 + sway;
    // борт саней: золотой загнутый полоз и красная обивка
    final rail = Path()
      ..moveTo(g.p(0.0, 9.2).dx, g.p(0, 9.2).dy + dy)
      ..quadraticBezierTo(g.p(2.5, 7.45).dx, g.p(2.5, 7.45).dy + dy, g.p(8.0, 7.55).dx, g.p(8, 7.55).dy + dy)
      ..quadraticBezierTo(g.p(13.5, 7.45).dx, g.p(13.5, 7.45).dy + dy, g.p(16.0, 9.2).dx, g.p(16, 9.2).dy + dy)
      ..lineTo(g.p(16, 10).dx, g.p(16, 10).dy)
      ..lineTo(g.p(0, 10).dx, g.p(0, 10).dy)
      ..close();
    c.drawPath(rail, Paint()..color = XvTheme.red.withValues(alpha: 0.92));
    c.drawPath(
        rail,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = u * 0.12
          ..strokeJoin = StrokeJoin.round
          ..shader = const LinearGradient(colors: [Color(0xFFB5762A), XvTheme.gold, Color(0xFFFFE2A8), XvTheme.gold, Color(0xFFB5762A)])
              .createShader(Rect.fromLTWH(0, g.p(0, 7).dy, s.width, u * 2)));
    // завиток на носу
    final curl = Paint()..style = PaintingStyle.stroke..strokeWidth = u * 0.1..strokeCap = StrokeCap.round..color = XvTheme.gold;
    for (final sd in const [0.0, 16.0]) {
      final p = g.p(sd, 8.5);
      c.drawCircle(Offset(p.dx + (sd == 0 ? u * 0.25 : -u * 0.25), p.dy + dy), u * 0.22, curl);
    }

    // руки: белые перчатки и красные рукава к краям
    for (final hx in const [6.6, 9.4]) {
      final p = g.p(hx, 7.25).translate(0, dy);
      final sleeve = Path()
        ..moveTo(p.dx - u * 0.35 * (hx < 8 ? 1.9 : 0.6), p.dy + u * 1.6)
        ..quadraticBezierTo(p.dx + (hx < 8 ? -u * 0.2 : u * 0.2), p.dy + u * 0.5, p.dx + (hx < 8 ? -u * 0.15 : u * 0.15), p.dy + u * 0.1)
        ..lineTo(p.dx + (hx < 8 ? u * 0.45 : u * 0.1), p.dy + u * 0.1)
        ..quadraticBezierTo(p.dx + (hx < 8 ? u * 0.6 : u * 0.75), p.dy + u * 0.9, p.dx + (hx < 8 ? u * 0.5 : u * 0.9), p.dy + u * 1.6)
        ..close();
      c.drawPath(sleeve, Paint()..color = const Color(0xFF9C1E27));
      c.drawPath(Path()..addOval(Rect.fromCenter(center: p.translate(u * 0.1, u * 0.1), width: u * 0.62, height: u * 0.28)), Paint()..color = XvTheme.snow);
      c.drawCircle(p, u * 0.21, Paint()..color = XvTheme.snow);
      for (var i = -1; i <= 1; i++) {
        c.drawCircle(p.translate(i * u * 0.1, -u * 0.17), u * 0.07, Paint()..color = const Color(0xFFDDE8F4));
      }
    }
    // фонарь на правом борту
    final lp = g.p(12.7, 7.6).translate(0, dy);
    if (lights) {
      c.drawCircle(lp, u * 1.1, Paint()..shader = RadialGradient(colors: [XvTheme.gold.withValues(alpha: 0.55), Colors.transparent]).createShader(Rect.fromCircle(center: lp, radius: u * 1.1)));
    }
    c.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: lp.translate(0, -u * 0.2), width: u * 0.34, height: u * 0.46), Radius.circular(u * 0.07)), Paint()..color = const Color(0xFFFFE2A8));
    c.drawLine(lp.translate(0, -u * 0.43), lp.translate(0, -u * 0.6), Paint()..strokeWidth = u * 0.05..color = XvTheme.gold);
  }

  @override
  bool shouldRepaint(XvSleighPainter o) => true;
}
