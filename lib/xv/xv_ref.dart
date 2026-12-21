import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:battery_plus/battery_plus.dart';
import 'package:flutter/material.dart';

import '../designs.dart';
import '../radar_family.dart';

/// Christmas Vision, этап 1: экран по эталону 1672×941.
/// Все координаты ниже — пиксели эталона. Левые элементы привязаны к левому краю,
/// правые — к правому, центральные — к центру; масштаб k = min(W/1672, H/941).
class XvRef extends StatelessWidget {
  const XvRef({
    super.key,
    required this.d,
    required this.blips,
    required this.stats,
    required this.status,
    required this.speed,
    required this.heading,
    required this.clockMode,
    required this.onTimeTap,
    required this.menu,
    required this.onMenu,
    this.demo = false,
    this.menuDetails,
    required this.scene,
    this.selected,
    this.onMarker,
  });
  final DesignData d;
  final List<RadarBlip> blips;
  final RadarStats stats;
  final RadarStatus status;
  final double speed, heading;
  final bool clockMode;
  final VoidCallback onTimeTap;
  final int menu;
  final void Function(int) onMenu;
  final bool demo;
  final Widget? menuDetails;
  final Widget scene;
  final int? selected; // открытая карточка камеры
  final void Function(int?)? onMarker;

  static const refW = 1672.0, refH = 941.0;
  static const white = Color(0xFFFFFFFF);
  static const gold = Color(0xFFF6B84A);
  static const goldLight = Color(0xFFFFE2A8);
  static const ice = Color(0xFF8EDBFF);
  static const iceBlue = Color(0xFF4FADEB);
  static const arcBlue = Color(0xFF36BFFF);
  static const camYellow = Color(0xFFFFC400);
  static const camRed = Color(0xFFFF3030);
  static const green = Color(0xFF39E56F);

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, b) {
      final W = b.maxWidth, H = b.maxHeight;
      final k = math.min(W / refW, H / refH);
      final oy = (H - refH * k) / 2;
      // вся композиция внутри кадра 16:9 по центру; поля по бокам — размытое продолжение сцены
      final fx = (W - refW * k) / 2;
      double lx(double x) => fx + x * k;
      double rx(double x) => fx + x * k;
      double cx(double x) => fx + x * k;
      double y(double v) => oy + v * k;
      TextStyle ts(double size, {Color color = white, FontWeight w = FontWeight.w400}) =>
          TextStyle(fontFamily: 'Roboto', fontSize: size * k, color: color, fontWeight: w, height: 1.0);
      Widget at(double left, double top, double w, double h, Widget child) =>
          Positioned(left: left, top: top, width: w * k, height: h * k, child: child);
      // по центру точки
      Widget atC(double x, double yy, double w, double h, Widget child) =>
          Positioned(left: x - w * k / 2, top: y(yy) - h * k / 2, width: w * k, height: h * k, child: child);
      Widget txtL(double left, double yc, String t, TextStyle s, {double w = 400}) => Positioned(
          left: left, top: y(yc) - s.fontSize! * 0.6, width: w * k, height: s.fontSize! * 1.2,
          child: Align(alignment: Alignment.centerLeft, child: Text(t, style: s, maxLines: 1, softWrap: false)));

      // ---------- верхняя строка ----------
      final gpsOk = status.gpsOk;
      final gpsCol = gpsOk ? const Color(0xFF22E04A) : (status.gpsLost ? camRed : camYellow);
      final gpsLabel = gpsOk ? 'GPS: OK' : (status.gpsLost ? 'GPS: нет' : 'GPS: поиск');
      final top = <Widget>[
        Positioned(left: lx(32), top: y(2), width: 86 * k, height: 80 * k, child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => onMenu(menu == 2 ? -1 : 2), child: Image.asset('assets/xv/snowflake.png', fit: BoxFit.contain))),
        at(lx(132.5), y(18), 1.5, 44, Container(color: white.withValues(alpha: 0.45))),
        atC(lx(177), 38, 22, 22, DecoratedBox(decoration: BoxDecoration(shape: BoxShape.circle, color: gpsCol, boxShadow: [BoxShadow(color: gpsCol.withValues(alpha: 0.6), blurRadius: 6 * k)]))),
        txtL(lx(203), 38, gpsLabel, ts(30)),
        at(lx(347.5), y(18), 1.5, 44, Container(color: white.withValues(alpha: 0.45))),
        atC(lx(398), 38, 34, 38, CustomPaint(painter: _DbPainter())),
        txtL(lx(432), 38, status.camText, ts(27), w: 330),
        Positioned(left: cx(735), top: y(4), width: 227 * k, height: 66 * k, child: Image.asset('assets/xv/sleigh.png', fit: BoxFit.contain)),
        Positioned(left: rx(1336), top: y(20), width: 75 * k, height: 37 * k, child: _XvBattery(demo: demo, k: k)),
        atC(rx(1548), 38, 46, 46, GestureDetector(onTap: status.onFuel, child: FittedBox(child: Icon(Icons.local_gas_station_outlined, color: white)))),
        atC(rx(1628), 38, 50, 50, GestureDetector(onTap: status.onSettings, child: FittedBox(child: Icon(Icons.settings_outlined, color: white)))),
      ];

      // ---------- карточка маршрута ----------
      final card = Positioned(
        left: lx(40), top: y(103), width: 300 * k, height: 169 * k,
        child: _Glass(k: k, radius: 24, child: Stack(children: [
          Positioned(left: 36 * k, top: 22 * k, width: 62 * k, height: 58 * k,
              child: ShaderMask(
                  shaderCallback: (r) => const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [goldLight, gold]).createShader(r),
                  child: const CustomPaint(painter: _TurnArrowPainter()))),
          Positioned(left: 115 * k, top: 30 * k, child: Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
            Text(stats.path.replaceAll(' км', ''), style: ts(45)),
            Text(' км', style: ts(36)),
          ])),
          Positioned(left: 22 * k, right: 22 * k, top: 88 * k, height: 1.5 * k, child: Container(color: white.withValues(alpha: 0.4))),
          Positioned(left: 40 * k, top: 104 * k, width: 52 * k, height: 52 * k,
              child: FittedBox(child: Icon(Icons.timer_outlined, color: goldLight))),
          Positioned(left: 118 * k, top: 110 * k, child: Text(stats.trip ?? stats.time, style: ts(45))),
        ])),
      );

      // ---------- левая вертикальная панель ----------
      Widget item(int i, double iy, double ly, double sz, Widget icon, String label) {
        final on = menu == i;
        return Positioned(
          left: 0, right: 0, top: (iy - 284 - sz / 2) * k, height: (ly - iy + sz / 2 + 34) * k,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => onMenu(on ? -1 : i),
            child: Stack(children: [
              Positioned(left: 0, right: 0, top: 0, height: sz * k,
                  child: ShaderMask(
                      shaderCallback: (r) => const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFFFF0C8), Color(0xFFE8A93C)]).createShader(r),
                      child: Center(child: SizedBox(width: sz * k, height: sz * k, child: icon)))),
              Positioned(left: 0, right: 0, top: (ly - iy + sz / 2 - (label.contains('\n') ? 22 : 12)) * k,
                  child: Text(label, textAlign: TextAlign.center, style: ts(19.5, color: on ? goldLight : white).copyWith(height: 0.95))),
            ]),
          ),
        );
      }

      Widget div(double yy) => Positioned(left: 22 * k, right: 22 * k, top: (yy - 284) * k, height: 1.2 * k, child: Container(color: white.withValues(alpha: 0.3)));
      // ignore: unused_local_variable
      final side = Positioned(
        left: lx(22), top: y(284), width: 140 * k, height: 416 * k,
        child: _Glass(k: k, radius: 22, child: Stack(children: [
          item(0, 322, 362, 50, const CustomPaint(painter: _RoutePinsPainter()), 'Маршрут'),
          div(382),
          item(1, 415, 465, 48, const FittedBox(child: Icon(Icons.castle, color: Colors.white)), 'Города\nи сёла'),
          div(494),
          item(2, 531, 570, 54, const CustomPaint(painter: _TreePainter()), 'Рождество'),
          div(596),
          item(3, 630, 680, 46, const FittedBox(child: Icon(Icons.photo_camera, color: Colors.white)), 'Камеры'),
        ])),
      );

      // ---------- скорость ----------
      final unit = d.unit == 'mph' ? 'mph' : 'км/ч';
      final speedW = <Widget>[
        Positioned(left: 0, top: 0, right: 0, bottom: 0, child: IgnorePointer(child: CustomPaint(painter: _ArcPainter(k: k, cx: cx(836.6), cy: y(391), over: d.over, frac: (speed / (d.unit == 'mph' ? 112 : 180)).clamp(0.0, 1.0))))),
        Positioned(
          left: cx(836) - 300 * k, top: y(146) - 120 * k, width: 600 * k, height: 240 * k,
          child: Center(
            child: Stack(children: [
              Text('${speed.round()}', style: _speedStyle(k, foreground: Paint()..color = gold.withValues(alpha: 0.75)..maskFilter = MaskFilter.blur(BlurStyle.normal, 9 * k))),
              ShaderMask(
                shaderCallback: (r) => LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter,
                    colors: d.over ? const [camRed, camRed] : const [Color(0xFFFFFFFF), Color(0xFFFFF6E2), Color(0xFFF6C46A)], stops: d.over ? null : const [0.0, 0.45, 1.0]).createShader(r),
                child: Text('${speed.round()}', style: _speedStyle(k, color: white)),
              ),
            ]),
          ),
        ),
        Positioned(left: cx(836) - 100 * k, top: y(246) - 18 * k, width: 200 * k, height: 36 * k,
            child: Center(child: Text(unit, style: ts(31, color: const Color(0xFFFFF3DC))))),
        if (d.limit != null) Positioned(left: cx(600) , top: y(110), child: limitSign(d.limit, 90 * k)),
      ];

      // ---------- маркеры камер ----------
      final marks = <Widget>[];
      final list = demo
          ? const [RadarBlip(-38, 1000, camYellow, false), RadarBlip(34, 500, camRed, true)]
          : ([...(status.gpsLost ? const <RadarBlip>[] : blips)]..retainWhere((b) => math.cos(b.rel * math.pi / 180) > 0)..sort((a, b) => a.fuel != b.fuel ? (a.fuel ? 1 : -1) : a.dist.compareTo(b.dist)));
      final placed = <double>[];
      Widget? cardW;
      for (var i = 0; i < list.length && i < 4; i++) {
        final bl = list[i];
        double px, py;
        if (demo) {
          px = bl.target ? 1068 : 705;
          py = 387;
        } else {
          // точка схода улицы (836; 400): дальние камеры ближе к ней, ближние — ниже и в сторону
          final f = (bl.dist / 1500).clamp(0.0, 1.0);
          px = 836 + math.sin(bl.rel.clamp(-60.0, 60.0) * math.pi / 180) * (520 - 180 * f);
          py = 430 - 60 * f;
          for (final o in placed) {
            if ((o - px).abs() < 130) px = o + (px >= o ? 130 : -130);
          }
          px = px.clamp(300.0, 1300.0);
        }
        placed.add(px);
        final red = bl.target;
        marks.add(Positioned(
            left: cx(px) - 70 * k, top: y(py) - 48 * k, width: 140 * k, height: 132 * k,
            child: GestureDetector(onTap: onMarker == null ? null : () => onMarker!(selected == i ? null : i), child: _Marker(k: k, red: red, dist: bl.dist, fuel: bl.fuel, price: bl.priceText, priceCol: RadarBlip.tierColor(bl.tier), best: bl.best))));
        if (selected == i) {
          final a = ((bl.rel % 360) + 360) % 360;
          final dir = a < 15 || a > 345 ? 'прямо по курсу' : (a < 180 ? 'справа по курсу' : 'слева по курсу');
          cardW = Positioned(
            left: cx(px) - 150 * k, top: y(py) + 90 * k, width: 300 * k,
            child: GestureDetector(
              onTap: () => onMarker?.call(null),
              child: _Glass(k: k, radius: 18, child: Padding(
                padding: EdgeInsets.all(16 * k),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Text(bl.fuel ? 'Заправка' : (d.camLabel ?? 'Камера'), style: ts(26, color: bl.fuel ? RadarBlip.fuelColor : (red ? camRed : camYellow), w: FontWeight.w600)),
                  if (bl.fuel && (bl.label ?? '').isNotEmpty) ...[SizedBox(height: 6 * k), Text(bl.label!, style: ts(22))],
                  SizedBox(height: 8 * k),
                  Text('${bl.dist.round()} м · $dir', style: ts(24)),
                  if (!bl.fuel && d.camMax != null && i == 0) ...[SizedBox(height: 6 * k), Text('Ограничение ${d.camMax} км/ч', style: ts(22, color: const Color(0xFFA9B6C5)))],
                ]),
              )),
            ),
          );
        }
      }
      if (cardW != null) marks.add(cardW);

      // ---------- компас ----------
      final compass = Positioned(
        left: rx(1514) - 130 * k, top: y(211) - 130 * k, width: 260 * k, height: 260 * k,
        child: CustomPaint(painter: _CompassPainter(k: k, heading: heading)),
      );
      final deg = Positioned(left: rx(1522) - 100 * k, top: y(357) - 30 * k, width: 200 * k, height: 60 * k,
          child: Center(child: Text('${heading.round() % 360}°', style: ts(47))));

      // ---------- нижняя панель ----------
      final prot = status.protection;
      final pCol = prot == 0 ? green : (prot == 1 ? camYellow : camRed);
      final pTxt = prot == 0 ? 'Защита\nактивна' : (prot == 1 ? 'Защита\nограничена' : 'Защита\nне работает');
      Widget block(double iconX, double iconSize, Widget ic, double textX, String label, String value, {VoidCallback? onTap}) => Positioned(
            left: (iconX - 40 - iconSize / 2) * k, top: 0, width: (textX - iconX + iconSize / 2 + 230) * k, bottom: 0,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onTap,
              child: Stack(children: [
                Positioned(left: 0, top: (80 - 13 - iconSize / 2) * k, width: iconSize * k, height: iconSize * k, child: ic),
                Positioned(left: (textX - iconX + iconSize / 2) * k, top: (50 - 13 - 12) * k, child: Text(label, style: ts(22))),
                Positioned(left: (textX - iconX + iconSize / 2) * k, top: (90 - 13 - 22) * k, child: Text(value, style: ts(47))),
              ]),
            ),
          );
      final timeVal = clockMode ? stats.time : (stats.trip ?? stats.time);
      final bottom = Positioned(
        left: lx(40), right: W - rx(1640), top: y(783), height: 132 * k,
        child: _Glass(k: k, radius: 62, frost: true, child: Stack(children: [
          block(160, 88, const CustomPaint(painter: _GaugePainter()), 233, 'Средняя скорость', stats.avg),
          Positioned(left: (490 - 40) * k, top: 27 * k, width: 1.5 * k, height: 75 * k, child: Container(color: white.withValues(alpha: 0.35))),
          block(597, 72, const CustomPaint(painter: _PathPainter()), 665, 'Путь', stats.path),
          Positioned(left: (878 - 40) * k, top: 27 * k, width: 1.5 * k, height: 75 * k, child: Container(color: white.withValues(alpha: 0.35))),
          block(973, 72, FittedBox(child: Icon(clockMode ? Icons.schedule : Icons.timer_outlined, color: white)), 1037, clockMode ? 'Сейчас' : 'Время', timeVal, onTap: onTimeTap),
          Positioned(left: (1232 - 40) * k, top: 27 * k, width: 1.5 * k, height: 75 * k, child: Container(color: white.withValues(alpha: 0.35))),
          Positioned(left: (1340 - 40 - 42) * k, top: (845 - 783 - 44) * k, width: 84 * k, height: 88 * k,
              child: CustomPaint(painter: _ShieldPainter(pCol, prot == 0))),
          Positioned(left: (1410 - 40) * k, top: (812 - 783) * k, child: Text(pTxt, style: ts(29, color: pCol).copyWith(height: 1.12))),
        ])),
      );

      return Stack(clipBehavior: Clip.hardEdge, children: [
        if (fx > 1 || oy > 1)
          Positioned.fill(
            child: RepaintBoundary(
              child: ImageFiltered(
                imageFilter: ui.ImageFilter.blur(sigmaX: 24, sigmaY: 24, tileMode: TileMode.clamp),
                child: ColorFiltered(
                  colorFilter: const ColorFilter.mode(Color(0x66000000), BlendMode.srcATop),
                  child: Image.asset('assets/xv/scene01.jpg', fit: BoxFit.fill),
                ),
              ),
            ),
          ),
        Positioned(left: fx, top: oy, width: refW * k, height: refH * k, child: ClipRect(child: scene)),
        ...speedW,
        ...marks,
        compass,
        deg,
        card,
        bottom,
        ...top,
        if (menuDetails != null) Positioned(left: lx(40), top: y(284), width: 300 * k, child: _Glass(k: k, radius: 18, child: menuDetails!)),
      ]);
    });
  }

  static TextStyle _speedStyle(double k, {Color? color, Paint? foreground}) => TextStyle(
        fontFamily: 'Playfair',
        fontSize: 164 * k,
        fontStyle: FontStyle.italic,
        fontVariations: const [ui.FontVariation('wght', 620)],
        fontFeatures: const [ui.FontFeature.liningFigures()],
        color: foreground == null ? color : null,
        foreground: foreground,
        height: 1.0,
        letterSpacing: -2 * k,
      );
}

/// Тёмное стекло с ледяной каймой (и морозной кромкой для нижней панели).
class _Glass extends StatelessWidget {
  const _Glass({required this.k, required this.radius, required this.child, this.frost = false});
  final double k, radius;
  final Widget child;
  final bool frost;
  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(radius * k);
    return Stack(children: [
      Positioned.fill(
        child: ClipRRect(
          borderRadius: r,
          child: BackdropFilter(
            filter: ui.ImageFilter.blur(sigmaX: 10 * k, sigmaY: 10 * k),
            child: Container(
              decoration: BoxDecoration(
                borderRadius: r,
                gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [
                  const Color(0xFF1A2234).withValues(alpha: 0.72),
                  const Color(0xFF080C16).withValues(alpha: 0.80),
                ]),
              ),
            ),
          ),
        ),
      ),
      Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: _FrostEdge(k: k, radius: radius, heavy: frost)))),
      Positioned.fill(child: child),
    ]);
  }
}

class _FrostEdge extends CustomPainter {
  _FrostEdge({required this.k, required this.radius, required this.heavy});
  final double k, radius;
  final bool heavy;
  @override
  void paint(Canvas c, Size s) {
    final rr = RRect.fromRectAndRadius(Offset.zero & s, Radius.circular(radius * k));
    c.drawRRect(rr, Paint()..style = PaintingStyle.stroke..strokeWidth = 6 * k..color = XvRef.ice.withValues(alpha: 0.35)..maskFilter = MaskFilter.blur(BlurStyle.normal, 5 * k));
    c.drawRRect(rr, Paint()..style = PaintingStyle.stroke..strokeWidth = 2.2 * k..color = const Color(0xFFDDF2FF).withValues(alpha: 0.85));
    // иней: короткие веточки по кромке, гуще в углах
    final rnd = math.Random(7);
    final p = Paint()..strokeWidth = 1.0 * k..color = Colors.white.withValues(alpha: 0.55);
    final metric = (Path()..addRRect(rr)).computeMetrics().first;
    final n = heavy ? 1600 : 260;
    for (var i = 0; i < n; i++) {
      final t = metric.getTangentForOffset(rnd.nextDouble() * metric.length)!;
      final pos = t.position;
      // вес у углов и торцов больше
      final edge = math.min(math.min(pos.dx, s.width - pos.dx), 9999.0);
      final corner = edge < radius * k * 1.4 ? 1.0 : 0.45;
      if (rnd.nextDouble() > corner) continue;
      final nrm = Offset(-t.vector.dy, t.vector.dx);
      final len = (3 + rnd.nextDouble() * (heavy ? 16 : 9)) * k * corner;
      final dir = Offset.fromDirection(nrm.direction + (rnd.nextDouble() - 0.5) * 1.6);
      final a = pos + nrm * (rnd.nextDouble() * 2 - 1) * 3 * k;
      c.drawLine(a, a + dir * len, p);
      c.drawLine(a, a - dir * len * 0.5, p);
    }
    if (heavy) {
      // золотые блики по центру верхней и нижней кромки, белое свечение у торцов
      for (final yy in [0.0, s.height]) {
        final ctr = Offset(s.width / 2, yy);
        c.drawOval(Rect.fromCenter(center: ctr, width: s.width * 0.35, height: 10 * k),
            Paint()..shader = RadialGradient(colors: [const Color(0xFFFFD48A).withValues(alpha: 0.95), const Color(0x00FFB34F)]).createShader(Rect.fromCenter(center: ctr, width: s.width * 0.35, height: 10 * k)));
        c.drawLine(ctr - Offset(s.width * 0.12, 0), ctr + Offset(s.width * 0.12, 0), Paint()..strokeWidth = 1.5 * k..color = Colors.white.withValues(alpha: 0.9));
      }
      for (final xx in [0.0, s.width]) {
        final ctr = Offset(xx, s.height / 2);
        c.drawOval(Rect.fromCenter(center: ctr, width: 40 * k, height: s.height * 0.9),
            Paint()..color = Colors.white.withValues(alpha: 0.18)..maskFilter = MaskFilter.blur(BlurStyle.normal, 10 * k));
      }
    }
  }

  @override
  bool shouldRepaint(_FrostEdge o) => false;
}

class _ArcPainter extends CustomPainter {
  _ArcPainter({required this.k, required this.cx, required this.cy, required this.over, required this.frac});
  final double k, cx, cy, frac;
  final bool over;
  @override
  void paint(Canvas c, Size s) {
    final r = 335.4 * k;
    final rect = Rect.fromCircle(center: Offset(cx, cy), radius: r);
    const a0 = 201 * math.pi / 180, a1 = 339 * math.pi / 180;
    final shader = SweepGradient(
      startAngle: 0, endAngle: 2 * math.pi,
      colors: over
          ? const [XvRef.camRed, XvRef.camRed, XvRef.camRed, XvRef.camRed]
          : const [Color(0xFF2A86E8), XvRef.arcBlue, Color(0xFFBFEFFF), Color(0xFFFFE6B5), XvRef.gold, Color(0x00F6B84A)],
      stops: over ? const [0, 0.5, 0.8, 1] : const [201 / 360, 222 / 360, 262 / 360, 276 / 360, 318 / 360, 343 / 360],
    ).createShader(rect);
    final glow = Paint()..style = PaintingStyle.stroke..strokeWidth = 14 * k..shader = shader..maskFilter = MaskFilter.blur(BlurStyle.normal, 9 * k);
    c.drawArc(rect, a0, a1 - a0, false, glow);
    c.drawArc(rect, a0, a1 - a0, false, Paint()..style = PaintingStyle.stroke..strokeWidth = 5 * k..strokeCap = StrokeCap.round..shader = shader);
    c.drawArc(rect, a0, a1 - a0, false, Paint()..style = PaintingStyle.stroke..strokeWidth = 1.6 * k..color = Colors.white.withValues(alpha: 0.55));
    // звёздочка — текущая скорость на шкале дуги
    final aa = a0 + (a1 - a0) * frac;
    final top = Offset(cx + math.cos(aa) * r, cy + math.sin(aa) * r);
    c.drawCircle(top, 10 * k, Paint()..color = Colors.white.withValues(alpha: 0.6)..maskFilter = MaskFilter.blur(BlurStyle.normal, 6 * k));
    final st = Paint()..color = Colors.white..strokeWidth = 1.6 * k;
    c.drawLine(top - Offset(0, 9 * k), top + Offset(0, 9 * k), st);
    c.drawLine(top - Offset(6 * k, 0), top + Offset(6 * k, 0), st);
  }

  @override
  bool shouldRepaint(_ArcPainter o) => o.k != k || o.cx != cx || o.cy != cy || o.over != over || o.frac != frac;
}

class _Marker extends StatelessWidget {
  const _Marker({required this.k, required this.red, required this.dist, this.fuel = false, this.price, this.priceCol = Colors.white, this.best = false});
  final double k;
  final bool red, fuel, best;
  final String? price;
  final Color priceCol;
  final double dist;
  @override
  Widget build(BuildContext context) {
    final col = fuel ? RadarBlip.fuelColor : (red ? XvRef.camRed : XvRef.camYellow);
    final label = dist >= 1000 ? '${(dist / 1000).toStringAsFixed(1)} км' : '${dist.round()} м';
    return Stack(clipBehavior: Clip.none, children: [
      Positioned(left: 70 * k - 36 * k, top: 48 * k - 36 * k, width: 72 * k, height: 72 * k,
          child: CustomPaint(painter: _RingPainter(col, red && !fuel, k, fuel: fuel))),
      Positioned(left: 70 * k - 17 * k, top: 48 * k - 15 * k, width: 34 * k, height: 30 * k, child: FittedBox(child: Icon(fuel ? Icons.local_gas_station : Icons.photo_camera, color: Colors.white))),
      if (fuel && best)
        Positioned(left: 70 * k - 16 * k, top: 48 * k - 36 * k - 30 * k, width: 32 * k, height: 30 * k,
            child: const FittedBox(child: Icon(Icons.star, color: Color(0xFFFFD54F)))),
      Positioned(
        left: -40 * k, right: -40 * k, top: 84 * k, height: 39 * k,
        child: Center(
          child: Container(
            padding: EdgeInsets.symmetric(horizontal: 11 * k),
            height: 38 * k,
            decoration: BoxDecoration(
              color: fuel ? const Color(0xFF06182A).withValues(alpha: 0.9) : (red ? const Color(0xFF2A0608).withValues(alpha: 0.9) : const Color(0xFF14100A).withValues(alpha: 0.88)),
              borderRadius: BorderRadius.circular(19 * k),
              border: Border.all(color: col, width: 2.2 * k),
              boxShadow: [BoxShadow(color: col.withValues(alpha: 0.45), blurRadius: 8 * k)],
            ),
            alignment: Alignment.center,
            child: Text.rich(
                TextSpan(text: label, children: [
                  if (fuel && price != null) TextSpan(text: '  $price', style: TextStyle(color: priceCol, fontWeight: FontWeight.w600)),
                ]),
                maxLines: 1,
                softWrap: false,
                style: TextStyle(fontFamily: 'Roboto', color: Colors.white, fontSize: 24 * k, height: 1.0)),
          ),
        ),
      ),
    ]);
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.col, this.fill, this.k, {this.fuel = false});
  final Color col;
  final bool fill, fuel;
  final double k;
  @override
  void paint(Canvas c, Size s) {
    final ctr = s.center(Offset.zero), r = s.width / 2 - 3 * k;
    c.drawCircle(ctr, r + 4 * k, Paint()..color = col.withValues(alpha: 0.55)..maskFilter = MaskFilter.blur(BlurStyle.normal, 9 * k));
    c.drawCircle(ctr, r, Paint()..shader = RadialGradient(colors: fuel ? [const Color(0xFF0A2A4A), const Color(0xFF1560A8)] : (fill ? [const Color(0xFF7A0A10), const Color(0xFFC0141C)] : [const Color(0xFF2A2210), const Color(0xFF5A4410)])).createShader(Rect.fromCircle(center: ctr, radius: r)));
    c.drawCircle(ctr, r, Paint()..style = PaintingStyle.stroke..strokeWidth = 4.5 * k..color = col);
  }

  @override
  bool shouldRepaint(_RingPainter o) => false;
}

class _CompassPainter extends CustomPainter {
  _CompassPainter({required this.k, required this.heading});
  final double k, heading;
  @override
  void paint(Canvas c, Size s) {
    final ctr = s.center(Offset.zero), r = 112 * k;
    c.drawCircle(ctr, r, Paint()..color = const Color(0xFF061326).withValues(alpha: 0.35));
    c.drawCircle(ctr, r, Paint()..style = PaintingStyle.stroke..strokeWidth = 10 * k..color = XvRef.iceBlue.withValues(alpha: 0.55)..maskFilter = MaskFilter.blur(BlurStyle.normal, 8 * k));
    c.drawCircle(ctr, r, Paint()..style = PaintingStyle.stroke..strokeWidth = 3.2 * k..color = const Color(0xFFEAF7FF));
    // этап 1: шкала как на эталоне — север вверху
    for (var deg = 0; deg < 360; deg += 15) {
      if (deg % 90 == 0) continue;
      final a = deg * math.pi / 180 - math.pi / 2;
      final dir = Offset(math.cos(a), math.sin(a));
      final len = (deg % 45 == 0 ? 16 : 11) * k;
      c.drawLine(ctr + dir * (r - 7 * k), ctr + dir * (r - 7 * k - len), Paint()..strokeWidth = 2 * k..color = Colors.white.withValues(alpha: 0.9));
    }
    const names = {0: 'N', 90: 'E', 180: 'S', 270: 'W'};
    for (final e in names.entries) {
      final a = e.key * math.pi / 180 - math.pi / 2;
      final dir = Offset(math.cos(a), math.sin(a));
      final tp = TextPainter(text: TextSpan(text: e.value, style: TextStyle(fontFamily: 'Roboto', color: Colors.white, fontSize: 33 * k, fontWeight: FontWeight.w500)), textDirection: TextDirection.ltr)..layout();
      tp.paint(c, ctr + dir * (r * 0.66) - Offset(tp.width / 2, tp.height / 2));
      _flake(c, ctr + dir * r, 13 * k);
    }
    // золотая стрелка с гранью — показывает курс
    c.save();
    c.translate(ctr.dx, ctr.dy);
    c.rotate(heading * math.pi / 180);
    c.translate(-ctr.dx, -ctr.dy);
    final tip = ctr + Offset(0, -43 * k), bl = ctr + Offset(-29 * k, 31 * k), br = ctr + Offset(29 * k, 31 * k), notch = ctr + Offset(0, 18 * k);
    c.drawPath(Path()..moveTo(tip.dx, tip.dy)..lineTo(bl.dx, bl.dy)..lineTo(notch.dx, notch.dy)..close(), Paint()..color = const Color(0xFFFFD98A));
    c.drawPath(Path()..moveTo(tip.dx, tip.dy)..lineTo(br.dx, br.dy)..lineTo(notch.dx, notch.dy)..close(), Paint()..color = const Color(0xFFD99A2E));
    c.restore();
  }

  void _flake(Canvas c, Offset p, double r) {
    c.drawCircle(p, r * 0.9, Paint()..color = const Color(0xFF061326));
    final pt = Paint()..strokeWidth = 1.8 * k..color = Colors.white..strokeCap = StrokeCap.round;
    for (var i = 0; i < 6; i++) {
      final a = i * math.pi / 3;
      final d = Offset(math.cos(a), math.sin(a));
      c.drawLine(p, p + d * r, pt);
      final m = p + d * r * 0.55;
      c.drawLine(m, m + Offset.fromDirection(a + 0.8) * r * 0.3, pt);
      c.drawLine(m, m + Offset.fromDirection(a - 0.8) * r * 0.3, pt);
    }
  }

  @override
  bool shouldRepaint(_CompassPainter o) => o.k != k || o.heading != heading;
}

class _ShieldPainter extends CustomPainter {
  _ShieldPainter(this.col, this.check);
  final Color col;
  final bool check;
  @override
  void paint(Canvas c, Size s) {
    final w = s.width, h = s.height;
    final path = Path()
      ..moveTo(w * 0.5, h * 0.04)
      ..quadraticBezierTo(w * 0.72, h * 0.16, w * 0.94, h * 0.17)
      ..lineTo(w * 0.94, h * 0.48)
      ..quadraticBezierTo(w * 0.9, h * 0.8, w * 0.5, h * 0.96)
      ..quadraticBezierTo(w * 0.1, h * 0.8, w * 0.06, h * 0.48)
      ..lineTo(w * 0.06, h * 0.17)
      ..quadraticBezierTo(w * 0.28, h * 0.16, w * 0.5, h * 0.04)
      ..close();
    c.drawPath(path, Paint()..style = PaintingStyle.stroke..strokeWidth = w * 0.11..color = col.withValues(alpha: 0.45)..maskFilter = MaskFilter.blur(BlurStyle.normal, w * 0.06));
    c.drawPath(path, Paint()..style = PaintingStyle.stroke..strokeWidth = w * 0.07..strokeJoin = StrokeJoin.round..color = col);
    final inner = Path()
      ..moveTo(w * 0.5, h * 0.17)
      ..quadraticBezierTo(w * 0.66, h * 0.25, w * 0.8, h * 0.26)
      ..lineTo(w * 0.8, h * 0.48)
      ..quadraticBezierTo(w * 0.77, h * 0.72, w * 0.5, h * 0.84)
      ..quadraticBezierTo(w * 0.23, h * 0.72, w * 0.2, h * 0.48)
      ..lineTo(w * 0.2, h * 0.26)
      ..quadraticBezierTo(w * 0.34, h * 0.25, w * 0.5, h * 0.17)
      ..close();
    c.drawPath(inner, Paint()..style = PaintingStyle.stroke..strokeWidth = w * 0.035..color = col);
    if (check) {
      c.drawPath(Path()..moveTo(w * 0.33, h * 0.5)..lineTo(w * 0.46, h * 0.62)..lineTo(w * 0.69, h * 0.38),
          Paint()..style = PaintingStyle.stroke..strokeWidth = w * 0.08..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round..color = col);
    }
  }

  @override
  bool shouldRepaint(_ShieldPainter o) => o.col != col || o.check != check;
}

/// Батарея как на эталоне: зелёная заливка в белом контуре и проценты справа.
class _XvBattery extends StatefulWidget {
  const _XvBattery({required this.demo, required this.k});
  final bool demo;
  final double k;
  @override
  State<_XvBattery> createState() => _XvBatteryState();
}

class _XvBatteryState extends State<_XvBattery> {
  int? _level;
  Timer? _t;
  @override
  void initState() {
    super.initState();
    if (widget.demo) {
      _level = 79;
    } else {
      _read();
      _t = Timer.periodic(const Duration(seconds: 60), (_) => _read());
    }
  }

  Future<void> _read() async {
    try {
      final l = await Battery().batteryLevel;
      if (mounted) setState(() => _level = l);
    } catch (_) {}
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final k = widget.k;
    final lv = _level;
    final col = lv == null ? Colors.white54 : (lv <= 15 ? XvRef.camRed : (lv <= 30 ? XvRef.camYellow : const Color(0xFF2EE02E)));
    return OverflowBox(
      alignment: Alignment.centerLeft,
      maxWidth: 170 * k,
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        SizedBox(width: 72 * k, height: 37 * k, child: CustomPaint(painter: _BattPainter(((lv ?? 0) / 100).clamp(0.0, 1.0), col, k))),
        SizedBox(width: 14 * k),
        Text(lv == null ? '—' : '$lv%', style: TextStyle(fontFamily: 'Roboto', color: Colors.white, fontSize: 32 * k, height: 1.0)),
      ]),
    );
  }
}

class _BattPainter extends CustomPainter {
  _BattPainter(this.f, this.col, this.k);
  final double f, k;
  final Color col;
  @override
  void paint(Canvas c, Size s) {
    final body = Rect.fromLTWH(1.5 * k, 1.5 * k, s.width - 9 * k, s.height - 3 * k);
    c.drawRRect(RRect.fromRectAndRadius(body, Radius.circular(5 * k)), Paint()..style = PaintingStyle.stroke..strokeWidth = 2.6 * k..color = Colors.white);
    c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(s.width - 7 * k, s.height * 0.32, 5 * k, s.height * 0.36), Radius.circular(1.5 * k)), Paint()..color = Colors.white);
    final inner = body.deflate(4 * k);
    c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(inner.left, inner.top, inner.width * math.max(f, 0.02), inner.height), Radius.circular(2 * k)), Paint()..color = col);
  }

  @override
  bool shouldRepaint(_BattPainter o) => o.f != f || o.col != col;
}


// ---------- рисованные пиктограммы ----------

class _DbPainter extends CustomPainter {
  @override
  void paint(Canvas c, Size s) {
    final p = Paint()..color = Colors.white;
    final h = s.height / 3.3;
    for (var i = 0; i < 3; i++) {
      final r = Rect.fromLTWH(0, i * h * 1.12, s.width, h);
      c.drawRRect(RRect.fromRectAndRadius(r, Radius.elliptical(s.width / 2, h * 0.45)), p);
    }
  }

  @override
  bool shouldRepaint(_DbPainter o) => false;
}

class _TurnArrowPainter extends CustomPainter {
  const _TurnArrowPainter();
  @override
  void paint(Canvas c, Size s) {
    final w = s.width, h = s.height;
    final p = Paint()..style = PaintingStyle.stroke..strokeWidth = w * 0.2..strokeCap = StrokeCap.butt..color = Colors.white;
    c.drawPath(Path()..moveTo(w * 0.17, h)..lineTo(w * 0.17, h * 0.62)..quadraticBezierTo(w * 0.17, h * 0.36, w * 0.45, h * 0.36)..lineTo(w * 0.66, h * 0.36), p);
    c.drawPath(Path()..moveTo(w * 0.6, h * 0.04)..lineTo(w, h * 0.36)..lineTo(w * 0.6, h * 0.68)..close(), Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(_TurnArrowPainter o) => false;
}

class _RoutePinsPainter extends CustomPainter {
  const _RoutePinsPainter();
  void _pin(Canvas c, Offset tip, double hgt, Paint p) {
    final r = hgt * 0.36;
    final ctr = tip - Offset(0, hgt - r);
    c.drawPath(
        Path()
          ..moveTo(tip.dx, tip.dy)
          ..quadraticBezierTo(ctr.dx - r * 1.1, ctr.dy + r * 0.9, ctr.dx - r, ctr.dy)
          ..arcToPoint(Offset(ctr.dx + r, ctr.dy), radius: Radius.circular(r))
          ..quadraticBezierTo(ctr.dx + r * 1.1, ctr.dy + r * 0.9, tip.dx, tip.dy),
        p);
    c.drawCircle(ctr, r * 0.42, Paint()..blendMode = BlendMode.clear);
  }

  @override
  void paint(Canvas c, Size s) {
    final w = s.width, h = s.height;
    c.saveLayer(Offset.zero & s, Paint());
    final p = Paint()..color = Colors.white;
    _pin(c, Offset(w * 0.5, h * 0.62), h * 0.6, p);
    _pin(c, Offset(w * 0.2, h * 0.98), h * 0.3, p);
    final d = Paint()..style = PaintingStyle.stroke..strokeWidth = w * 0.06..strokeCap = StrokeCap.round..color = Colors.white;
    c.drawPath(Path()..moveTo(w * 0.42, h * 0.82)..quadraticBezierTo(w * 0.55, h * 0.68, w * 0.66, h * 0.78)..quadraticBezierTo(w * 0.8, h * 0.9, w * 0.86, h * 0.72), d);
    c.restore();
  }

  @override
  bool shouldRepaint(_RoutePinsPainter o) => false;
}

class _TreePainter extends CustomPainter {
  const _TreePainter();
  @override
  void paint(Canvas c, Size s) {
    final w = s.width, h = s.height;
    final p = Paint()..color = Colors.white;
    // звезда
    final st = Offset(w * 0.5, h * 0.07);
    final star = Path();
    for (var i = 0; i < 10; i++) {
      final r = i.isEven ? h * 0.08 : h * 0.035;
      final a = -math.pi / 2 + i * math.pi / 5;
      final pt = st + Offset(math.cos(a), math.sin(a)) * r;
      i == 0 ? star.moveTo(pt.dx, pt.dy) : star.lineTo(pt.dx, pt.dy);
    }
    c.drawPath(star..close(), p);
    for (final t in const [(0.16, 0.42, 0.22), (0.32, 0.64, 0.32), (0.5, 0.86, 0.44)]) {
      c.drawPath(Path()..moveTo(w * 0.5, h * t.$1)..lineTo(w * (0.5 + t.$3), h * t.$2)..lineTo(w * (0.5 - t.$3), h * t.$2)..close(), p);
    }
    c.drawRect(Rect.fromLTWH(w * 0.42, h * 0.86, w * 0.16, h * 0.12), p);
  }

  @override
  bool shouldRepaint(_TreePainter o) => false;
}

class _GaugePainter extends CustomPainter {
  const _GaugePainter();
  @override
  void paint(Canvas c, Size s) {
    final w = s.width;
    final ctr = Offset(w / 2, s.height * 0.58), r = w * 0.44;
    final p = Paint()..style = PaintingStyle.stroke..strokeWidth = w * 0.065..strokeCap = StrokeCap.round..color = Colors.white;
    c.drawArc(Rect.fromCircle(center: ctr, radius: r), math.pi * 0.8, math.pi * 1.4, false, p);
    for (var i = 0; i < 5; i++) {
      final a = math.pi * (1.0 + i * 0.25);
      final d = Offset(math.cos(a), math.sin(a));
      c.drawLine(ctr + d * r * 0.62, ctr + d * r * 0.78, p..strokeWidth = w * 0.045);
    }
    final a = -math.pi * 0.22;
    c.drawLine(ctr, ctr + Offset(math.cos(a), math.sin(a)) * r * 0.62, p..strokeWidth = w * 0.06);
    c.drawCircle(ctr, w * 0.06, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(_GaugePainter o) => false;
}

class _PathPainter extends CustomPainter {
  const _PathPainter();
  @override
  void paint(Canvas c, Size s) {
    final w = s.width, h = s.height;
    c.saveLayer(Offset.zero & s, Paint());
    final p = Paint()..color = Colors.white;
    void pin(Offset tip, double hh) {
      final r = hh * 0.36;
      final ctr = tip - Offset(0, hh - r);
      c.drawPath(
          Path()
            ..moveTo(tip.dx, tip.dy)
            ..quadraticBezierTo(ctr.dx - r * 1.1, ctr.dy + r * 0.9, ctr.dx - r, ctr.dy)
            ..arcToPoint(Offset(ctr.dx + r, ctr.dy), radius: Radius.circular(r))
            ..quadraticBezierTo(ctr.dx + r * 1.1, ctr.dy + r * 0.9, tip.dx, tip.dy),
          p);
      c.drawCircle(ctr, r * 0.45, Paint()..blendMode = BlendMode.clear);
    }

    pin(Offset(w * 0.2, h * 0.95), h * 0.44);
    pin(Offset(w * 0.78, h * 0.55), h * 0.52);
    for (var i = 0; i < 4; i++) {
      c.drawCircle(Offset(w * (0.33 + i * 0.09), h * (0.74 - i * 0.07)), w * 0.035, p);
    }
    c.restore();
  }

  @override
  bool shouldRepaint(_PathPainter o) => false;
}
