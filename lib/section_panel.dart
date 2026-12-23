import 'package:flutter/material.dart';

import 'sections.dart';

/// Нижняя панель на участке контроля средней скорости.
class SectionPanel extends StatelessWidget {
  const SectionPanel({super.key, required this.v, required this.unit, this.tall = false, this.speed, this.flat = false});
  final bool flat; // без фона и рамки
  final SectionView v;
  final String unit;
  final bool tall;
  final double? speed; // для видов, где своя скорость живёт в нижней панели

  static const green = Color(0xFF37D67A), red = Color(0xFFFF3B45), grey = Color(0xFFA9B6C5);

  Color get col => v.limit == null || v.early ? Colors.white : (v.over ? red : green);

  /// Подпись и текст «что делать»; null — лимит неизвестен.
  (String, String)? get advice {
    if (v.limit == null) return null;
    if (v.done) return v.over ? ('Итог', 'выше лимита') : ('Итог', 'уложились');
    if (v.early) return ('Участок начался', 'считаю…');
    if (!v.over) return ('Скорость', 'в норме');
    return v.advice == null ? ('Уже не уложиться', 'держите лимит') : ('Чтобы уложиться', 'не быстрее ${v.advice}');
  }

  String get left {
    final mi = unit == 'mph';
    if (!mi && v.leftKm < 1) return '${(v.leftKm * 100).round() * 10} м';
    return '${v.leftKm.toStringAsFixed(1).replaceAll('.', ',')} ${mi ? 'ми' : 'км'}';
  }

  static TextStyle _t(double s, Color c, [FontWeight w = FontWeight.w700]) =>
      TextStyle(fontFamily: 'Roboto', fontSize: s, color: c, fontWeight: w, height: 1.12, fontFeatures: const [FontFeature.tabularFigures()]);

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, b) {
        final h = b.maxHeight;
        return Container(
          decoration: flat ? null : BoxDecoration(
            color: const Color(0xEB0A111B),
            borderRadius: BorderRadius.circular(tall ? h * 0.17 : h * 0.32),
            border: Border.all(color: col.withValues(alpha: 0.9), width: 2),
          ),
          padding: EdgeInsets.symmetric(horizontal: flat ? 0 : tall ? b.maxWidth * 0.055 : h * 0.35, vertical: tall ? h * 0.08 : h * 0.08),
          child: tall ? _tall(h) : _wide(h),
        );
      });

  Widget _fit(Widget w, [Alignment a = Alignment.centerLeft]) => FittedBox(fit: BoxFit.scaleDown, alignment: a, child: w);

  Widget _bar(double h) => ClipRRect(
        borderRadius: BorderRadius.circular(h),
        child: SizedBox(
          height: h,
          child: Stack(children: [
            const Positioned.fill(child: ColoredBox(color: Color(0xFF26303D))),
            FractionallySizedBox(alignment: Alignment.centerLeft, widthFactor: v.frac, heightFactor: 1, child: ColoredBox(color: col)),
          ]),
        ),
      );

  Widget _wide(double h) {
    Widget cell(int flex, String l, String t, Color c) => Expanded(
          flex: flex,
          child: _fit(Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(l, style: _t(h * 0.18, grey, FontWeight.w500)),
            Text(t, style: _t(h * 0.36, c)),
          ])),
        );
    final sep = Container(width: 1, height: h * 0.48, margin: EdgeInsets.symmetric(horizontal: h * 0.2), color: const Color(0xFF3A4656));
    final a = advice;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Expanded(
        child: Row(children: [
          if (speed != null) ...[cell(4, 'Скорость', '${speed!.round()} $unit', Colors.white), sep],
          cell(5, v.done ? 'Участок пройден' : 'Средняя на участке', '${v.avg} $unit', col),
          if (v.limit != null) ...[sep, cell(2, 'Лимит', '${v.limit}', Colors.white)],
          if (!v.done) ...[sep, cell(3, 'До конца', left, Colors.white)],
          if (a != null) ...[sep, cell(6, a.$1, a.$2, col)],
        ]),
      ),
      SizedBox(height: h * 0.04),
      _bar(h * 0.06),
    ]);
  }

  Widget _tall(double h) {
    final a = advice;
    final right = [
      if (speed != null) '${speed!.round()} $unit' else if (!v.done) left,
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Expanded(
        flex: 3,
        child: Row(children: [
          Expanded(child: _fit(Text(v.done ? 'Участок пройден' : 'Средняя на участке', style: _t(h * 0.11, grey, FontWeight.w500)))),
          SizedBox(width: h * 0.08),
          if (speed != null) Text('Скорость', style: _t(h * 0.11, grey, FontWeight.w500))
          else if (v.limit != null) Text('Лимит ${v.limit}', style: _t(h * 0.11, grey, FontWeight.w500)),
        ]),
      ),
      Expanded(
        flex: 6,
        child: Row(children: [
          Expanded(child: _fit(Text('${v.avg} $unit', style: _t(h * 0.27, col)))),
          SizedBox(width: h * 0.08),
          for (final r in right) Text(r, style: _t(h * 0.2, Colors.white)),
        ]),
      ),
      SizedBox(height: h * 0.03),
      _bar(h * 0.045),
      SizedBox(height: h * 0.03),
      Expanded(
        flex: 4,
        child: _fit(Text(
            [
              if (a != null) v.done || !v.over || v.early ? '${a.$1}: ${a.$2}' : (v.advice == null ? 'Держите лимит' : 'До конца не быстрее ${v.advice}'),
              if (speed != null && v.limit != null) 'лимит ${v.limit}',
              if (speed != null && !v.done) 'ещё $left',
            ].join(' · '),
            style: _t(h * 0.16, Colors.white, FontWeight.w600))),
      ),
    ]);
  }
}
