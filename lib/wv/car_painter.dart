import 'package:flutter/material.dart';

import 'wv_theme.dart';

/// Контур автомобиля сзади. Стоит на месте относительно экрана, дорога едет под ним.
class WvCarPainter extends CustomPainter {
  @override
  void paint(Canvas c, Size s) {
    final w = s.width, h = s.height;
    Offset p(double x, double y) => Offset(x * w, y * h);
    Path poly(List<List<double>> pts) {
      final path = Path()..moveTo(pts[0][0] * w, pts[0][1] * h);
      for (var i = 1; i < pts.length; i++) {
        path.lineTo(pts[i][0] * w, pts[i][1] * h);
      }
      return path..close();
    }

    // красный отсвет на дороге под машиной
    final ref = Rect.fromCenter(center: p(0.5, 1.0), width: w * 0.9, height: h * 0.22);
    c.drawOval(ref, Paint()..shader = RadialGradient(colors: [const Color(0xFFFF2A2A).withValues(alpha: 0.28), Colors.transparent]).createShader(ref));

    final body = Path()
      ..moveTo(0.04 * w, 0.92 * h)
      ..lineTo(0.03 * w, 0.62 * h)
      ..quadraticBezierTo(0.03 * w, 0.5 * h, 0.15 * w, 0.46 * h)
      ..lineTo(0.25 * w, 0.14 * h)
      ..quadraticBezierTo(0.27 * w, 0.06 * h, 0.37 * w, 0.06 * h)
      ..lineTo(0.63 * w, 0.06 * h)
      ..quadraticBezierTo(0.73 * w, 0.06 * h, 0.75 * w, 0.14 * h)
      ..lineTo(0.85 * w, 0.46 * h)
      ..quadraticBezierTo(0.97 * w, 0.5 * h, 0.97 * w, 0.62 * h)
      ..lineTo(0.96 * w, 0.92 * h)
      ..close();
    c.drawPath(body, Paint()..color = const Color(0xFF040C16));
    c.drawPath(body, Paint()..style = PaintingStyle.stroke..strokeWidth = 4..color = WvTheme.cyan.withValues(alpha: 0.25)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4));
    c.drawPath(body, Paint()..style = PaintingStyle.stroke..strokeWidth = 1.6..strokeJoin = StrokeJoin.round..color = WvTheme.cyan.withValues(alpha: 0.85));

    final glass = poly([[0.21, 0.44], [0.29, 0.15], [0.71, 0.15], [0.79, 0.44]]);
    c.drawPath(glass, Paint()..color = WvTheme.blue.withValues(alpha: 0.12));
    c.drawPath(glass, Paint()..style = PaintingStyle.stroke..strokeWidth = 1.2..color = WvTheme.cyan.withValues(alpha: 0.6));

    // красная световая полоса по ширине кузова
    final bar = Path()
      ..moveTo(0.07 * w, 0.56 * h)
      ..lineTo(0.93 * w, 0.56 * h)
      ..lineTo(0.9 * w, 0.62 * h)
      ..lineTo(0.5 * w, 0.64 * h)
      ..lineTo(0.1 * w, 0.62 * h)
      ..close();
    c.drawPath(bar, Paint()..color = const Color(0xFFFF2A2A).withValues(alpha: 0.55)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4));
    c.drawPath(bar, Paint()..style = PaintingStyle.stroke..strokeWidth = 2..color = const Color(0xFFFF5050));

    // бампер, номерной знак, колёса
    c.drawLine(p(0.04, 0.8), p(0.96, 0.8), Paint()..strokeWidth = 1.2..color = WvTheme.cyan.withValues(alpha: 0.5));
    c.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: p(0.5, 0.78), width: w * 0.2, height: h * 0.09), const Radius.circular(3)),
        Paint()..style = PaintingStyle.stroke..strokeWidth = 1..color = WvTheme.text2);
    for (final x in const [0.12, 0.88]) {
      c.drawRect(Rect.fromLTRB((x - 0.07) * w, 0.8 * h, (x + 0.07) * w, 0.98 * h), Paint()..color = const Color(0xFF02060C));
    }
  }

  @override
  bool shouldRepaint(WvCarPainter o) => false;
}
