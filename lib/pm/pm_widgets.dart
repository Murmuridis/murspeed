import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../battery_chip.dart';
import '../designs.dart';
import '../fuel_api.dart' show Station;
import '../fuel_nav.dart';
import '../layouts.dart' show fmtDist;
import '../radar_family.dart';
import '../weather.dart';

/// Pure Minimal: чёрный фон, белый текст, тонкие линии и ничего лишнего.
abstract final class Pm {
  static const text = Color(0xFFFFFFFF), text2 = Color(0xFFA0A0A0), line = Color(0xFF333333);
  static const gps = Color(0xFF20D86A), cyan = Color(0xFF26C6DA), alert = Color(0xFFFF303B);
  static const red = Color(0xFFFF4B55), amber = Color(0xFFF2B84B), blue = Color(0xFF42C8E8);

  static TextStyle t(double size, {Color c = text, FontWeight w = FontWeight.w400, double ls = 0}) => TextStyle(
      fontFamily: 'Roboto', fontSize: size, color: c, fontWeight: w, letterSpacing: ls, height: 1.1, fontFeatures: const [FontFeature.tabularFigures()]);

  /// Цвет маркера одной камеры меняется по мере приближения.
  static Color camColor(double m) => m <= 500 ? red : (m <= 1000 ? amber : blue);

  static Widget fit(Widget w, [Alignment a = Alignment.center]) => FittedBox(fit: BoxFit.scaleDown, alignment: a, child: w);
}

class PmLine extends StatelessWidget {
  const PmLine({super.key, this.vertical = false});
  final bool vertical;
  @override
  Widget build(BuildContext context) => ColoredBox(color: Pm.line, child: SizedBox(width: vertical ? 1 : null, height: vertical ? null : 1));
}

class PmGps extends StatelessWidget {
  const PmGps({super.key, required this.s, required this.size});
  final RadarStatus s;
  final double size;
  @override
  Widget build(BuildContext context) {
    final (c, t) = s.gpsLost
        ? (Pm.alert, 'GPS нет')
        : s.gpsOk
            ? (Pm.gps, 'GPS')
            : s.gpsText.contains('слабый')
                ? (Pm.amber, 'GPS ${RegExp(r'±\d+ м').stringMatch(s.gpsText) ?? 'слабый'}')
                : (Pm.text2, 'GPS ищу…');
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Container(width: size * 0.6, height: size * 0.6, decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
      SizedBox(width: size * 0.42),
      Text(t, style: Pm.t(size, c: c, w: FontWeight.w500)),
    ]);
  }
}

class PmBattery extends StatelessWidget {
  const PmBattery({super.key, required this.size});
  final double size;
  @override
  Widget build(BuildContext context) => SizedBox(height: size * 1.2, child: const FittedBox(child: BatteryChip(nordic: true, okColor: Pm.text)));
}

class PmSettingsButton extends StatelessWidget {
  const PmSettingsButton({super.key, required this.onTap, required this.size});
  final VoidCallback? onTap;
  final double size;
  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: 'Настройки',
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          // область нажатия больше значка
          child: SizedBox(width: math.max(48, size * 1.3), height: double.infinity, child: Icon(Icons.settings_outlined, color: Pm.text, size: size)),
        ),
      );
}

/// Город и дорога. Неизвестное не показываем.
class PmLocationRoad extends StatelessWidget {
  const PmLocationRoad({super.key, required this.d, required this.size, this.spread = false});
  final DesignData d;
  final double size;
  final bool spread; // дорога у правого края
  @override
  Widget build(BuildContext context) {
    final road = d.road == null ? null : Text(d.road!, maxLines: 1, overflow: TextOverflow.ellipsis, style: Pm.t(size, w: FontWeight.w700));
    final town = d.town == null ? null : Text(d.town!, maxLines: 1, overflow: TextOverflow.ellipsis, style: Pm.t(size));
    if (road == null && town == null) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (context, b) => Row(children: [
        Icon(Icons.location_on_outlined, color: Pm.text2, size: size * 1.05),
        SizedBox(width: size * 0.3),
        if (town != null) spread ? Expanded(child: town) : Flexible(child: town),
        if (town != null) SizedBox(width: size * 0.8) else if (spread) const Spacer(),
        if (road != null) ConstrainedBox(constraints: BoxConstraints(maxWidth: b.maxWidth * 0.5), child: road),
      ]),
    );
  }
}

/// Скорость — главное на экране. Знак лимита стоит рядом с единицами и не уменьшает цифры.
class PmSpeed extends StatelessWidget {
  const PmSpeed({super.key, required this.speed, required this.d, required this.lost});
  final double speed;
  final DesignData d;
  final bool lost;
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, b) {
        final h = b.maxHeight;
        final sign = h * 0.19;
        return Column(children: [
          Expanded(
            child: SizedBox(
              width: b.maxWidth,
              child: FittedBox(
                // высота по самим цифрам, без пустых полей шрифта
                child: Align(
                  alignment: const Alignment(0, -0.54),
                  widthFactor: 1,
                  heightFactor: 0.76,
                  child: Text(lost ? '—' : '${speed.round()}',
                        style: Pm.t(200, c: lost ? Pm.text2 : (d.over ? Pm.alert : Pm.text), w: FontWeight.w500, ls: -5).copyWith(height: 1.0)),
                ),
              ),
            ),
          ),
          SizedBox(height: h * 0.065),
          SizedBox(
            height: sign,
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              if (d.limit != null) SizedBox(width: sign * 1.35),
              Text(d.unit.toUpperCase(), style: Pm.t(h * 0.075, c: Pm.text2, ls: 3)),
              if (d.limit != null) ...[SizedBox(width: sign * 0.35), limitSign(d.limit, sign)],
            ]),
          ),
        ]);
      });
}

/// Погода здесь и сейчас. Старые данные помечаются, выдуманных нет.
class PmWeather extends StatelessWidget {
  const PmWeather({super.key, required this.wx});
  final WeatherAhead? wx;

  static const _from = ['северный', 'сев.-вост.', 'восточный', 'юго-вост.', 'южный', 'юго-зап.', 'западный', 'сев.-зап.'];

  static String wind(WxPoint p) {
    final ms = '${(p.wind / 3.6).round()} м/с';
    return p.windDir == null || p.wind < 2 ? ms : '$ms, ${_from[((p.windDir! % 360) / 45).round() % 8]}';
  }

  /// Подпись давности или null, если данные свежие.
  static String? age(DateTime? at, DateTime now) {
    if (at == null) return null;
    final m = now.difference(at).inMinutes;
    return m < 25 ? null : (m < 60 ? '$m мин назад' : '${m ~/ 60} ч назад');
  }

  @override
  Widget build(BuildContext context) {
    final p = wx?.here, now = DateTime.now();
    if (p == null || wx!.at == null || now.difference(wx!.at!).inHours >= 6) {
      return Center(child: Pm.fit(Text('Нет данных\nо погоде', textAlign: TextAlign.center, style: Pm.t(16, c: Pm.text2))));
    }
    final old = age(wx!.at, now);
    return LayoutBuilder(builder: (context, b) {
      final h = b.maxHeight;
      return Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        SizedBox(width: h * 0.32, height: h * 0.29, child: CustomPaint(painter: PmWxIcon(p.code))),
        SizedBox(height: h * 0.02),
        SizedBox(height: h * 0.27, child: Pm.fit(Text(' ${p.tempText}', style: Pm.t(h * 0.25, w: FontWeight.w300)))),
        SizedBox(height: h * 0.11, child: Pm.fit(Text(p.text, style: Pm.t(h * 0.085)))),
        SizedBox(height: h * 0.05),
        SizedBox(
          height: h * 0.08,
          child: Pm.fit(Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.air, color: Pm.text2, size: h * 0.07),
            SizedBox(width: h * 0.02),
            Text(wind(p), style: Pm.t(h * 0.06, c: Pm.text2)),
          ])),
        ),
        SizedBox(height: h * 0.07, child: old == null ? null : Pm.fit(Text(old, style: Pm.t(h * 0.05, c: Pm.amber)))),
      ]);
    });
  }
}

/// Тонкие белые пиктограммы погоды по коду WMO.
class PmWxIcon extends CustomPainter {
  const PmWxIcon(this.code);
  final int code;

  @override
  void paint(Canvas c, Size s) {
    final k = math.min(s.width / 30, s.height / 27);
    c.translate(s.width / 2, s.height / 2);
    c.scale(k);
    final p = Paint()
      ..color = Pm.text
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    void sun(Offset o, double r) {
      c.drawCircle(o, r, p);
      for (var i = 0; i < 8; i++) {
        final d = Offset(math.cos(i * math.pi / 4), math.sin(i * math.pi / 4));
        c.drawLine(o + d * (r * 1.4), o + d * (r * 1.85), p);
      }
    }

    void cloud(double dy) {
      final path = Path()
        ..moveTo(-10, 4 + dy)
        ..arcToPoint(Offset(-9, -6 + dy), radius: const Radius.circular(5.4))
        ..arcToPoint(Offset(7, -6.5 + dy), radius: const Radius.circular(8.3))
        ..arcToPoint(Offset(9.5, 4 + dy), radius: const Radius.circular(5.4))
        ..close();
      c.drawPath(path, Paint()..color = Colors.black);
      c.drawPath(path, p);
    }

    if (code == 0) return sun(Offset.zero, 6.2);
    if (code <= 2) {
      sun(const Offset(6, -6), 4.4);
      return cloud(4);
    }
    if (code == 3) return cloud(2);
    if (code == 45 || code == 48) {
      for (final (y, a, b) in const [(-7.0, -8.0, 9.0), (-2.0, -11.0, 6.0), (3.0, -7.0, 11.0), (8.0, -10.0, 5.0)]) {
        c.drawLine(Offset(a, y), Offset(b, y), p);
      }
      return;
    }
    cloud(-2);
    if (code >= 95) {
      c.drawPath(
          Path()
            ..moveTo(1.5, 4)
            ..lineTo(-2.5, 8.5)
            ..lineTo(1.5, 8.5)
            ..lineTo(-1.5, 13),
          p);
    } else if (code >= 71 && code <= 77 || code == 85 || code == 86) {
      for (final o in const [Offset(-7, 7), Offset(0, 10), Offset(7, 7)]) {
        for (var i = 0; i < 3; i++) {
          final d = Offset(math.sin(i * math.pi / 3), math.cos(i * math.pi / 3)) * 2.1;
          c.drawLine(o - d, o + d, p);
        }
      }
    } else {
      final len = code <= 57 ? 2.2 : 5.0;
      for (final x in const [-6.0, 0.0, 6.0]) {
        c.drawLine(Offset(x, 6), Offset(x - len * 0.35, 6 + len), p);
      }
    }
  }

  @override
  bool shouldRepaint(PmWxIcon o) => o.code != code;
}

/// Компас: север сверху, стрелка — куда едем. Источник курса подписан.
class PmCompass extends StatelessWidget {
  const PmCompass({super.key, required this.heading, required this.magnetic});
  final double? heading;
  final bool magnetic;

  static const _names = ['Север', 'Северо-восток', 'Восток', 'Юго-восток', 'Юг', 'Юго-запад', 'Запад', 'Северо-запад'];
  static int deg(double h) => ((h.round() % 360) + 360) % 360;
  static String name(double h) => _names[(deg(h) / 45).round() % 8];

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, b) {
        final h = b.maxHeight, v = heading;
        return Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          SizedBox(width: math.min(b.maxWidth, h * 0.57), height: h * 0.57, child: CustomPaint(painter: _DialP(v))),
          SizedBox(height: h * 0.04),
          SizedBox(height: h * 0.16, child: Pm.fit(Text(v == null ? '—' : ' ${deg(v)}°', style: Pm.t(h * 0.145)))),
          SizedBox(height: h * 0.10, child: Pm.fit(Text(v == null ? 'Нет данных' : name(v), style: Pm.t(h * 0.078)))),
          SizedBox(height: h * 0.075, child: v == null ? null : Pm.fit(Text(magnetic ? 'магнитный компас' : 'курс по GPS', style: Pm.t(h * 0.052, c: Pm.text2)))),
        ]);
      });
}

class _DialP extends CustomPainter {
  _DialP(this.h);
  final double? h;
  @override
  void paint(Canvas c, Size s) {
    final r = math.min(s.width, s.height) / 2 - 1;
    c.translate(s.width / 2, s.height / 2);
    c.drawCircle(Offset.zero, r, Paint()..color = Pm.line..style = PaintingStyle.stroke..strokeWidth = 1.2);
    for (var a = 0; a < 360; a += 30) {
      final d = Offset(math.sin(a * math.pi / 180), -math.cos(a * math.pi / 180));
      if (a % 90 != 0) {
        c.drawLine(d * (r * 0.91), d * r, Paint()..color = Pm.text2..strokeWidth = 1);
      } else {
        final tp = TextPainter(
            text: TextSpan(text: const ['N', 'E', 'S', 'W'][a ~/ 90], style: Pm.t(r * 0.24, c: a == 0 ? Pm.cyan : Pm.text, w: FontWeight.w500)),
            textDirection: TextDirection.ltr)
          ..layout();
        tp.paint(c, d * (r * 0.80) - Offset(tp.width / 2, tp.height / 2));
      }
    }
    if (h == null) return; // курса нет — нейтральный круг без стрелки
    c.rotate(h! * math.pi / 180);
    final k = r * 0.5;
    c.drawPath(
        Path()
          ..moveTo(0, -k)
          ..lineTo(k * 0.52, k * 0.72)
          ..lineTo(0, k * 0.40)
          ..lineTo(-k * 0.52, k * 0.72)
          ..close(),
        Paint()..color = Pm.text);
  }

  @override
  bool shouldRepaint(_DialP o) => o.h != h;
}

/// До трёх камер впереди: ближайшая крупно, цвет каждой — по расстоянию.
class PmCameras extends StatelessWidget {
  const PmCameras({super.key, required this.cams, this.twoRows = false});
  final List<CamAhead> cams;
  final bool twoRows;

  Widget _mark(CamAhead a, double size, FontWeight w) {
    final c = Pm.camColor(a.dist);
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(a.icon, color: c, size: size * 1.15),
      SizedBox(width: size * 0.3),
      Text(fmtDist(a.dist), style: Pm.t(size, c: c, w: w)),
    ]);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, b) {
        if (cams.isEmpty) return const SizedBox.shrink();
        final h = b.maxHeight;
        final rest = cams.skip(1).take(2).toList();
        if (twoRows) {
          return Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Row(children: [
              _mark(cams.first, h * 0.30, FontWeight.w600),
              SizedBox(width: h * 0.12),
              Expanded(child: Pm.fit(Text(cams.first.label, style: Pm.t(h * 0.16)), Alignment.centerRight)),
            ]),
            if (rest.isNotEmpty) ...[
              SizedBox(height: h * 0.10),
              Row(children: [for (final r in rest) Padding(padding: EdgeInsets.only(right: h * 0.4), child: _mark(r, h * 0.17, FontWeight.w500))]),
            ],
          ]);
        }
        return Row(children: [
          _mark(cams.first, h * 0.44, FontWeight.w600),
          SizedBox(width: h * 0.3),
          Expanded(child: Pm.fit(Text(cams.first.label, style: Pm.t(h * 0.28)), Alignment.centerLeft)),
          for (final r in rest) Padding(padding: EdgeInsets.only(left: h * 0.6), child: _mark(r, h * 0.28, FontWeight.w500)),
        ]);
      });
}

/// Цена — цветом: зелёная дёшево, янтарная средне, красная дорого для этой округи.
Color _tier(int? t) => switch (t) { 1 => Pm.gps, 2 => Pm.amber, 3 => Pm.red, _ => Pm.text };

/// Ближайшая заправка впереди, путь, защита.
class PmStats extends StatelessWidget {
  const PmStats({super.key, required this.stats, required this.protection, this.fuel, this.short = false});
  final FuelInfo? fuel;
  final RadarStats stats;
  final int protection;
  final bool short;

  Widget _fuelCell(BuildContext context, Widget Function(String, Widget) cell, double h, TextStyle val) {
    final f = fuel;
    if (f == null || f.name == null) {
      final n = f?.note ?? '';
      return cell('АЗС', Text(n.isEmpty ? '—' : n, style: val.copyWith(color: Pm.text2)));
    }
    final price = f.price;
    final c = _tier(f.tier);
    final w = cell(
        '${f.name} · ${fmtDist(f.dist!)}',
        Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.local_gas_station_outlined, color: price == null ? Pm.text2 : c, size: h * 0.38),
          SizedBox(width: h * 0.08),
          Text(price == null ? 'цены нет' : '${price.toStringAsFixed(2).replaceAll('.', ',')} €', style: val.copyWith(color: price == null ? Pm.text2 : c)),
        ]));
    // нажатие — маршрут в навигаторе, выбранном во вкладке «Бензин»
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () async {
          final st = f.ref;
          if (st is! Station) return;
          var pref = 'ask';
          try {
            pref = (await SharedPreferences.getInstance()).getString('fuel_nav') ?? 'ask';
          } catch (_) {}
          if (context.mounted) Nav.byPref(context, st, pref);
        },
        child: Row(children: [w]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, b) {
        final h = b.maxHeight;
        Widget cell(String l, Widget v) => Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Pm.fit(Text(l, style: Pm.t(h * 0.25, c: Pm.text2))),
                  SizedBox(height: h * 0.06),
                  SizedBox(height: h * 0.44, child: Pm.fit(v)),
                ]),
              ),
            );
        final (pc, pt) = switch (protection) {
          0 => (Pm.gps, 'Активна'),
          1 => (Pm.amber, 'Ограничена'),
          _ => (Pm.alert, 'Не работает'),
        };
        final val = Pm.t(h * 0.38, w: FontWeight.w500);
        final sep = SizedBox(height: h * 0.78, child: const PmLine(vertical: true));
        return Row(children: [
          _fuelCell(context, cell, h, val),
          sep,
          cell(short ? 'Путь' : 'Пройденный путь', Text(stats.path.replaceAll('.', ','), style: val)),
          sep,
          cell(
              'Защита',
              Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(protection == 0 ? Icons.gpp_good_outlined : Icons.gpp_maybe_outlined, color: pc, size: h * 0.38),
                SizedBox(width: h * 0.08),
                Text(pt, style: val),
              ])),
        ]);
      });
}
