import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../designs.dart';
import 'xv_theme.dart';

/// Скорость: дуга сине-золотая, цифры белые с золотым свечением, «км/ч», сани над дугой.
class XvSpeed extends StatelessWidget {
  const XvSpeed({super.key, required this.speed, required this.unit, required this.over, required this.limit, this.note, this.noteColor});
  final double speed;
  final String unit;
  final bool over;
  final int? limit;
  final String? note;
  final Color? noteColor;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, b) {
      final h = b.maxHeight, w = b.maxWidth;
      final maxV = unit == 'mph' ? 125.0 : 200.0;
      final frac = (speed / maxV).clamp(0.0, 1.0);
      final col = over ? XvTheme.danger : XvTheme.snow;
      return Stack(children: [
        Positioned.fill(child: CustomPaint(painter: _ArcPainter(frac, over))),
        Positioned(
          top: h * 0.02,
          left: 0,
          right: 0,
          child: Center(
            child: ShaderMask(
              shaderCallback: (r) => LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [col, over ? col : const Color(0xFFFFE6B0)]).createShader(r),
              child: Text('${speed.round()}',
                  style: TextStyle(
                      fontFamily: 'Roboto',
                      color: Colors.white,
                      fontSize: h * 0.27,
                      fontWeight: FontWeight.w700,
                      fontStyle: FontStyle.italic,
                      height: 1.0,
                      shadows: [Shadow(color: XvTheme.gold.withValues(alpha: 0.5), blurRadius: 18)])),
            ),
          ),
        ),
        Positioned(
          top: h * 0.245,
          left: 0,
          right: 0,
          child: Center(child: Text(unit == 'mph' ? 'mph' : 'км/ч', style: TextStyle(fontFamily: 'Roboto', color: XvTheme.snow, fontSize: h * 0.05, fontWeight: FontWeight.w500))),
        ),
        if (note != null)
          Positioned(
            top: h * 0.31,
            left: 0,
            right: 0,
            child: Center(
              child: Container(
                padding: EdgeInsets.symmetric(horizontal: h * 0.025, vertical: h * 0.005),
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(h * 0.03), color: Colors.black.withValues(alpha: 0.7), border: Border.all(color: noteColor ?? XvTheme.warn, width: 1.4)),
                child: Text(note!, style: TextStyle(color: noteColor ?? XvTheme.warn, fontSize: h * 0.04, fontWeight: FontWeight.w600)),
              ),
            ),
          ),
        if (limit != null) Positioned(left: w / 2 - h * 0.42, top: h * 0.08, child: limitSign(limit, h * 0.11)),
      ]);
    });
  }
}

class _ArcPainter extends CustomPainter {
  _ArcPainter(this.frac, this.over);
  final double frac;
  final bool over;

  @override
  void paint(Canvas c, Size s) {
    final cx = s.width / 2, cy = s.height * 0.45, r = s.height * 0.43;
    final rect = Rect.fromCircle(center: Offset(cx, cy), radius: r);
    const start = 180 * math.pi / 180 + 0.12, sweep = math.pi - 0.24;
    c.drawArc(rect, start, sweep, false, Paint()..style = PaintingStyle.stroke..strokeWidth = 2..color = XvTheme.ice.withValues(alpha: 0.35));
    // сани над вершиной дуги
    _sleigh(c, Offset(cx, cy - r - s.height * 0.01), s.height * 0.1);
    if (frac <= 0.003) return;
    final prog = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 5
      ..shader = SweepGradient(
        startAngle: start,
        endAngle: start + 2 * math.pi,
        colors: over ? [XvTheme.danger.withValues(alpha: 0.5), XvTheme.danger, XvTheme.danger] : [XvTheme.iceBlue, XvTheme.ice, XvTheme.gold, XvTheme.gold],
        stops: over ? [0.0, sweep * frac / (2 * math.pi), 1.0] : [0.0, sweep * frac * 0.5 / (2 * math.pi), sweep * frac / (2 * math.pi), 1.0],
      ).createShader(rect);
    c.drawArc(rect, start, sweep * frac, false, prog..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7));
    c.drawArc(rect, start, sweep * frac, false, prog..maskFilter = null..strokeWidth = 3.5);
    final a = start + sweep * frac;
    final head = Offset(cx + math.cos(a) * r, cy + math.sin(a) * r);
    c.drawCircle(head, 9, Paint()..color = XvTheme.gold.withValues(alpha: 0.55)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6));
    c.drawCircle(head, 3.4, Paint()..color = Colors.white);
  }

  void _sleigh(Canvas c, Offset o, double k) {
    final p = Paint()..color = XvTheme.snow.withValues(alpha: 0.95);
    // сани
    final s = Path()
      ..moveTo(o.dx - k * 1.7, o.dy - k * 0.35)
      ..lineTo(o.dx - k * 1.0, o.dy - k * 0.35)
      ..lineTo(o.dx - k * 0.9, o.dy)
      ..lineTo(o.dx - k * 1.9, o.dy)
      ..close();
    c.drawPath(s, p);
    c.drawCircle(Offset(o.dx - k * 1.45, o.dy - k * 0.55), k * 0.2, p);
    c.drawLine(Offset(o.dx - k * 2.0, o.dy + k * 0.1), Offset(o.dx - k * 0.8, o.dy + k * 0.1), Paint()..color = XvTheme.snow..strokeWidth = k * 0.07);
    // три оленя-силуэта
    for (var i = 0; i < 3; i++) {
      final x = o.dx - k * 0.5 + i * k * 0.9;
      c.drawOval(Rect.fromCenter(center: Offset(x, o.dy - k * 0.2), width: k * 0.6, height: k * 0.28), p);
      c.drawCircle(Offset(x + k * 0.33, o.dy - k * 0.38), k * 0.1, p);
      c.drawLine(Offset(x + k * 0.33, o.dy - k * 0.45), Offset(x + k * 0.42, o.dy - k * 0.7), Paint()..color = XvTheme.snow..strokeWidth = k * 0.05);
      c.drawLine(Offset(x - k * 0.2, o.dy - k * 0.1), Offset(x - k * 0.25, o.dy + k * 0.15), Paint()..color = XvTheme.snow..strokeWidth = k * 0.05);
      c.drawLine(Offset(x + k * 0.2, o.dy - k * 0.1), Offset(x + k * 0.3, o.dy + k * 0.15), Paint()..color = XvTheme.snow..strokeWidth = k * 0.05);
    }
  }

  @override
  bool shouldRepaint(_ArcPainter o) => o.frac != frac || o.over != over;
}

/// Компас N/E/S/W со снежинками на концах и градусами внизу.
class XvCompass extends StatelessWidget {
  const XvCompass({super.key, required this.heading});
  final double heading;
  @override
  Widget build(BuildContext context) => CustomPaint(painter: _CompassPainter(heading));
}

class _CompassPainter extends CustomPainter {
  _CompassPainter(this.heading);
  final double heading;

  void _txt(Canvas c, String t, Offset p, double size, {Color col = XvTheme.snow, FontWeight w = FontWeight.w600}) {
    final tp = TextPainter(text: TextSpan(text: t, style: TextStyle(fontFamily: 'Roboto', color: col, fontSize: size, fontWeight: w)), textDirection: TextDirection.ltr)..layout();
    tp.paint(c, p - Offset(tp.width / 2, tp.height / 2));
  }

  @override
  void paint(Canvas c, Size s) {
    final r = math.min(s.width, s.height * 0.8) / 2 - 5;
    final ctr = Offset(s.width / 2, r + 5);
    c.drawCircle(ctr, r, Paint()..color = const Color(0xFF06101F).withValues(alpha: 0.55));
    c.drawCircle(ctr, r, Paint()..style = PaintingStyle.stroke..strokeWidth = 5..color = XvTheme.ice.withValues(alpha: 0.4)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5));
    c.drawCircle(ctr, r, Paint()..style = PaintingStyle.stroke..strokeWidth = 2..color = XvTheme.ice);
    const names = {0: 'N', 90: 'E', 180: 'S', 270: 'W'};
    for (var deg = 0; deg < 360; deg += 15) {
      final a = (deg - heading) * math.pi / 180 - math.pi / 2;
      final dir = Offset(math.cos(a), math.sin(a));
      if (deg % 90 == 0) {
        _txt(c, names[deg]!, ctr + dir * (r * 0.74), r * 0.26);
        // снежинка на ободе
        final f = ctr + dir * r;
        final fp = Paint()..strokeWidth = 1.3..color = XvTheme.snow;
        for (var k = 0; k < 3; k++) {
          final q = k * math.pi / 3;
          c.drawLine(f + Offset(math.cos(q), math.sin(q)) * r * 0.07, f - Offset(math.cos(q), math.sin(q)) * r * 0.07, fp);
        }
      } else {
        final len = deg % 45 == 0 ? r * 0.14 : r * 0.08;
        c.drawLine(ctr + dir * (r - 3), ctr + dir * (r - 3 - len), Paint()..strokeWidth = 1.4..color = XvTheme.snow.withValues(alpha: 0.85));
      }
    }
    final up = Path()
      ..moveTo(ctr.dx, ctr.dy - r * 0.5)
      ..lineTo(ctr.dx + r * 0.2, ctr.dy + r * 0.28)
      ..lineTo(ctr.dx, ctr.dy + r * 0.14)
      ..lineTo(ctr.dx - r * 0.2, ctr.dy + r * 0.28)
      ..close();
    c.drawPath(up, Paint()..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFFFE2A8), XvTheme.gold]).createShader(up.getBounds()));
    _txt(c, '${heading.round() % 360}°', Offset(ctr.dx, ctr.dy + r + r * 0.28), r * 0.36, w: FontWeight.w500);
  }

  @override
  bool shouldRepaint(_CompassPainter o) => o.heading != heading;
}
