import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../designs.dart';
import '../fuel_api.dart';
import '../fuel_nav.dart';

/// CAMERA ALERT MARKERS — маркеры камер впереди в стиле Nordic Dark.
/// Один маркер на камеру; цвет меняется по дистанции: ≤1500 м голубой, ≤1000 м янтарный, ≤500 м красный.
/// После проезда камера плавно исчезает. Не больше трёх маркеров одновременно.
class CameraAlertOverlay extends StatefulWidget {
  const CameraAlertOverlay({super.key, required this.blips, this.lost = false, this.instant = false, this.portrait = false});
  final bool portrait; // узкая вертикальная зона дороги
  final List<RadarBlip> blips; // реальные камеры (заправки отбрасываются)
  final bool lost;
  final bool instant; // без анимации появления (снимки прототипа)

  static const blue = Color(0xFF42C8E8);
  static const amber = Color(0xFFF2B84B);
  static const red = Color(0xFFFF4B55);
  static const maxDist = 1500.0;

  static Color colorFor(double d) => d <= 500 ? red : (d <= 1000 ? amber : blue);

  @override
  State<CameraAlertOverlay> createState() => _CameraAlertOverlayState();
}

class _Gone {
  _Gone(this.blip, this.x, this.y);
  final RadarBlip blip;
  final double x, y;
}

class _CameraAlertOverlayState extends State<CameraAlertOverlay> {
  final Map<String, (double, double)> _last = {}; // последние места маркеров (доли экрана)
  final Map<String, _Gone> _gone = {}; // проехали — гаснут 400 мс

  static String _key(RadarBlip b) {
    final st = b.ref;
    if (b.fuel) return 'f_${st is Station ? st.id : '${b.rel.round()}_${(b.dist / 50).round()}'}';
    return b.id ?? '${b.rel.round()}_${(b.dist / 50).round()}';
  }

  List<RadarBlip> _ahead() {
    if (widget.lost) return const [];
    List<RadarBlip> pick(bool fuel, int n) {
      final l = widget.blips
          .where((b) => b.fuel == fuel && b.dist <= CameraAlertOverlay.maxDist && math.cos(b.rel * math.pi / 180) > 0.17) // только впереди, ±80°
          .toList()
        ..sort((a, b) => a.dist.compareTo(b.dist));
      final seen = <String>{};
      return [for (final b in l) if (seen.add(_key(b))) b].take(n).toList();
    }

    // камеры первыми — они важнее и раздвигают заправки, а не наоборот
    return [...pick(false, 3), ...pick(true, 2)];
  }

  @override
  void didUpdateWidget(CameraAlertOverlay old) {
    super.didUpdateWidget(old);
    final now = {for (final b in _ahead()) _key(b)};
    for (final b in old.blips) {
      final k = _key(b);
      if (!now.contains(k) && _last.containsKey(k) && !_gone.containsKey(k)) {
        final p = _last[k]!;
        _gone[k] = _Gone(b, p.$1, p.$2);
        Timer(const Duration(milliseconds: 450), () {
          if (mounted) setState(() => _gone.remove(k));
        });
      }
    }
  }

  double _base(double W, double H) => widget.portrait ? math.min(H * 0.085, W * 0.12) : H * 0.095;

  /// Место в перспективе дороги: дальние выше и ближе к центру, ближние ниже и в сторону.
  static (double, double) _place(RadarBlip b) {
    final f = (b.dist / CameraAlertOverlay.maxDist).clamp(0.0, 1.0); // 1 — далеко
    final s = math.sin(b.rel.clamp(-80.0, 80.0) * math.pi / 180);
    final x = 0.5 + s * (0.52 - 0.26 * f);
    final y = 0.66 - 0.11 * f; // кончик указателя
    return (x, y);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final W = c.maxWidth, H = c.maxHeight;
      final list = _ahead();
      final placed = <(double, double)>[];
      final children = <Widget>[];
      final base = _base(W, H);
      final sepX = base * 2.35 / W, sepY = base * 2.3 / H; // маркеры не налезают друг на друга
      final maxX = widget.portrait ? 0.86 : 0.82;
      for (final b in list) {
        var (x, y) = _place(b);
        for (final o in placed) {
          if ((o.$1 - x).abs() < sepX && (o.$2 - y).abs() < sepY) x = o.$1 + (x >= o.$1 ? sepX : -sepX);
        }
        x = x.clamp(1 - maxX, maxX);
        // не влез по ширине — поднимаем выше по дороге
        for (final o in placed) {
          if ((o.$1 - x).abs() < sepX && (o.$2 - y).abs() < sepY) y = o.$2 - sepY;
        }
        placed.add((x, y));
        final k = _key(b);
        _last[k] = (x, y);
        children.add(_positioned(k, b, x, y, W, H, visible: true));
      }
      for (final g in _gone.entries) {
        if (list.any((b) => _key(b) == g.key)) continue;
        children.add(_positioned(g.key, g.value.blip, g.value.x, g.value.y, W, H, visible: false));
      }
      return Stack(clipBehavior: Clip.none, children: children);
    });
  }

  Widget _positioned(String k, RadarBlip b, double x, double y, double W, double H, {required bool visible}) {
    final f = (b.dist / CameraAlertOverlay.maxDist).clamp(0.0, 1.0);
    final scale = 1.0 + 0.10 * (1 - f); // ближе — до +10%
    final base = _base(W, H); // диаметр круга
    final w = base * (b.fuel ? 3.2 : 2.2), h = base * 2.15;
    return AnimatedPositioned(
      key: ValueKey('cam_$k'),
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOut,
      left: W * x - w / 2,
      top: H * y - h,
      width: w,
      height: h,
      child: _Fade(
        visible: visible,
        instant: widget.instant,
        child: AnimatedScale(
          scale: scale,
          alignment: Alignment.bottomCenter,
          duration: const Duration(milliseconds: 300),
          child: b.fuel
              ? GestureDetector(onTap: visible ? () => _go(b) : null, child: FuelAlertMarker(blip: b, size: base))
              : IgnorePointer(
                  child: TweenAnimationBuilder<Color?>(
                    tween: ColorTween(end: CameraAlertOverlay.colorFor(b.dist)),
                    duration: const Duration(milliseconds: 300),
                    builder: (context, col, _) => CameraAlertMarker(color: col ?? CameraAlertOverlay.blue, dist: b.dist, size: base),
                  ),
                ),
        ),
      ),
    );
  }
}

extension on _CameraAlertOverlayState {
  /// Нажатие на заправку — навигация в выбранном во вкладке «Бензин» навигаторе.
  Future<void> _go(RadarBlip b) async {
    final st = b.ref;
    if (st is! Station) return;
    var pref = 'ask';
    try {
      pref = (await SharedPreferences.getInstance()).getString('fuel_nav') ?? 'ask';
    } catch (_) {}
    if (mounted) Nav.byPref(context, st, pref);
  }
}

/// Появление 250 мс, исчезновение 400 мс.
class _Fade extends StatefulWidget {
  const _Fade({required this.visible, required this.child, this.instant = false});
  final bool visible, instant;
  final Widget child;
  @override
  State<_Fade> createState() => _FadeState();
}

class _FadeState extends State<_Fade> {
  double _o = 0;
  @override
  void initState() {
    super.initState();
    if (widget.instant) _o = widget.visible ? 1 : 0;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _o = widget.visible ? 1 : 0);
    });
  }

  @override
  void didUpdateWidget(_Fade old) {
    super.didUpdateWidget(old);
    _o = widget.visible ? 1 : 0;
  }

  @override
  Widget build(BuildContext context) => AnimatedOpacity(
        opacity: _o,
        duration: Duration(milliseconds: widget.visible ? 250 : 400),
        child: widget.child,
      );
}

/// Маркер: камера в тонком круге, крупное расстояние, указатель вниз на дорогу.
class CameraAlertMarker extends StatelessWidget {
  const CameraAlertMarker({super.key, required this.color, required this.dist, required this.size});
  final Color color;
  final double dist, size;

  static String distText(double d) =>
      d >= 1000 ? '${(d / 1000).toStringAsFixed(1).replaceAll('.', ',')} км' : '${(d / 10).round() * 10} м';

  @override
  Widget build(BuildContext context) {
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: const Color(0xFF07111C).withValues(alpha: 0.72),
          border: Border.all(color: color, width: 2),
        ),
        child: Icon(Icons.photo_camera_outlined, color: color, size: size * 0.48),
      ),
      SizedBox(height: size * 0.12),
      Text(
        distText(dist),
        style: TextStyle(
          fontFamily: 'Roboto',
          color: const Color(0xFFF4F7FA),
          fontSize: size * 0.42,
          fontWeight: FontWeight.w600,
          height: 1.0,
          shadows: [Shadow(color: Colors.black.withValues(alpha: 0.85), blurRadius: 6)],
        ),
      ),
      SizedBox(height: size * 0.1),
      CustomPaint(size: Size(size * 0.3, size * 0.2), painter: _Pointer(color)),
    ]);
  }
}

class _Pointer extends CustomPainter {
  _Pointer(this.c);
  final Color c;
  @override
  void paint(Canvas canvas, Size s) {
    final p = Path()
      ..moveTo(0, 0)
      ..lineTo(s.width, 0)
      ..lineTo(s.width / 2, s.height)
      ..close();
    canvas.drawPath(p, Paint()..color = c);
  }

  @override
  bool shouldRepaint(_Pointer o) => o.c != c;
}

/// Заправка: квадратный маркер с колонкой, расстояние и цена цветом уровня; лучшая — со звездой.
class FuelAlertMarker extends StatelessWidget {
  const FuelAlertMarker({super.key, required this.blip, required this.size});
  final RadarBlip blip;
  final double size;

  static const frame = Color(0xFFDDE6EE);

  @override
  Widget build(BuildContext context) {
    final s = size * 0.9;
    final pt = blip.priceText;
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Stack(clipBehavior: Clip.none, alignment: Alignment.topCenter, children: [
        Container(
          width: s,
          height: s,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(s * 0.16),
            color: const Color(0xFF07111C).withValues(alpha: 0.72),
            border: Border.all(color: frame, width: 2),
          ),
          child: Icon(Icons.local_gas_station_outlined, color: frame, size: s * 0.52),
        ),
        if (blip.best) Positioned(top: -s * 0.42, child: Icon(Icons.star, color: const Color(0xFFF2B84B), size: s * 0.38)),
      ]),
      SizedBox(height: size * 0.12),
      Text.rich(
        TextSpan(text: CameraAlertMarker.distText(blip.dist), children: [
          if (pt != null) TextSpan(text: '  $pt', style: TextStyle(color: RadarBlip.tierColor(blip.tier))),
        ]),
        maxLines: 1,
        softWrap: false,
        style: TextStyle(
          fontFamily: 'Roboto',
          color: const Color(0xFFF4F7FA),
          fontSize: size * 0.34,
          fontWeight: FontWeight.w600,
          height: 1.0,
          shadows: [Shadow(color: Colors.black.withValues(alpha: 0.85), blurRadius: 6)],
        ),
      ),
      SizedBox(height: size * 0.1),
      CustomPaint(size: Size(size * 0.3, size * 0.2), painter: _Pointer(frame)),
    ]);
  }
}
