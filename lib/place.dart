import 'dart:convert';

import 'package:http/http.dart' as http;

import 'models.dart';
import 'sources.dart';

/// Населённый пункт по координатам (Nominatim, данные OpenStreetMap).
/// Запрос — только после 1,5 км пути и не чаще раза в 45 секунд.
class PlaceSource {
  String? _town;
  double? _lat, _lon;
  DateTime _try = DateTime(2000);
  bool _busy = false;

  /// Название или null, если место неизвестно или мы уже далеко от последнего ответа.
  String? townAt(double lat, double lon) =>
      _lat != null && distanceM(_lat!, _lon!, lat, lon) < 5000 ? _town : null;

  static String? parse(Map j) {
    final a = j['address'];
    if (a is! Map) return null;
    for (final k in const ['city', 'town', 'village', 'hamlet', 'municipality']) {
      final v = a[k]?.toString().trim() ?? '';
      if (v.isNotEmpty) return v;
    }
    return null;
  }

  void set(String? town, double lat, double lon) {
    _town = town;
    _lat = lat;
    _lon = lon;
  }

  Future<bool> tick(double lat, double lon) async {
    final now = DateTime.now();
    if (_busy || now.difference(_try).inSeconds < 45) return false;
    if (_lat != null && distanceM(_lat!, _lon!, lat, lon) < 1500) return false;
    _busy = true;
    _try = now;
    try {
      final r = await http.get(
        Uri.parse('https://nominatim.openstreetmap.org/reverse?format=jsonv2&zoom=13&lat=${lat.toStringAsFixed(4)}&lon=${lon.toStringAsFixed(4)}'),
        headers: {'User-Agent': kUserAgent},
      ).timeout(const Duration(seconds: 15));
      if (r.statusCode != 200) return false;
      set(parse(jsonDecode(utf8.decode(r.bodyBytes)) as Map), lat, lon);
      return true;
    } catch (_) {
      return false;
    } finally {
      _busy = false;
    }
  }
}
