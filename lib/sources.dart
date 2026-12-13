import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';

const _ua = 'MurSpeed/1.0 (personal Android app)';

// ---------------------------------------------------------------------------
// OpenStreetMap: стационарные камеры и ограничение скорости (Overpass API)
// ---------------------------------------------------------------------------
class OsmSource {
  static const _endpoints = [
    'https://overpass-api.de/api/interpreter',
    'https://overpass.kumi.systems/api/interpreter',
  ];
  static const _radius = 10000; // м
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
    if (DateTime.now().difference(_lastTry).inSeconds < 60) return false;
    _busy = true;
    _lastTry = DateTime.now();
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
      final els = (jsonDecode(body)['elements'] as List?) ?? [];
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
    } catch (_) {
      status = 'OSM: ошибка${items.isEmpty ? '' : ' (кэш ${items.length})'}';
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
    for (final url in _endpoints) {
      try {
        final r = await http
            .post(Uri.parse(url),
                headers: {'User-Agent': _ua},
                body: {'data': query})
            .timeout(const Duration(seconds: 30));
        if (r.statusCode == 200) return utf8.decode(r.bodyBytes);
      } catch (_) {}
    }
    return null;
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

// ---------------------------------------------------------------------------
// Waze Live Map: отметки полиции и камер от водителей.
// ВНИМАНИЕ: это неофициальный адрес сайта Waze Live Map. Публичного API у Waze
// нет, формат и доступ могут измениться в любой момент.
// ---------------------------------------------------------------------------
class WazeSource {
  List<Hazard> items = [];
  String status = 'Waze: выкл';
  DateTime? lastOk;

  Future<bool> fetch(double lat, double lon) async {
    const dLat = 0.05; // ~5.5 км
    final dLon = 0.05 / _cosDeg(lat);
    final uri = Uri.https('www.waze.com', '/live-map/api/georss', {
      'top': (lat + dLat).toStringAsFixed(5),
      'bottom': (lat - dLat).toStringAsFixed(5),
      'left': (lon - dLon).toStringAsFixed(5),
      'right': (lon + dLon).toStringAsFixed(5),
      'env': 'row',
      'types': 'alerts',
    });
    try {
      final r = await http.get(uri, headers: {
        'User-Agent':
            'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0 Mobile Safari/537.36',
        'Referer': 'https://www.waze.com/live-map',
        'Accept': 'application/json',
      }).timeout(const Duration(seconds: 15));
      if (r.statusCode != 200) {
        status = 'Waze: нет доступа (${r.statusCode})';
        items = [];
        return true;
      }
      final j = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
      final alerts = (j['alerts'] as List?) ?? [];
      final out = <Hazard>[];
      final now = DateTime.now().millisecondsSinceEpoch;
      for (final a in alerts) {
        final m = a as Map<String, dynamic>;
        final type = (m['type'] ?? '').toString();
        final sub = (m['subtype'] ?? '').toString();
        final isPolice = type == 'POLICE';
        final isCam = type.contains('CAMERA') || sub.contains('CAMERA');
        if (!isPolice && !isCam) continue;
        final pub = (m['pubMillis'] as num?)?.toInt();
        if (pub != null && now - pub > 3 * 3600 * 1000) continue;
        final loc = m['location'] as Map?;
        if (loc == null) continue;
        final id = 'waze${m['uuid'] ?? m['id'] ?? '${loc['x']}_${loc['y']}'}';
        out.add(Hazard(
          id: id,
          lat: (loc['y'] as num).toDouble(),
          lon: (loc['x'] as num).toDouble(),
          kind: isCam ? HazardKind.camera : HazardKind.police,
          label: isCam
              ? 'Камера (Waze)'
              : (sub == 'POLICE_HIDDEN' ? 'Полиция, скрытый пост' : 'Полиция'),
          source: 'waze',
        ));
      }
      items = out;
      lastOk = DateTime.now();
      status = 'Waze: ${out.length}';
      return true;
    } catch (_) {
      status = 'Waze: нет связи';
      return true;
    }
  }

  static double _cosDeg(double lat) {
    final c = math.cos(lat * math.pi / 180);
    return c < 0.1 ? 0.1 : c;
  }
}
