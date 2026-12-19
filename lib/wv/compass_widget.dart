import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'wv_theme.dart';

/// Круглый компас: шкала поворачивается по курсу, синий указатель неподвижен.
class WvCompass extends StatelessWidget {
  const WvCompass({super.key, required this.heading, required this.known});
  final double heading;
  final bool known;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, b) {
      final sz = math.min(b.maxWidth, b.maxHeight);
      return Column(mainAxisSize: MainAxisSize.min, children: [
        SizedBox(width: sz * 0.78, height: sz * 0.78, child: CustomPaint(painter: _CompassPainter(heading))),
        Text(known ? '${heading.round() % 360}°' : '—',
            style: TextStyle(fontFamily: 'Roboto', color: WvTheme.text, fontSize: sz * 0.17, fontWeight: FontWeight.w500, height: 1.25)),
      ]);
    });
  }
}

class _CompassPainter extends CustomPainter {
  _CompassPainter(this.heading);
  final double heading;

  @override
  void paint(Canvas c, Size s) {
    final r = math.min(s.width, s.height) / 2 - 5;
    final ctr = s.center(Offset.zero);
    c.drawCircle(ctr, r, Paint()..color = Colors.black.withValues(alpha: 0.5));
    c.drawCircle(ctr, r, Paint()..style = PaintingStyle.stroke..strokeWidth = 4..color = WvTheme.cyan.withValues(alpha: 0.4)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5));
    c.drawCircle(ctr, r, Paint()..style = PaintingStyle.stroke..strokeWidth = 2..color = WvTheme.cyan);
    const names = {0: 'С', 90: 'В', 180: 'Ю', 270: 'З'};
    for (var deg = 0; deg < 360; deg += 15) {
      final a = (deg - heading) * math.pi / 180 - math.pi / 2;
      final dir = Offset(math.cos(a), math.sin(a));
      if (deg % 90 == 0) {
        final tp = TextPainter(
          text: TextSpan(
              text: names[deg],
              style: TextStyle(fontFamily: 'Roboto', color: WvTheme.text, fontSize: r * 0.27, fontWeight: FontWeight.w600)),
          textDirection: TextDirection.ltr,
        )..layout();
        final p = ctr + dir * (r * 0.78);
        tp.paint(c, p - Offset(tp.width / 2, tp.height / 2));
      } else {
        final len = deg % 45 == 0 ? r * 0.14 : r * 0.08;
        c.drawLine(ctr + dir * (r - 3), ctr + dir * (r - 3 - len), Paint()..strokeWidth = 1.4..color = WvTheme.text.withValues(alpha: 0.85));
      }
    }
    // синий указатель, как на референсе
    final up = Path()
      ..moveTo(ctr.dx, ctr.dy - r * 0.5)
      ..lineTo(ctr.dx + r * 0.2, ctr.dy + r * 0.28)
      ..lineTo(ctr.dx, ctr.dy + r * 0.14)
      ..lineTo(ctr.dx - r * 0.2, ctr.dy + r * 0.28)
      ..close();
    c.drawPath(
        up,
        Paint()
          ..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF5CC8FF), WvTheme.blue])
              .createShader(up.getBounds()));
  }

  @override
  bool shouldRepaint(_CompassPainter o) => o.heading != heading;
}
