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

  const SkinView({
    super.key,
    required this.skin,
    required this.speed,
    required this.limit,
    required this.over,
    required this.unit,
    required this.maxV,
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
        _ => _card(),
      };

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
