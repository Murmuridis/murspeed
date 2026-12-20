import 'dart:math' as math;
import 'dart:ui' show PointMode;

import 'package:flutter/material.dart';

import 'wv_theme.dart';

/// Дорога, горы и точечный рельеф в перспективе. Рисуется кодом каждый кадр;
/// [phase] — пройденный путь в «клетках» сетки, растёт от GPS-скорости.
class WvRoadPainter extends CustomPainter {
  WvRoadPainter(this.phase, {this.edge = WvTheme.cyan, this.edge2 = WvTheme.blue});
  final double phase;
  final Color edge, edge2; // цвет краёв дороги: голубой — чисто, жёлтый/красный — камера

  static const _far = 34.0;

  @override
  void paint(Canvas c, Size s) {
    final w = s.width, h = s.height;
    final cx = w / 2, hy = h * 0.50, dy = h - hy, halfW = w * 1.04;
    c.save();
    c.clipRect(Offset.zero & s);

    double sy(double d) => hy + dy / d;
    double sx(double x, double d) => cx + x * halfW / d;

    // небо
    final skyRect = Rect.fromLTWH(0, 0, w, hy);
    c.drawRect(
        skyRect,
        Paint()
          ..shader = const LinearGradient(
                  begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [WvTheme.bg, Color(0xFF071A3A)])
              .createShader(skyRect));

    // горы: два слоя силуэтов
    void ridge(double amp, double base, Color top, List<double> k) {
      final p = Path()..moveTo(0, hy);
      for (var i = 0; i <= 80; i++) {
        final u = i / 80;
        final side = math.pow((2 * u - 1).abs(), 1.3).toDouble();
        final v = 0.5 * math.sin(u * k[0] + k[1]) + 0.3 * math.sin(u * k[2] + k[3]) + 0.2 * math.sin(u * k[4]);
        final y = hy - h * (base + amp * (0.35 + 0.65 * side) * (0.55 + 0.45 * v));
        p.lineTo(u * w, y);
      }
      p.lineTo(w, hy);
      p.close();
      final r = Rect.fromLTWH(0, hy - h * (base + amp), w, h * (base + amp));
      c.drawPath(
          p,
          Paint()
            ..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [top, WvTheme.bg])
                .createShader(r));
    }

    ridge(0.2, 0.03, const Color(0xFF1F4A8C), const [9.0, 1.0, 21.0, 2.3, 41.0]);
    ridge(0.12, 0.0, const Color(0xFF143063), const [6.0, 4.0, 15.0, 0.7, 33.0]);

    // свечение у горизонта
    final glow = Rect.fromCenter(center: Offset(cx, hy), width: w * 0.7, height: h * 0.07);
    c.drawOval(glow,
        Paint()..shader = RadialGradient(colors: [WvTheme.cyan.withValues(alpha: 0.55), Colors.transparent]).createShader(glow));
    final hl = Rect.fromLTWH(cx - w * 0.3, hy - 1, w * 0.6, 2);
    c.drawRect(
        hl,
        Paint()
          ..shader = LinearGradient(colors: [Colors.transparent, WvTheme.cyan.withValues(alpha: 0.9), Colors.transparent])
              .createShader(hl));

    // полотно дороги
    final road = Path()
      ..moveTo(cx, hy)
      ..lineTo(sx(-1, 0.45), sy(0.45))
      ..lineTo(sx(1, 0.45), sy(0.45))
      ..close();
    final roadRect = Rect.fromLTWH(0, hy, w, dy);
    c.drawPath(
        road,
        Paint()
          ..shader = const LinearGradient(
                  begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xCC0B2347), Color(0xF0020711)])
              .createShader(roadRect));

    final f = phase - phase.floorToDouble();
    final zBase = phase.floorToDouble();

    double hill(double x, double z) {
      final ax = x.abs();
      final e = ((ax - 1.2) / 1.6).clamp(0.0, 1.0);
      final k = e * e * (3 - 2 * e);
      final v = math.sin(0.55 * x + 0.35 * z) + 0.9 * math.sin(0.23 * x - 0.28 * z + 1.7) + 0.8 * math.sin(0.12 * x + 0.13 * z + 0.4);
      return k * (1.0 + v / 2.7).clamp(0.0, 2.0);
    }

    // точечный рельеф по бокам, корзины по яркости и размеру
    final bins = <int, List<Offset>>{};
    for (final side in const [-1.0, 1.0]) {
      for (var n = 0; n < 85; n++) {
        final zRel = n * 0.4 - f * 0.4;
        final d = zRel + 1.4;
        if (d < 1.4 || d > _far) continue;
        final zAbs = (n + zBase) * 0.4;
        final fa = math.pow(1 - d / _far, 0.8).toDouble();
        for (var x = 1.25; x <= 13.0; x += 0.22) {
          final xx = side * x;
          final hh = hill(xx, zAbs);
          if (hh < 0.04) continue;
          final px = sx(xx, d);
          if (px < -10 || px > w + 10) continue;
          final py = hy + dy / d - hh * 0.36 * h / math.pow(d, 0.5);
          if (py > h) continue;
          final a = ((0.25 + 0.5 * hh / 2) * fa * 4).clamp(0.4, 3.99).floor();
          final big = d < 5 ? 1 : 0;
          (bins[a * 2 + big] ??= []).add(Offset(px, py));
        }
      }
    }
    for (final e in bins.entries) {
      final a = (e.key ~/ 2 + 1) / 4;
      final big = e.key % 2 == 1;
      c.drawPoints(
          PointMode.points,
          e.value,
          Paint()
            ..strokeCap = StrokeCap.round
            ..strokeWidth = big ? 3.0 : 1.8
            ..color = Color.lerp(WvTheme.grid, WvTheme.cyan, a)!.withValues(alpha: 0.25 + 0.65 * a));
    }

    // поперечные линии дороги, едва заметные
    for (var n = 0; n <= _far.toInt(); n++) {
      final d = n - f + 1.4;
      if (d < 1.4 || d > _far) continue;
      final a = math.pow(1 - d / _far, 1.3).toDouble();
      c.drawLine(Offset(sx(-1, d), sy(d)), Offset(sx(1, d), sy(d)),
          Paint()..strokeWidth = 1..color = WvTheme.grid.withValues(alpha: 0.2 * a));
    }

    // яркие границы дороги
    for (final side in const [-1.0, 1.0]) {
      final a = Offset(sx(side, _far), sy(_far));
      final b = Offset(sx(side, 0.45), sy(0.45));
      final sh2 = LinearGradient(
              begin: side < 0 ? Alignment.centerRight : Alignment.centerLeft,
              end: side < 0 ? Alignment.centerLeft : Alignment.centerRight,
              colors: [edge.withValues(alpha: 0.0), edge, edge2])
          .createShader(Rect.fromLTWH(side < 0 ? 0 : cx, hy, cx, dy));
      c.drawLine(a, b, Paint()..strokeWidth = 9..shader = sh2..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6));
      c.drawLine(a, b, Paint()..strokeWidth = 2.6..shader = sh2);
    }

    // разметка: толстые штрихи в перспективе, движутся с дорогой
    const period = 1.6, dash = 0.8;
    final off = (phase * 1.0) % period;
    for (final lx in const [-0.38, 0.38]) {
      for (var k = -1; k * period < _far; k++) {
        final z0 = k * period - off, z1 = z0 + dash;
        final d0 = math.max(z0 + 1.4, 0.6), d1 = z1 + 1.4;
        if (d1 <= 0.6 || d0 >= _far) continue;
        final a = (1 - d0 / _far).clamp(0.0, 1.0);
        const half = 0.035;
        final q = Path()
          ..moveTo(sx(lx - half, d0), sy(d0))
          ..lineTo(sx(lx + half, d0), sy(d0))
          ..lineTo(sx(lx + half, d1), sy(d1))
          ..lineTo(sx(lx - half, d1), sy(d1))
          ..close();
        final near = ((d0 - 0.9) / 1.3).clamp(0.0, 1.0);
        c.drawPath(q, Paint()..color = const Color(0xFFCFF4FF).withValues(alpha: 0.95 * near * math.pow(a, 0.5).toDouble()));
      }
    }
    c.restore();
  }

  @override
  bool shouldRepaint(WvRoadPainter o) => o.phase != phase || o.edge != edge;
}
