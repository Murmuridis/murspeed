import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

import 'alerts.dart';
import 'models.dart';
import 'settings.dart';
import 'sources.dart';

class DriveController extends ChangeNotifier {
  DriveController(this.settings, this.osm, this.waze, this.alerts);

  final Settings settings;
  final OsmSource osm;
  final WazeSource waze;
  final AlertService alerts;

  double speedKmh = 0;
  double? heading;
  Position? pos;
  Hazard? target;
  double? targetDist;
  double warnDist = 500;
  String gpsStatus = 'GPS: ищу…';
  String? fatal;

  StreamSubscription<Position>? _sub;
  Timer? _wazeTimer;
  final Set<String> _warned = {};

  int? get limit => osm.limit;
  bool get overLimit => limit != null && speedKmh > limit! + 2;

  Future<void> start() async {
    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) {
      perm = await Geolocator.requestPermission();
    }
    if (perm == LocationPermission.denied ||
        perm == LocationPermission.deniedForever) {
      fatal = 'Нет доступа к геолокации. Разреши её в настройках Android.';
      notifyListeners();
      return;
    }
    if (!await Geolocator.isLocationServiceEnabled()) {
      fatal = 'Включи геолокацию (GPS) на телефоне.';
      notifyListeners();
      return;
    }

    final settingsAndroid = AndroidSettings(
      accuracy: LocationAccuracy.bestForNavigation,
      distanceFilter: 0,
      intervalDuration: const Duration(seconds: 1),
      foregroundNotificationConfig: const ForegroundNotificationConfig(
        notificationTitle: 'МурСкорость',
        notificationText: 'Слежение за скоростью и камерами',
        enableWakeLock: true,
      ),
    );
    _sub = Geolocator.getPositionStream(locationSettings: settingsAndroid)
        .listen(_onPosition, onError: (e) {
      gpsStatus = 'GPS: ошибка';
      notifyListeners();
    });

    _wazeTimer = Timer.periodic(const Duration(seconds: 30), (_) => _pollWaze());
  }

  Future<void> _pollWaze() async {
    final p = pos;
    if (!settings.waze) {
      waze.items = [];
      waze.status = 'Waze: выкл';
      notifyListeners();
      return;
    }
    if (p == null) return;
    await waze.fetch(p.latitude, p.longitude);
    notifyListeners();
  }

  Future<void> onSettingsChanged() => _pollWaze();

  void _onPosition(Position p) {
    final firstFix = pos == null;
    pos = p;
    final v = p.speed.isNaN || p.speed < 0 ? 0.0 : p.speed;
    speedKmh = v * 3.6 < 2 ? 0.0 : v * 3.6;
    if (speedKmh >= 8 && p.heading >= 0 && !p.heading.isNaN) {
      heading = p.heading;
    }
    gpsStatus = p.accuracy > 50
        ? 'GPS: слабый (±${p.accuracy.round()} м)'
        : 'GPS: ок';

    if (firstFix) _pollWaze();
    osm.maybeRefresh(p.latitude, p.longitude, settings.prefs).then((changed) {
      if (changed) notifyListeners();
    });
    osm.maybeLimit(p.latitude, p.longitude).then((changed) {
      if (changed) notifyListeners();
    });

    _evaluate(p);
    notifyListeners();
  }

  List<Hazard> _all() {
    final out = <Hazard>[...osm.items];
    for (final w in waze.items) {
      if (w.kind != HazardKind.police) {
        // не дублируем камеру, которая уже есть в OSM
        final dup = osm.items.any(
            (o) => distanceM(o.lat, o.lon, w.lat, w.lon) < 80);
        if (dup) continue;
      }
      out.add(w);
    }
    return out;
  }

  void _evaluate(Position p) {
    final v = p.speed.isNaN ? 0.0 : math.max(0.0, p.speed);
    warnDist = math.min(1500.0,
        math.max(settings.warnMeters.toDouble(), v * 14));

    Hazard? best;
    var bestD = double.infinity;
    final canJudgeDirection = speedKmh >= 8 && heading != null;

    for (final h in _all()) {
      final d = distanceM(p.latitude, p.longitude, h.lat, h.lon);
      if (d > warnDist * 1.6) {
        _warned.remove(h.id);
        continue;
      }
      if (d > warnDist) continue;
      if (!canJudgeDirection) continue; // стоим — не предупреждаем
      final brg = bearingDeg(p.latitude, p.longitude, h.lat, h.lon);
      if (angleDiff(brg, heading!) > 50) continue; // не по ходу движения
      if (h.direction != null && angleDiff(heading!, h.direction!) > 100) {
        continue; // камера смотрит в другую сторону
      }
      if (d < bestD) {
        bestD = d;
        best = h;
      }
    }

    target = best;
    targetDist = best == null ? null : bestD;

    if (best != null && !_warned.contains(best.id) && speedKmh >= 10) {
      _warned.add(best.id);
      alerts.warn(_phrase(best, bestD));
    }
  }

  String labelOf(Hazard h) =>
      settings.franceMode ? 'Зона опасности' : h.label;

  String _phrase(Hazard h, double d) {
    final m = math.max(50, (d / 50).round() * 50);
    final what = settings.franceMode
        ? 'Зона опасности'
        : switch (h.kind) {
            HazardKind.police => 'Впереди полиция',
            HazardKind.redLight => 'Камера на светофоре',
            HazardKind.camera => 'Камера',
          };
    var s = '$what через $m метров';
    final lim = h.maxspeed;
    if (lim != null) {
      s += ', ограничение $lim';
      if (speedKmh > lim + 3) s += ', снизьте скорость';
    } else if (overLimit) {
      s += ', вы превышаете скорость';
    }
    return s;
  }

  Future<void> testAlert() =>
      alerts.warn(settings.franceMode
          ? 'Зона опасности через 400 метров'
          : 'Камера через 400 метров, ограничение 50');

  @override
  void dispose() {
    _sub?.cancel();
    _wazeTimer?.cancel();
    super.dispose();
  }
}
