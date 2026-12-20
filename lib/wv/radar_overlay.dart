import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../designs.dart';
import 'wv_theme.dart';

/// Радарные дуги 500/1000/1500 м и маркеры камер.
/// Положение — по относительному пеленгу и дистанции; камеры позади не показываются.
class WvRadarPainter extends CustomPainter {
  WvRadarPainter({required this.layer, required this.range, required this.t, required this.blips, required this.pulse});
  final int layer; // 0 — дуги и подписи, 1 — маркеры
  final double range, t;
  final List<RadarBlip> blips;
  final bool pulse;

  static double _ry(double f, double h) => h * 0.40 * math.pow(f, 0.85).toDouble();
  static double _rx(double f, double w) => w * 0.38 * math.pow(f, 0.6).toDouble();

  /// Центр «головки» метки на экране — для нажатий; null, если метка не рисуется.
  static Offset? markerAt(RadarBlip b, Size s, double range) {
    final w = s.width, h = s.height;
    if (b.dist > range) return null;
    final ang = b.rel * math.pi / 180;
    if (math.cos(ang) < -0.05) return null;
    final ctr = Offset(w / 2, h * 0.545);
    final f = (b.dist / range).clamp(0.05, 1.0);
    final g = ctr + Offset(math.sin(ang) * _rx(f, w), -math.cos(ang) * _ry(f, h) * 0.85);
    final rad = h * (0.032 + 0.022 * (1 - f)) * (b.target ? 1.15 : (b.best ? 1.2 : 1.0));
    return g - Offset(0, rad * 3.4);
  }

  @override
  void paint(Canvas c, Size s) {
    final w = s.width, h = s.height;
    final ctr = Offset(w / 2, h * 0.545);

    if (layer == 0) {
      final arc = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.3
        ..color = WvTheme.radar.withValues(alpha: 0.35);
      for (var i = 1; i <= 3; i++) {
        final f = i / 3;
        final r = Rect.fromCenter(center: ctr, width: 2 * _rx(f, w), height: 2 * _ry(f, h));
        c.drawArc(r, math.pi * 1.02, math.pi * 0.96, false, arc);
      }
      // спокойная развёртка
      final a = math.sin(t * 0.8) * 70 * math.pi / 180;
      final tip = ctr + Offset(math.sin(a) * _rx(1, w), -math.cos(a) * _ry(1, h));
      c.drawLine(ctr, tip, Paint()..strokeWidth = 1..color = WvTheme.radar.withValues(alpha: 0.14));
      for (var i = 3; i >= 1; i--) {
        final f = i / 3;
        final p = ctr + Offset(0, -_ry(f, h));
        final tp = TextPainter(
          text: TextSpan(
              text: '${(range * f).round()} м',
              style: TextStyle(fontFamily: 'Roboto', color: WvTheme.text, fontSize: h * 0.038, fontWeight: FontWeight.w500)),
          textDirection: TextDirection.ltr,
        )..layout();
        final rect = Rect.fromCenter(center: p, width: tp.width + h * 0.03, height: tp.height + 4);
        c.drawRRect(RRect.fromRectAndRadius(rect, Radius.circular(h * 0.012)), Paint()..color = Colors.black.withValues(alpha: 0.6));
        tp.paint(c, p - Offset(tp.width / 2, tp.height / 2));
      }
      return;
    }

    for (final b in blips) {
      if (b.dist > range) continue;
      final ang = b.rel * math.pi / 180;
      if (math.cos(ang) < -0.05) continue;
      final f = (b.dist / range).clamp(0.05, 1.0);
      final g = ctr + Offset(math.sin(ang) * _rx(f, w), -math.cos(ang) * _ry(f, h) * 0.85);
      final col = b.fuel ? RadarBlip.fuelColor : (b.target ? WvTheme.danger : WvTheme.warn);
      final rad = h * (0.032 + 0.022 * (1 - f)) * (b.target ? 1.15 : (b.best ? 1.2 : 1.0));
      final m = g - Offset(0, rad * 3.4);

      // кольца на земле
      for (var i = 0; i < 2; i++) {
        c.drawOval(Rect.fromCenter(center: g, width: rad * (3.6 - i * 1.5), height: rad * (1.1 - i * 0.4)),
            Paint()..style = PaintingStyle.stroke..strokeWidth = 1.4..color = col.withValues(alpha: 0.85 - i * 0.3));
      }
      // стойка и «капля»
      final tip = m + Offset(0, rad * 1.7);
      c.drawLine(tip, g, Paint()..strokeWidth = 2.4..color = col);
      final drop = Path()
        ..moveTo(m.dx - rad * 0.62, m.dy + rad * 0.78)
        ..lineTo(tip.dx, tip.dy)
        ..lineTo(m.dx + rad * 0.62, m.dy + rad * 0.78)
        ..close();
      if (b.target && pulse) {
        final k = (t * 1.3) % 1.0;
        c.drawCircle(m, rad * (1.15 + 0.9 * k),
            Paint()..style = PaintingStyle.stroke..strokeWidth = 1.6..color = col.withValues(alpha: 0.6 * (1 - k)));
      }
      c.drawCircle(m, rad * 1.25, Paint()..color = col.withValues(alpha: 0.35)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8));
      c.drawPath(drop, Paint()..color = const Color(0xFF05101C));
      c.drawPath(drop, Paint()..style = PaintingStyle.stroke..strokeWidth = 2..color = col);
      c.drawCircle(m, rad, Paint()..color = const Color(0xFF05101C));
      c.drawCircle(m, rad, Paint()..style = PaintingStyle.stroke..strokeWidth = 2.6..color = col);
      final ic = TextPainter(
        text: TextSpan(
            text: String.fromCharCode((b.fuel ? Icons.local_gas_station : Icons.photo_camera).codePoint),
            style: TextStyle(fontFamily: 'MaterialIcons', fontSize: rad * 1.15, color: WvTheme.text)),
        textDirection: TextDirection.ltr,
      )..layout();
      ic.paint(c, m - Offset(ic.width / 2, ic.height / 2));
      if (b.fuel && b.best) {
        // самая дешёвая — золотая звезда над меткой
        final st = TextPainter(
          text: TextSpan(text: String.fromCharCode(Icons.star.codePoint), style: TextStyle(fontFamily: 'MaterialIcons', fontSize: rad * 1.1, color: const Color(0xFFFFD54F))),
          textDirection: TextDirection.ltr,
        )..layout();
        st.paint(c, m - Offset(st.width / 2, rad * 1.05 + st.height));
      }

      // расстояние до камеры рядом со стойкой, со стороны центра экрана
      final dist = b.dist >= 1000 ? '${(b.dist / 1000).toStringAsFixed(1)} км' : '${(b.dist / 10).round() * 10} м';
      final ts = TextStyle(fontFamily: 'Roboto', color: WvTheme.text, fontSize: rad * 0.95, fontWeight: FontWeight.w600);
      final pt = b.fuel ? b.priceText : null;
      final tp = TextPainter(
        text: TextSpan(text: dist, style: ts, children: [
          if (pt != null) TextSpan(text: '  $pt', style: ts.copyWith(color: RadarBlip.tierColor(b.tier))),
        ]),
        textDirection: TextDirection.ltr,
      )..layout();
      final pw = tp.width + rad * 0.9, ph = tp.height + rad * 0.3;
      // подпись — со стороны центра, а если там подписи дуг, то с внешней стороны
      var toRight = g.dx < w / 2;
      Offset place(bool r) => Offset(g.dx + (r ? 1 : -1) * (rad * 0.9 + pw / 2), (m.dy + g.dy) / 2 + rad * 0.3);
      if ((place(toRight).dx - w / 2).abs() < pw / 2 + h * 0.08) toRight = !toRight;
      final pc = place(toRight);
      final pr = RRect.fromRectAndRadius(Rect.fromCenter(center: pc, width: pw, height: ph), Radius.circular(ph / 2));
      c.drawRRect(pr, Paint()..color = const Color(0xFF05101C));
      c.drawRRect(pr, Paint()..style = PaintingStyle.stroke..strokeWidth = 1.6..color = col);
      tp.paint(c, pc - Offset(tp.width / 2, tp.height / 2));
    }
  }

  @override
  bool shouldRepaint(WvRadarPainter o) => true;
}
