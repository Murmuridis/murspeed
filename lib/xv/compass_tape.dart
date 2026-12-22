import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Компас-лента: стороны света едут под неподвижной отметкой, посередине — курс.
/// Края плавно исчезают. Курс неизвестен — прочерк.
class CompassTape extends StatelessWidget {
  const CompassTape({super.key, required this.heading});
  final double? heading;

  static const names = {0: 'N', 45: 'NE', 90: 'E', 135: 'SE', 180: 'S', 225: 'SW', 270: 'W', 315: 'NW'};

  /// Деления рядом с курсом: отклонение от центра в градусах и подпись (null — чёрточка).
  static List<(double, String?)> ticks(double heading, double half) {
    final out = <(double, String?)>[];
    for (var d = ((heading - half) / 15).ceil() * 15; d <= heading + half; d += 15) {
      out.add((d - heading, names[(d % 360 + 360) % 360]));
    }
    return out;
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(child: CustomPaint(size: Size.infinite, painter: _TapeP(heading)));
}

class _TapeP extends CustomPainter {
  _TapeP(this.heading);
  final double? heading;

  static const _half = 80.0; // видно градусов в каждую сторону
  static final _cache = <String, TextPainter>{};
  static double _cacheSize = 0;

  static TextPainter _text(String s, double size) {
    if (size != _cacheSize) {
      _cache.clear();
      _cacheSize = size;
    }
    return _cache[s] ??= TextPainter(
      text: TextSpan(text: s, style: TextStyle(fontFamily: 'Roboto', fontSize: size, height: 1, color: Colors.white, fontWeight: FontWeight.w700)),
      textDirection: TextDirection.ltr,
    )..layout();
  }

  @override
  void paint(Canvas c, Size s) {
    final cx = s.width / 2, cy = s.height * 0.42, fs = s.height * 0.62;
    final rect = Offset.zero & s;
    // мягкая тень, чтобы лента читалась на светлом фоне
    c.drawOval(
        rect.deflate(s.height * 0.1),
        Paint()
          ..color = const Color(0xFF05080E).withValues(alpha: 0.6)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, s.height * 0.3));

    void label(String t, double x, double k) {
      final tp = _text(t, fs);
      c.save();
      c.translate(x, cy);
      c.scale(k);
      tp.paint(c, Offset(-tp.width / 2, -tp.height / 2));
      c.restore();
    }

    final h = heading;
    if (h == null) {
      label('—', cx, 1);
      return;
    }
    c.saveLayer(rect, Paint());
    final ppd = cx / _half;
    final line = Paint()
      ..color = Colors.white.withValues(alpha: 0.8)
      ..strokeWidth = math.max(1.2, s.height * 0.035);
    for (final (d, name) in CompassTape.ticks(h, _half)) {
      final x = cx + d * ppd;
      if (name == null) {
        c.drawLine(Offset(x, cy - fs * 0.2), Offset(x, cy + fs * 0.2), line);
      } else {
        // к середине буквы растут; полный размер в пределах 6° от курса
        final near = (1 - (d.abs() - 6) / 28).clamp(0.0, 1.0);
        label(name, x, 0.66 + 0.34 * near);
      }
    }
    c.drawRect(
        rect,
        Paint()
          ..blendMode = BlendMode.dstIn
          ..shader = const LinearGradient(
            colors: [Color(0x00FFFFFF), Color(0xC0FFFFFF), Colors.white, Colors.white, Color(0xC0FFFFFF), Color(0x00FFFFFF)],
            stops: [0, 0.22, 0.4, 0.6, 0.78, 1],
          ).createShader(rect));
    c.restore();
    // неподвижная отметка
    final w = s.height * 0.15, top = s.height * 0.8;
    c.drawPath(
        Path()
          ..moveTo(cx, top)
          ..lineTo(cx + w, s.height)
          ..lineTo(cx - w, s.height)
          ..close(),
        Paint()..color = const Color(0xFF4FD1FF));
  }

  @override
  bool shouldRepaint(_TapeP o) => o.heading != heading;
}
