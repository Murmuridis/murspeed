import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fuel_api.dart';
import 'sources.dart' show Overpass;

/// Парковка из OpenStreetMap (amenity=parking).
class Parking {
  Parking(this.lat, this.lng, this.name, this.fee, this.capacity, this.kind,
      {this.charge, this.website, this.hours, this.operator, this.maxstay, this.phone});
  final double lat;
  final double lng;
  final String name;
  final String? fee; // yes | no | null
  final String? capacity;
  final String? kind; // surface | multi-storey | underground | …
  final String? charge; // тариф, например «2 EUR/hour»
  final String? website;
  final String? hours; // opening_hours
  final String? operator;
  final String? maxstay;
  final String? phone;
}

final kDefaultPlace = Place(51.6167, 5.5486, 'Veghel (по умолчанию)');

class FuelState extends ChangeNotifier {
  FuelState(this.prefs) {
    fuel = 'e10'; // приложение показывает только 95 E10
    radius = prefs.getInt('fuel_r') ?? 10;
    sortByDist = prefs.getBool('fuel_sortDist') ?? false;
    nav = prefs.getString('fuel_nav') ?? 'ask';
    showBest = prefs.getBool('fuel_showBest') ?? false;
    themeMode = prefs.getString('fuel_theme') ?? 'auto';
    showParking = prefs.getBool('fuel_parking') ?? false;
    final p = prefs.getString('fuel_place');
    if (p != null) {
      try {
        final m = jsonDecode(p) as Map<String, dynamic>;
        fixedPlace = Place((m['lat'] as num).toDouble(),
            (m['lng'] as num).toDouble(), m['name'].toString());
      } catch (_) {}
    }
  }

  final SharedPreferences prefs;

  late String fuel; // всегда e10
  late int radius;
  late bool sortByDist;
  late String nav; // ask | waze | google
  late bool showParking; // слой парковок на карте
  String themeMode = 'auto'; // auto | day | night
  bool get night {
    if (themeMode == 'day') return false;
    if (themeMode == 'night') return true;
    final h = DateTime.now().hour;
    return h < 7 || h >= 19;
  }

  void setThemeMode(String v) {
    themeMode = v;
    prefs.setString('fuel_theme', v);
    notifyListeners();
  }

  late bool showBest; // вкладка «Лучшая цена» (по умолчанию скрыта)
  Place? fixedPlace; // null — GPS

  Place? center;
  StationsResult? data;
  Refs? refs;
  bool loading = false;
  String? error;
  String? notice;

  static const radii = [5, 10, 15, 25, 50];

  // ---- карта: область, на которую сдвинули карту, и фильтр по категории цены ----
  StationsResult? mapData;
  bool areaLoading = false;
  double? _aLat, _aLng;
  int? _aR;

  /// null — все станции, 0 — норма, 1 — средне, 2 — дорого.
  int? mapTier;

  void setMapTier(int? v) {
    mapTier = v;
    notifyListeners();
  }

  List<Station> get mapStations => (mapData ?? data)?.stations ?? const [];

  static double _km(double lat1, double lng1, double lat2, double lng2) {
    const r = 6371.0;
    double rad(double d) => d * math.pi / 180;
    final a = math.pow(math.sin(rad(lat2 - lat1) / 2), 2) +
        math.cos(rad(lat1)) *
            math.cos(rad(lat2)) *
            math.pow(math.sin(rad(lng2 - lng1) / 2), 2);
    return 2 * r * math.asin(math.min(1, math.sqrt(a)));
  }

  /// Подгружает станции для области, на которую сдвинули карту.
  /// Не перезагружает, если центр почти не сдвинулся и масштаб тот же.
  Future<void> loadArea(double lat, double lng, int r) async {
    if (areaLoading) return;
    if (_aLat != null &&
        _km(lat, lng, _aLat!, _aLng!) < _aR! * 0.3 &&
        (r - _aR!).abs() <= _aR! * 0.3) {
      return;
    }
    areaLoading = true;
    notifyListeners();
    try {
      mapData = await Api.stations(lat, lng, r, 'e10');
      _aLat = lat;
      _aLng = lng;
      _aR = r;
    } catch (_) {
      // оставляем прежние станции
    } finally {
      areaLoading = false;
      notifyListeners();
    }
  }

  void _resetArea() {
    mapData = null;
    _aLat = _aLng = _aR = null;
  }

  void setRadius(int v) {
    radius = v;
    prefs.setInt('fuel_r', v);
    load();
  }

  void setSort(bool byDist) {
    sortByDist = byDist;
    prefs.setBool('fuel_sortDist', byDist);
    notifyListeners();
  }

  List<Parking> parkings = const [];
  bool parkingLoading = false;
  double? _pLat, _pLng;
  int? _pR;

  void setShowParking(bool v, {double? lat, double? lng, int? r}) {
    showParking = v;
    prefs.setBool('fuel_parking', v);
    notifyListeners();
    if (v) {
      final c = center ?? kDefaultPlace;
      loadParking(lat ?? c.lat, lng ?? c.lng, r ?? radius, force: true);
    }
  }

  /// Парковки вокруг точки (радиус до 4 км, чтобы запрос был лёгким).
  Future<void> loadParking(double lat, double lng, int rKm, {bool force = false}) async {
    if (!showParking || parkingLoading) return;
    if (!force &&
        _pLat != null &&
        _km(lat, lng, _pLat!, _pLng!) < (_pR! * 0.3) &&
        (rKm - _pR!).abs() <= _pR! * 0.5) {
      return;
    }
    parkingLoading = true;
    notifyListeners();
    try {
      final r = rKm.clamp(1, 4) * 1000;
      final j = await Overpass.run(
          '[out:json][timeout:25];(node["amenity"="parking"](around:$r,$lat,$lng);'
          'way["amenity"="parking"](around:$r,$lat,$lng););out center tags 200;',
          timeoutSec: 30);
      final out = <Parking>[];
      for (final e in (j['elements'] as List? ?? [])) {
        final m = e as Map<String, dynamic>;
        final tags = (m['tags'] as Map?)?.cast<String, dynamic>() ?? {};
        final acc = tags['access']?.toString();
        if (acc == 'private' || acc == 'no') continue;
        final la = (m['lat'] ?? (m['center'] as Map?)?['lat']) as num?;
        final lo = (m['lon'] ?? (m['center'] as Map?)?['lon']) as num?;
        if (la == null || lo == null) continue;
        out.add(Parking(
          la.toDouble(),
          lo.toDouble(),
          (tags['name'] ?? '').toString(),
          tags['fee']?.toString(),
          tags['capacity']?.toString(),
          tags['parking']?.toString(),
          charge: tags['charge']?.toString(),
          website: (tags['website'] ?? tags['contact:website'] ?? tags['url'])?.toString(),
          hours: tags['opening_hours']?.toString(),
          operator: tags['operator']?.toString(),
          maxstay: tags['maxstay']?.toString(),
          phone: (tags['phone'] ?? tags['contact:phone'])?.toString(),
        ));
      }
      out.sort((a, b) => _km(lat, lng, a.lat, a.lng).compareTo(_km(lat, lng, b.lat, b.lng)));
      parkings = out.take(150).toList();
      _pLat = lat;
      _pLng = lng;
      _pR = rKm;
    } catch (_) {
      notice = 'Парковки не загрузились. Попробуйте позже.';
    } finally {
      parkingLoading = false;
      notifyListeners();
    }
  }

  void setShowBest(bool v) {
    showBest = v;
    prefs.setBool('fuel_showBest', v);
    notifyListeners();
  }

  void setNav(String v) {
    nav = v;
    prefs.setString('fuel_nav', v);
    notifyListeners();
  }

  void setPlace(Place? p) {
    fixedPlace = p;
    if (p == null) {
      prefs.remove('fuel_place');
    } else {
      prefs.setString(
          'fuel_place', jsonEncode({'lat': p.lat, 'lng': p.lng, 'name': p.name}));
    }
    load();
  }

  Future<Place> _locate() async {
    if (fixedPlace != null) return fixedPlace!;
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        notice = 'Геолокация выключена — показываю Veghel';
        return kDefaultPlace;
      }
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever) {
        notice = 'Нет доступа к геопозиции — показываю Veghel';
        return kDefaultPlace;
      }
      Position? pos = await Geolocator.getLastKnownPosition();
      final fresh = pos != null &&
          DateTime.now().difference(pos.timestamp).inMinutes < 3;
      if (!fresh) {
        pos = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.medium,
            timeLimit: Duration(seconds: 15),
          ),
        );
      }
      return Place(pos!.latitude, pos.longitude, 'Рядом со мной', gps: true);
    } catch (_) {
      notice = 'Не удалось определить место — показываю Veghel';
      return kDefaultPlace;
    }
  }

  Future<void> load() async {
    _resetArea();
    loading = true;
    error = null;
    notice = null;
    notifyListeners();
    try {
      center = await _locate();
      notifyListeners();
      final c = center!;
      // Виджет на рабочем столе берёт отсюда последнюю известную позицию.
      prefs.setString('fuel_lastPos', '${c.lat},${c.lng}');
      final results = await Future.wait<Object?>([
        Api.stations(c.lat, c.lng, radius, fuel),
        Api.refs(fuel).then<Refs?>((r) => r).catchError((_) => null),
      ]);
      data = results[0] as StationsResult;
      refs = results[1] as Refs?;
    } catch (e) {
      error = e is String ? e : 'нет связи с сервером';
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  List<Station> get stations => data?.stations ?? const [];
  List<Station> get priced => stations.where((s) => s.price != null).toList();

  List<Station> get sorted {
    final l = List<Station>.of(stations);
    if (sortByDist) l.sort((a, b) => a.dist.compareTo(b.dist));
    return l;
  }

  /// Оценка цены: 0 — норма, 1 — средне, 2 — дорого, -1 — нет цены.
  int Function(double?) get tier => tierFor(priced);

  /// То же для произвольного списка станций (например, видимой области карты).
  int Function(double?) tierFor(List<Station> list) {
    final ps = list.where((s) => s.price != null).map((s) => s.price!).toList()..sort();
    if (ps.isEmpty) return (_) => -1;
    double q(double f) =>
        ps[(f * ps.length).floor().clamp(0, ps.length - 1)];
    final a = q(0.33), b = q(0.66);
    return (p) => p == null ? -1 : (p <= a ? 0 : (p <= b ? 1 : 2));
  }

  /// Оценка станции: для индикативных цен ANWB берём уровень ANWB (как на их карте),
  /// иначе — по месту цены среди станций в списке.
  int tierOf(Station s, [int Function(double?)? fn]) {
    if (!s.exact && s.price != null) {
      final b = s.band ?? s.tier;
      if (b != null && b >= 1 && b <= 3) return b - 1;
    }
    return (fn ?? tier)(s.price);
  }
}
