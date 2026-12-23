import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'sections.dart';

/// Новые виды главного экрана: «Стекло» и «Плитки».
/// Три отдельных блока: скорость и лимит, компас, камеры. Ничего не накладывается.
/// Камера впереди по ходу движения.
class CamAhead {
  const CamAhead(this.dist, this.label, this.icon);
  final double dist; // метры
  final String label;
  final IconData icon;
}

/// Заправка для нижней строки Pure Minimal.
class FuelInfo {
  const FuelInfo({this.name, this.dist, this.price, this.tier, this.note = '', this.ref});
  final String? name; // null — показать [note]
  final double? dist, price; // метры; € за литр
  final int? tier;
  final String note;
  final Object? ref; // заправка — для навигации
}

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
    this.road,
    this.section,
    this.town,
    this.magnetic = false,
    this.cams = const [],
    this.fuelInfo,
  });
  final FuelInfo? fuelInfo;
  final String? town; // населённый пункт; null — неизвестен
  final bool magnetic; // курс от магнитного компаса, а не от GPS
  final List<CamAhead> cams; // ближайшие сначала, до 1500 м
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
  final SectionView? section; // едем по участку контроля средней скорости
  final String? road; // «A2» или название улицы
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
            color: Colors.black, fontSize: d * (lim > 99 ? 0.32 : 0.4), fontWeight: FontWeight.w800)),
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


/// Лаконичный компас: кольцо из чёрточек, в центре крест и буквы,
/// красный треугольник на кольце показывает север. Вращается по курсу.
class _MinimalCompassPainter extends CustomPainter {
  _MinimalCompassPainter(this.h, {this.accent = const Color(0xFFFF4A4A)});
  final double h;
  final Color accent;

  @override
  void paint(Canvas c, Size s) {
    final ctr = s.center(Offset.zero);
    final r = math.min(s.width, s.height) / 2 - 6;
    if (r <= 20) return;
    // чёрточки: яркие каждые 30°, остальные приглушены
    for (var d = 0; d < 360; d += 6) {
      final a = (d - h) * math.pi / 180;
      final dir = Offset(math.sin(a), -math.cos(a));
      final major = d % 30 == 0;
      c.drawLine(
          ctr + dir * (r * 0.97),
          ctr + dir * (r * (major ? 0.84 : 0.90)),
          Paint()
            ..color = major ? Colors.white : const Color(0xFFB8C8FF).withValues(alpha: 0.55)
            ..strokeWidth = math.max(2, r * (major ? 0.035 : 0.025))
            ..strokeCap = StrokeCap.round);
    }
    // крест на всю внутреннюю область, вращается вместе с буквами
    final cross = Paint()
      ..color = Colors.white30
      ..strokeWidth = math.max(2, r * 0.02);
    final west = (270 - h) * math.pi / 180;
    final north = (0 - h) * math.pi / 180;
    Offset dirOf(double a) => Offset(math.sin(a), -math.cos(a));
    c.drawLine(ctr - dirOf(north) * r * 0.62, ctr + dirOf(north) * r * 0.62, cross);
    c.drawLine(ctr - dirOf(west) * r * 0.62, ctr + dirOf(west) * r * 0.62, cross);
    // буквы С В Ю З рядом с центром (повёрнуты по курсу, читаются прямо)
    const names = {0: 'С', 90: 'В', 180: 'Ю', 270: 'З'};
    names.forEach((d, n) {
      final a = (d - h) * math.pi / 180;
      final p = ctr + dirOf(a) * r * 0.52;
      final tp = TextPainter(
        text: TextSpan(
            text: n,
            style: TextStyle(
                color: Colors.white,
                fontSize: r * 0.26,
                fontWeight: FontWeight.w700)),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(c, p - Offset(tp.width / 2, tp.height / 2));
    });
    // красный треугольник севера на кольце
    final nd = dirOf(north);
    final perp = Offset(-nd.dy, nd.dx);
    final base = ctr + nd * (r * 0.99);
    c.drawPath(
        Path()
          ..moveTo(base.dx, base.dy)
          ..lineTo((base - nd * r * 0.15 + perp * r * 0.07).dx, (base - nd * r * 0.15 + perp * r * 0.07).dy)
          ..lineTo((base - nd * r * 0.15 - perp * r * 0.07).dx, (base - nd * r * 0.15 - perp * r * 0.07).dy)
          ..close(),
        Paint()..color = accent);
    // неподвижная метка направления движения сверху
    c.drawPath(
        Path()
          ..moveTo(ctr.dx, ctr.dy - r - 2)
          ..lineTo(ctr.dx - r * 0.05, ctr.dy - r + r * 0.07)
          ..lineTo(ctr.dx + r * 0.05, ctr.dy - r + r * 0.07)
          ..close(),
        Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(_MinimalCompassPainter o) => o.h != h || o.accent != accent;
}

Widget _minimalCompassBody(DesignData d, double labelSize) {
  return Column(children: [
    Expanded(
      child: LayoutBuilder(
        builder: (context, b) {
          final sz = math.min(b.maxWidth, b.maxHeight);
          return Center(
            child: SizedBox(
              width: sz,
              height: sz,
              child: CustomPaint(painter: _MinimalCompassPainter(d.heading ?? 0)),
            ),
          );
        },
      ),
    ),
    const SizedBox(height: 4),
    Text(headingText(d.heading),
        style: TextStyle(color: Colors.white, fontSize: labelSize, fontWeight: FontWeight.w600)),
  ]);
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
    return Center(child: Icon(Icons.verified_user, color: clear, size: 56));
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

/// Уведомление о камере: когда чисто — точка и подпись без рамки,
/// когда камера рядом — узкая плашка с крупной дистанцией.
class CameraStrip extends StatelessWidget {
  const CameraStrip({super.key, required this.d, this.outline = false});
  final DesignData d;
  final bool outline;

  @override
  Widget build(BuildContext context) {
    if (d.camLabel == null) {
      // впереди чисто: только зелёный щит с галочкой, без подписи
      return Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Tooltip(
            message: 'Впереди чисто',
            child: Icon(outline ? Icons.gpp_good_outlined : Icons.verified_user, color: const Color(0xFF39FF7A), size: 48),
          ),
        ),
      );
    }
    final col = d.camColor;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
      decoration: BoxDecoration(
        color: col.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(40),
        border: Border.all(color: col, width: 1.5),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(d.camPolice ? Icons.local_police : Icons.camera_alt, color: col, size: 28),
          const SizedBox(width: 12),
          Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(d.camLabel!,
                style: TextStyle(color: col.withValues(alpha: 0.85), fontSize: 14)),
            Text('${d.camDist} м',
                style: const TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.w700, height: 1)),
          ]),
          if (d.camMax != null) ...[
            const SizedBox(width: 14),
            limitSign(d.camMax, 44),
          ],
        ]),
      ),
    );
  }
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
        ? CameraStrip(d: d)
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
        ? CameraStrip(d: d)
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

// ---------------------------------------------------------------------------
// 7 · Радар: крупный радар с дугами и сектором по ходу, как в антирадарах.
// ---------------------------------------------------------------------------


// ---------------------------------------------------------------------------
// Стеклянный альбомный вид «Радара»: карточки со светящейся каймой на сумеречном фоне.
// ---------------------------------------------------------------------------

Widget glassCard(Widget child,
        {EdgeInsets pad = const EdgeInsets.all(14), double radius = 34, Color glow = const Color(0xFF6C7BFF)}) =>
    Container(
      padding: pad,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            const Color(0xFF8FA6FF).withValues(alpha: 0.20),
            const Color(0xFF1B2A6B).withValues(alpha: 0.38),
            const Color(0xFF8A4DFF).withValues(alpha: 0.18),
          ],
        ),
        border: Border.all(color: const Color(0xFF9CB4FF).withValues(alpha: 0.55), width: 1.4),
        boxShadow: [BoxShadow(color: glow.withValues(alpha: 0.28), blurRadius: 18, spreadRadius: 0.5)],
      ),
      child: child,
    );

class _SpeedArcPainter extends CustomPainter {
  _SpeedArcPainter(this.frac, this.over);
  final double frac;
  final bool over;

  @override
  void paint(Canvas c, Size s) {
    final r = math.min(s.width, s.height) / 2 - 10;
    if (r <= 20) return;
    final rect = Rect.fromCircle(center: s.center(Offset.zero), radius: r);
    const start = 130 * math.pi / 180, sweep = 280 * math.pi / 180;
    final w = math.max(6.0, r * 0.07);
    c.drawArc(rect, start, sweep, false,
        Paint()..color = Colors.white12..style = PaintingStyle.stroke..strokeWidth = w..strokeCap = StrokeCap.round);
    final f = frac.clamp(0.03, 1.0);
    final cols = over
        ? [const Color(0xFFFF8A80), const Color(0xFFFF1744)]
        : [const Color(0xFF38D9FF), const Color(0xFF8A7CFF)];
    c.drawArc(
        rect,
        start,
        sweep * f,
        false,
        Paint()
          ..shader = SweepGradient(
            startAngle: start,
            endAngle: start + sweep,
            colors: cols,
            transform: const GradientRotation(0),
          ).createShader(rect)
          ..style = PaintingStyle.stroke
          ..strokeWidth = w
          ..strokeCap = StrokeCap.round);
  }

  @override
  bool shouldRepaint(_SpeedArcPainter o) => o.frac != frac || o.over != over;
}

class RadarBlip {
  const RadarBlip(this.rel, this.dist, this.color, this.target,
      {this.fuel = false, this.label, this.price, this.tier, this.best = false, this.ref, this.id});
  final double rel; // угол относительно курса, градусы
  final double dist; // метры
  final Color color;
  final bool target;
  final bool fuel; // заправка, а не камера
  final String? label; // для заправки: марка и цена
  final double? price; // цена E10, €
  final int? tier; // 1 — дёшево, 2 — средне, 3 — дорого
  final bool best; // самая дешёвая на радаре
  final Object? ref; // заправка (Station) — для навигации
  final String? id; // камера в базе — чтобы маркер был один и тот же

  /// Цвет цены по уровню.
  static Color tierColor(int? t) => switch (t) {
        1 => const Color(0xFF39E56F),
        2 => const Color(0xFFFFC400),
        3 => const Color(0xFFFF5252),
        _ => const Color(0xFFB0BEC5),
      };

  /// «1,90 €» или null.
  String? get priceText => price == null ? null : '${price!.toStringAsFixed(2).replaceAll('.', ',')} €';

  static const fuelColor = Color(0xFF2E9BFF);
}

class RadarStats {
  const RadarStats({
    required this.avg,
    required this.path,
    required this.dangers,
    required this.time,
    this.trip,
  });
  final String? trip; // длительность поездки, если задана
  final String avg;
  final String path;
  final String dangers;
  final String time;
}

class _RadarPainter extends CustomPainter {
  _RadarPainter(this.blips, this.range, this.heading, this.col, {this.bottomPad = 34, this.mode = 0});
  final List<RadarBlip> blips;
  final double range;
  final double? heading;
  final Color col;
  final double bottomPad;
  final int mode; // 0 обычный, 1 стекло, 2 контур, 3 неон

  void _label(Canvas c, String t, Offset at, double size, Color color) {
    final tp = TextPainter(
      text: TextSpan(
          text: t, style: TextStyle(color: color, fontSize: size, fontWeight: FontWeight.w600)),
      textDirection: TextDirection.ltr,
    )..layout();
    final r = Rect.fromCenter(
        center: at, width: tp.width + 12, height: tp.height + 2);
    c.drawRect(r, Paint()..color = Colors.black);
    tp.paint(c, at - Offset(tp.width / 2, tp.height / 2));
  }

  @override
  void paint(Canvas c, Size s) {
    final cx = s.width / 2;
    final cy = s.height - bottomPad;
    final big = math.min(cy - 10, s.width / 2 - 2);
    if (big <= 20) return;
    // чем больше радар, тем крупнее подписи, метки и стрелка
    final k = (big / 110).clamp(1.0, 2.2);
    final ctr = Offset(cx, cy);
    final line = Paint()
      ..color = mode >= 2 ? Colors.white.withValues(alpha: 0.9) : Colors.white24
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    final glass = mode == 1;
    if (glass) {
      // купол и светящийся горизонт
      final dome = Rect.fromCircle(center: ctr, radius: big);
      c.drawArc(
          dome,
          math.pi,
          math.pi,
          true,
          Paint()
            ..shader = RadialGradient(colors: [
              const Color(0xFF3A6BFF).withValues(alpha: 0.05),
              const Color(0xFF3A6BFF).withValues(alpha: 0.22),
            ], stops: const [0.6, 1.0]).createShader(dome));
      c.drawArc(dome, math.pi, math.pi, false,
          Paint()..color = const Color(0xFF6C9CFF).withValues(alpha: 0.6)..style = PaintingStyle.stroke..strokeWidth = 2.5);
      final glow = Rect.fromCenter(center: Offset(cx, cy + 4), width: big * 1.7, height: big * 0.34);
      c.drawOval(
          glow,
          Paint()
            ..shader = RadialGradient(colors: [
              const Color(0xFF38D9FF).withValues(alpha: 0.55),
              Colors.transparent,
            ]).createShader(glow));
    }
    // сектор по ходу движения
    final cone = Path()
      ..moveTo(cx, cy)
      ..lineTo(cx - math.sin(14 * math.pi / 180) * big, cy - math.cos(14 * math.pi / 180) * big)
      ..arcTo(Rect.fromCircle(center: ctr, radius: big), -math.pi / 2 - 14 * math.pi / 180,
          28 * math.pi / 180, false)
      ..close();
    if (mode >= 2) {
      // линия горизонта со свечением: белая («контур») или зелёная («неон»)
      final hc = mode == 3 ? const Color(0xFF39FF7A) : Colors.white;
      final glow = Rect.fromCenter(center: Offset(cx, cy + 6), width: big * 1.7, height: big * 0.22);
      c.drawOval(glow, Paint()..shader = RadialGradient(colors: [hc.withValues(alpha: 0.5), Colors.transparent]).createShader(glow));
      c.drawLine(Offset(cx - big * 0.85, cy + 6), Offset(cx + big * 0.85, cy + 6),
          Paint()..shader = LinearGradient(colors: [Colors.transparent, hc, Colors.transparent]).createShader(Rect.fromLTWH(cx - big * 0.85, cy, big * 1.7, 12))..strokeWidth = 2.2);
    }
    c.drawPath(cone, Paint()..color = col.withValues(alpha: glass ? 0.45 : (mode >= 2 ? 0.38 : 0.10)));
    // дальности
    for (var i = 1; i <= 3; i++) {
      final rr = big * i / 3;
      c.drawArc(Rect.fromCircle(center: ctr, radius: rr), math.pi, math.pi, false, line);
      final m = (range * i / 3).round();
      _label(c, '$m м', Offset(cx, cy - rr), 15 * k, Colors.white70);
    }
    // север: красная метка «С» на внешней дуге
    final h = heading;
    if (h != null) {
      final a = -h * math.pi / 180;
      final dx = math.sin(a), dy = -math.cos(a);
      // север показываем на внешней дуге, только когда он впереди (не вылезает за радар)
      if (dy < -0.15) {
        _label(c, 'С', ctr + Offset(dx, dy) * (big - 14 * k), 16 * k, const Color(0xFFFF5A4D));
      }
    }
    // камеры
    for (final b in blips) {
      if (b.dist > range) continue;
      final a = b.rel * math.pi / 180;
      final dy = -math.cos(a);
      if (dy > 0.05) continue; // за спиной не показываем
      final rr = big * (b.dist / range);
      final p = ctr + Offset(math.sin(a), dy) * rr;
      final bc = b.fuel ? (b.tier == null ? RadarBlip.fuelColor : RadarBlip.tierColor(b.tier)) : (mode == 3 ? (b.target ? const Color(0xFF39FF7A) : Colors.white) : b.color);
      final rad = (b.target ? 13.0 : 9.0) * k;
      c.drawCircle(p, rad, Paint()..color = bc.withValues(alpha: 0.25));
      c.drawCircle(
          p,
          rad,
          Paint()
            ..color = bc
            ..style = PaintingStyle.stroke
            ..strokeWidth = (b.target ? 3 : 2) * k);
      if (b.fuel) {
        final ic = TextPainter(
            text: TextSpan(text: String.fromCharCode(Icons.local_gas_station.codePoint), style: TextStyle(fontFamily: 'MaterialIcons', fontSize: rad * 1.3, color: Colors.white)),
            textDirection: TextDirection.ltr)
          ..layout();
        ic.paint(c, p - Offset(ic.width / 2, ic.height / 2));
      } else {
        c.drawCircle(p, 3.5 * k, Paint()..color = Colors.white);
      }
    }
    // стрелка автомобиля
    c.drawPath(
        Path()
          ..moveTo(cx, cy - 22 * k)
          ..lineTo(cx - 14 * k, cy + 10 * k)
          ..lineTo(cx, cy + 2 * k)
          ..lineTo(cx + 14 * k, cy + 10 * k)
          ..close(),
        Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(_RadarPainter o) => true;
}

class RadarDesign extends StatelessWidget {
  const RadarDesign({
    super.key,
    required this.d,
    required this.landscape,
    required this.blips,
    required this.range,
    required this.stats,
    this.variant = 0,
  });
  final int variant; // 0 стекло, 1 контур, 2 неон
  final DesignData d;
  final bool landscape;
  final List<RadarBlip> blips;
  final double range;
  final RadarStats stats;

  static const _ok = Color(0xFF39FF7A);

  Widget _speed() => Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
        Expanded(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text('${d.speed.round()}',
                  style: TextStyle(
                      color: d.over ? const Color(0xFFFF5252) : Colors.white,
                      fontSize: 110,
                      fontWeight: FontWeight.w300,
                      height: 1)),
              Text(d.unit, style: const TextStyle(color: Colors.white70, fontSize: 20)),
            ]),
          ),
        ),
        const SizedBox(width: 8),
        limitSign(d.limit, 64),
      ]);

  Widget _stat(String label, String value) => Expanded(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text(label, style: const TextStyle(color: Colors.white60, fontSize: 15)),
              Text(value,
                  style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w400)),
            ]),
          ),
        ),
      );

  Widget _grid() => Column(children: [
        Expanded(child: Row(children: [_stat('Средняя скорость', stats.avg), _stat('Опасностей в базе', stats.dangers)])),
        Expanded(child: Row(children: [_stat('Путь', stats.path), _stat('Время', stats.time)])),
      ]);

  Widget _camera() => CameraStrip(d: d, outline: variant == 2);

  /// Альбомный режим: скорость и знак лимита в одном крупном блоке.
  Widget _speedBig() => LayoutBuilder(
        builder: (context, b) {
          final sign = math.min(b.maxWidth * 0.42, b.maxHeight * 0.4);
          return Column(children: [
            Expanded(
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text('${d.speed.round()}',
                        style: TextStyle(
                            color: d.over ? const Color(0xFFFF5252) : Colors.white,
                            fontSize: 190,
                            fontWeight: FontWeight.w300,
                            height: 1)),
                    Text(d.unit, style: const TextStyle(color: Colors.white70, fontSize: 24)),
                  ]),
                ),
              ),
            ),
            limitSign(d.limit, sign),
          ]);
        },
      );

  Widget _speedGlass() => glassCard(
        LayoutBuilder(builder: (context, b) {
          final sz = math.min(b.maxWidth, b.maxHeight);
          final maxV = d.unit == 'mph' ? 112.0 : 180.0;
          return Stack(alignment: Alignment.center, children: [
            Positioned.fill(
                child: CustomPaint(painter: _SpeedArcPainter(d.speed / maxV, d.over))),
            Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text('${d.speed.round()}',
                    style: TextStyle(
                        color: d.over ? const Color(0xFFFF5252) : Colors.white,
                        fontSize: sz * 0.5,
                        fontWeight: FontWeight.w600,
                        height: 1)),
              ),
              Text(d.unit, style: TextStyle(color: Colors.white, fontSize: sz * 0.1, fontWeight: FontWeight.w500)),
              SizedBox(height: sz * 0.03),
              limitSign(d.limit, sz * 0.2),
            ]),
          ]);
        }),
      );

  Widget _compassGlass() => glassCard(
        Column(children: [
          Expanded(
            child: LayoutBuilder(builder: (context, b) {
              final sz = math.min(b.maxWidth, b.maxHeight);
              return Center(
                child: SizedBox(
                    width: sz,
                    height: sz,
                    child: CustomPaint(painter: _MinimalCompassPainter(d.heading ?? 0))),
              );
            }),
          ),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.3),
              borderRadius: BorderRadius.circular(30),
              border: Border.all(color: Colors.white24),
            ),
            child: FittedBox(
              child: Text(headingText(d.heading),
                  style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w600)),
            ),
          ),
        ]),
        pad: const EdgeInsets.fromLTRB(14, 14, 14, 12),
      );

  Widget _glassStat(IconData icon, String label, String value) => Expanded(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, color: Colors.white70, size: 40),
            const SizedBox(width: 12),
            Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text(label, style: const TextStyle(color: Colors.white70, fontSize: 18)),
              Text(value, style: const TextStyle(color: Colors.white, fontSize: 40, fontWeight: FontWeight.w500, height: 1.1)),
            ]),
          ]),
        ),
      );


  Widget _rule() => Container(
        height: 1.4,
        margin: const EdgeInsets.fromLTRB(8, 0, 8, 4),
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: [Colors.white.withValues(alpha: 0.2), Colors.white, Colors.white.withValues(alpha: 0.2)]),
        ),
      );

  Widget _speedFlat() => LayoutBuilder(builder: (context, b) {
        final sz = math.min(b.maxWidth, b.maxHeight);
        return Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text('${d.speed.round()}',
                style: TextStyle(
                    color: d.over ? const Color(0xFFFF5252) : Colors.white,
                    fontSize: sz * 0.72,
                    fontWeight: FontWeight.w400,
                    height: 1)),
          ),
          Text(d.unit, style: TextStyle(color: Colors.white, fontSize: sz * 0.12, fontWeight: FontWeight.w500)),
          SizedBox(height: sz * 0.04),
          if (d.limit != null)
            limitSign(d.limit, sz * 0.22)
          else
            Container(
              width: sz * 0.2,
              height: 4,
              decoration: BoxDecoration(
                color: variant == 2 ? const Color(0xFF39FF7A) : Colors.white70,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
        ]);
      });

  Widget _compassFlat() => Column(children: [
        Expanded(
          child: LayoutBuilder(builder: (context, b) {
            final sz = math.min(b.maxWidth, b.maxHeight);
            return Center(
              child: SizedBox(
                  width: sz,
                  height: sz,
                  child: CustomPaint(
                      painter: _MinimalCompassPainter(d.heading ?? 0,
                          accent: variant == 2 ? const Color(0xFF39FF7A) : const Color(0xFFFF4A4A)))),
            );
          }),
        ),
        const SizedBox(height: 4),
        Text(headingText(d.heading),
            style: const TextStyle(color: Colors.white, fontSize: 34, fontWeight: FontWeight.w500)),
      ]);

  Widget _bottomFlat() {
    final div = Container(width: 1.2, margin: const EdgeInsets.symmetric(vertical: 10), color: Colors.white54);
    return Row(children: [
      _glassStat(Icons.speed, 'Средняя скорость', stats.avg),
      div,
      _glassStat(Icons.route, 'Путь', stats.path),
      div,
      _glassStat(Icons.timer_outlined, 'Время', stats.time),
      div,
      SizedBox(width: 150, child: _camera()),
    ]);
  }

  Widget _bottomGlass() {
    final div = Container(width: 1.2, margin: const EdgeInsets.symmetric(vertical: 6), color: Colors.white24);
    return glassCard(
      Row(children: [
        _glassStat(Icons.speed, 'Средняя скорость', stats.avg),
        div,
        _glassStat(Icons.route, 'Путь', stats.path),
        div,
        _glassStat(Icons.timer_outlined, 'Время', stats.time),
        div,
        SizedBox(width: 150, child: _camera()),
      ]),
      pad: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
      radius: 40,
    );
  }

  Widget _compassBig() => _minimalCompassBody(d, 28);

  Widget _statBig(String label, String value) => Flexible(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(crossAxisAlignment: CrossAxisAlignment.center, mainAxisSize: MainAxisSize.min, children: [
            Text(label, style: const TextStyle(color: Colors.white60, fontSize: 15)),
            Text(value,
                style: const TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.w400)),
          ]),
        ),
      );

  Widget _radar({bool wide = false, bool showHeading = true, int mode = 0}) => LayoutBuilder(
        builder: (context, b) => Stack(children: [
          Positioned.fill(
            child: CustomPaint(
                painter: _RadarPainter(blips, range, d.heading,
                    d.over ? const Color(0xFFFF5252) : _ok,
                    bottomPad: wide ? 16 : 34, mode: mode)),
          ),
          // в альбомном режиме курс — в углу, чтобы радар был на всю высоту
          if (showHeading)
          Positioned(
            left: wide ? 4 : 0,
            right: wide ? null : 0,
            bottom: 0,
            child: wide
                ? Text(headingText(d.heading),
                    style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w700))
                : Center(
                    child: Text(headingText(d.heading),
                        style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w700)),
                  ),
          ),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    if (landscape) {
      Widget band(Widget w) => variant == 1
          ? Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(40),
                border: Border.all(color: Colors.white.withValues(alpha: 0.85), width: 1.2),
              ),
              child: w)
          : w;
      return Column(children: [
        Expanded(
          child: band(Row(children: [
            Expanded(flex: 10, child: variant == 0 ? _speedGlass() : _speedFlat()),
            const SizedBox(width: 12),
            Expanded(flex: 12, child: _radar(wide: true, showHeading: false, mode: variant == 0 ? 1 : variant + 1)),
            const SizedBox(width: 12),
            Expanded(flex: 10, child: variant == 0 ? _compassGlass() : _compassFlat()),
          ])),
        ),
        const SizedBox(height: 10),
        if (variant != 0) _rule(),
        SizedBox(height: 92, child: variant == 0 ? _bottomGlass() : _bottomFlat()),
      ]);
    }
    return Column(children: [
      SizedBox(height: 100, child: _speed()),
      Expanded(flex: 6, child: _radar()),
      const SizedBox(height: 8),
      SizedBox(height: 56, child: _camera()),
      const SizedBox(height: 8),
      Expanded(flex: 2, child: _grid()),
    ]);
  }
}
