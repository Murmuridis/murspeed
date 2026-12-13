import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'drive.dart';
import 'models.dart';
import 'widgets.dart';

/// Виды главного экрана.
const kLayoutNames = {0: 'Классика', 1: 'Горизонт', 2: 'Кокпит с радаром'};

/// Цвет полосы горизонта: зелёный — норма, жёлтый — камера рядом,
/// оранжевый — превышение.
Color horizonColor(DriveController c) {
  if (c.overLimit) return const Color(0xFFFF8F00);
  if (c.target != null) return const Color(0xFFFFD54F);
  return const Color(0xFF43A047);
}

/// Плитки поездки (вариант «Классика»).
class TripTiles extends StatelessWidget {
  const TripTiles(
      {super.key, required this.c, required this.mph, required this.onReset});
  final DriveController c;
  final bool mph;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    final k = mph ? 0.621371 : 1.0;
    final sec = c.tripSeconds;
    final time = '${sec ~/ 3600}:${((sec % 3600) ~/ 60).toString().padLeft(2, '0')}';
    Widget tile(String label, String value) => Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xFF13161B),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    style: const TextStyle(fontSize: 12, color: Colors.white54)),
                const SizedBox(height: 2),
                Text(value,
                    style: const TextStyle(
                        fontSize: 20, fontWeight: FontWeight.w600)),
              ],
            ),
          ),
        );
    return GestureDetector(
      onLongPress: onReset,
      child: Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Row(children: [
          tile('В пути', time),
          const SizedBox(width: 8),
          tile('Пройдено', '${(c.tripKm * k).toStringAsFixed(1)} ${mph ? 'ми' : 'км'}'),
          const SizedBox(width: 8),
          tile('Средняя', '${(c.tripAvg * k).round()}'),
        ]),
      ),
    );
  }
}

/// Дорога в перспективе с камерами впереди (вариант «Горизонт»).
class RoadView extends StatelessWidget {
  const RoadView(
      {super.key,
      required this.blips,
      required this.range,
      required this.targetId});
  final List<Blip> blips;
  final double range;
  final String? targetId;

  @override
  Widget build(BuildContext context) => CustomPaint(
        painter: _RoadPainter(blips, range, targetId),
        size: Size.infinite,
      );
}

class _RoadPainter extends CustomPainter {
  _RoadPainter(this.blips, this.range, this.targetId);
  final List<Blip> blips;
  final double range;
  final String? targetId;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFF151B23));
    final cx = w / 2;
    final topHalf = w * 0.06, botHalf = w * 0.46;
    final road = Path()
      ..moveTo(cx - topHalf, 0)
      ..lineTo(cx + topHalf, 0)
      ..lineTo(cx + botHalf, h)
      ..lineTo(cx - botHalf, h)
      ..close();
    canvas.drawPath(road, Paint()..color = const Color(0xFF222A35));

    // разметка: штрихи растут к зрителю
    final dash = Paint()..color = const Color(0xFF5B6675);
    for (var i = 0; i < 6; i++) {
      final t0 = i / 6, t1 = t0 + 0.07;
      final y0 = h * t0 * t0, y1 = h * t1 * t1;
      dash.strokeWidth = 2 + 6 * t0;
      canvas.drawLine(Offset(cx, y0), Offset(cx, y1), dash);
    }

    // камеры впереди: t = 0 у горизонта (дальность радара), 1 — рядом с тобой
    final ahead = blips.where((b) => b.rel.abs() < 60 && b.dist < range).toList()
      ..sort((a, b) => b.dist.compareTo(a.dist));
    for (final b in ahead) {
      final t = (1 - b.dist / range).clamp(0.0, 1.0);
      final y = h * t * t * 0.92 + 8;
      final half = topHalf + (botHalf - topHalf) * (y / h);
      final side = math.sin(b.rel * math.pi / 180).clamp(-1.0, 1.0);
      final x = cx + half * (0.55 + 0.35 * side.abs()) * (side >= 0 ? 1 : -1);
      final r = 6 + 16 * t;
      final color = kindColor(b.hazard.kind);
      final dim = b.hazard.id == targetId ? 1.0 : 0.55;
      canvas.drawLine(Offset(x, y), Offset(x, y + r * 2.2),
          Paint()
            ..color = color.withValues(alpha: dim)
            ..strokeWidth = 2 + 2 * t);
      canvas.drawRRect(
          RRect.fromRectAndRadius(
              Rect.fromCenter(center: Offset(x, y), width: r * 2.2, height: r * 1.7),
              Radius.circular(r * 0.4)),
          Paint()..color = color.withValues(alpha: dim));
      canvas.drawCircle(Offset(x, y), r * 0.45,
          Paint()..color = const Color(0xFF151B23));
      if (b.hazard.id == targetId) {
        canvas.drawCircle(
            Offset(x, y),
            r * 1.8,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _RoadPainter old) => true;
}
