import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'drive.dart';
import 'models.dart';

Color themeColor(int t) => switch (t) {
      1 => const Color(0xFFFFB74D),
      2 => const Color(0xFF69F0AE),
      _ => Colors.white,
    };

Color kindColor(HazardKind k) => switch (k) {
      HazardKind.police => const Color(0xFF42A5F5),
      HazardKind.redLight => const Color(0xFFFF5252),
      HazardKind.average => const Color(0xFFBA68C8),
      HazardKind.camera => const Color(0xFFFFB300),
    };

void _drawText(Canvas canvas, String t, Offset center, double size, Color color,
    {FontWeight weight = FontWeight.w600}) {
  final tp = TextPainter(
    text: TextSpan(
        text: t,
        style: TextStyle(fontSize: size, color: color, fontWeight: weight)),
    textDirection: TextDirection.ltr,
  )..layout();
  tp.paint(canvas, center - Offset(tp.width / 2, tp.height / 2));
}

// ---------------------------------------------------------------------------
// Радар: вид сверху, «вперёд» всегда вверх. Центр — ты.
// ---------------------------------------------------------------------------
class RadarView extends StatelessWidget {
  const RadarView({
    super.key,
    required this.blips,
    required this.range,
    required this.heading,
    this.targetId,
    this.northUp = false,
    this.source,
  });
  final List<Blip> blips;
  final double range;
  final double heading;
  final String? targetId;
  final bool northUp;
  final String? source;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: AspectRatio(
        aspectRatio: 1,
        child: CustomPaint(
          painter: RadarPainter(
            blips: blips,
            range: range,
            heading: heading,
            targetId: targetId,
            northUp: northUp,
            source: source,
          ),
        ),
      ),
    );
  }
}

class RadarPainter extends CustomPainter {
  RadarPainter({
    required this.blips,
    required this.range,
    required this.heading,
    this.targetId,
    this.northUp = false,
    this.source,
  });
  final List<Blip> blips;
  final double range;
  final double heading;
  final String? targetId;
  final bool northUp;
  final String? source;

  static const _green = Color(0xFF39FF7A);

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = math.min(size.width, size.height) / 2 - 3;
    final rect = Rect.fromCircle(center: c, radius: r);

    canvas.drawCircle(c, r, Paint()..color = const Color(0xFF04100A));

    // сектор «по ходу движения» ±50°
    canvas.drawArc(
      rect,
      -math.pi / 2 - 50 * math.pi / 180,
      100 * math.pi / 180,
      true,
      Paint()..color = _green.withValues(alpha: 0.07),
    );

    // кольца и перекрестие
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = _green.withValues(alpha: 0.35);
    for (var i = 1; i <= 3; i++) {
      canvas.drawCircle(c, r * i / 3, ring);
    }
    canvas.drawLine(Offset(c.dx - r, c.dy), Offset(c.dx + r, c.dy), ring);
    canvas.drawLine(Offset(c.dx, c.dy - r), Offset(c.dx, c.dy + r), ring);
    canvas.drawCircle(
        c,
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..color = _green.withValues(alpha: 0.8));

    // подписи дистанции
    for (var i = 1; i <= 3; i++) {
      final m = (range * i / 3).round();
      _drawText(canvas, '$m', Offset(c.dx + 12, c.dy - r * i / 3 + 8), 9,
          _green.withValues(alpha: 0.6));
    }

    // север (карта поворачивается вместе с курсом)
    final nA = northUp ? 0.0 : -heading * math.pi / 180;
    _drawText(
        canvas,
        'С',
        Offset(c.dx + (r - 11) * math.sin(nA), c.dy - (r - 11) * math.cos(nA)),
        12,
        Colors.white70,
        weight: FontWeight.w800);

    // метки
    for (final b in blips) {
      if (b.dist > range) continue;
      final rel = (northUp ? b.rel + heading : b.rel) * math.pi / 180;
      final rr = b.dist / range * r;
      final p = Offset(c.dx + rr * math.sin(rel), c.dy - rr * math.cos(rel));
      final color = kindColor(b.hazard.kind);
      final isTarget = b.hazard.id == targetId;
      if (isTarget) {
        canvas.drawCircle(
            p,
            13,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2.5
              ..color = color);
      }
      canvas.drawCircle(p, isTarget ? 7 : 5, Paint()..color = color);
    }

    // ты: треугольник по центру
    final me = Path()
      ..moveTo(c.dx, c.dy - 10)
      ..lineTo(c.dx + 7, c.dy + 8)
      ..lineTo(c.dx, c.dy + 4)
      ..lineTo(c.dx - 7, c.dy + 8)
      ..close();
    canvas.save();
    if (northUp) {
      canvas.translate(c.dx, c.dy);
      canvas.rotate(heading * math.pi / 180);
      canvas.translate(-c.dx, -c.dy);
    }
    canvas.drawPath(me, Paint()..color = Colors.white);
    canvas.restore();

    // источник курса: GPS в движении, компас на стоянке
    if (source != null) {
      _drawText(
          canvas,
          '${source == 'gps' ? 'GPS' : 'компас'} ${heading.round()}°',
          Offset(c.dx, c.dy + r - 14),
          10,
          Colors.white54);
    }
  }

  @override
  bool shouldRepaint(covariant RadarPainter old) => true;
}

// ---------------------------------------------------------------------------
// Аналоговый спидометр
// ---------------------------------------------------------------------------
class SpeedometerView extends StatelessWidget {
  const SpeedometerView({
    super.key,
    required this.speed,
    required this.limit,
    required this.over,
    required this.maxV,
    required this.unit,
  });
  final double speed;
  final int? limit;
  final bool over;
  final double maxV;
  final String unit;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: AspectRatio(
        aspectRatio: 1,
        child: TweenAnimationBuilder<double>(
          tween: Tween<double>(begin: 0, end: speed),
          duration: const Duration(milliseconds: 500),
          curve: Curves.easeOut,
          builder: (context, v, _) => CustomPaint(
            painter: SpeedometerPainter(
                animated: v,
                actual: speed,
                limit: limit,
                over: over,
                maxV: maxV,
                unit: unit),
          ),
        ),
      ),
    );
  }
}

class SpeedometerPainter extends CustomPainter {
  SpeedometerPainter({
    required this.animated,
    required this.actual,
    required this.limit,
    required this.over,
    required this.maxV,
    required this.unit,
  });
  final double animated;
  final double actual;
  final int? limit;
  final bool over;
  final double maxV;
  final String unit;

  static const double _startA = 135 * math.pi / 180;
  static const double _sweep = 270 * math.pi / 180;

  double _ang(num v) => _startA + _sweep * (v / maxV).clamp(0.0, 1.0);

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = math.min(size.width, size.height) / 2 - 4;

    canvas.drawCircle(c, r, Paint()..color = const Color(0xFF0B0F13));
    canvas.drawCircle(
        c,
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4
          ..color = const Color(0xFF2A323A));

    // красная зона выше ограничения
    if (limit != null && limit! < maxV) {
      canvas.drawArc(
        Rect.fromCircle(center: c, radius: r - 8),
        _ang(limit!),
        _ang(maxV) - _ang(limit!),
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 6
          ..color = const Color(0xFFD32F2F).withValues(alpha: 0.85),
      );
    }

    // деления
    final outer = r - 14;
    for (var v = 0; v <= maxV; v += 10) {
      final major = v % 20 == 0;
      final a = _ang(v);
      final inner = outer - (major ? 18 : 9);
      canvas.drawLine(
        Offset(c.dx + inner * math.cos(a), c.dy + inner * math.sin(a)),
        Offset(c.dx + outer * math.cos(a), c.dy + outer * math.sin(a)),
        Paint()
          ..strokeWidth = major ? 3 : 1.5
          ..color = major ? Colors.white : Colors.white54,
      );
      if (major) {
        final lr = outer - 34;
        _drawText(canvas, '$v',
            Offset(c.dx + lr * math.cos(a), c.dy + lr * math.sin(a)),
            r * 0.1, Colors.white);
      }
    }

    // цифровое значение внутри
    _drawText(canvas, actual.round().toString(),
        Offset(c.dx, c.dy + r * 0.50), r * 0.28,
        over ? const Color(0xFFFF5252) : Colors.white,
        weight: FontWeight.w800);
    _drawText(canvas, unit, Offset(c.dx, c.dy + r * 0.72), r * 0.09,
        Colors.white54);

    // стрелка
    final a = _ang(animated);
    final tip = Offset(c.dx + (r - 20) * math.cos(a), c.dy + (r - 20) * math.sin(a));
    final tail = Offset(c.dx - 18 * math.cos(a), c.dy - 18 * math.sin(a));
    canvas.drawLine(
        tail,
        tip,
        Paint()
          ..strokeWidth = 5
          ..strokeCap = StrokeCap.round
          ..color = over ? const Color(0xFFFF5252) : const Color(0xFFFF9100));
    canvas.drawCircle(c, 10, Paint()..color = const Color(0xFF2A323A));
    canvas.drawCircle(c, 5, Paint()..color = Colors.white70);
  }

  @override
  bool shouldRepaint(covariant SpeedometerPainter old) =>
      old.animated != animated ||
      old.actual != actual ||
      old.limit != limit ||
      old.over != over ||
      old.maxV != maxV;
}
