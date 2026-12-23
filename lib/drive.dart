import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

import 'alerts.dart';
import 'camera_store.dart';
import 'compass.dart';
import 'fuel_api.dart';
import 'weather.dart';
import 'models.dart';
import 'place.dart';
import 'sections.dart';
import 'settings.dart';
import 'sources.dart';

class Blip {
  Blip(this.hazard, this.dist, this.rel);
  final Hazard hazard;

  /// расстояние, м
  final double dist;

  /// угол относительно курса, градусы (0 = прямо по ходу)
  final double rel;
}

/// Заправка в зоне радара.
class FuelBlip {
  FuelBlip(this.station, this.dist, this.rel, {this.tier, this.best = false});
  final Station station;
  final double dist; // м
  final double rel; // градусы относительно курса
  final int? tier; // 1 — дёшево, 2 — средне, 3 — дорого (среди заправок округи)
  final bool best; // самая дешёвая на радаре
}

class DriveController extends ChangeNotifier {
  DriveController(this.settings, this.store, this.limits, this.alerts);

  final Settings settings;
  final CameraStore store;
  final SpeedLimitSource limits;
  final AlertService alerts;

  double speedKmh = 0;
  /// Курс, который используют радар и фильтр камер.
  double? heading;

  /// Откуда взят курс: 'gps', 'compass' или null.
  String? headingSource;
  double? _gpsHeading;
  final Compass compass = Compass();
  Timer? _compassTimer;
  Position? pos;
  Hazard? target;
  double? targetDist;
  double warnDist = 500;
  List<Blip> blips = [];

  // заправки: те же станции, что во вкладке «Бензин» (сервер MurFuel), обновляются по ходу
  final PlaceSource place = PlaceSource(); // город
  String? get town => pos == null ? null : place.townAt(pos!.latitude, pos!.longitude);
  List<(Hazard, double)> camsAhead = []; // камеры впереди до 1500 м, ближайшие сначала
  final WeatherAhead wx = WeatherAhead(); // погода по курсу
  List<FuelBlip> fuelBlips = [];
  Station? fuel; // ближайшая заправка впереди
  double? fuelDist;
  static const fuelWarnM = 2000.0;
  FuelBlip? fuelNext; // ближайшая открытая заправка впереди до 5 км
  bool get fuelKnown => _st.isNotEmpty;
  List<Station> _st = [];
  double? _stLat, _stLng;
  DateTime _stAt = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _stTry = DateTime.fromMillisecondsSinceEpoch(0);
  bool _stBusy = false;
  bool muted = false;
  String gpsStatus = 'GPS: ищу…';
  String? fatal;

  // поездка
  double tripKm = 0;
  double tripMax = 0;
  double _movingSec = 0;
  Position? _last;
  int get tripSeconds => _movingSec.round();
  final Stopwatch _tripWatch = Stopwatch()..start(); // монотонный таймер поездки
  int get tripElapsed => _tripWatch.elapsed.inSeconds;
  DateTime? lastFixAt; // когда пришла последняя точка GPS
  double get tripAvg => _movingSec > 0 ? tripKm / (_movingSec / 3600) : 0;

  StreamSubscription<Position>? _sub;
  final Set<String> _warned = {};
  DateTime _lastOver = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _lastHaz = DateTime.fromMillisecondsSinceEpoch(0);

  double get radarRange => settings.radarRange.toDouble();
  // участки контроля средней скорости
  late final SectionStore sections = SectionStore(settings.prefs);
  final SectionTracker tracker = SectionTracker();
  bool get _sectionsOn => settings.kindOn(HazardKind.average) && !settings.franceMode;
  SectionView? sectionView(double k) => _sectionsOn ? tracker.view(DateTime.now(), k: k) : null;

  int? get limit => limits.limit;
  String? get road => limits.road;

  /// Насколько превышено ограничение (км/ч), или null, если ограничения нет.
  double? get excess {
    final l = limit;
    final cl = settings.customLimit;
    double? e;
    if (l != null) e = speedKmh - l;
    if (cl > 0) {
      final c = speedKmh - cl;
      e = e == null ? c : math.max(e, c);
    }
    return e;
  }

  /// Ступень превышения: 0 — норма, 1 — лёгкое (цифра красная),
  /// 2 — сильное (красный фон и сигнал).
  int get overLevel {
    final e = excess;
    if (e == null || speedKmh < 5) return 0;
    if (e > settings.majorOver) return 2;
    if (e > settings.tolerance) return 1;
    return 0;
  }

  bool get overLimit => overLevel >= 1;
  bool get overMajor => overLevel >= 2;

  /// Опасности впереди по ходу движения, ближайшие сначала (для «Ленты»).
  List<Blip> get ahead {
    final list = blips
        .where((b) => heading == null || b.rel.abs() <= 60)
        .toList()
      ..sort((a, b) => a.dist.compareTo(b.dist));
    return list.take(5).toList();
  }

  void toggleMute() {
    muted = !muted;
    notifyListeners();
  }

  void resetTrip() {
    tripKm = 0;
    tripMax = 0;
    _movingSec = 0;
    _tripWatch
      ..reset()
      ..start();
    notifyListeners();
  }

  /// В движении верим GPS, на стоянке и медленно — магнитному компасу.
  void _pickHeading() {
    final useCompass = settings.compass &&
        compass.available &&
        (speedKmh < 8 || _gpsHeading == null);
    if (useCompass) {
      heading = compass.heading;
      headingSource = 'compass';
    } else if (_gpsHeading != null) {
      heading = _gpsHeading;
      headingSource = 'gps';
    }
  }

  void _startCompass() {
    compass.start();
    _compassTimer = Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (!settings.compass || speedKmh >= 8) return;
      final before = heading;
      _pickHeading();
      if (heading != before && pos != null) {
        _evaluate(pos!);
        notifyListeners();
      }
    });
  }

  Future<void> start() async {
    _startCompass();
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

    final android = AndroidSettings(
      accuracy: LocationAccuracy.bestForNavigation,
      distanceFilter: 0,
      intervalDuration: const Duration(seconds: 1),
      foregroundNotificationConfig: const ForegroundNotificationConfig(
        notificationTitle: 'Бродячие артисты',
        notificationText: 'Слежение за скоростью и камерами',
        enableWakeLock: true,
      ),
    );
    _sub = Geolocator.getPositionStream(locationSettings: android)
        .listen(_onPosition, onError: (e) {
      gpsStatus = 'GPS: ошибка';
      notifyListeners();
    });
  }

  void _onPosition(Position p) {
    lastFixAt = DateTime.now();
    final v = p.speed.isNaN || p.speed < 0 ? 0.0 : p.speed;
    speedKmh = v * 3.6 < 2 ? 0.0 : v * 3.6;
    if (speedKmh >= 8 && p.heading >= 0 && !p.heading.isNaN) {
      _gpsHeading = p.heading;
    }
    _pickHeading();
    gpsStatus = p.accuracy > 50
        ? 'GPS: слабый (±${p.accuracy.round()} м)'
        : 'GPS: ок';

    // статистика поездки
    final last = _last;
    if (last != null && p.accuracy < 40 && speedKmh >= 3) {
      final d = distanceM(last.latitude, last.longitude, p.latitude, p.longitude);
      final dt = p.timestamp.difference(last.timestamp).inMilliseconds / 1000.0;
      if (d < 200 && dt > 0) {
        tripKm += d / 1000;
        _movingSec += math.min(dt, 5.0);
      }
    }
    if (speedKmh > tripMax) tripMax = speedKmh;
    _last = p;
    pos = p;

    store.autoTick(p.latitude, p.longitude,
        days: settings.autoUpdateDays, radiusKm: settings.nearRadiusKm);
    limits.maybeLimit(p.latitude, p.longitude).then((changed) {
      if (changed) notifyListeners();
    });

    if (_sectionsOn) {
      sections.tick(p.latitude, p.longitude);
      tracker.update(p.latitude, p.longitude, _gpsHeading ?? heading, speedKmh, DateTime.now(), sections.all);
    } else {
      tracker.reset();
    }
    _evaluate(p);
    _updateBlips(p);
    _updateAhead(p);
    _fuelTick(p);
    if (p.accuracy <= 100) {
      place.tick(p.latitude, p.longitude).then((ch) {
        if (ch) notifyListeners();
      });
    }
    wx.tick(p.latitude, p.longitude, heading).then((ch) {
      if (ch) notifyListeners();
    });
    _overspeed();
    notifyListeners();
  }

  bool _near(Hazard h, Position p, double meters) {
    final dLat = meters / 111000.0;
    if ((h.lat - p.latitude).abs() > dLat) return false;
    final cosLat = math.max(0.2, math.cos(p.latitude * math.pi / 180));
    return (h.lon - p.longitude).abs() <= dLat / cosLat;
  }

  /// Точки базы и въезды на участки контроля средней скорости.
  Iterable<Hazard> get _hazards => _sectionsOn ? sections.starts(DateTime.now()).followedBy(store.all) : store.all;

  /// Впереди по ходу движения и смотрит в нашу сторону.
  bool _onWay(Hazard h, Position p) {
    if (angleDiff(bearingDeg(p.latitude, p.longitude, h.lat, h.lon), heading!) > 50) return false;
    return h.direction == null || angleDiff(heading!, h.direction!) <= 100;
  }

  /// Камеры впереди до 1500 м без повторов: одна и та же камера бывает в двух источниках.
  void _updateAhead(Position p) {
    final l = <(Hazard, double)>[];
    if (heading != null) {
      for (final h in _hazards) {
        if (!settings.kindOn(h.kind) || !_near(h, p, 1500)) continue;
        final d = distanceM(p.latitude, p.longitude, h.lat, h.lon);
        if (d > 1500 || !_onWay(h, p)) continue;
        if (_sectionsOn && (tracker.continues(h) || sections.covers(h, heading))) continue;
        l.add((h, d));
      }
    }
    camsAhead = dedupe(l);
  }

  static List<(Hazard, double)> dedupe(List<(Hazard, double)> l) {
    l.sort((a, b) => a.$2.compareTo(b.$2));
    final out = <(Hazard, double)>[];
    for (final x in l) {
      if (!out.any((o) => distanceM(o.$1.lat, o.$1.lon, x.$1.lat, x.$1.lon) < 60)) out.add(x);
      if (out.length == 3) break;
    }
    return out;
  }

  void _evaluate(Position p) {
    final v = p.speed.isNaN ? 0.0 : math.max(0.0, p.speed);
    warnDist = math.min(
        2000.0, math.max(settings.warnMeters.toDouble(), v * settings.warnSeconds));

    Hazard? best;
    var bestD = double.infinity;
    final moving = speedKmh >= 8;
    final canJudge = moving && heading != null;

    for (final h in _hazards) {
      if (!settings.kindOn(h.kind)) continue;
      if (!_near(h, p, warnDist * 1.6)) continue;
      final d = distanceM(p.latitude, p.longitude, h.lat, h.lon);
      if (d > warnDist * 1.6) {
        _warned.remove(h.id);
        continue;
      }
      if (d > warnDist) continue;
      if (!moving) continue; // стоим — не предупреждаем
      if (_sectionsOn && (tracker.continues(h) || sections.covers(h, heading))) continue; // уже учтено участком
      if (settings.directionOnly && canJudge && !_onWay(h, p)) continue;
      if (d < bestD) {
        bestD = d;
        best = h;
      }
    }

    target = best;
    targetDist = best == null ? null : bestD;

    if (best != null && !_warned.contains(best.id) && speedKmh >= 10) {
      _warned.add(best.id);
      if (!muted) {
        _lastHaz = DateTime.now();
        final lim = best.maxspeed ?? limit;
        alerts.warn(Phrases.hazard(settings, best, bestD,
            limit: best.maxspeed,
            slow: lim != null && speedKmh > lim + 3));
      }
    }
  }

  void _updateBlips(Position p) {
    final hd = heading ?? 0;
    final range = radarRange;
    final out = <Blip>[];
    for (final h in _hazards) {
      if (!settings.kindOn(h.kind)) continue;
      if (!_near(h, p, range)) continue;
      final dist = distanceM(p.latitude, p.longitude, h.lat, h.lon);
      if (dist > range) continue;
      if (_sectionsOn && sections.covers(h, heading)) continue;
      out.add(Blip(h, dist, bearingDeg(p.latitude, p.longitude, h.lat, h.lon) - hd));
    }
    blips = out;
  }

  void _fuelTick(Position p) {
    final now = DateTime.now();
    final stale = _stLat == null ||
        distanceM(p.latitude, p.longitude, _stLat!, _stLng!) > 3000 ||
        now.difference(_stAt).inMinutes >= 20;
    if (stale && !_stBusy && now.difference(_stTry).inSeconds >= 60) {
      _stBusy = true;
      _stTry = now;
      Api.stations(p.latitude, p.longitude, 6, 'e10').then((r) {
        _st = r.stations;
        _stLat = p.latitude;
        _stLng = p.longitude;
        _stAt = DateTime.now();
        final cur = pos;
        if (cur != null) _updateFuel(cur);
        notifyListeners();
      }).catchError((_) {}).whenComplete(() => _stBusy = false);
    }
    _updateFuel(p);
  }

  void _updateFuel(Position p) {
    if (!settings.fuelOnRoad) {
      fuelBlips = [];
      fuel = null;
      fuelNext = null;
      fuelDist = null;
      return;
    }
    final hd = heading;
    final range = radarRange;
    // пороги «дёшево / средне / дорого» — по третям цен загруженной округи
    final prices = [for (final s in _st) if (s.price != null) s.price!]..sort();
    int? tierOf(double? v) {
      if (v == null || prices.length < 3) return null;
      final t1 = prices[(prices.length / 3).floor()], t2 = prices[(prices.length * 2 / 3).floor()];
      return v <= t1 ? 1 : (v <= t2 ? 2 : 3);
    }

    final raw = <(Station, double, double)>[];
    Station? best;
    var bestD = double.infinity;
    for (final s in _st) {
      final d = distanceM(p.latitude, p.longitude, s.lat, s.lng);
      if (d > math.max(range, fuelWarnM)) continue;
      final brg = bearingDeg(p.latitude, p.longitude, s.lat, s.lng);
      if (d <= range) raw.add((s, d, brg - (hd ?? 0)));
      if (d <= fuelWarnM && (hd == null || angleDiff(brg, hd) <= 50) && d < bestD) {
        bestD = d;
        best = s;
      }
    }
    FuelBlip? next;
    for (final s in _st) {
      if (s.open == false) continue;
      final d = distanceM(p.latitude, p.longitude, s.lat, s.lng);
      if (d > 5000 || (next != null && d >= next.dist)) continue;
      final brg = bearingDeg(p.latitude, p.longitude, s.lat, s.lng);
      if (hd != null && angleDiff(brg, hd) > 50) continue;
      next = FuelBlip(s, d, brg - (hd ?? 0), tier: tierOf(s.price));
    }
    fuelNext = next;
    double? cheapest;
    for (final r in raw) {
      final v = r.$1.price;
      if (v != null && (cheapest == null || v < cheapest)) cheapest = v;
    }
    var marked = false;
    fuelBlips = [
      for (final r in raw)
        FuelBlip(r.$1, r.$2, r.$3,
            tier: tierOf(r.$1.price),
            best: !marked && raw.length > 1 && r.$1.price != null && r.$1.price == cheapest && (marked = true)),
    ];
    fuel = best;
    fuelDist = best == null ? null : bestD;
  }

  void _overspeed() {
    if (!settings.overspeedAlert || muted || !overMajor) return;
    final now = DateTime.now();
    if (now.difference(_lastOver).inSeconds < 12) return;
    if (now.difference(_lastHaz).inSeconds < 8) return;
    _lastOver = now;
    alerts.warn(Phrases.over(settings.lang));
  }

  String labelOf(Hazard h) =>
      settings.franceMode ? 'Зона опасности' : h.label;

  Future<void> testAlert() => alerts.warn(Phrases.test(settings));

  @override
  void dispose() {
    _sub?.cancel();
    _compassTimer?.cancel();
    compass.stop();
    super.dispose();
  }
}
