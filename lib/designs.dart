import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Новые виды главного экрана: «Стекло» и «Плитки».
/// Три отдельных блока: скорость и лимит, компас, камеры. Ничего не накладывается.
class DesignData {
  const DesignData({
    required this.speed,
    required this.unit,
    required this.limit,
    required this.over,
    required this.heading,
    required this.camLabel,
    required this.camDist,
    required this.camColor,
    required this.camPolice,
    required this.camMax,
    required this.camFrac,
  });
  final double speed;
  final String unit;
  final int? limit;
  final bool over;
  final double? heading;
  final String? camLabel; // null — впереди чисто
  final int? camDist;
  final Color camColor;
  final bool camPolice;
  final int? camMax;
  final double camFrac;
}

const _dirs = ['С', 'СВ', 'В', 'ЮВ', 'Ю', 'ЮЗ', 'З', 'СЗ'];

String headingText(double? h) {
  if (h == null) return '—';
  final v = ((h % 360) + 360) % 360;
  return '${_dirs[(v / 45).round() % 8]} · ${v.round()}°';
}

Widget limitSign(int? lim, double d) {
  if (lim == null) {
    return SizedBox(
        width: d,
        height: d,
        child: Center(
            child: Text('—',
                style: TextStyle(color: Colors.white38, fontSize: d * 0.5))));
  }
  return Container(
    width: d,
    height: d,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: Colors.white,
      shape: BoxShape.circle,
      border: Border.all(color: const Color(0xFFD32F2F), width: d * 0.11),
    ),
    child: Text('$lim',
        style: TextStyle(
            color: Colors.black, fontSize: d * 0.4, fontWeight: FontWeight.w800)),
  );
}

class _CompassPainter extends CustomPainter {
  _CompassPainter(this.h, this.col, this.text);
  final double h;
  final Color col;
  final Color text;

  @override
  void paint(Canvas c, Size s) {
    final ctr = s.center(Offset.zero);
    final r = math.min(s.width, s.height) / 2 - 8;
    c.drawCircle(
        ctr,
        r,
        Paint()
          ..color = col.withValues(alpha: 0.35)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2);
    for (var d = 0; d < 360; d += 10) {
      final a = (d - h) * math.pi / 180;
      final dir = Offset(math.sin(a), -math.cos(a));
      final len = d % 90 == 0 ? 0.0 : (d % 30 == 0 ? 10.0 : 6.0);
      if (len > 0) {
        c.drawLine(ctr + dir * r, ctr + dir * (r - len),
            Paint()..color = text.withValues(alpha: 0.55)..strokeWidth = 2);
      }
    }
    const names = {0: 'С', 90: 'В', 180: 'Ю', 270: 'З'};
    names.forEach((d, n) {
      final a = (d - h) * math.pi / 180;
      final p = ctr + Offset(math.sin(a), -math.cos(a)) * (r - 16);
      final tp = TextPainter(
        text: TextSpan(
            text: n,
            style: TextStyle(
                color: d == 0 ? const Color(0xFFFF5A4D) : text,
                fontSize: math.max(12, r * 0.22),
                fontWeight: FontWeight.w800)),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(c, p - Offset(tp.width / 2, tp.height / 2));
    });
    // указатель курса сверху и стрелка в центре
    c.drawPath(
        Path()
          ..moveTo(ctr.dx, ctr.dy - r - 6)
          ..lineTo(ctr.dx - 7, ctr.dy - r + 5)
          ..lineTo(ctr.dx + 7, ctr.dy - r + 5)
          ..close(),
        Paint()..color = col);
    c.drawPath(
        Path()
          ..moveTo(ctr.dx, ctr.dy - r * 0.28)
          ..lineTo(ctr.dx - r * 0.12, ctr.dy + r * 0.18)
          ..lineTo(ctr.dx, ctr.dy + r * 0.08)
          ..lineTo(ctr.dx + r * 0.12, ctr.dy + r * 0.18)
          ..close(),
        Paint()..color = text);
  }

  @override
  bool shouldRepaint(_CompassPainter o) => o.h != h || o.col != col;
}

Widget _compassBody(DesignData d, Color col, Color text, double labelSize) {
  return Column(children: [
    Expanded(
      child: LayoutBuilder(
        builder: (context, b) => Center(
          child: SizedBox(
            width: math.min(b.maxWidth, b.maxHeight),
            height: math.min(b.maxWidth, b.maxHeight),
            child: CustomPaint(painter: _CompassPainter(d.heading ?? 0, col, text)),
          ),
        ),
      ),
    ),
    const SizedBox(height: 4),
    Text(headingText(d.heading),
        style: TextStyle(color: text, fontSize: labelSize, fontWeight: FontWeight.w700)),
  ]);
}

Widget _cameraBody(DesignData d, Color text, Color sub, Color clear) {
  if (d.camLabel == null) {
    return Center(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.check_circle, color: clear, size: 34),
          const SizedBox(width: 10),
          Text('Впереди чисто',
              style: TextStyle(color: clear, fontSize: 24, fontWeight: FontWeight.w600)),
        ]),
      ),
    );
  }
  return Column(children: [
    Row(children: [
      Icon(d.camPolice ? Icons.local_police : Icons.camera_alt, color: text, size: 24),
      const SizedBox(width: 8),
      Expanded(
        child: Text(d.camLabel!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: text, fontSize: 18, fontWeight: FontWeight.w600)),
      ),
    ]),
    Expanded(
      child: Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('${d.camDist} м',
                style: TextStyle(color: text, fontSize: 60, fontWeight: FontWeight.w800, height: 1)),
            if (d.camMax != null)
              Text('ограничение ${d.camMax}',
                  style: TextStyle(color: sub, fontSize: 18)),
          ]),
        ),
      ),
    ),
    ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: LinearProgressIndicator(
        value: d.camFrac,
        minHeight: 10,
        color: text,
        backgroundColor: text.withValues(alpha: 0.2),
      ),
    ),
  ]);
}

Widget _speedBody(DesignData d, Color text, Color sub, Color over, {String label = 'Скорость'}) {
  return Column(children: [
    SizedBox(
      height: 52,
      child: Row(children: [
        Expanded(child: Text(label, style: TextStyle(color: sub, fontSize: 16))),
        limitSign(d.limit, 52),
      ]),
    ),
    Expanded(
      child: Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('${d.speed.round()}',
                style: TextStyle(
                    color: d.over ? over : text,
                    fontSize: 150,
                    fontWeight: FontWeight.w800,
                    height: 1)),
            Text(d.unit, style: TextStyle(color: sub, fontSize: 22)),
          ]),
        ),
      ),
    ),
  ]);
}

/// 5 · Стекло: тёмно-синие карточки со светящейся каймой.
class GlassDesign extends StatelessWidget {
  const GlassDesign({super.key, required this.d, required this.landscape});
  final DesignData d;
  final bool landscape;

  static const _acc = Color(0xFF7C9CFF);
  static const _cyan = Color(0xFF22D3EE);

  Widget _card(Widget child, {Color glow = _acc, Color? fill}) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: fill ?? const Color(0xFF141B33),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: glow.withValues(alpha: 0.45), width: 1.5),
          boxShadow: [BoxShadow(color: glow.withValues(alpha: 0.18), blurRadius: 18)],
        ),
        child: child,
      );

  @override
  Widget build(BuildContext context) {
    final col = d.over ? const Color(0xFFFF5A5F) : _cyan;
    final speed = _card(
        _speedBody(d, Colors.white, const Color(0xFF9AA6D0), const Color(0xFFFF5A5F)),
        glow: d.over ? const Color(0xFFFF5A5F) : _acc);
    final compass = _card(_compassBody(d, col, Colors.white, 18), glow: _cyan);
    final cam = d.camLabel == null
        ? _card(_cameraBody(d, Colors.white, const Color(0xFF9AA6D0), const Color(0xFF4CD964)),
            glow: const Color(0xFF4CD964))
        : _card(_cameraBody(d, Colors.white, Colors.white70, Colors.white),
            glow: d.camColor, fill: d.camColor.withValues(alpha: 0.16));
    if (landscape) {
      return Row(children: [
        Expanded(flex: 5, child: speed),
        const SizedBox(width: 12),
        Expanded(flex: 4, child: compass),
        const SizedBox(width: 12),
        Expanded(flex: 4, child: cam),
      ]);
    }
    return Column(children: [
      Expanded(flex: 5, child: speed),
      const SizedBox(height: 12),
      Expanded(flex: 3, child: compass),
      const SizedBox(height: 12),
      Expanded(flex: 3, child: cam),
    ]);
  }
}

/// 6 · Плитки: крупные плитки, камера — цветная плитка.
class TilesDesign extends StatelessWidget {
  const TilesDesign({super.key, required this.d, required this.landscape});
  final DesignData d;
  final bool landscape;

  static const _tile = Color(0xFF1A1A1F);

  Widget _t(Widget child, {Color? color, EdgeInsets? pad}) => Container(
        padding: pad ?? const EdgeInsets.all(16),
        decoration: BoxDecoration(
            color: color ?? _tile, borderRadius: BorderRadius.circular(28)),
        child: child,
      );

  @override
  Widget build(BuildContext context) {
    const sub = Color(0xFF8A8A93);
    final speed = _t(Column(children: [
      Align(
          alignment: Alignment.centerLeft,
          child: Text('Скорость', style: const TextStyle(color: sub, fontSize: 16))),
      Expanded(
        child: Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text('${d.speed.round()}',
                  style: TextStyle(
                      color: d.over ? const Color(0xFFFF5252) : Colors.white,
                      fontSize: 160,
                      fontWeight: FontWeight.w800,
                      height: 1)),
              Text(d.unit, style: const TextStyle(color: sub, fontSize: 22)),
            ]),
          ),
        ),
      ),
    ]));
    final lim = _t(Column(children: [
      Align(
          alignment: Alignment.centerLeft,
          child: Text('Лимит', style: const TextStyle(color: sub, fontSize: 14))),
      const SizedBox(height: 4),
      Expanded(
        child: LayoutBuilder(
          builder: (context, b) => Center(
              child: limitSign(d.limit, math.max(20, math.min(b.maxWidth, b.maxHeight)))),
        ),
      ),
    ]), pad: const EdgeInsets.all(12));
    final compass = _t(_compassBody(d, Colors.white, Colors.white, 15),
        pad: const EdgeInsets.all(12));
    final clean = d.camLabel == null;
    final ink = const Color(0xFF1A1200);
    final cam = clean
        ? _t(_cameraBody(d, Colors.white, sub, const Color(0xFF4CD964)))
        : _t(_cameraBody(d, ink, ink.withValues(alpha: 0.75), ink),
            color: d.camColor);
    if (landscape) {
      return Row(children: [
        Expanded(flex: 5, child: speed),
        const SizedBox(width: 12),
        Expanded(
          flex: 3,
          child: Column(children: [
            Expanded(child: lim),
            const SizedBox(height: 12),
            Expanded(child: compass),
          ]),
        ),
        const SizedBox(width: 12),
        Expanded(flex: 4, child: cam),
      ]);
    }
    return Column(children: [
      Expanded(flex: 5, child: speed),
      const SizedBox(height: 12),
      Expanded(
        flex: 3,
        child: Row(children: [
          Expanded(child: lim),
          const SizedBox(width: 12),
          Expanded(child: compass),
        ]),
      ),
      const SizedBox(height: 12),
      Expanded(flex: 3, child: cam),
    ]);
  }
}
