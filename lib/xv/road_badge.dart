import 'package:flutter/material.dart';

/// Дорога, по которой едем: номер табличкой (A — красная, N — жёлтая, как в Нидерландах)
/// или название улицы. Неизвестна — пусто.
class RoadBadge extends StatelessWidget {
  const RoadBadge({super.key, required this.road});
  final String? road;

  static final _num = RegExp(r'^[A-Z]{1,2}\d{1,4}[a-z]?$');

  @override
  Widget build(BuildContext context) {
    final r = road;
    if (r == null || r.isEmpty) return const SizedBox.shrink();
    return LayoutBuilder(builder: (context, b) {
      final h = b.maxHeight;
      TextStyle st(Color c, double k, FontWeight w, [List<Shadow>? sh]) =>
          TextStyle(fontFamily: 'Roboto', fontSize: h * k, height: 1.1, color: c, fontWeight: w, shadows: sh);
      if (!_num.hasMatch(r)) {
        return Center(
          child: Text(r,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: st(Colors.white, 0.72, FontWeight.w500, const [Shadow(color: Color(0xE605080E), blurRadius: 8), Shadow(color: Color(0xE605080E), blurRadius: 3)])),
        );
      }
      final (bg, fg) = switch (r[0]) {
        'A' => (const Color(0xFFC8202F), Colors.white),
        'N' => (const Color(0xFFFFC917), const Color(0xFF111111)),
        _ => (Colors.white, const Color(0xFF111111)),
      };
      return Center(
        child: Container(
          height: h,
          padding: EdgeInsets.symmetric(horizontal: h * 0.35),
          decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(h * 0.18)),
          child: Center(widthFactor: 1, child: Text(r, maxLines: 1, style: st(fg, 0.72, FontWeight.w700))),
        ),
      );
    });
  }
}
