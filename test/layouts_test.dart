// Снимки всех 12 видов экрана скорости (альбом и портрет) для обзора.
// Запуск: flutter test test/layouts_test.dart → папка preview/ (layout_NN_land.png, layout_NN_port.png)
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:murspeed/alerts.dart';
import 'package:murspeed/cam_fullscreen.dart';
import 'package:murspeed/camera_store.dart';
import 'package:murspeed/drive.dart';
import 'package:murspeed/fuel_api.dart';
import 'package:murspeed/main.dart';
import 'package:murspeed/models.dart';
import 'package:murspeed/settings.dart';
import 'package:murspeed/sources.dart';
import 'package:murspeed/updater.dart';
import 'package:murspeed/weather.dart';
import 'package:murspeed/xv/xv_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _font(String family, List<String> files) async {
  final l = FontLoader(family);
  for (final f in files) {
    final file = File(f);
    if (file.existsSync()) l.addFont(Future.value(ByteData.sublistView(file.readAsBytesSync())));
  }
  await l.load();
}

class _Alerts implements AlertService {
  @override
  dynamic noSuchMethod(Invocation i) => null;
}

class _Ctrl extends DriveController {
  _Ctrl(super.settings, super.store, super.limits, super.alerts);
  @override
  Future<void> start() async {}
}

Hazard _h(String id, HazardKind k, String label) =>
    Hazard(id: id, lat: 0, lon: 0, kind: k, label: label, source: 'demo', maxspeed: 50);

void main() {
  testWidgets('all layouts', (tester) async {
    final root = Platform.environment['FLUTTER_ROOT'] ?? '';
    final dir = '$root/bin/cache/artifacts/material_fonts';
    await _font('Roboto', ['$dir/Roboto-Light.ttf', '$dir/Roboto-Regular.ttf', '$dir/Roboto-Medium.ttf', '$dir/Roboto-Bold.ttf']);
    await _font('Playfair', ['assets/fonts/PlayfairDisplay-Italic.ttf']);
    await _font('MaterialIcons', ['$dir/MaterialIcons-Regular.otf']);
    for (final ch in ['dev.fluttercommunity.plus/connectivity', 'dev.fluttercommunity.plus/connectivity_status']) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(MethodChannel(ch), (call) async {
        if (call.method == 'check') return ['wifi'];
        return null;
      });
    }
    Directory('preview').createSync(recursive: true);

    // платформенные каналы в тесте молчат
    final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    for (final ch in [
      'flutter.baseflow.com/permissions/methods',
      'dev.fluttercommunity.plus/battery',
      'dev.fluttercommunity.plus/charging',
      'wakelock_plus',
      'flutter_overlay_window',
      'x-slayer/overlay_channel',
    ]) {
      m.setMockMethodCallHandler(MethodChannel(ch), (call) async {
        if (call.method == 'requestPermissions') return {17: 1};
        if (call.method == 'getBatteryLevel') return 79;
        return null;
      });
    }

    SharedPreferences.setMockInitialValues({});
    final settings = Settings();
    await settings.load();
    final store = CameraStore(settings.prefs);
    store.all = List.generate(32105, (i) => _h('c$i', HazardKind.camera, 'Камера скорости'));
    final limits = SpeedLimitSource()
      ..limit = 90
      ..road = 'N65';
    final ctrl = _Ctrl(settings, store, limits, _Alerts());
    final h1 = _h('a', HazardKind.camera, 'Камера скорости');
    final h2 = _h('b', HazardKind.average, 'Средняя скорость');
    ctrl
      ..speedKmh = 84
      ..heading = 285
      ..headingSource = 'gps'
      ..gpsStatus = 'GPS: ок'
      ..blips = [Blip(h1, 1000, -38), Blip(h2, 420, 34)]
      ..camsAhead = [(h2, 620.0), (h1, 1000.0)]
      ..target = h2
      ..targetDist = 620
      ..tripKm = 12.4
      ..lastFixAt = DateTime.now();
    final st = Station(
        id: 'f1', c: 'NL', name: 'Tankstation', brand: 'Shell', addr: '', lat: 0, lng: 0, price: 1.899,
        fuel: 'e10', exact: true, src: 'demo', upd: null, dist: 0.8, open: true);
    final st2 = Station(
        id: 'f2', c: 'NL', name: 'Tankstation', brand: 'Esso', addr: '', lat: 0, lng: 0, price: 2.049,
        fuel: 'e10', exact: true, src: 'demo', upd: null, dist: 1.3, open: true);
    ctrl
      ..fuelBlips = [FuelBlip(st, 800, 12, tier: 1, best: true), FuelBlip(st2, 1300, -20, tier: 3)]
      ..fuel = st
      ..fuelNext = FuelBlip(st, 800, 12, tier: 1)
      ..fuelDist = 800;
    final upd = UpdateService(settings.prefs);
    XvSettings.demo = false;

    Future<void> shot(String name) async {
      ctrl.lastFixAt = DateTime.now().add(const Duration(minutes: 5)); // свежая точка GPS на время снимка
      final key = GlobalKey();
      await tester.pumpWidget(MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(fontFamily: 'Roboto', brightness: Brightness.dark),
        home: RepaintBoundary(key: key, child: DriveScreen(ctrl: ctrl, settings: settings, store: store, upd: upd)),
      ));
      await tester.runAsync(() async {
        final ctx = tester.element(find.byType(DriveScreen));
        for (final a in ['assets/xv/scene01.jpg', 'assets/xv/scene02.jpg', 'assets/xv/sleigh.png', 'assets/xv/snowflake.png']) {
          try {
            await precacheImage(AssetImage(a), ctx);
          } catch (_) {}
        }
        await Future<void>.delayed(const Duration(milliseconds: 500));
      });
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump(const Duration(milliseconds: 50));
      final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(key));
      final bytes = await tester.runAsync(() async {
        final img = await boundary.toImage(pixelRatio: 2.8);
        final bd = await img.toByteData(format: ui.ImageByteFormat.png);
        return bd!.buffer.asUint8List();
      });
      File('preview/$name.png').writeAsBytesSync(bytes!);
    }

    tester.view.devicePixelRatio = 2.8;
    addTearDown(tester.view.reset);
    for (var l = 0; l < 14; l++) {
      settings.put('layout', l);
      final n = l.toString().padLeft(2, '0');
      tester.view.physicalSize = const Size(2340, 1080);
      await shot('layout_${n}_land');
      tester.view.physicalSize = const Size(1080, 2340);
      await shot('layout_${n}_port');
    }
    // предупреждение на весь экран: появляется ближе 500 м и убирается касанием
    settings.put('layout', 0);
    tester.view.physicalSize = const Size(2340, 1080);
    expect(find.byType(CamFullView), findsNothing);
    ctrl.targetDist = 350;
    await shot('full_live');
    expect(find.byType(CamFullView), findsOneWidget);
    await tester.tap(find.byType(CamFullView));
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.byType(CamFullView), findsNothing);
    ctrl.lastFixAt = DateTime.now();
    ctrl.targetDist = 620;
    print('CAMFULL_OK');
    ctrl.wx.points = [
      WxPoint(km: 0, temp: 2, code: 3, precip: 0, snow: 0, wind: 10, gust: 20, visibility: 20000, humidity: 80),
      WxPoint(km: 10, temp: 1, code: 3, precip: 0, snow: 0, wind: 10, gust: 20, visibility: 20000, humidity: 85),
      WxPoint(km: 30, temp: -1, code: 71, precip: 0.3, snow: 0.2, wind: 15, gust: 30, visibility: 3000, humidity: 95),
      WxPoint(km: 60, temp: -3, code: 73, precip: 0.6, snow: 0.5, wind: 20, gust: 40, visibility: 1500, humidity: 96),
    ];
    ctrl.wx.at = DateTime.now();
    // только заправка впереди, камер нет
    ctrl
      ..blips = []
      ..target = null
      ..targetDist = null;
    tester.view.physicalSize = const Size(2340, 1080);
    for (final l in [0, 6, 10, 11]) {
      settings.put('layout', l);
      await shot('fuel_${l.toString().padLeft(2, '0')}');
    }
    await tester.pumpWidget(const SizedBox());
  });
}
