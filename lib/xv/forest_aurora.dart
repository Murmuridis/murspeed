import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Варианты индикатора; имена совпадают с файлами assets/xv/fa_<name>.png.
enum AuroraStyle {
  compact('компактный'),
  main('основной'),
  forest('лес'),
  minimal('минимум');

  const AuroraStyle(this.title);
  final String title;
}

/// Forest Aurora — индикатор сторон света вместо компаса: четыре буквы, у каждой свой пейзаж.
/// Север всегда сверху; сторона, куда едем, светится, остальные приглушены.
/// Между сторонами (например, северо-восток) светятся обе соседние.
/// Рисунки строит tool/forest_aurora.py, координаты букв взяты оттуда же.
class ForestAurora extends StatelessWidget {
  const ForestAurora({super.key, required this.heading, required this.style});
  final double? heading; // null — курс неизвестен, ничего не выделяем
  final AuroraStyle style;

  static const _deg = {'N': 0.0, 'E': 90.0, 'S': 180.0, 'W': 270.0};
  static const _glow = {'N': Color(0xFF19E3B6), 'E': Color(0xFFFFD37A), 'S': Color(0xFF00D4FF), 'W': Color(0xFFFF8A00)};
  // центр x, y и высота буквы в долях стороны квадрата
  static const _norm = {'N': (0.5, 0.145, 0.125), 'W': (0.165, 0.475, 0.115), 'E': (0.865, 0.475, 0.115), 'S': (0.5, 0.755, 0.115)};
  static const _big = {'N': (0.5, 0.150, 0.155), 'W': (0.185, 0.465, 0.145), 'E': (0.845, 0.465, 0.145), 'S': (0.5, 0.750, 0.145)};

  /// Насколько активна сторона: 1 — едем точно туда, 0 — отклонение 67° и больше.
  static double weight(String side, double? heading) {
    if (heading == null) return 0;
    final d = (((heading - _deg[side]! + 540) % 360) - 180).abs();
    return (1 - math.max(0.0, d - 22.5) / 45).clamp(0.0, 1.0);
  }

  static List<String> get assets => [
        for (final s in AuroraStyle.values) 'assets/xv/fa_${s.name}.png',
        for (final t in ['n', 'b'])
          for (final c in _deg.keys) 'assets/xv/fa_${t}_$c.png',
      ];

  @override
  Widget build(BuildContext context) {
    final large = style == AuroraStyle.compact || style == AuroraStyle.minimal;
    final pos = large ? _big : _norm;
    return LayoutBuilder(builder: (context, b) {
      final s = math.min(b.maxWidth, b.maxHeight);
      Widget box(double x, double y, double size, Widget child) =>
          Positioned(left: x * s - size / 2, top: y * s - size / 2, width: size, height: size, child: child);
      return SizedBox(
        width: s,
        height: s,
        child: Stack(children: [
          Positioned.fill(child: Image.asset('assets/xv/fa_${style.name}.png', filterQuality: FilterQuality.medium)),
          for (final e in pos.entries) ...[
            box(
              e.value.$1,
              e.value.$2,
              e.value.$3 * s * 2.6,
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(colors: [
                    _glow[e.key]!.withValues(alpha: 0.55 * weight(e.key, heading)),
                    _glow[e.key]!.withValues(alpha: 0),
                  ]),
                ),
              ),
            ),
            box(
              e.value.$1,
              e.value.$2,
              e.value.$3 * s * 1.9,
              Opacity(
                opacity: heading == null ? 0.85 : 0.55 + 0.45 * weight(e.key, heading),
                child: Image.asset('assets/xv/fa_${large ? 'b' : 'n'}_${e.key}.png', filterQuality: FilterQuality.medium),
              ),
            ),
          ],
        ]),
      );
    });
  }
}
