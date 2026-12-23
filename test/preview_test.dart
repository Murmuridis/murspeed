// Рендерит альбомные виды «Радара» в PNG (2340x1080) для сверки с макетами.
// Запуск: flutter test test/preview_test.dart  → папка preview/
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:murspeed/xv/compass_tape.dart';
import 'package:murspeed/xv/xv_screen.dart';
import 'package:murspeed/cam_fullscreen.dart';
import 'package:murspeed/designs.dart';
import 'package:murspeed/models.dart';
import 'package:murspeed/radar_family.dart';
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

    DesignData data({bool cam = false, double speed = 0, int? limit, String? road}) => DesignData(
          road: road,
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
