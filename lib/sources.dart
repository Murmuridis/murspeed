import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';

const _ua = 'MurSpeed/1.0 (personal Android app)';

// ---------------------------------------------------------------------------
// OpenStreetMap: стационарные камеры и ограничение скорости (Overpass API)
// ---------------------------------------------------------------------------
class OsmSource {
  static const _endpoints = [
    'https://overpass.private.coffee/api/interpreter',
    'https://overpass.kumi.systems/api/interpreter',
    'https://overpass-api.de/api/interpreter',
    'https://overpass.openstreetmap.fr/api/interpreter',
  ];
  static const _radius = 6000; // м
  static const _refreshAfter = 4000.0; // м от центра прошлой загрузки

  List<Hazard> items = [];
  double? _cLat, _cLon;
  bool _busy = false;
  DateTime _lastTry = DateTime.fromMillisecondsSinceEpoch(0);
  String status = 'OSM: ждёт GPS';

  // ограничение скорости
  int? limit;
  DateTime _limitAt = DateTime.fromMillisecondsSinceEpoch(0);
  double? _limLat, _limLon;
  bool _limBusy = false;

  Future<void> loadCache(SharedPreferences p) async {
    final s = p.getString('osm_cache');
    if (s == null) return;
    try {
      final j = jsonDecode(s) as Map<String, dynamic>;
      _cLat = (j['lat'] as num).toDouble();
      _cLon = (j['lon'] as num).toDouble();
      items = (j['items'] as List)
          .map((e) => Hazard.fromJson(e as Map<String, dynamic>))
          .toList();
      status = 'OSM: ${items.length} (кэш)';
    } catch (_) {}
  }

  /// Возвращает true, если список камер обновился.
  Future<bool> maybeRefresh(double lat, double lon, SharedPreferences p) async {
    if (_busy) return false;
    if (_cLat != null &&
        distanceM(_cLat!, _cLon!, lat, lon) < _refreshAfter) {
      return false;
    }
    if (DateTime.now().difference(_lastTry).inSeconds < 30) return false;
    _busy = true;
    _lastTry = DateTime.now();
    status = 'OSM: загружаю камеры…';
    try {
      final q = '[out:json][timeout:25];('
          'node["highway"="speed_camera"](around:$_radius,$lat,$lon);'
          'node["enforcement"~"^(maxspeed|average_speed|traffic_signals)\$"](around:$_radius,$lat,$lon);'
          ');out body;';
      final body = await _overpass(q);
      if (body == null) {
        status = 'OSM: нет связи${items.isEmpty ? '' : ' (кэш ${items.length})'}';
        return false;
      }
      final head = body.trimLeft();
      if (!head.startsWith('{')) {
        final text = head
            .replaceAll(RegExp(r'<[^>]*>'), ' ')
            .replaceAll(RegExp(r'\s+'), ' ')
            .trim();
        final i = text.indexOf('Error');
        final msg = i >= 0 ? text.substring(i) : text;
        status = 'OSM: ${msg.length > 160 ? msg.substring(0, 160) : msg}';
        return false;
      }
      final decoded = jsonDecode(body) as Map<String, dynamic>;
      final remark = decoded['remark']?.toString();
      final els = (decoded['elements'] as List?) ?? [];
      if (els.isEmpty && remark != null) {
        final r = remark.length > 70 ? remark.substring(0, 70) : remark;
        status = 'OSM: сервер: $r';
        return false;
      }
      final out = <Hazard>[];
      final seen = <String>{};
      for (final e in els) {
        final m = e as Map<String, dynamic>;
        if (m['type'] != 'node') continue;
        final tags = (m['tags'] as Map?)?.cast<String, dynamic>() ?? {};
        final id = 'osm${m['id']}';
        if (!seen.add(id)) continue;
        final enf = tags['enforcement']?.toString();
        final red = enf == 'traffic_signals';
        out.add(Hazard(
          id: id,
          lat: (m['lat'] as num).toDouble(),
          lon: (m['lon'] as num).toDouble(),
          kind: red ? HazardKind.redLight : HazardKind.camera,
          label: red ? 'Камера на светофоре' : 'Камера скорости',
          source: 'osm',
          maxspeed: _parseSpeed(tags['maxspeed']?.toString()),
          direction: _parseDir(
              (tags['direction'] ?? tags['camera:direction'])?.toString()),
        ));
      }
      items = out;
      _cLat = lat;
      _cLon = lon;
      status = 'OSM: ${items.length}';
      await p.setString(
          'osm_cache',
          jsonEncode({
            'lat': lat,
            'lon': lon,
            'items': items.map((h) => h.toJson()).toList(),
          }));
      return true;
    } catch (e) {
      final t = e.toString().replaceAll(RegExp(r'\s+'), ' ');
      status = 'OSM: ошибка ${t.length > 80 ? t.substring(0, 80) : t}';
      return false;
    } finally {
      _busy = false;
    }
  }

  /// Ограничение скорости на текущей дороге. Возвращает true, если значение изменилось.
  Future<bool> maybeLimit(double lat, double lon) async {
    if (_limBusy) return false;
    final now = DateTime.now();
    final moved = _limLat == null
        ? 1e9
        : distanceM(_limLat!, _limLon!, lat, lon);
    if (now.difference(_limitAt).inSeconds < 15 || moved < 100) return false;
    _limBusy = true;
    _limitAt = now;
    _limLat = lat;
    _limLon = lon;
    try {
      final q = '[out:json][timeout:10];'
          'way(around:25,$lat,$lon)["highway"]["maxspeed"];out tags 5;';
      final body = await _overpass(q);
      if (body == null) return false;
      final els = (jsonDecode(body)['elements'] as List?) ?? [];
      int? found;
      for (final e in els) {
        final tags = ((e as Map)['tags'] as Map?)?.cast<String, dynamic>();
        final v = _parseSpeed(tags?['maxspeed']?.toString());
        if (v != null) {
          found = v;
          break;
        }
      }
      if (found != limit) {
        limit = found;
        return true;
      }
      return false;
    } catch (_) {
      return false;
    } finally {
      _limBusy = false;
    }
  }

  Future<String?> _overpass(String query) async {
    String? lastBad;
    for (final url in _endpoints) {
      try {
        final r = await http
            .post(Uri.parse(url),
                headers: {'User-Agent': _ua},
                body: {'data': query})
            .timeout(const Duration(seconds: 30));
        if (r.statusCode == 200) {
          final t = utf8.decode(r.bodyBytes);
          if (t.trimLeft().startsWith('{')) {
            // сервер иногда отвечает JSON с пустым списком и текстом ошибки
            final j = jsonDecode(t);
            final empty = j is Map && ((j['elements'] as List?)?.isEmpty ?? true);
            if (!(empty && j['remark'] != null)) return t;
          }
          lastBad = t;
        }
      } catch (_) {}
    }
    return lastBad;
  }

  static int? _parseSpeed(String? s) {
    if (s == null) return null;
    final m = RegExp(r'^\s*(\d{2,3})\s*(mph)?').firstMatch(s);
    if (m == null) return null;
    final v = int.parse(m.group(1)!);
    return m.group(2) != null ? (v * 1.609).round() : v;
  }

  static double? _parseDir(String? s) {
    if (s == null) return null;
    final v = double.tryParse(s.trim());
    if (v == null || v < 0 || v > 360) return null;
    return v;
  }
}
