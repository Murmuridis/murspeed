import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../battery_chip.dart';
import '../designs.dart';
import '../radar_family.dart';
import 'camera_alerts.dart';

/// Christmas Vision · Nordic Monochrome: строгий HUD поверх рождественских сцен.
/// Зоны заданы в долях экрана (ТЗ, раздел 4). Компоненты независимы от фона.
class NordicTheme {
  static const text = Color(0xFFF4F7FA);
  static const text2 = Color(0xFFAAB5C0);
  static const hud = Color(0xFF07111C);
  static const line = Color(0xFF9AAAB8);
  static const accent = Color(0xFF55D9E8);
  static const ok = Color(0xFF38D879);
  static const red = Color(0xFFFF4B55);
  static const amber = Color(0xFFF2B84B);

  static TextStyle t(double size, {Color color = text, FontWeight w = FontWeight.w500, double ls = 0}) =>
      TextStyle(fontFamily: 'Roboto', fontSize: size, color: color, fontWeight: w, letterSpacing: ls, height: 1.0);
}

/// Корневой экран: фон (сцены) + HUD.
class NordicDashboard extends StatelessWidget {
  const NordicDashboard({
    super.key,
    required this.scene,
    required this.d,
    required this.blips,
    required this.stats,
    required this.status,
    required this.speed,
    required this.heading,
    required this.camCount,
    this.demo = false,
    this.topBar,
    this.overlay,
    this.blink = false,
  });
  final bool blink; // фаза мигания тревоги
  final Widget scene;
  /// Своя верхняя строка (значки, как в прошлом дизайне); иначе — NordicTopBar.
  final Widget? topBar;
  /// Всплывающая панель поверх (настройки снега и огней).
  final Widget? overlay;
  final DesignData d;
  final List<RadarBlip> blips;
  final RadarStats stats;
  final RadarStatus status;
  final double speed, heading;
  final String camCount;
  final bool demo;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, b) {
      final W = b.maxWidth, H = b.maxHeight;
      return Stack(clipBehavior: Clip.hardEdge, children: [
        Positioned.fill(child: scene),
        // локальные мягкие затемнения под HUD, фон целиком не темним
        Positioned(left: 0, right: 0, top: 0, height: H * 0.42, child: const _Shade(top: true)),
        Positioned(left: 0, right: 0, bottom: 0, height: H * 0.22, child: const _Shade(top: false)),
        // под скоростью и компасом — едва заметное круглое затемнение, чтобы луна и огни не мешали
        Positioned(left: W * 0.5 - H * 0.36, top: H * 0.02, width: H * 0.72, height: H * 0.42, child: const _Spot()),
        Positioned(left: W * 0.89 - H * 0.2, top: H * 0.06, width: H * 0.4, height: H * 0.4, child: const _Spot()),
        Positioned(left: W * 0.03, right: W * 0.03, top: H * 0.03, height: math.max(H * 0.06, 44), child: topBar ?? NordicTopBar(status: status, camCount: camCount, demo: demo)),
        Positioned(left: W * 0.3, right: W * 0.3, top: H * 0.10, height: H * 0.26, child: NordicSpeed(speed: speed, d: d, lost: status.gpsLost)),
        Positioned(left: W * 0.84, top: H * 0.12, width: W * 0.10, height: H * 0.26, child: NordicCompass(heading: heading)),
        Positioned.fill(
            child: CameraAlertOverlay(
          blips: demo
              ? const [RadarBlip(-26, 1400, Colors.white, false, id: 'd1'), RadarBlip(8, 900, Colors.white, false, id: 'd2'), RadarBlip(30, 350, Colors.white, true, id: 'd3'), RadarBlip(-48, 650, Colors.white, false, fuel: true, price: 1.83, tier: 1, best: true)]
              : blips,
          lost: !demo && status.gpsLost,
          instant: demo,
        )),
        Positioned(left: W * 0.03, right: W * 0.03, top: H * 0.84, height: H * 0.13, child: NordicBottomBar(stats: stats, protection: status.protection, d: d, alert: NordicCamAlert.active(d, !demo && status.gpsLost), blink: blink)),
        if (overlay != null) Positioned(left: W * 0.03, top: H * 0.12, width: math.max(260.0, W * 0.25), child: overlay!),
      ]);
    });
  }
}

class _Spot extends StatelessWidget {
  const _Spot();
  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(colors: [NordicTheme.hud.withValues(alpha: 0.42), NordicTheme.hud.withValues(alpha: 0.0)]),
          ),
        ),
      );
}

class _Shade extends StatelessWidget {
  const _Shade({required this.top});
  final bool top;
  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: top ? Alignment.topCenter : Alignment.bottomCenter,
              end: top ? Alignment.bottomCenter : Alignment.topCenter,
              colors: [NordicTheme.hud.withValues(alpha: 0.55), NordicTheme.hud.withValues(alpha: 0.0)],
            ),
          ),
        ),
      );
}

/// Верхняя строка: GPS · камеры в базе … батарея · настройки.
class NordicTopBar extends StatelessWidget {
  const NordicTopBar({super.key, required this.status, required this.camCount, this.demo = false});
  final RadarStatus status;
  final String camCount;
  final bool demo;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, b) {
      final h = b.maxHeight;
      final fs = h * 0.42;
      final lost = status.gpsLost;
      final gCol = lost ? NordicTheme.red : (status.gpsOk ? NordicTheme.ok : NordicTheme.amber);
      Widget div() => Container(width: 1, height: h * 0.55, margin: EdgeInsets.symmetric(horizontal: h * 0.45), color: NordicTheme.line.withValues(alpha: 0.3));
      return Row(children: [
        GestureDetector(
          onTap: status.onSources,
          child: Row(children: [
            Container(width: h * 0.26, height: h * 0.26, decoration: BoxDecoration(shape: BoxShape.circle, color: gCol)),
            SizedBox(width: h * 0.22),
            Text(lost ? 'GPS нет' : (status.gpsOk ? 'GPS' : 'GPS поиск'), style: NordicTheme.t(fs)),
          ]),
        ),
        div(),
        Icon(Icons.photo_camera, color: NordicTheme.text, size: h * 0.5),
        SizedBox(width: h * 0.22),
        Text(camCount, style: NordicTheme.t(fs)),
        const Spacer(),
        SizedBox(height: h * 0.6, child: FittedBox(child: demo ? const _DemoBattery() : const BatteryChip(nordic: true))),
        SizedBox(width: h * 0.5),
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: status.onSettings,
          child: Padding(padding: EdgeInsets.all(h * 0.1), child: Icon(Icons.settings_outlined, color: NordicTheme.text, size: h * 0.55)),
        ),
      ]);
    });
  }
}

class _DemoBattery extends StatelessWidget {
  const _DemoBattery();
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        const NordicBatteryIcon(level: 38),
        const SizedBox(width: 8),
        Text('38%', style: NordicTheme.t(20)),
      ]);
}

/// Горизонтальная батарея: белый контур, заливка по уровню.
class NordicBatteryIcon extends StatelessWidget {
  const NordicBatteryIcon({super.key, required this.level, this.charging = false});
  final int level;
  final bool charging;
  @override
  Widget build(BuildContext context) => SizedBox(width: 40, height: 20, child: CustomPaint(painter: _BattP(level, charging)));
}

class _BattP extends CustomPainter {
  _BattP(this.l, this.ch);
  final int l;
  final bool ch;
  @override
  void paint(Canvas c, Size s) {
    final body = Rect.fromLTWH(1, 1, s.width - 6, s.height - 2);
    c.drawRRect(RRect.fromRectAndRadius(body, const Radius.circular(4)), Paint()..style = PaintingStyle.stroke..strokeWidth = 1.8..color = NordicTheme.text);
    c.drawRect(Rect.fromLTWH(s.width - 4, s.height * 0.32, 3, s.height * 0.36), Paint()..color = NordicTheme.text);
    final col = l <= 15 ? NordicTheme.red : (l <= 30 && !ch ? NordicTheme.amber : NordicTheme.ok);
    final inner = body.deflate(3);
    c.drawRect(Rect.fromLTWH(inner.left, inner.top, inner.width * (l / 100).clamp(0.04, 1.0), inner.height), Paint()..color = col);
  }

  @override
  bool shouldRepaint(_BattP o) => o.l != l || o.ch != ch;
}

/// Крупная скорость и «КМ/Ч». При потере GPS — «—».
class NordicSpeed extends StatelessWidget {
  const NordicSpeed({super.key, required this.speed, required this.d, required this.lost});
  final double speed;
  final DesignData d;
  final bool lost;
  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, b) {
      final h = b.maxHeight;
      final col = d.over ? NordicTheme.red : NordicTheme.text;
      return Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        SizedBox(
          height: h * 0.72,
          child: FittedBox(
            child: Text(lost ? '—' : '${speed.round()}',
                style: NordicTheme.t(100, color: col, w: FontWeight.w600, ls: -2)
                    .copyWith(shadows: [Shadow(color: Colors.black.withValues(alpha: 0.45), blurRadius: 12)])),
          ),
        ),
        SizedBox(height: h * 0.04),
        Text(d.unit == 'mph' ? 'MPH' : 'КМ/Ч', style: NordicTheme.t(h * 0.11, color: NordicTheme.text2, ls: 2)),
      ]);
    });
  }
}

/// Компактный компас: N/E/S/W, тонкая шкала, стрелка курса, градусы под ним.
class NordicCompass extends StatelessWidget {
  const NordicCompass({super.key, required this.heading});
  final double heading;
  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, b) {
      final dd = math.min(b.maxWidth, b.maxHeight * 0.74);
      return Column(children: [
        SizedBox(width: dd, height: dd, child: CustomPaint(painter: _CompassP(heading))),
        SizedBox(height: b.maxHeight * 0.04),
        Text('${heading.round() % 360}°', style: NordicTheme.t(b.maxHeight * 0.13)),
      ]);
    });
  }
}

class _CompassP extends CustomPainter {
  _CompassP(this.h);
  final double h;
  @override
  void paint(Canvas c, Size s) {
    final ctr = s.center(Offset.zero), r = s.width / 2 - 2;
    c.drawCircle(ctr, r, Paint()..color = NordicTheme.hud.withValues(alpha: 0.35));
    c.drawCircle(ctr, r, Paint()..style = PaintingStyle.stroke..strokeWidth = 1.4..color = NordicTheme.text.withValues(alpha: 0.85));
    for (var d = 0; d < 360; d += 30) {
      if (d % 90 == 0) continue;
      final a = d * math.pi / 180 - math.pi / 2;
      final v = Offset(math.cos(a), math.sin(a));
      c.drawLine(ctr + v * (r - 2), ctr + v * (r - r * 0.1), Paint()..strokeWidth = 1.2..color = NordicTheme.text2);
    }
    const n = {0: 'N', 90: 'E', 180: 'S', 270: 'W'};
    for (final e in n.entries) {
      final a = e.key * math.pi / 180 - math.pi / 2;
      final tp = TextPainter(text: TextSpan(text: e.value, style: NordicTheme.t(r * 0.27)), textDirection: TextDirection.ltr)..layout();
      tp.paint(c, ctr + Offset(math.cos(a), math.sin(a)) * (r * 0.74) - Offset(tp.width / 2, tp.height / 2));
    }
    c.save();
    c.translate(ctr.dx, ctr.dy);
    c.rotate(h * math.pi / 180);
    final p = Path()
      ..moveTo(0, -r * 0.48)
      ..lineTo(r * 0.2, r * 0.22)
      ..lineTo(0, r * 0.1)
      ..lineTo(-r * 0.2, r * 0.22)
      ..close();
    c.drawPath(p, Paint()..color = NordicTheme.accent);
    c.restore();
  }

  @override
  bool shouldRepaint(_CompassP o) => o.h != h;
}

// ignore: unused_element
/// (прежний вариант) До двух ближайших реальных камер: красная — ближайшая, янтарная — следующая.
class NordicCameraOverlay extends StatelessWidget {
  const NordicCameraOverlay({super.key, required this.blips, required this.lost, this.demo = false});
  final List<RadarBlip> blips;
  final bool lost, demo;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, b) {
      final W = b.maxWidth, H = b.maxHeight;
      final list = demo
          ? const [RadarBlip(-30, 500, NordicTheme.red, true), RadarBlip(24, 1200, NordicTheme.amber, false)]
          : lost
              ? const <RadarBlip>[]
              : (blips.where((x) => !x.fuel && math.cos(x.rel * math.pi / 180) > 0).toList()..sort((a, c) => a.dist.compareTo(c.dist))).take(2).toList();
      final out = <Widget>[];
      double? prevX;
      for (var i = 0; i < list.length; i++) {
        final bl = list[i];
        final col = i == 0 ? NordicTheme.red : NordicTheme.amber;
        final f = (bl.dist / 1500).clamp(0.0, 1.0);
        double x, y;
        if (demo) {
          x = i == 0 ? 0.363 : 0.645;
          y = i == 0 ? 0.385 : 0.395;
        } else {
          // перспектива дороги: точка схода (0.5; 0.47); ближе — ниже и в сторону
          x = 0.5 + math.sin(bl.rel.clamp(-60.0, 60.0) * math.pi / 180) * (0.32 - 0.12 * f);
          y = 0.43 - 0.06 * f;
          if (prevX != null && (x - prevX).abs() < 0.09) x = prevX + (x >= prevX ? 0.09 : -0.09);
          x = x.clamp(0.2, 0.8);
        }
        prevX = x;
        final sz = H * 0.11;
        out.add(Positioned(
          left: W * x - sz / 2,
          top: H * y - sz / 2,
          width: sz,
          height: sz + H * 0.14,
          child: _Pin(col: col, dist: bl.dist, size: sz, stem: H * 0.14),
        ));
      }
      return IgnorePointer(child: Stack(clipBehavior: Clip.none, children: out));
    });
  }
}

class _Pin extends StatelessWidget {
  const _Pin({required this.col, required this.dist, required this.size, required this.stem});
  final Color col;
  final double dist, size, stem;
  @override
  Widget build(BuildContext context) {
    final dt = dist >= 1000 ? '${(dist / 1000).toStringAsFixed(1).replaceAll('.', ',')} км' : '${(dist / 10).round() * 10} м';
    return Column(children: [
      Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: NordicTheme.hud.withValues(alpha: 0.78),
          border: Border.all(color: col, width: 2.2),
          boxShadow: [BoxShadow(color: col.withValues(alpha: 0.35), blurRadius: 10)],
        ),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(Icons.photo_camera, color: NordicTheme.text, size: size * 0.3),
          SizedBox(height: size * 0.03),
          Text(dt, style: NordicTheme.t(size * 0.19)),
        ]),
      ),
      Container(width: 2, height: stem * 0.7, decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [col, col.withValues(alpha: 0)]))),
    ]);
  }
}

/// Нижняя панель: средняя скорость, путь, текущее время, защита.
class NordicBottomBar extends StatelessWidget {
  const NordicBottomBar({super.key, required this.stats, required this.protection, this.d, this.alert = false, this.blink = false});
  final RadarStats stats;
  final int protection;
  final DesignData? d;
  final bool alert, blink;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, b) {
      final h = b.maxHeight;
      final lab = NordicTheme.t(h * 0.17, color: NordicTheme.text2);
      final val = NordicTheme.t(h * 0.3, w: FontWeight.w600);
      Widget cell(IconData ic, String l, String v) => Expanded(
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(ic, color: NordicTheme.text, size: h * 0.42),
              SizedBox(width: h * 0.25),
              Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(l, style: lab),
                SizedBox(height: h * 0.07),
                Text(v, style: val),
              ]),
            ]),
          );
      Widget div() => Container(width: 1, height: h * 0.5, color: NordicTheme.line.withValues(alpha: 0.3));
      final pc = protection == 0 ? NordicTheme.ok : (protection == 1 ? NordicTheme.amber : NordicTheme.red);
      final pt = protection == 0 ? 'Защита активна' : (protection == 1 ? 'Защита ограничена' : 'Защита не работает');
      return ClipRRect(
        borderRadius: BorderRadius.circular(h * 0.32),
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 8, sigmaY: 8),
          child: Container(
            decoration: NordicCamAlert.deco(h * 0.32, alert: alert, on: blink),
            child: alert && d != null ? NordicCamAlert.content(d!, h) : Row(children: [
              cell(Icons.speed, 'Средняя скорость', stats.avg),
              div(),
              cell(Icons.route_outlined, 'Путь', stats.path),
              div(),
              cell(Icons.schedule, 'Время', stats.time),
              div(),
              Expanded(
                child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Icon(protection == 0 ? Icons.verified_user_outlined : Icons.gpp_maybe_outlined, color: pc, size: h * 0.44),
                  SizedBox(width: h * 0.22),
                  Text(pt, style: NordicTheme.t(h * 0.22, color: protection == 0 ? NordicTheme.text : pc)),
                ]),
              ),
            ]),
          ),
        ),
      );
    });
  }
}


/// Портретная компоновка Nordic Dark (9:16): строка значков, крупная скорость,
/// пейзаж с маркерами и компасом, нижняя статистика 2×2.
class NordicPortrait extends StatelessWidget {
  const NordicPortrait({
    super.key,
    required this.scene,
    required this.topBar,
    required this.d,
    required this.blips,
    required this.stats,
    required this.status,
    required this.speed,
    required this.heading,
    this.demo = false,
    this.overlay,
    this.blink = false,
  });
  final bool blink;
  final Widget scene, topBar;
  final DesignData d;
  final List<RadarBlip> blips;
  final RadarStats stats;
  final RadarStatus status;
  final double speed, heading;
  final bool demo;
  final Widget? overlay;

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    return Container(
      color: NordicTheme.hud,
      padding: EdgeInsets.only(top: pad.top, bottom: pad.bottom),
      child: LayoutBuilder(builder: (context, b) {
        final W = b.maxWidth, H = b.maxHeight;
        final sceneTop = H * 0.23, sceneH = H * 0.59;
        final cd = math.min(W * 0.27, 140.0);
        return Stack(clipBehavior: Clip.hardEdge, children: [
          // пейзаж: кадрирование по центру, края плавно уходят в тёмный фон
          Positioned(
            left: 0,
            right: 0,
            top: sceneTop,
            height: sceneH,
            child: ShaderMask(
              blendMode: BlendMode.dstIn,
              shaderCallback: (r) => const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.transparent, Colors.white, Colors.white, Colors.transparent],
                stops: [0.0, 0.12, 0.9, 1.0],
              ).createShader(r),
              child: ClipRect(child: scene),
            ),
          ),
          Positioned(left: 10, right: 10, top: H * 0.012, height: H * 0.055, child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: SizedBox(width: math.max(W - 20, 380), height: 44, child: topBar))),
          Positioned(left: 0, right: 0, top: H * 0.075, height: H * 0.15, child: NordicSpeed(speed: speed, d: d, lost: !demo && status.gpsLost)),
          Positioned(
            left: 0,
            right: 0,
            top: sceneTop,
            height: sceneH,
            child: CameraAlertOverlay(
              blips: demo
                  ? const [RadarBlip(-14, 1450, Colors.white, false, id: 'd1'), RadarBlip(12, 950, Colors.white, false, id: 'd2'), RadarBlip(-4, 420, Colors.white, true, id: 'd3')]
                  : blips,
              lost: !demo && status.gpsLost,
              instant: demo,
              portrait: true,
            ),
          ),
          Positioned(right: W * 0.04 - cd * 0.35, top: sceneTop + H * 0.015 - cd * 0.3, width: cd * 1.7, height: cd * 1.9, child: const _Spot()),
          Positioned(right: W * 0.04, top: sceneTop + H * 0.015, width: cd, height: cd * 1.32, child: NordicCompass(heading: heading)),
          Positioned(left: W * 0.04, right: W * 0.04, top: H * 0.83, height: H * 0.15, child: _PortraitStats(stats: stats, protection: status.protection, d: d, alert: NordicCamAlert.active(d, !demo && status.gpsLost), blink: blink)),
          if (overlay != null) Positioned(left: 12, right: 12, top: sceneTop, child: overlay!),
        ]);
      }),
    );
  }
}

class _PortraitStats extends StatelessWidget {
  const _PortraitStats({required this.stats, required this.protection, required this.d, this.alert = false, this.blink = false});
  final RadarStats stats;
  final int protection;
  final DesignData d;
  final bool alert, blink;
  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, b) {
      final h = b.maxHeight / 2;
      final lab = NordicTheme.t(h * 0.24, color: NordicTheme.text2);
      final val = NordicTheme.t(h * 0.4, w: FontWeight.w600);
      Widget cell(IconData ic, String l, String v, {Color? ic2}) => Expanded(
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: h * 0.25),
              child: Row(children: [
                Icon(ic, color: ic2 ?? NordicTheme.text, size: h * 0.5),
                SizedBox(width: h * 0.2),
                Expanded(
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(l, style: lab, maxLines: 1, overflow: TextOverflow.ellipsis),
                    SizedBox(height: h * 0.08),
                    FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(v, style: val, maxLines: 1)),
                  ]),
                ),
              ]),
            ),
          );
      final pc = protection == 0 ? NordicTheme.ok : (protection == 1 ? NordicTheme.amber : NordicTheme.red);
      final pt = protection == 0 ? 'Активна' : (protection == 1 ? 'Ограничена' : 'Не работает');
      Widget hd() => Container(height: 1, color: NordicTheme.line.withValues(alpha: 0.25));
      Widget vd() => Container(width: 1, margin: EdgeInsets.symmetric(vertical: h * 0.18), color: NordicTheme.line.withValues(alpha: 0.25));
      if (alert) {
        return Container(decoration: NordicCamAlert.deco(h * 0.35, alert: true, on: blink), child: NordicCamAlert.content(d, h * 1.5, compact: true));
      }
      return Container(
        decoration: BoxDecoration(
          color: NordicTheme.hud.withValues(alpha: 0.85),
          borderRadius: BorderRadius.circular(h * 0.35),
          border: Border.all(color: NordicTheme.line.withValues(alpha: 0.3)),
        ),
        child: Column(children: [
          Expanded(child: Row(children: [cell(Icons.speed, 'Ср. скорость', stats.avg), vd(), cell(Icons.route_outlined, 'Путь', stats.path)])),
          hd(),
          Expanded(child: Row(children: [cell(Icons.schedule, 'Время', stats.time), vd(), cell(protection == 0 ? Icons.verified_user_outlined : Icons.gpp_maybe_outlined, 'Защита', pt, ic2: pc)])),
        ]),
      );
    });
  }
}


/// Тревога камеры в нижней панели: ближе 500 м панель мигает и показывает камеру и отсчёт 500 → 0 м.
class NordicCamAlert {
  static bool active(DesignData d, bool lost) => !lost && d.camLabel != null && d.camDist != null && d.camDist! <= 500;

  /// Содержимое панели во время тревоги.
  /// [speed] — показать текущую скорость в начале (для видов, где скорость живёт в нижней панели).
  static Widget content(DesignData d, double h0, {bool compact = false, double? speed}) => LayoutBuilder(builder: (context, c) {
        // размер от высоты, но не шире, чем помещается
        if (compact) return _tall(d, c.maxWidth, c.maxHeight, speed: speed);
        final h = math.min(h0, c.maxWidth / (speed == null ? 6.2 : 8.0));
        return _content(d, h, speed: speed);
      });

  /// Портрет: подпись и лимит сверху, крупный отсчёт, полоска снизу.
  static Widget _tall(DesignData d, double w, double h, {double? speed}) {
    final dist = d.camDist!;
    final shown = (dist / 10).round() * 10;
    final overCam = d.camMax != null && d.speed > d.camMax! + 2;
    final u = h / 4.2;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: w * 0.06, vertical: u * 0.3),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Row(children: [
          Icon(d.camPolice ? Icons.local_police_outlined : Icons.photo_camera_outlined, color: NordicTheme.red, size: u * 0.8),
          SizedBox(width: u * 0.3),
          Expanded(child: Text(d.camLabel!, maxLines: 1, overflow: TextOverflow.ellipsis, style: NordicTheme.t(u * 0.55, color: NordicTheme.text2))),
          if (d.camMax != null) limitSign(d.camMax, u * 1.1),
        ]),
        SizedBox(height: u * 0.2),
        FittedBox(fit: BoxFit.scaleDown, child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (speed != null) ...[
            Text('${speed.round()}', style: NordicTheme.t(u * 1.35, w: FontWeight.w700, color: overCam ? NordicTheme.red : NordicTheme.text)),
            Text(' км/ч', style: NordicTheme.t(u * 0.5, color: NordicTheme.text2)),
            Container(width: 1, height: u, margin: EdgeInsets.symmetric(horizontal: u * 0.4), color: NordicTheme.line.withValues(alpha: 0.4)),
          ],
          Text('$shown м', style: NordicTheme.t(u * 1.35, w: FontWeight.w700)),
          if (overCam) ...[SizedBox(width: u * 0.3), Icon(Icons.arrow_downward, color: NordicTheme.red, size: u)],
        ])),
        SizedBox(height: u * 0.3),
        ClipRRect(
          borderRadius: BorderRadius.circular(u),
          child: SizedBox(
            height: u * 0.18,
            child: Stack(children: [
              Positioned.fill(child: Container(color: NordicTheme.line.withValues(alpha: 0.25))),
              FractionallySizedBox(widthFactor: (dist / 500).clamp(0.0, 1.0), child: Container(color: NordicTheme.red)),
            ]),
          ),
        ),
      ]),
    );
  }

  static Widget _content(DesignData d, double h, {bool compact = false, double? speed}) {
    final dist = d.camDist!;
    final shown = (dist / 10).round() * 10;
    final overCam = d.camMax != null && d.speed > d.camMax! + 2;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: h * 0.3),
      child: Row(children: [
        if (speed != null) ...[
          FittedBox(fit: BoxFit.scaleDown, child: Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
            Text('${speed.round()}', style: NordicTheme.t(h * 0.56, w: FontWeight.w700, color: overCam ? NordicTheme.red : NordicTheme.text)),
            Text(' км/ч', style: NordicTheme.t(h * 0.2, color: NordicTheme.text2)),
          ])),
          Container(width: 1, height: h * 0.5, margin: EdgeInsets.symmetric(horizontal: h * 0.3), color: NordicTheme.line.withValues(alpha: 0.4)),
        ],
        Container(
          width: h * 0.62,
          height: h * 0.62,
          decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: NordicTheme.red, width: 2)),
          child: Icon(d.camPolice ? Icons.local_police_outlined : Icons.photo_camera_outlined, color: NordicTheme.red, size: h * 0.34),
        ),
        SizedBox(width: h * 0.25),
        Expanded(
          child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
            FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(d.camLabel!, style: NordicTheme.t(h * (compact ? 0.2 : 0.22), color: NordicTheme.text2))),
            SizedBox(height: h * 0.08),
            // отсчёт до камеры: полоска от 500 м к нулю
            ClipRRect(
              borderRadius: BorderRadius.circular(h),
              child: SizedBox(
                height: h * 0.07,
                child: Stack(children: [
                  Positioned.fill(child: Container(color: NordicTheme.line.withValues(alpha: 0.25))),
                  FractionallySizedBox(widthFactor: (dist / 500).clamp(0.0, 1.0), child: Container(color: NordicTheme.red)),
                ]),
              ),
            ),
          ]),
        ),
        SizedBox(width: h * 0.3),
        Flexible(
          flex: 0,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Text('$shown м', style: NordicTheme.t(h * (compact ? 0.42 : 0.46), w: FontWeight.w700)),
              if (d.camMax != null) ...[
                SizedBox(width: h * 0.25),
                limitSign(d.camMax, h * 0.6),
              ],
              if (overCam) ...[
                SizedBox(width: h * 0.15),
                Icon(Icons.arrow_downward, color: NordicTheme.red, size: h * 0.4),
              ],
            ]),
          ),
        ),
      ]),
    );
  }

  /// Подложка панели: при тревоге мигает красным (≈1,5 раза в секунду).
  static BoxDecoration deco(double radius, {required bool alert, required bool on}) => BoxDecoration(
        color: alert ? Color.lerp(NordicTheme.hud, const Color(0xFF3A0A10), on ? 0.85 : 0.25)!.withValues(alpha: 0.88) : NordicTheme.hud.withValues(alpha: 0.8),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: alert ? NordicTheme.red.withValues(alpha: on ? 1 : 0.45) : NordicTheme.line.withValues(alpha: 0.3), width: alert ? 2 : 1),
      );
}
