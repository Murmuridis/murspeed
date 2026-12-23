// Рендерит альбомные виды «Радара» в PNG (2340x1080) для сверки с макетами.
// Запуск: flutter test test/preview_test.dart  → папка preview/
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:murspeed/xv/compass_tape.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:murspeed/xv/xv_screen.dart';
import 'package:murspeed/cam_fullscreen.dart';
import 'package:murspeed/designs.dart';
import 'package:murspeed/models.dart';
import 'package:murspeed/drive.dart';
import 'package:murspeed/place.dart';
import 'package:murspeed/pm/pm_widgets.dart';
import 'package:murspeed/pm/pure_minimal.dart';
import 'package:murspeed/radar_family.dart';
import 'package:murspeed/weather.dart';
import 'package:murspeed/sections.dart';
import 'package:murspeed/sources.dart';

Future<void> _font(String family, List<String> files) async {
  final l = FontLoader(family);
  for (final f in files) {
    final file = File(f);
    if (file.existsSync()) l.addFont(Future.value(ByteData.sublistView(file.readAsBytesSync())));
  }
  await l.load();
}

void main() {
  testWidgets('radar previews', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final root = Platform.environment['FLUTTER_ROOT'] ?? '';
    final dir = '$root/bin/cache/artifacts/material_fonts';
    await _font('Roboto', [
      '$dir/Roboto-Light.ttf',
      '$dir/Roboto-Regular.ttf',
      '$dir/Roboto-Medium.ttf',
      '$dir/Roboto-Bold.ttf',
    ]);
    await _font('Playfair', ['assets/fonts/PlayfairDisplay-Italic.ttf']);
    await _font('MaterialIcons', ['$dir/MaterialIcons-Regular.otf']);
    for (final ch in ['dev.fluttercommunity.plus/connectivity', 'dev.fluttercommunity.plus/connectivity_status', 'dev.fluttercommunity.plus/battery', 'dev.fluttercommunity.plus/charging']) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(MethodChannel(ch), (call) async {
        if (call.method == 'check') return ['wifi'];
        if (call.method == 'getBatteryLevel') return 79;
        return null;
      });
    }

    tester.view.physicalSize = const Size(2340, 1080);
    tester.view.devicePixelRatio = 2.8;
    addTearDown(tester.view.reset);
    Directory('preview').createSync(recursive: true);

    DesignData data({bool cam = false, double speed = 0, int? limit, String? road, SectionView? sec}) => DesignData(
          road: road,
          section: sec,
          speed: speed,
          unit: 'км/ч',
          limit: limit,
          over: false,
          heading: 285,
          camLabel: cam ? 'Камера скорости' : null,
          camDist: cam ? 420 : null,
          camColor: const Color(0xFFFFC107),
          camPolice: false,
          camMax: cam ? 50 : null,
          camFrac: 0.4,
        );
    final blips = [
      const RadarBlip(-38, 1000, Color(0xFFFFC107), false),
      const RadarBlip(34, 500, Color(0xFFFF5A4D), true),
    ];
    const stats = RadarStats(avg: '84 км/ч', path: '12.4 км', dangers: '32105', time: '15:18', trip: '00:15');
    final status = RadarStatus(
      gpsOk: true,
      gpsText: 'GPS: OK',
      camText: 'Камеры: 32105',
      camError: false,
      update: false,
      battery: const Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.battery_full, color: Color(0xFF39FF7A)),
        SizedBox(width: 4),
        Text('79%', style: TextStyle(color: Colors.white, fontSize: 16)),
      ]),
    );

    Future<void> shot(String name, Widget w) async {
      final key = GlobalKey();
      await tester.pumpWidget(MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(fontFamily: 'Roboto', brightness: Brightness.dark),
        home: Scaffold(
          backgroundColor: Colors.black,
          body: RepaintBoundary(key: key, child: w),
        ),
      ));
      await tester.runAsync(() async {
        final ctx = tester.element(find.byType(Scaffold));
        for (final a in ['assets/xv/scene01.jpg', 'assets/xv/scene02.jpg', 'assets/xv/winter01.jpg', 'assets/xv/winter02.jpg', 'assets/xv/winter03.jpg', 'assets/xv/winter04.jpg', 'assets/xv/winter05.jpg', 'assets/xv/winter06.jpg', 'assets/xv/winter07.jpg', 'assets/xv/winter08.jpg', 'assets/xv/winter09.jpg', 'assets/xv/winter10.jpg', 'assets/xv/winter11.jpg', 'assets/xv/winter12.jpg', 'assets/xv/sleigh.png', 'assets/xv/snowflake.png']) {
          await precacheImage(AssetImage(a), ctx);
        }
        await Future<void>.delayed(const Duration(milliseconds: 400));
      });
      await tester.pump();
      final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(key));
      final bytes = await tester.runAsync(() async {
        final img = await boundary.toImage(pixelRatio: 2.8);
        final bd = await img.toByteData(format: ui.ImageByteFormat.png);
        return bd!.buffer.asUint8List();
      });
      File('preview/$name.png').writeAsBytesSync(bytes!);
    }

    Widget screen(int v, DesignData d) => RadarScreen(
          variant: v,
          d: d,
          blips: blips,
          range: 1500,
          stats: stats,
          status: status,
          alarm: false,
          animate: false,
          garland: v == 0 ? const SizedBox(height: 70) : null,
        );

    {
      final g = CamGate(), t0 = DateTime(2026);
      Hazard hz(String id, double lat) => Hazard(id: id, lat: lat, lon: 5, kind: HazardKind.camera, label: '', source: 't');
      expect(g.show(hz('a', 51), 501, t0), false);
      expect(g.show(null, null, t0), false);
      expect(g.show(hz('a', 51), 500, t0), true);
      g.dismiss(hz('a', 51), t0);
      expect(g.show(hz('a', 51), 300, t0), false);
      expect(g.show(hz('dup', 51.0005), 300, t0), false); // та же камера из другого источника
      expect(g.show(hz('b', 51.01), 300, t0), true); // следующая камера
      g.dismiss(hz('b', 51.01), t0);
      expect(g.show(hz('b', 51.01), 300, t0.add(const Duration(minutes: 5))), true);

      DesignData fd(double sp, int dist, int? max, [String label = 'Камера скорости']) => DesignData(
          speed: sp, unit: 'км/ч', limit: 50, over: false, heading: 0, camLabel: label, camDist: dist,
          camColor: Colors.red, camPolice: false, camMax: max, camFrac: 0);
      await shot('full_land', CamFullView(d: fd(62, 350, 50)));
      await shot('full_land_ok', CamFullView(d: fd(118, 120, 120, 'Контроль средней скорости')));
      await shot('full_land_nolim', CamFullView(d: fd(62, 500, null)));
      tester.view.physicalSize = const Size(1080, 2340);
      await shot('full_port', CamFullView(d: fd(62, 350, 50)));
      await shot('full_port_nolim', CamFullView(d: fd(118, 60, null, 'Контроль средней скорости')));
      tester.view.physicalSize = const Size(2340, 1080);
    }
    await shot('glass', screen(0, data()));
    await shot('outline', screen(1, data()));
    await shot('neon', screen(2, data()));
    await shot('minimal', screen(3, data(speed: 0)));
    await shot('minimal_cam', screen(3, data(cam: true, speed: 62, limit: 50)));
    await shot('wire', screen(4, data(speed: 90)));
    await shot('wire_cam', screen(4, data(cam: true, speed: 62, limit: 50)));
    XvSettings.demo = true;
    tester.view.physicalSize = const Size(1672, 941); // формат эталона 16:9
    await shot('xmas_ref', screen(5, data(speed: 90)));
    await shot('nordic', screen(6, data(speed: 90)));
String? mid(double h) => CompassTape.ticks(h, 22).where((t) => t.$2 != null).map((t) => t.$2).join();
    expect(mid(0), 'N');
    expect(mid(359), 'N');
    expect(mid(44), 'NE');
    expect(mid(257), 'W');
    // правее курса — по часовой стрелке
    expect(CompassTape.ticks(0, 80).firstWhere((t) => t.$2 == 'E' || t.$1 == 45.0).$2, 'NE');
    {
      String? rd(Map t) => SpeedLimitSource.roadFromTags(t);
      expect(rd({'ref': 'E25;A2', 'name': 'Rijksweg'}), 'A2');
      expect(rd({'ref': 'A 3'}), 'A3');
      expect(rd({'name': 'Vlijmenseweg'}), 'Vlijmenseweg');
      expect(rd({'highway': 'service'}), null);
      final src = SpeedLimitSource();
      src.setRoad('A2');
      expect(src.road, null);
      src.setRoad('A2');
      expect(src.road, 'A2');
      src.setRoad('N65'); // мост: один замер чужой дороги
      src.setRoad('A2');
      src.setRoad('N65');
      expect(src.road, 'A2');
      src.setRoad('N65');
      expect(src.road, 'N65');
    }
    {
      // участок на север, 8 км: 5,7 км со средней 104, затем совет
      Map rel({bool ways = true, bool to = true, bool rev = false}) => {
            'id': 1,
            'tags': {'name': 'T', 'maxspeed': '100', 'maxspeed:conditional': '130 @ (19:00-06:00)'},
            'members': [
              {'type': 'node', 'role': 'from', 'lat': 51.0, 'lon': 5.0},
              if (to) {'type': 'node', 'role': 'to', 'lat': 51.072, 'lon': 5.0},
              if (ways)
                for (final w in [
                  [51.04, 51.08],
                  [50.99, 51.02],
                  if (rev) [51.04, 51.02] else [51.02, 51.04],
                ])
                  {
                    'type': 'way',
                    'role': 'section',
                    'geometry': [for (final la in w) {'lat': la, 'lon': 5.0}],
                  },
            ],
          };
      for (final s in [SpeedSection.fromRelation(rel())!, SpeedSection.fromRelation(rel(rev: true))!, SpeedSection.fromJson(SpeedSection.fromRelation(rel())!.toJson())]) {
        expect(s.exact, true);
        expect(s.length, closeTo(8006, 10));
        expect(s.startBearing, closeTo(0, 0.1));
      }
      expect(SpeedSection.fromRelation(rel(ways: false))!.exact, false);
      expect(SpeedSection.fromRelation(rel(ways: false, to: false)), null);
      final sec = SpeedSection.fromRelation(rel())!;
      expect(sec.limitAt(DateTime(2026, 1, 1, 12)), 100);
      expect(sec.limitAt(DateTime(2026, 1, 1, 23)), 130);
      expect(sec.limitAt(DateTime(2026, 1, 1, 5, 59)), 130);

      const mPerDeg = 111195.0;
      final t0 = DateTime(2026, 1, 1, 12);
      // едем со скоростью v(пройдено); возвращаем трекер в момент stop метров
      (SectionTracker, DateTime) drive(double Function(double) v, double stop, {double lon = 5.0, double startAt = -300, double head = 0, double? gapFrom, double? gapTo}) {
        final tr = SectionTracker();
        var x = startAt;
        var t = t0;
        while (x < stop) {
          if (gapFrom == null || x < gapFrom || x > gapTo!) {
            tr.update(51.0 + x / mPerDeg, lon, head, v(x), t, [sec]);
          }
          x += v(x) / 3.6;
          t = t.add(const Duration(seconds: 1));
        }
        return (tr, t.subtract(const Duration(seconds: 1)));
      }

      var (tr, t) = drive((_) => 104, 5700);
      var vw = tr.view(t)!;
      expect(vw.avg, 104);
      expect(vw.over, true);
      expect(vw.advice, 90);
      expect(vw.leftKm, closeTo(2.3, 0.05));
      // послушались совета — уложились
      (tr, t) = drive((x) => x < 5700 ? 104 : 90, 8030);
      vw = tr.view(t)!;
      expect(vw.done, true);
      expect(vw.over, false);
      expect(tr.view(t.add(const Duration(seconds: 6))), null);
      // уже не уложиться
      (tr, t) = drive((_) => 125, 7600);
      expect(tr.view(t)!.advice, null);
      expect(tr.view(t)!.over, true);
      // встречная сторона, соседняя дорога, въезд с середины — не считаем
      expect(drive((_) => 100, 3000, head: 180).$1.cur, null);
      expect(drive((_) => 100, 3000, lon: 5.001).$1.cur, null);
      expect(drive((_) => 100, 3000, startAt: 1000).$1.cur, null);
      // тоннель: 6 км без GPS
      (tr, t) = drive((_) => 98, 8060, gapFrom: 1000, gapTo: 7000);
      expect(tr.view(t)!.done, true);
      expect(tr.view(t)!.avg, 98);
      // съехали
      (tr, t) = drive((_) => 100, 3000);
      expect(tr.cur, isNotNull);
      for (var i = 1; i < 12; i++) {
        tr.update(51.0 + 3000 / mPerDeg, 5.0 + i * 0.0004, 90, 100, t.add(Duration(seconds: i)), [sec]);
      }
      expect(tr.cur, null);
      expect(tr.view(t.add(const Duration(seconds: 12))), null);
      // следующий участок начинается там, где кончился этот
      (tr, t) = drive((_) => 100, 3000);
      expect(tr.continues(Hazard(id: 'section:2', lat: 51.0725, lon: 5, kind: HazardKind.average, label: '', source: 't')), true);
      expect(tr.continues(Hazard(id: 'cam', lat: 51.0725, lon: 5, kind: HazardKind.camera, label: '', source: 't')), false);
      // выезд не отмечен, но есть дальняя рамка
      final noTo = rel(ways: false, to: false);
      (noTo['members'] as List).add({'type': 'node', 'role': 'device', 'lat': 51.05, 'lon': 5.0});
      expect(SpeedSection.fromRelation(noTo)!.length, closeTo(5560, 10));
      // метка «середина участка» и камера с рамки уже учтены, чужая камера — нет
      final st = SectionStore(await SharedPreferences.getInstance())..all = [sec];
      Hazard hz(HazardKind k, double la, double lo) => Hazard(id: 'x', lat: la, lon: lo, kind: k, label: '', source: 't');
      expect(st.covers(hz(HazardKind.average, 51.036, 5.0002), 0), true);
      expect(st.covers(hz(HazardKind.average, 51.036, 5.0002), 180), false);
      expect(st.covers(hz(HazardKind.camera, 51.036, 5.0002), 0), false);
      expect(st.starts(t0).single.direction, closeTo(0, 0.1));
    }
    {
      expect(PlaceSource.parse({'address': {'village': 'Vlijmen', 'municipality': 'Heusden'}}), 'Vlijmen');
      expect(PlaceSource.parse({'error': 'x'}), null);
      final pl = PlaceSource()..set('Vlijmen', 51.7, 5.2);
      expect(pl.townAt(51.71, 5.2), 'Vlijmen');
      expect(pl.townAt(51.8, 5.2), null);
      expect(PmCompass.name(257), 'Запад');
      expect(PmCompass.deg(359.7), 0);
      expect(PmCompass.name(338), 'Север');
      Hazard hz(String id, double la) => Hazard(id: id, lat: la, lon: 5, kind: HazardKind.camera, label: '', source: 't');
      final dd = DriveController.dedupe([(hz('b', 51.008), 900.0), (hz('a', 51.004), 440.0), (hz('a2', 51.0043), 475.0)]);
      expect(dd.map((e) => e.$1.id).join(), 'ab');
      final t = DateTime(2026, 1, 1, 12);
      expect(PmWeather.age(t, t.add(const Duration(minutes: 12))), null);
      expect(PmWeather.age(t, t.add(const Duration(minutes: 45))), '45 мин назад');

      WeatherAhead wx(int code, double temp, {int old = 0}) => WeatherAhead()
        ..at = DateTime.now().subtract(Duration(minutes: old))
        ..points = [WxPoint(km: 0, temp: temp, code: code, precip: 0, snow: 0, wind: 11, gust: 20, visibility: null, humidity: 80, windDir: 5)];
      const cams0 = [
        CamAhead(420, 'Контроль скорости', Icons.photo_camera_outlined),
        CamAhead(950, 'Контроль скорости', Icons.photo_camera_outlined),
        CamAhead(1400, 'Контроль скорости', Icons.photo_camera_outlined),
      ];
      Widget pm({double speed = 94, double? hd = 257, int? limit = 100, bool over = false, String? town = "'s-Hertogenbosch", String? road = 'A2', List<CamAhead> cams = cams0, WeatherAhead? w, bool lost = false, String gps = 'GPS: OK', int prot = 0, bool mag = false, SectionView? sec, FuelInfo? fuel = const FuelInfo(name: 'Shell', dist: 650, price: 1.829, tier: 1)}) => PureMinimal(
            animate: false,
            d: DesignData(speed: speed, unit: 'км/ч', limit: limit, over: over, heading: hd, camLabel: null, camDist: null, camColor: Colors.red, camPolice: false, camMax: null, camFrac: 0, town: town, road: road, cams: cams, fuelInfo: fuel, magnetic: mag, section: sec),
            stats: const RadarStats(avg: '76 км/ч', path: '56.8 км', dangers: '1', time: '18:42'),
            status: RadarStatus(gpsOk: gps.contains('OK'), gpsText: gps, camText: '', camError: false, update: false, battery: const SizedBox(), weather: w, gpsLost: lost, protection: prot, onSettings: () {}),
          );
      const long = 'Burgemeester van der Heijdenstraat';
      final sec = SectionView(avg: 104, limit: 100, leftKm: 2.3, frac: 0.71, advice: 90);
      final views = {
        'a': pm(w: wx(71, -2)),
        'b': pm(speed: 128, over: true, w: wx(2, 14, old: 45), town: 'Sint-Pieters-Leeuw', road: long, cams: cams0.sublist(1), sec: sec),
        'c': pm(speed: 0, hd: null, limit: null, town: null, road: null, cams: const [], w: null, lost: true, prot: 2, fuel: const FuelInfo(note: 'нет данных')),
        'd': pm(speed: 48, limit: 50, hd: 45, mag: true, cams: const [], w: wx(61, 7), gps: 'GPS: слабый (±60 м)', prot: 1, fuel: const FuelInfo(name: 'TotalEnergies Express', dist: 3400, price: 2.049, tier: 3)),
      };
      for (final e in views.entries) {
        tester.view.physicalSize = const Size(2340, 1080);
        await shot('pm_${e.key}_land', e.value);
        tester.view.physicalSize = const Size(1080, 2340);
        await shot('pm_${e.key}_port', e.value);
      }
      // эталонные размеры из ТЗ
      tester.view.physicalSize = const Size(1920, 1080);
      await shot('pm_ref_land', views['a']!);
      tester.view.physicalSize = const Size(1080, 1920);
      await shot('pm_ref_port', views['a']!);
      tester.view.physicalSize = const Size(2340, 1080);
    }
    const sOver = SectionView(avg: 104, limit: 100, leftKm: 2.3, frac: 0.71, advice: 90);
    const sOk = SectionView(avg: 97, limit: 100, leftKm: 5.1, frac: 0.36);
    const sEnd = SectionView(avg: 99, limit: 100, leftKm: 0, frac: 1, done: true);
    const sNoLim = SectionView(avg: 97, limit: null, leftKm: 0.84, frac: 0.8);
    const sHard = SectionView(avg: 118, limit: 100, leftKm: 0.4, frac: 0.95);
    await shot('sec_n1', screen(6, data(speed: 97, limit: 100, road: 'A2', sec: sOk)));
    await shot('sec_n2', screen(6, data(speed: 104, limit: 100, road: 'A2', sec: sOver)));
    await shot('sec_n3', screen(6, data(speed: 97, limit: 100, road: 'A2', sec: sEnd)));
    await shot('sec_n4', screen(6, data(speed: 97, road: 'A2', sec: sNoLim)));
    await shot('sec_x', screen(5, data(speed: 104, limit: 100, road: 'A2', sec: sHard)));
    await shot('sec_w', screen(4, data(speed: 104, limit: 100, road: 'A2', sec: sOver)));
    tester.view.physicalSize = const Size(1080, 2340);
    await shot('sec_np', screen(6, data(speed: 104, limit: 100, road: 'A2', sec: sOver)));
    await shot('sec_xp', screen(5, data(speed: 97, limit: 100, road: 'A2', sec: sOk)));
    await shot('sec_wp', screen(4, data(speed: 104, limit: 100, road: 'A2', sec: sOver)));
    tester.view.physicalSize = const Size(2340, 1080);
    await shot('road_n_land', screen(6, data(speed: 90, limit: 80, road: 'N65')));
    await shot('road_x_land', screen(5, data(speed: 118, limit: 100, road: 'A2')));
    await shot('road_w_land', screen(4, data(speed: 48, limit: 50, road: 'Vlijmenseweg')));
    tester.view.physicalSize = const Size(1080, 2340);
    await shot('road_n_port', screen(6, data(speed: 118, limit: 100, road: 'A2')));
    await shot('road_x_port', screen(5, data(speed: 48, limit: 50, road: 'Burgemeester van der Heijdenstraat')));
    tester.view.physicalSize = const Size(2340, 1080);
    for (final hd in [0.0, 22.0]) {
      XvSettings.demoHeading = hd;
      await shot('tape_${hd.round()}', screen(6, data(speed: 90)));
    }
    XvSettings.demoHeading = null;
    await shot('nordic_cam', screen(6, data(speed: 62, cam: true)));
    await shot('xmas_cam', screen(5, data(speed: 62, cam: true)));
    tester.view.physicalSize = const Size(1080, 2340);
    await shot('nordic_p', screen(6, data(speed: 90)));
    await shot('nordic_p_cam', screen(6, data(speed: 62, cam: true)));
    tester.view.physicalSize = const Size(1080, 1920);
    await shot('nordic_p916', screen(6, data(speed: 90)));
    tester.view.physicalSize = const Size(1672, 941);
    for (final k in [7, 9]) {
      XvSettings.clockOverride = 16.0 * k + 1;
      await shot('nordic_bg${k + 1}', screen(6, data(speed: 90)));
    }
    XvSettings.clockOverride = null;
    // демо-ролик Nordic: три смены фона подряд (для ролика сцена 5 с вместо 30), 15 кадров в секунду
    {
      Directory('preview/xv_frames').createSync(recursive: true);
      final keepSec = XvSettings.sceneSec;
      XvSettings.sceneSec = 5;
      for (var f = 0; f < 233; f++) {
        XvSettings.clockOverride = f / 15;
        final key = GlobalKey();
        await tester.pumpWidget(MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: ThemeData(fontFamily: 'Roboto', brightness: Brightness.dark),
          home: Scaffold(backgroundColor: Colors.black, body: RepaintBoundary(key: key, child: screen(6, data(speed: 90)))),
        ));
        if (f == 0) await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 600)));
        await tester.pump();
        final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(key));
        final bytes = await tester.runAsync(() async {
          final img = await boundary.toImage(pixelRatio: 1.6);
          final bd = await img.toByteData(format: ui.ImageByteFormat.png);
          return bd!.buffer.asUint8List();
        });
        File('preview/xv_frames/f${f.toString().padLeft(3, '0')}.png').writeAsBytesSync(bytes!);
      }
      XvSettings.clockOverride = null;
      XvSettings.sceneSec = keepSec;
    }
    tester.view.physicalSize = const Size(2340, 1080);
    await shot('xmas', screen(5, data(speed: 90)));
    XvSettings.demo = false;
    tester.view.physicalSize = const Size(1080, 2340);
    await shot('xmas_p', screen(5, data(speed: 90)));
    XvSettings.previewMenu = 2;
    await shot('xmas_p_menu', screen(5, data(speed: 90)));
    tester.view.physicalSize = const Size(2340, 1080);
    await shot('xmas_menu', screen(5, data(speed: 90)));
    XvSettings.previewMenu = null;
    tester.view.physicalSize = const Size(1080, 2340);
    await shot('wire_p', screen(4, data(speed: 90)));
    await shot('wire_p_cam', screen(4, data(cam: true, speed: 62, limit: 50)));
    tester.view.physicalSize = const Size(2340, 1080);
    await shot('glass_cam', screen(0, data(cam: true, speed: 62, limit: 50)));
    await shot('neon_cam', screen(2, data(cam: true, speed: 62, limit: 50)));
  });
}
