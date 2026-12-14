import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fuel_api.dart';

final kDefaultPlace = Place(51.6167, 5.5486, 'Veghel (по умолчанию)');

class FuelState extends ChangeNotifier {
  FuelState(this.prefs) {
    fuel = prefs.getString('fuel_fuel') ?? '95';
    radius = prefs.getInt('fuel_r') ?? 10;
    sortByDist = prefs.getBool('fuel_sortDist') ?? false;
    nav = prefs.getString('fuel_nav') ?? 'ask';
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

  late String fuel; // 95 | e10 | e5
  late int radius;
  late bool sortByDist;
  late String nav; // ask | waze | google
  Place? fixedPlace; // null — GPS

  Place? center;
  StationsResult? data;
  Refs? refs;
  bool loading = false;
  String? error;
  String? notice;

  static const radii = [5, 10, 15, 25, 50];

  void setFuel(String v) {
    fuel = v;
    prefs.setString('fuel_fuel', v);
    load();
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
    loading = true;
    error = null;
    notice = null;
    notifyListeners();
    try {
      center = await _locate();
      notifyListeners();
      final c = center!;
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

  /// Оценка цены: 0 — дёшево, 1 — средне, 2 — дорого, -1 — нет цены.
  int Function(double?) get tier {
    final ps = priced.map((s) => s.price!).toList()..sort();
    if (ps.isEmpty) return (_) => -1;
    double q(double f) =>
        ps[(f * ps.length).floor().clamp(0, ps.length - 1)];
    final a = q(0.33), b = q(0.66);
    return (p) => p == null ? -1 : (p <= a ? 0 : (p <= b ? 1 : 2));
  }

  /// Оценка станции: для индикативных цен ANWB берём уровень ANWB (как на их карте),
  /// иначе — по месту цены среди станций в списке.
  int tierOf(Station s) {
    if (!s.exact && s.price != null && s.tier != null && s.tier! >= 1 && s.tier! <= 3) {
      return s.tier! - 1;
    }
    return tier(s.price);
  }
}
