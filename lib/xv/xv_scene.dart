import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'xv_theme.dart';

/// Ночная рождественская деревня: небо, дома, фонари, ёлки, ярмарка, дорога, снег.
/// [dist] — пройденный путь в метрах сцены, от него зависит положение всего вдоль улицы.
class XvScenePainter extends CustomPainter {
  XvScenePainter({required this.dist, required this.t, required this.lights, required this.snow, required this.motion});
  final double dist, t;
  final bool lights; // тёплая подсветка и гирлянды
  final int snow; // число снежинок, 0 — выключен
  final bool motion; // мерцание звёзд и снег

  static const _fog = Color(0xFF12274A);
  static const _seg = 7.0; // длина участка улицы, м

  @override
  void paint(Canvas c, Size s) {
    final g = XvGeom(s);
    final u = g.u;
    final horizon = g.p(0, XvGeom.vy).dy;

    // небо
    final skyRect = Rect.fromLTWH(0, 0, s.width, horizon);
    c.drawRect(
        skyRect,
        Paint()
          ..shader = const LinearGradient(
                  begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [XvTheme.night, Color(0xFF0F2347), Color(0xFF1B3868)])
              .createShader(skyRect));
    for (var i = 0; i < 110; i++) {
      final x = xvRnd(i, 1) * s.width;
      final y = xvRnd(i, 2) * (horizon - u * 0.6);
      final tw = motion ? 0.55 + 0.35 * math.sin(t * (0.8 + xvRnd(i, 3) * 2) + i) : 0.7;
      c.drawCircle(Offset(x, y), u * (0.01 + 0.014 * xvRnd(i, 4)), Paint()..color = Colors.white.withValues(alpha: tw * (0.25 + 0.6 * xvRnd(i, 5))));
    }

    // дальний силуэт деревни и церковь
    final far = Paint()..color = const Color(0xFF0B1730);
    for (var i = 0; i < 26; i++) {
      final x = 1.2 + i * 0.52 + xvRnd(i, 7) * 0.2;
      if ((x - 8).abs() < 0.5) continue;
      final w = 0.35 + xvRnd(i, 8) * 0.3, h = 0.25 + xvRnd(i, 9) * 0.35;
      final r = Rect.fromLTWH(g.p(x, 0).dx, g.p(0, XvGeom.vy - h).dy, w * u, h * u);
      c.drawRect(r, far);
      c.drawPath(Path()..moveTo(r.left - 0.04 * u, r.top)..lineTo(r.center.dx, r.top - 0.25 * u)..lineTo(r.right + 0.04 * u, r.top)..close(), far);
      if (xvRnd(i, 10) > 0.4) {
        c.drawRect(Rect.fromLTWH(r.left + w * u * 0.35, r.top + h * u * 0.35, 0.1 * u, 0.12 * u), Paint()..color = XvTheme.gold.withValues(alpha: 0.8));
      }
    }
    final tower = Rect.fromLTRB(g.p(11.35, 0).dx, g.p(0, 2.1).dy, g.p(11.95, 0).dx, g.p(0, 4.05).dy);
    c.drawRect(tower, Paint()..color = const Color(0xFF111C33));
    c.drawPath(
        Path()
          ..moveTo(tower.left - 0.08 * u, tower.top)
          ..lineTo(tower.center.dx, g.p(0, 0.85).dy)
          ..lineTo(tower.right + 0.08 * u, tower.top)
          ..close(),
        Paint()..color = const Color(0xFF1B2B4B));
    c.drawLine(Offset(tower.center.dx, g.p(0, 0.85).dy), tower.topLeft + Offset(-0.08 * u, 0), Paint()..strokeWidth = 1.2..color = XvTheme.ice.withValues(alpha: 0.6));
    c.drawRect(Rect.fromLTWH(tower.center.dx - 0.07 * u, tower.top + 0.3 * u, 0.14 * u, 0.3 * u), Paint()..color = XvTheme.gold);

    // тёплое свечение в конце улицы
    final vp = g.p(XvGeom.vx, XvGeom.vy);
    final glow = Rect.fromCircle(center: vp, radius: u * 3.2);
    c.drawCircle(vp, u * 3.2, Paint()..shader = RadialGradient(colors: [XvTheme.gold.withValues(alpha: 0.38), Colors.transparent]).createShader(glow));

    // земля, обочины, дорога
    final groundRect = Rect.fromLTWH(0, horizon, s.width, s.height - horizon);
    c.drawRect(
        groundRect,
        Paint()
          ..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF1A2C4D), Color(0xFF34507A)])
              .createShader(groundRect));
    for (final side in const [-1.0, 1.0]) {
      final bank = Path()
        ..moveTo(g.ground(side * 3.0, 1.0).dx, g.ground(side * 3.0, 1.0).dy)
        ..lineTo(g.ground(side * 3.0, 160).dx, g.ground(side * 3.0, 160).dy)
        ..lineTo(g.ground(side * 4.5, 160).dx, g.ground(side * 4.5, 160).dy)
        ..lineTo(g.ground(side * 4.5, 1.0).dx, g.ground(side * 4.5, 1.0).dy)
        ..close();
      c.drawPath(bank, Paint()..color = const Color(0xFF8FB0D8).withValues(alpha: 0.55));
    }
    final road = Path()
      ..moveTo(g.ground(-3.1, 1.0).dx, g.ground(-3.1, 1.0).dy)
      ..lineTo(g.ground(-3.1, 160).dx, g.ground(-3.1, 160).dy)
      ..lineTo(g.ground(3.1, 160).dx, g.ground(3.1, 160).dy)
      ..lineTo(g.ground(3.1, 1.0).dx, g.ground(3.1, 1.0).dy)
      ..close();
    final roadRect = Rect.fromLTWH(0, horizon, s.width, s.height - horizon);
    c.drawPath(
        road,
        Paint()
          ..shader = const LinearGradient(
                  begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF3A5278), Color(0xFF5F7DA6), Color(0xFF4B678F)])
              .createShader(roadRect));
    // мокрые тёплые отблески и колея
    for (final xw in const [-1.9, -0.7, 0.6, 1.8]) {
      final a = g.ground(xw, 120), b = g.ground(xw, 1.0);
      c.drawLine(
          a,
          b,
          Paint()
            ..strokeWidth = u * 0.1
            ..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.transparent, XvTheme.gold.withValues(alpha: 0.2)])
                .createShader(Rect.fromPoints(a, b)));
    }
    final off = dist % 9.0;
    for (var k = -1; k < 14; k++) {
      final z0 = 1.0 + k * 9.0 - off, z1 = z0 + 3.5;
      if (z1 < 1.0) continue;
      final a = (1 - (z0 / 120)).clamp(0.0, 1.0);
      for (final xw in const [-1.2, 1.2]) {
        c.drawLine(g.ground(xw, math.max(z0, 1.0)), g.ground(xw, z1),
            Paint()..strokeWidth = u * 0.07..color = Colors.white.withValues(alpha: 0.22 * a));
      }
    }

    // улица: участки от дальнего к ближнему
    final nHigh = ((dist + 120) / _seg).floor();
    final nLow = ((dist - 8) / _seg).ceil();
    for (var n = nHigh; n >= nLow; n--) {
      final z0 = n * _seg - dist + 1.0;
      for (final side in const [-1.0, 1.0]) {
        final seed = n * 2 + (side > 0 ? 1 : 0);
        _lot(c, g, seed, side, z0);
      }
      _lamp(c, g, n, z0 + 3.5);
    }

    // дымка у горизонта
    final fogRect = Rect.fromLTRB(0, horizon - u * 1.1, s.width, horizon + u * 0.9);
    c.drawRect(
        fogRect,
        Paint()
          ..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.transparent, _fog.withValues(alpha: 0.35), Colors.transparent])
              .createShader(fogRect));

    // снег
    if (snow > 0) {
      for (var i = 0; i < snow; i++) {
        final sp = 0.07 + xvRnd(i, 21) * 0.16;
        final x = ((xvRnd(i, 20) + (motion ? t * 0.012 * (1 + xvRnd(i, 22)) : 0)) % 1.0) * s.width;
        final y = ((xvRnd(i, 23) + (motion ? t * sp : 0)) % 1.0) * s.height;
        final r = u * (0.012 + 0.03 * xvRnd(i, 24) * xvRnd(i, 24));
        c.drawCircle(Offset(x, y), r, Paint()..color = XvTheme.snow.withValues(alpha: 0.35 + 0.5 * xvRnd(i, 25)));
      }
    }
  }

  Color _mix(Color a, double z) => Color.lerp(a, _fog, math.pow((z / 120).clamp(0.0, 1.0), 0.7).toDouble())!;

  void _lamp(Canvas c, XvGeom g, int n, double z) {
    if (z < 1.0 || z > 90) return;
    final side = n.isEven ? -1.0 : 1.0;
    final base = g.ground(side * 3.6, z), top = g.at(side * 3.6, 3.4, z);
    final w = math.max(0.6, g.u * 0.07 * 3.1 / z);
    c.drawLine(base, top, Paint()..strokeWidth = w..color = const Color(0xFF0B1220));
    final r = g.u * 0.5 * 3.1 / z;
    if (lights) {
      c.drawCircle(top, r * 3.2, Paint()..shader = RadialGradient(colors: [XvTheme.gold.withValues(alpha: 0.5), Colors.transparent]).createShader(Rect.fromCircle(center: top, radius: r * 3.2)));
    }
    c.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: top, width: r * 0.8, height: r * 1.2), Radius.circular(r * 0.2)), Paint()..color = const Color(0xFFFFE2A8));
  }

  void _lot(Canvas c, XvGeom g, int seed, double side, double z0) {
    final kind = xvHash(seed) % 13;
    final len = _seg - 1.0;
    final z1 = z0 + len;
    if (z1 < 1.0 || z0 > 118) return;
    final zn = math.max(z0, 1.0);
    if (side > 0 && kind == 3) {
      _tree(c, g, side, z0 + 3.0, seed);
      return;
    }
    if (side > 0 && kind == 8) {
      _stall(c, g, side, zn, z1, z0);
      return;
    }
    _house(c, g, seed, side, z0, z1, zn);
  }

  void _house(Canvas c, XvGeom g, int seed, double side, double z0, double z1, double zn) {
    final walls = const [Color(0xFF5B4336), Color(0xFF6E5646), Color(0xFF7C6650), Color(0xFF4E3B33), Color(0xFF5A4A40)];
    final wall = walls[xvHash(seed + 4) % walls.length];
    final h = 3.3 + xvRnd(seed, 5) * 1.3, roof = 1.5 + xvRnd(seed, 6) * 0.9;
    const xi = 6.2;
    final zf = (z1 + z0) / 2;
    final wc = _mix(wall, zf);
    final dark = _mix(const Color(0xFF241812), zf);

    // фасад торца (лицом к камере)
    if (z0 >= 1.0) {
      final a = g.at(side * xi, 0, z0), b = g.at(side * (xi + 4.2), 0, z0), cc = g.at(side * (xi + 4.2), h, z0), d = g.at(side * xi, h, z0);
      c.drawPath(Path()..moveTo(a.dx, a.dy)..lineTo(b.dx, b.dy)..lineTo(cc.dx, cc.dy)..lineTo(d.dx, d.dy)..close(), Paint()..color = _mix(wall.withValues(alpha: 1), z0 + 6));
      final apex = g.at(side * (xi + 2.1), h + roof, z0);
      final gab = Path()..moveTo(d.dx, d.dy)..lineTo(apex.dx, apex.dy)..lineTo(cc.dx, cc.dy)..close();
      c.drawPath(gab, Paint()..color = _mix(const Color(0xFF3A2C26), z0));
      c.drawPath(gab, Paint()..style = PaintingStyle.stroke..strokeWidth = math.max(1.0, g.u * 0.1 * 3.1 / z0)..color = _mix(const Color(0xFFE8F1FB), z0));
      _window(c, g, side * (xi + 0.8), side * (xi + 1.7), 1.2, 2.5, z0, z0, seed + 40, true);
      _window(c, g, side * (xi + 2.4), side * (xi + 3.3), 1.2, 2.5, z0, z0, seed + 41, true);
    }

    // боковая стена вдоль улицы
    final a = g.at(side * xi, 0, zn), b = g.at(side * xi, 0, z1), cc = g.at(side * xi, h, z1), d = g.at(side * xi, h, zn);
    c.drawPath(Path()..moveTo(a.dx, a.dy)..lineTo(b.dx, b.dy)..lineTo(cc.dx, cc.dy)..lineTo(d.dx, d.dy)..close(), Paint()..color = wc);
    // фахверк
    final beam = Paint()..strokeWidth = math.max(0.6, g.u * 0.08 * 3.1 / zf)..color = dark;
    for (final zz in [z0 + 0.2, z0 + (z1 - z0) / 2, z1 - 0.2]) {
      if (zz < 1.0) continue;
      c.drawLine(g.at(side * xi, 0, zz), g.at(side * xi, h, zz), beam);
    }
    if (zn < z1) c.drawLine(g.at(side * xi, h * 0.5, zn), g.at(side * xi, h * 0.5, z1), beam);

    // окна: два ряда по два
    if (z1 > 1.0) {
      for (var r = 0; r < 2; r++) {
        for (var k = 0; k < 2; k++) {
          final zz = z0 + 0.9 + k * 3.0;
          if (zz < 1.0) continue;
          final y0 = r == 0 ? 0.7 : 2.1;
          _window(c, g, side * xi, side * xi, y0, y0 + 1.0, zz, zz + 1.3, seed + r * 7 + k * 3, false);
        }
      }
    }

    // снежная крыша (скат к улице) и подкрышная тень
    final e0 = g.at(side * (xi - 0.4), h, zn), e1 = g.at(side * (xi - 0.4), h, z1);
    final r1 = g.at(side * (xi + 2.1), h + roof, z1), r0 = g.at(side * (xi + 2.1), h + roof, zn);
    c.drawPath(Path()..moveTo(e0.dx, e0.dy)..lineTo(e1.dx, e1.dy)..lineTo(r1.dx, r1.dy)..lineTo(r0.dx, r0.dy)..close(), Paint()..color = _mix(const Color(0xFFDCE9F8), zf));
    c.drawLine(e0, e1, Paint()..strokeWidth = math.max(1.0, g.u * 0.12 * 3.1 / zf)..color = _mix(const Color(0xFF1B120E), zf));
    c.drawLine(g.at(side * (xi - 0.4), h - 0.15, zn), g.at(side * (xi - 0.4), h - 0.15, z1), Paint()..strokeWidth = math.max(0.8, g.u * 0.06 * 3.1 / zf)..color = Colors.black.withValues(alpha: 0.35));

    // гирлянда вдоль карниза
    if (lights && zf < 45) {
      const cols = [XvTheme.red, XvTheme.gold, Color(0xFFFFFFFF), Color(0xFF5BE0A0)];
      for (var i = 0; i < 9; i++) {
        final zz = zn + (z1 - zn) * i / 8;
        if (zz < 1.0) continue;
        final p = g.at(side * (xi - 0.3), h - 0.35 - 0.25 * math.sin(i * math.pi / 8 * 2).abs(), zz);
        final rr = g.u * 0.07 * 3.1 / zz;
        final col = cols[(i + seed) % cols.length];
        c.drawCircle(p, rr * 2.2, Paint()..color = col.withValues(alpha: 0.25));
        c.drawCircle(p, rr, Paint()..color = col);
      }
    }
  }

  /// Окно в плоскости: вдоль улицы (z0..z1) или на торце (x0..x1 при z0==z1).
  void _window(Canvas c, XvGeom g, double xa, double xb, double ya, double yb, double za, double zb, int seed, bool front) {
    final lit = xvRnd(seed, 3) > 0.25;
    final col = lit ? XvTheme.gold : const Color(0xFF1E2B44);
    final p0 = g.at(xa, ya, za), p1 = g.at(xb, ya, zb), p2 = g.at(xb, yb, zb), p3 = g.at(xa, yb, za);
    if (lit && lights) {
      final ctr = Offset((p0.dx + p2.dx) / 2, (p0.dy + p2.dy) / 2);
      final rr = (p2 - p0).distance * 1.1;
      c.drawCircle(ctr, rr, Paint()..shader = RadialGradient(colors: [XvTheme.gold.withValues(alpha: 0.3), Colors.transparent]).createShader(Rect.fromCircle(center: ctr, radius: rr)));
    }
    final path = Path()..moveTo(p0.dx, p0.dy)..lineTo(p1.dx, p1.dy)..lineTo(p2.dx, p2.dy)..lineTo(p3.dx, p3.dy)..close();
    c.drawPath(path, Paint()..color = col);
    c.drawPath(path, Paint()..style = PaintingStyle.stroke..strokeWidth = math.max(0.6, (p1 - p0).distance * 0.06 + 0.4)..color = const Color(0xFF241812));
  }

  void _tree(Canvas c, XvGeom g, double side, double z, int seed) {
    if (z < 1.0 || z > 100) return;
    final xw = side * 4.7;
    final base = g.ground(xw, z);
    final k = g.u * 3.1 / z;
    final hgt = 6.0 * k;
    final col = _mix(const Color(0xFF0E3A2D), z);
    for (var i = 0; i < 4; i++) {
      final yb = base.dy - hgt * (0.12 + i * 0.2), w = hgt * (0.38 - i * 0.07);
      c.drawPath(Path()..moveTo(base.dx - w, yb)..lineTo(base.dx, yb - hgt * 0.34)..lineTo(base.dx + w, yb)..close(), Paint()..color = col);
      c.drawLine(Offset(base.dx - w, yb), Offset(base.dx + w, yb), Paint()..strokeWidth = math.max(1.0, k * 0.16)..color = _mix(const Color(0xFFDCE9F8), z));
    }
    if (lights && z < 70) {
      for (var i = 0; i < 18; i++) {
        final yy = base.dy - hgt * (0.1 + 0.7 * xvRnd(seed, i));
        final span = hgt * 0.36 * (1 - (base.dy - yy) / hgt * 1.05).clamp(0.05, 1.0);
        final p = Offset(base.dx + (xvRnd(seed, i + 30) * 2 - 1) * span, yy);
        final cc = const [XvTheme.red, XvTheme.gold, Colors.white][i % 3];
        c.drawCircle(p, k * 0.1, Paint()..color = cc);
      }
    }
    final star = Offset(base.dx, base.dy - hgt * 1.0);
    c.drawCircle(star, k * 0.6, Paint()..shader = RadialGradient(colors: [XvTheme.gold.withValues(alpha: 0.85), Colors.transparent]).createShader(Rect.fromCircle(center: star, radius: k * 0.6)));
    c.drawCircle(star, k * 0.14, Paint()..color = const Color(0xFFFFF1C2));
  }

  void _stall(Canvas c, XvGeom g, double side, double zn, double z1, double z0) {
    if (z1 < 1.0) return;
    final xw = side * 5.4;
    final a = g.at(xw, 0, zn), b = g.at(xw, 0, z1), cc = g.at(xw, 3.0, z1), d = g.at(xw, 3.0, zn);
    c.drawPath(Path()..moveTo(a.dx, a.dy)..lineTo(b.dx, b.dy)..lineTo(cc.dx, cc.dy)..lineTo(d.dx, d.dy)..close(), Paint()..color = _mix(const Color(0xFF4A2F22), zn));
    final r0 = g.at(xw - side * 0.6, 3.0, zn), r1 = g.at(xw - side * 0.6, 3.0, z1), q1 = g.at(xw + side * 1.2, 3.9, z1), q0 = g.at(xw + side * 1.2, 3.9, zn);
    c.drawPath(Path()..moveTo(r0.dx, r0.dy)..lineTo(r1.dx, r1.dy)..lineTo(q1.dx, q1.dy)..lineTo(q0.dx, q0.dy)..close(), Paint()..color = _mix(const Color(0xFFE8F1FB), zn));
    final lamp = g.at(xw, 2.0, (zn + z1) / 2);
    final rr = g.u * 0.9 * 3.1 / ((zn + z1) / 2);
    if (lights) c.drawCircle(lamp, rr * 2, Paint()..shader = RadialGradient(colors: [XvTheme.gold.withValues(alpha: 0.55), Colors.transparent]).createShader(Rect.fromCircle(center: lamp, radius: rr * 2)));
    c.drawCircle(lamp, rr * 0.3, Paint()..color = const Color(0xFFFFE2A8));
  }

  @override
  bool shouldRepaint(XvScenePainter o) => true;
}
