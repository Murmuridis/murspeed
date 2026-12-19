import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../designs.dart';
import 'wv_theme.dart';

/// Большая дуга над сценой и крупная скорость. Стрелки нет: прогресс — свечение дуги.
class WvSpeedWidget extends StatelessWidget {
  const WvSpeedWidget({super.key, required this.speed, required this.unit, required this.over, required this.limit, this.note, this.noteColor});
  final double speed;
  final String unit;
  final bool over;
  final int? limit;
  final String? note; // «GPS Lost» и т. п.
  final Color? noteColor;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, b) {
      final w = b.maxWidth, h = b.maxHeight;
      final maxV = unit == 'mph' ? 125.0 : 200.0;
      final frac = (speed / maxV).clamp(0.0, 1.0);
      final col = over ? WvTheme.danger : WvTheme.text;
      return Stack(children: [
        Positioned.fill(child: CustomPaint(painter: _SpeedArcPainter(frac, over))),
        Positioned(
          top: h * 0.035,
          left: 0,
          right: 0,
          child: Center(
            child: Text('${speed.round()}',
                style: TextStyle(
                    fontFamily: 'Roboto',
                    color: col,
                    fontSize: h * 0.3,
                    fontWeight: FontWeight.w700,
                    fontStyle: FontStyle.italic,
                    height: 1.0,
                    shadows: [Shadow(color: WvTheme.cyan.withValues(alpha: 0.35), blurRadius: 18)])),
          ),
        ),
        Positioned(
          top: h * 0.035 + h * 0.31,
          left: 0,
          right: 0,
          child: Center(
            child: Text(unit == 'mph' ? 'mph' : 'км/ч',
                style: TextStyle(fontFamily: 'Roboto', color: WvTheme.text, fontSize: h * 0.05, fontWeight: FontWeight.w500, height: 1.0)),
          ),
        ),
        if (note != null)
          Positioned(
            top: h * 0.035 + h * 0.375,
            left: 0,
            right: 0,
            child: Center(
              child: Container(
                padding: EdgeInsets.symmetric(horizontal: h * 0.025, vertical: h * 0.005),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(h * 0.03),
                  color: Colors.black.withValues(alpha: 0.7),
                  border: Border.all(color: noteColor ?? WvTheme.warn, width: 1.4),
                ),
                child: Text(note!,
                    style: TextStyle(fontFamily: 'Roboto', color: noteColor ?? WvTheme.warn, fontSize: h * 0.04, fontWeight: FontWeight.w600)),
              ),
            ),
          ),
        if (limit != null)
          Positioned(left: w / 2 - h * 0.4, top: h * 0.1, child: limitSign(limit, h * 0.11)),
      ]);
    });
  }
}

class _SpeedArcPainter extends CustomPainter {
  _SpeedArcPainter(this.frac, this.over);
  final double frac;
  final bool over;

  @override
  void paint(Canvas c, Size s) {
    final cx = s.width / 2, cy = s.height * 0.45, r = s.height * 0.43;
    final rect = Rect.fromCircle(center: Offset(cx, cy), radius: r);
    const start = 172 * math.pi / 180, sweep = 196 * math.pi / 180;
    // тонкая дорожка на всю длину
    c.drawArc(rect, start, sweep, false,
        Paint()..style = PaintingStyle.stroke..strokeWidth = 2..color = WvTheme.blue.withValues(alpha: 0.35));
    if (frac <= 0.003) return;
    final col = over ? WvTheme.danger : WvTheme.cyan;
    final prog = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 6
      ..shader = SweepGradient(
        startAngle: start,
        endAngle: start + 2 * math.pi,
        colors: over ? [WvTheme.danger.withValues(alpha: 0.4), WvTheme.danger, WvTheme.danger] : [WvTheme.blue.withValues(alpha: 0.35), WvTheme.cyan, WvTheme.cyan],
        stops: [0.0, sweep * frac / (2 * math.pi), 1.0],
      ).createShader(rect);
    c.drawArc(rect, start, sweep * frac, false, prog..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7));
    c.drawArc(rect, start, sweep * frac, false, prog..maskFilter = null..strokeWidth = 4);
    // яркая точка на конце прогресса
    final a = start + sweep * frac;
    final head = Offset(cx + math.cos(a) * r, cy + math.sin(a) * r);
    c.drawCircle(head, 9, Paint()..color = col.withValues(alpha: 0.5)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6));
    c.drawCircle(head, 3.4, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(_SpeedArcPainter o) => o.frac != frac || o.over != over;
}
