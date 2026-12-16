import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Названия тем экрана скорости (0 — классика, остальное рисуется здесь).
const kSkinNames = {
  0: 'Классика',
  1: 'HUD: кольцо',
  2: 'Неоновая шкала',
  3: 'Тёмный минимализм',
  4: 'Светлая карточка',
  5: 'Дед Мороз (минимализм)',
  6: 'Олень (минимализм)',
  7: 'Компас-кольцо',
  8: 'Лента курса',
  9: 'Приборная панель',
};

const _red = Color(0xFFFF5252);

Widget _limitSign(int lim, double d) => Container(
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
              color: Colors.black,
              fontSize: d * 0.4,
              fontWeight: FontWeight.w800)),
    );

/// Экран скорости в одной из тем 1–4.
class SkinView extends StatelessWidget {
  final int skin;
  final double speed;
  final int? limit;
  final bool over;
  final String unit;
  final double maxV;
  final double? heading; // курс, градусы (компас или GPS)

  const SkinView({
    super.key,
    required this.skin,
    required this.speed,
    required this.limit,
    required this.over,
    required this.unit,
    required this.maxV,
    this.heading,
  });

  double get _frac => (speed / maxV).clamp(0.0, 1.0);
  double? get _limFrac =>
      limit == null ? null : (limit! / maxV).clamp(0.0, 1.0);

  @override
  Widget build(BuildContext context) => switch (skin) {
        1 => _ring(),
        2 => _neon(),
        3 => _minimal(),
        5 => _minimal(runner: 1),
        6 => _minimal(runner: 2),
        7 => _compassRing(),
        8 => _tape(),
        9 => _gauge(),
        _ => _card(),
      };

  static const _dirs = ['С', 'СВ', 'В', 'ЮВ', 'Ю', 'ЮЗ', 'З', 'СЗ'];
  String get _hLabel {
    final h = heading;
    if (h == null) return '—';
    final d = _dirs[((h % 360) / 45).round() % 8];
    return '$d · ${h.round() % 360}°';
  }

  // 7. Компас-кольцо: вокруг скорости вращается кольцо с сторонами света
  Widget _compassRing() {
    final col = over ? _red : const Color(0xFF4CD964);
    return Center(
      child: AspectRatio(
        aspectRatio: 1,
        child: Stack(alignment: Alignment.center, children: [
          Positioned.fill(
              child: CustomPaint(painter: _CompassRingPainter(heading ?? 0, col))),
          Column(mainAxisSize: MainAxisSize.min, children: [
            Text('${speed.round()}',
                style: TextStyle(
                    color: over ? _red : Colors.white,
                    fontSize: 96,
                    fontWeight: FontWeight.w800,
                    height: 1)),
            Text(unit,
                style: const TextStyle(color: Colors.white60, fontSize: 18)),
            const SizedBox(height: 6),
            Text(_hLabel,
                style: TextStyle(
                    color: col, fontSize: 20, fontWeight: FontWeight.w700)),
          ]),
          if (limit != null)
            Positioned(right: 4, bottom: 4, child: _limitSign(limit!, 52)),
        ]),
      ),
    );
  }

  // 8. Лента курса: горизонтальная шкала сверху, скорость крупно
  Widget _tape() {
    final col = over ? _red : const Color(0xFFFFB300);
    return Column(mainAxisAlignment: MainAxisAlignment.center, children: [
      SizedBox(
        height: 64,
        width: double.infinity,
        child: CustomPaint(painter: _TapePainter(heading, col)),
      ),
      const SizedBox(height: 24),
      Text('${speed.round()}',
          style: TextStyle(
              color: over ? _red : Colors.white,
              fontSize: 150,
              fontWeight: FontWeight.w800,
              height: 1)),
      Text(unit, style: const TextStyle(color: Colors.white60, fontSize: 20)),
      const SizedBox(height: 14),
      Text(_hLabel,
          style: TextStyle(color: col, fontSize: 22, fontWeight: FontWeight.w700)),
      if (limit != null) ...[
        const SizedBox(height: 14),
        _limitSign(limit!, 64),
      ],
    ]);
  }

  // 9. Приборная панель: стрелочный спидометр и компас
  Widget _gauge() {
    final col = over ? _red : Colors.white;
    return Center(
      child: AspectRatio(
        aspectRatio: 1,
        child: Stack(alignment: Alignment.center, children: [
          Positioned.fill(
              child: CustomPaint(
                  painter: _GaugePainter(_frac, _limFrac, over, maxV))),
          Align(
            alignment: const Alignment(0, 0.62),
            child: Text('${speed.round()}',
                style: TextStyle(
                    color: col,
                    fontSize: 54,
                    fontWeight: FontWeight.w800,
                    height: 1)),
          ),
          Align(
            alignment: const Alignment(0, 0.92),
            child: Text(unit,
                style: const TextStyle(color: Colors.white54, fontSize: 14)),
          ),
          Align(
            alignment: const Alignment(0, -0.45),
            child: Container(
              width: 74,
              height: 74,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white38),
              ),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(
                    heading == null
                        ? '—'
                        : _dirs[((heading! % 360) / 45).round() % 8],
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 22,
                        fontWeight: FontWeight.w800)),
                Text(heading == null ? '' : '${heading!.round() % 360}°',
                    style: const TextStyle(color: Colors.white60, fontSize: 13)),
              ]),
            ),
          ),
          if (limit != null)
            Positioned(right: 0, bottom: 0, child: _limitSign(limit!, 48)),
        ]),
      ),
    );
  }

  // 1. HUD: кольцо
  Widget _ring() {
    final col = over ? _red : const Color(0xFF22D3EE);
    return Center(
      child: AspectRatio(
        aspectRatio: 1,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Positioned.fill(
              child: CustomPaint(
                  painter: _RingPainter(_frac, _limFrac, col)),
            ),
            FractionallySizedBox(
              widthFactor: 0.62,
              heightFactor: 0.62,
              child: FittedBox(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(speed.round().toString(),
                        style: TextStyle(
                            fontSize: 200,
                            height: 1.0,
                            fontWeight: FontWeight.w600,
                            color: over ? _red : const Color(0xFFE0FAFF),
                            fontFeatures: const [
                              FontFeature.tabularFigures()
                            ])),
                    Text(unit,
                        style: TextStyle(fontSize: 44, color: col)),
                  ],
                ),
              ),
            ),
            if (limit != null)
              Positioned(
                bottom: 4,
                child: Text('ЛИМИТ $limit',
                    style: const TextStyle(
                        fontSize: 16,
                        letterSpacing: 2,
                        color: Color(0xFF7DD3FC))),
              ),
          ],
        ),
      ),
    );
  }

  // 2. Неоновая шкала
  Widget _neon() {
    const n = 24;
    final lit = (_frac * n).round();
    final lf = _limFrac;
    Color segColor(int i) {
      final f = (i + 1) / n;
      if (i >= lit) return const Color(0xFF1F1B3A);
      if (f > 0.75) return const Color(0xFFEF4444);
      if (f > 0.5) return const Color(0xFFF59E0B);
      return const Color(0xFF22C55E);
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Expanded(
            child: FittedBox(
              child: Text(speed.round().toString(),
                  style: TextStyle(
                      fontSize: 220,
                      height: 1.0,
                      fontWeight: FontWeight.w600,
                      color: over ? _red : const Color(0xFFF5F3FF),
                      fontFeatures: const [FontFeature.tabularFigures()])),
            ),
          ),
          SizedBox(
            height: 46,
            child: LayoutBuilder(
              builder: (context, cs) => Stack(
                children: [
                  Row(
                    children: [
                      for (var i = 0; i < n; i++)
                        Expanded(
                          child: Container(
                            margin: const EdgeInsets.symmetric(horizontal: 1.5),
                            color: segColor(i),
                          ),
                        ),
                    ],
                  ),
                  if (lf != null)
                    Positioned(
                      left: (cs.maxWidth * lf - 1).clamp(0.0, cs.maxWidth),
                      top: -4,
                      bottom: -4,
                      child: Container(
                          width: 3, color: const Color(0xFFF0ABFC)),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(limit == null ? '' : 'ЛИМИТ $limit',
                  style: const TextStyle(
                      fontSize: 16,
                      letterSpacing: 2,
                      color: Color(0xFFF0ABFC))),
              Text(unit,
                  style: const TextStyle(
                      fontSize: 16, color: Color(0xFFA78BFA))),
            ],
          ),
        ],
      ),
    );
  }

  // 3. Тёмный минимализм
  Widget _minimal({int runner = 0}) {
    final santa = runner != 0;
    final rw = runner == 2 ? 50.0 : 40.0; // ширина рисунка бегуна
    final lf = _limFrac;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(unit,
                  style:
                      const TextStyle(fontSize: 18, color: Colors.white54)),
              Text(limit == null ? '' : '$limit',
                  style: const TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w600,
                      color: _red)),
            ],
          ),
          Expanded(
            child: FittedBox(
              alignment: Alignment.centerLeft,
              child: Text(speed.round().toString(),
                  style: TextStyle(
                      fontSize: 300,
                      height: 1.0,
                      fontWeight: FontWeight.w200,
                      color: over ? _red : Colors.white,
                      fontFeatures: const [FontFeature.tabularFigures()])),
            ),
          ),
          const SizedBox(height: 8),
          LayoutBuilder(
            builder: (context, cs) {
              const sc = 2.6; // размер Деда Мороза относительно базового рисунка 40×44
              final h = santa ? 44 * sc + 12 : 14.0;
              final y = h - 9; // линия шкалы у нижнего края
              return SizedBox(
                height: h,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned(
                        left: 0,
                        right: 0,
                        top: y,
                        child: Container(
                            height: 3, color: const Color(0xFF2A2A2A))),
                    Positioned(
                        left: 0,
                        top: y,
                        child: Container(
                            height: 3,
                            width: cs.maxWidth * _frac,
                            color: over ? _red : Colors.white)),
                    if (lf != null)
                      Positioned(
                          left: (cs.maxWidth * lf - 1).clamp(0.0, cs.maxWidth),
                          top: y - 5,
                          child: Container(width: 2, height: 14, color: _red)),
                    if (santa)
                      Positioned(
                        left: (cs.maxWidth * _frac - rw / 2 * sc)
                            .clamp(0.0, cs.maxWidth - rw * sc),
                        top: y - 42 * sc + 2,
                        child: _Santa(running: speed > 1, deer: runner == 2),
                      ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 4),
          const Text('лимит',
              textAlign: TextAlign.right,
              style: TextStyle(fontSize: 14, color: Colors.white38)),
        ],
      ),
    );
  }

  // 4. Светлая карточка
  Widget _card() {
    final bar = over ? const Color(0xFFD32F2F) : const Color(0xFF2E7D32);
    return Container(
      margin: const EdgeInsets.all(4),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFF3F1EC),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        children: [
          Expanded(
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: FittedBox(
                          alignment: Alignment.centerLeft,
                          child: Text(speed.round().toString(),
                              style: TextStyle(
                                  fontSize: 260,
                                  height: 1.0,
                                  fontWeight: FontWeight.w600,
                                  color: over
                                      ? const Color(0xFFD32F2F)
                                      : const Color(0xFF171717),
                                  fontFeatures: const [
                                    FontFeature.tabularFigures()
                                  ])),
                        ),
                      ),
                      Text(unit,
                          style: const TextStyle(
                              fontSize: 18, color: Color(0xFF6B6B6B))),
                    ],
                  ),
                ),
                if (limit != null) _limitSign(limit!, 84),
              ],
            ),
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: _frac,
              minHeight: 14,
              backgroundColor: const Color(0xFFE0DCD1),
              valueColor: AlwaysStoppedAnimation(bar),
            ),
          ),
        ],
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  final double frac;
  final double? limFrac;
  final Color color;

  _RingPainter(this.frac, this.limFrac, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.shortestSide / 2 - 14;
    final center = size.center(Offset.zero);
    final rect = Rect.fromCircle(center: center, radius: r);
    const start = 3 * math.pi / 4;
    const sweep = 3 * math.pi / 2;
    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 14
      ..color = const Color(0xFF0E3A4D);
    final prog = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 14
      ..strokeCap = StrokeCap.round
      ..color = color;
    canvas.drawArc(rect, start, sweep, false, track);
    if (frac > 0) canvas.drawArc(rect, start, sweep * frac, false, prog);
    final lf = limFrac;
    if (lf != null) {
      final a = start + sweep * lf;
      final p1 = center + Offset(math.cos(a), math.sin(a)) * (r - 14);
      final p2 = center + Offset(math.cos(a), math.sin(a)) * (r + 14);
      canvas.drawLine(
          p1,
          p2,
          Paint()
            ..color = Colors.white
            ..strokeWidth = 3);
    }
  }

  @override
  bool shouldRepaint(_RingPainter o) =>
      o.frac != frac || o.limFrac != limFrac || o.color != color;
}

/// Бегущий Дед Мороз: бежит, пока машина едет.
class _Santa extends StatefulWidget {
  final bool running;
  final bool deer;
  const _Santa({required this.running, this.deer = false});

  @override
  State<_Santa> createState() => _SantaState();
}

class _SantaState extends State<_Santa> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 420));

  @override
  void initState() {
    super.initState();
    if (widget.running) _c.repeat();
  }

  @override
  void didUpdateWidget(_Santa old) {
    super.didUpdateWidget(old);
    if (widget.running && !_c.isAnimating) {
      _c.repeat();
    } else if (!widget.running && _c.isAnimating) {
      _c.stop();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
        width: (widget.deer ? 50 : 40) * 2.6,
        height: 44 * 2.6,
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, _) => CustomPaint(
              painter: widget.deer
                  ? _DeerPainter(_c.value)
                  : _SantaPainter(_c.value)),
        ),
      );
}

class _SantaPainter extends CustomPainter {
  final double t;
  _SantaPainter(this.t);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 40);
    final ph = t * 2 * math.pi;
    final sw = math.sin(ph);
    final bob = -1.5 * (math.cos(ph * 2)).abs();
    Paint f(Color c) => Paint()..color = c;
    Paint st(Color c, double w) => Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..strokeCap = StrokeCap.round;
    const red = Color(0xFFD32F2F);
    canvas.save();
    canvas.translate(0, bob);
    // ноги
    canvas.drawLine(const Offset(17, 33), Offset(17 + 7 * sw, 42), st(const Color(0xFF1A1A1A), 4));
    canvas.drawLine(const Offset(23, 33), Offset(23 - 7 * sw, 42), st(const Color(0xFF1A1A1A), 4));
    // мешок за спиной
    canvas.drawCircle(const Offset(10, 24), 7, f(const Color(0xFF8D6E63)));
    // тело
    canvas.drawOval(const Rect.fromLTWH(11, 19, 20, 17), f(red));
    canvas.drawRect(const Rect.fromLTWH(11, 28, 20, 3), f(const Color(0xFF1A1A1A)));
    // руки
    canvas.drawLine(const Offset(22, 24), Offset(28 + 5 * sw, 29), st(red, 3));
    canvas.drawLine(const Offset(22, 24), Offset(28 - 5 * sw, 29), st(red, 3));
    // голова и борода
    canvas.drawCircle(const Offset(24, 13), 6, f(const Color(0xFFF5C9A6)));
    canvas.drawCircle(const Offset(25, 19), 6, f(Colors.white));
    canvas.drawCircle(const Offset(27, 12), 1, f(const Color(0xFF1A1A1A)));
    // колпак
    final hat = Path()
      ..moveTo(17, 10)
      ..lineTo(31, 10)
      ..lineTo(18, 0)
      ..close();
    canvas.drawPath(hat, f(red));
    canvas.drawRect(const Rect.fromLTWH(17, 9, 14, 3), f(Colors.white));
    canvas.drawCircle(const Offset(17, 1), 3, f(Colors.white));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SantaPainter o) => o.t != t;
}

/// Рождественский олень (Рудольф) в галопе, смотрит вправо. Рисунок 50×44.
class _DeerPainter extends CustomPainter {
  final double t;
  _DeerPainter(this.t);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 50);
    final ph = t * 2 * math.pi;
    final sw = math.sin(ph);
    final bob = -1.5 * (math.cos(ph * 2)).abs();
    Paint f(Color c) => Paint()..color = c;
    Paint st(Color c, double w) => Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..strokeCap = StrokeCap.round;
    const brown = Color(0xFF8D6E63);
    const dark = Color(0xFF5D4037);
    canvas.save();
    canvas.translate(0, bob);
    // ноги: передние и задние идут в противофазе
    canvas.drawLine(const Offset(16, 31), Offset(16 + 7 * sw, 42), st(dark, 3));
    canvas.drawLine(const Offset(20, 31), Offset(20 - 7 * sw, 42), st(dark, 3));
    canvas.drawLine(const Offset(32, 31), Offset(32 - 7 * sw, 42), st(dark, 3));
    canvas.drawLine(const Offset(36, 31), Offset(36 + 7 * sw, 42), st(dark, 3));
    // хвост и тело
    canvas.drawCircle(const Offset(9, 25), 3, f(Colors.white));
    canvas.drawOval(const Rect.fromLTWH(10, 20, 30, 14), f(brown));
    canvas.drawOval(const Rect.fromLTWH(15, 27, 20, 7), f(const Color(0xFFD7CCC8)));
    // упряжь и бубенчик
    canvas.drawRect(const Rect.fromLTWH(26, 20, 3, 13), f(const Color(0xFFD32F2F)));
    canvas.drawCircle(const Offset(27.5, 33), 2.2, f(const Color(0xFFFFC107)));
    // шея и голова
    canvas.drawLine(const Offset(37, 24), const Offset(42, 14), st(brown, 6));
    canvas.drawCircle(const Offset(44, 12), 5.5, f(brown));
    canvas.drawCircle(const Offset(47.5, 13.5), 3, f(const Color(0xFFD7CCC8)));
    canvas.drawCircle(const Offset(49, 13), 2.8, f(const Color(0xFFFF1744)));
    canvas.drawCircle(const Offset(45, 10), 0.9, f(const Color(0xFF1A1A1A)));
    // рога
    final a = st(const Color(0xFFE0D6CF), 1.8);
    canvas.drawLine(const Offset(42, 7), const Offset(40, 0), a);
    canvas.drawLine(const Offset(40.6, 3.5), const Offset(37.5, 2), a);
    canvas.drawLine(const Offset(44, 7), const Offset(46.5, 0), a);
    canvas.drawLine(const Offset(45.8, 3.5), const Offset(49, 2), a);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_DeerPainter o) => o.t != t;
}


void _txt(Canvas c, String t, Offset at, double size, Color col,
    {FontWeight w = FontWeight.w700}) {
  final tp = TextPainter(
    text: TextSpan(text: t, style: TextStyle(color: col, fontSize: size, fontWeight: w)),
    textDirection: TextDirection.ltr,
  )..layout();
  tp.paint(c, at - Offset(tp.width / 2, tp.height / 2));
}

const _cardinal = {0: 'С', 45: 'СВ', 90: 'В', 135: 'ЮВ', 180: 'Ю', 225: 'ЮЗ', 270: 'З', 315: 'СЗ'};

class _CompassRingPainter extends CustomPainter {
  _CompassRingPainter(this.h, this.col);
  final double h;
  final Color col;

  @override
  void paint(Canvas c, Size s) {
    final ctr = s.center(Offset.zero);
    final r = s.width / 2 - 4;
    c.drawCircle(ctr, r, Paint()..color = Colors.white12..style = PaintingStyle.stroke..strokeWidth = 1.5);
    c.save();
    c.translate(ctr.dx, ctr.dy);
    c.rotate(-h * math.pi / 180);
    final tick = Paint()..strokeWidth = 2;
    for (var d = 0; d < 360; d += 5) {
      final big = d % 45 == 0;
      final len = big ? 16.0 : (d % 15 == 0 ? 10.0 : 5.0);
      c.save();
      c.rotate(d * math.pi / 180);
      c.drawLine(Offset(0, -r), Offset(0, -r + len), tick..color = d == 0 ? _red : Colors.white54);
      if (big) {
        _txt(c, _cardinal[d]!, Offset(0, -r + 32), d % 90 == 0 ? 20 : 14,
            d == 0 ? _red : Colors.white70);
      }
      c.restore();
    }
    c.restore();
    // неподвижный указатель сверху
    final tri = Path()
      ..moveTo(ctr.dx, ctr.dy - r - 2)
      ..lineTo(ctr.dx - 9, ctr.dy - r - 18)
      ..lineTo(ctr.dx + 9, ctr.dy - r - 18)
      ..close();
    c.drawPath(tri, Paint()..color = col);
  }

  @override
  bool shouldRepaint(_CompassRingPainter o) => o.h != h || o.col != col;
}

class _TapePainter extends CustomPainter {
  _TapePainter(this.h, this.col);
  final double? h;
  final Color col;

  @override
  void paint(Canvas c, Size s) {
    final w = s.width;
    final hh = h ?? 0;
    final ppd = w / 100; // пикселей на градус: видно 100°
    c.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(0, 0, w, s.height - 10), const Radius.circular(8)),
        Paint()..color = Colors.white10);
    final tick = Paint()..strokeWidth = 2;
    final start = (hh - 55).floor() ~/ 5 * 5;
    for (var d = start; d <= hh + 55; d += 5) {
      final x = w / 2 + (d - hh) * ppd;
      if (x < 4 || x > w - 4) continue;
      final m = ((d % 360) + 360) % 360;
      final big = m % 45 == 0;
      c.drawLine(Offset(x, s.height - 10), Offset(x, s.height - (big ? 28 : (m % 15 == 0 ? 20 : 15))),
          tick..color = m == 0 ? _red : Colors.white54);
      if (big) _txt(c, _cardinal[m]!, Offset(x, 16), m % 90 == 0 ? 20 : 14, m == 0 ? _red : Colors.white);
    }
    c.drawPath(
        Path()
          ..moveTo(w / 2, s.height - 8)
          ..lineTo(w / 2 - 8, s.height + 4)
          ..lineTo(w / 2 + 8, s.height + 4)
          ..close(),
        Paint()..color = col);
  }

  @override
  bool shouldRepaint(_TapePainter o) => o.h != h || o.col != col;
}

class _GaugePainter extends CustomPainter {
  _GaugePainter(this.frac, this.limFrac, this.over, this.maxV);
  final double frac;
  final double? limFrac;
  final bool over;
  final double maxV;

  @override
  void paint(Canvas c, Size s) {
    final ctr = s.center(Offset.zero);
    final r = s.width / 2 - 14;
    const a0 = 0.75 * math.pi;
    const sw = 1.5 * math.pi;
    final rect = Rect.fromCircle(center: ctr, radius: r);
    c.drawArc(rect, a0, sw, false,
        Paint()..color = Colors.white12..style = PaintingStyle.stroke..strokeWidth = 12..strokeCap = StrokeCap.round);
    c.drawArc(rect, a0, sw * frac, false,
        Paint()..color = over ? _red : const Color(0xFF4CD964)..style = PaintingStyle.stroke..strokeWidth = 12..strokeCap = StrokeCap.round);
    final step = maxV > 160 ? 20 : 20;
    for (var v = 0; v <= maxV; v += step) {
      final a = a0 + sw * (v / maxV);
      final p1 = ctr + Offset(math.cos(a), math.sin(a)) * (r - 16);
      final p2 = ctr + Offset(math.cos(a), math.sin(a)) * (r - 24);
      c.drawLine(p1, p2, Paint()..color = Colors.white38..strokeWidth = 2);
      if (v % 40 == 0) {
        _txt(c, '$v', ctr + Offset(math.cos(a), math.sin(a)) * (r - 40), 12, Colors.white54, w: FontWeight.w500);
      }
    }
    if (limFrac != null) {
      final a = a0 + sw * limFrac!;
      c.drawLine(ctr + Offset(math.cos(a), math.sin(a)) * (r - 18),
          ctr + Offset(math.cos(a), math.sin(a)) * (r + 8),
          Paint()..color = const Color(0xFFFFB300)..strokeWidth = 4..strokeCap = StrokeCap.round);
    }
    final na = a0 + sw * frac;
    c.drawLine(ctr, ctr + Offset(math.cos(na), math.sin(na)) * (r - 20),
        Paint()..color = Colors.white..strokeWidth = 3..strokeCap = StrokeCap.round);
    c.drawCircle(ctr, 7, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(_GaugePainter o) => o.frac != frac || o.limFrac != limFrac || o.over != over;
}
