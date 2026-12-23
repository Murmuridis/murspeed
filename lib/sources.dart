import 'dart:convert';
import 'dart:math' as math;

import 'package:http/http.dart' as http;

import 'models.dart';
import 'parsers.dart';

const kUserAgent =
    'MurSpeed/1.2 (Android; +https://github.com/Murmuridis/murspeed)';

/// Запросы к Overpass API (данные OpenStreetMap). Если один сервер недоступен
/// или отвечает ошибкой, пробуется следующий.
/// Короткое сообщение, когда все серверы OpenStreetMap заняты.
const kOsmBusy = 'Серверы OpenStreetMap временно перегружены. Повторю сам через 10 минут, '
    'остальные источники камер работают.';

class Overpass {
  static const endpoints = [
    'https://overpass-api.de/api/interpreter',
    'https://lz4.overpass-api.de/api/interpreter',
    'https://z.overpass-api.de/api/interpreter',
    'https://overpass.private.coffee/api/interpreter',
    'https://overpass.kumi.systems/api/interpreter',
    'https://maps.mail.ru/osm/tools/overpass/api/interpreter',
  ];

  /// Сервер, ответивший «слишком часто» или «перегружен», временно не трогаем.
  static final Map<String, DateTime> _coolUntil = {};

  static void _cool(String host, int sec) =>
      _coolUntil[host] = DateTime.now().add(Duration(seconds: sec));

  static Future<Map<String, dynamic>> run(String query,
      {int timeoutSec = 30}) async {
    final errs = <String>[];
    String? lastMsg;
    String prevHost = '';
    var tried = 0;
    for (final url in endpoints) {
      if (lastMsg != null) errs.add('$prevHost: $lastMsg');
      lastMsg = null;
      prevHost = Uri.parse(url).host;
      final until = _coolUntil[prevHost];
      if (until != null && DateTime.now().isBefore(until)) continue;
      tried++;
      try {
        final r = await http
            .post(Uri.parse(url),
                headers: {
                  'User-Agent': kUserAgent,
                  'Accept': 'application/json',
                },
                body: {'data': query})
            .timeout(Duration(seconds: timeoutSec));
        if (r.statusCode != 200) {
          _cool(prevHost, r.statusCode == 429 ? 180 : 300);
          lastMsg = 'HTTP ${r.statusCode}'
              '${r.statusCode == 429 ? ' (слишком часто)' : r.statusCode == 403 ? ' (запрещено)' : r.statusCode == 504 || r.statusCode == 502 ? ' (перегружен)' : ''}';
          continue;
        }
        final t = utf8.decode(r.bodyBytes);
        final head = t.trimLeft();
        if (!head.startsWith('{')) {
          lastMsg = _htmlError(head);
          _cool(prevHost, 300);
          continue;
        }
        final j = jsonDecode(t) as Map<String, dynamic>;
        final els = (j['elements'] as List?) ?? [];
        final remark = j['remark']?.toString();
        if (els.isEmpty && remark != null) {
          lastMsg = remark;
          continue;
        }
        return j;
      } catch (e) {
        lastMsg = shortNetError(e);
        _cool(prevHost, 120);
      }
    }
    if (lastMsg != null) errs.add('$prevHost: $lastMsg');
    if (tried == 0) throw kOsmBusy;
    throw errs.isEmpty ? 'нет связи' : kOsmBusy;
  }

  /// Короткое человеческое описание сетевой ошибки.
  static String shortNetError(Object e) {
    final t = e.toString();
    if (t.contains('TimeoutException')) return 'не ответил вовремя';
    if (t.contains('Network is unreachable')) return 'сеть недоступна';
    if (t.contains('Failed host lookup')) return 'адрес не найден (DNS)';
    if (t.contains('Connection refused')) return 'соединение отклонено';
    if (t.contains('Connection reset')) return 'соединение сброшено';
    if (t.contains('HandshakeException') || t.contains('CERTIFICATE')) {
      return 'ошибка сертификата';
    }
    return t.length > 60 ? t.substring(0, 60) : t;
  }

  static String _htmlError(String head) {
    final text = head
        .replaceAll(RegExp(r'<[^>]*>'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (text.contains('osm3s_osm_base') || text.contains('Dispatcher')) {
      return 'база на сервере недоступна';
    }
    if (text.contains('timeout') || text.contains('Timeout')) {
      return 'сервер перегружен';
    }
    final i = text.indexOf('Error');
    final msg = i >= 0 ? text.substring(i) : text;
    return msg.length > 160 ? msg.substring(0, 160) : msg;
  }

  static String cameraQuery(String selector,
          {String prefix = '', int timeout = 25}) =>
      '[out:json][timeout:$timeout];$prefix('
      'node["highway"="speed_camera"]$selector;'
      'node["enforcement"~"^(maxspeed|average_speed|traffic_signals)\$"]$selector;'
      ');out body;';

  static Future<List<Hazard>> around(
      double lat, double lon, int radiusM, String sid) async {
    final j = await run(cameraQuery('(around:$radiusM,$lat,$lon)'));
    return _fromElements(j, sid);
  }

  static Future<List<Hazard>> country(String iso, String sid) async {
    final code = iso.toUpperCase().replaceAll(RegExp(r'[^A-Z]'), '');
    final j = await run(
        cameraQuery('(area.a)',
            prefix: 'area["ISO3166-1"="$code"]["admin_level"="2"]->.a;',
            timeout: 180),
        timeoutSec: 200);
    return _fromElements(j, sid);
  }

  static List<Hazard> _fromElements(Map<String, dynamic> j, String sid) {
    final out = <Hazard>[];
    for (final e in (j['elements'] as List? ?? [])) {
      if (e is! Map || e['type'] != 'node') continue;
      final tags = (e['tags'] as Map?)?.cast<String, dynamic>() ??
          <String, dynamic>{};
      final h = hazardFromTags(
          '$sid:${e['id']}',
          (e['lat'] as num).toDouble(),
          (e['lon'] as num).toDouble(),
          tags,
          HazardKind.camera,
          sid);
      if (h != null) out.add(h);
    }
    return out;
  }
}

/// Ограничение скорости на текущей дороге (OSM): ближайшая дорога в точке,
/// теги maxspeed, zone:maxspeed и типы вида «NL:urban».
class SpeedLimitSource {
  int? limit;
  String? road; // «A2», «N65» или название улицы
  String? _roadNext;

  /// Номер дороги (A/N важнее европейского E), иначе название улицы.
  static String? roadFromTags(Map tags) {
    final refs = [
      for (final r in (tags['ref']?.toString() ?? '').split(';'))
        if (r.trim().isNotEmpty) r.trim().replaceAll(' ', ''),
    ];
    if (refs.isNotEmpty) return refs.firstWhere((r) => !r.startsWith('E'), orElse: () => refs.first);
    final n = tags['name']?.toString().trim() ?? '';
    return n.isEmpty ? null : n;
  }

  /// Меняем дорогу только после двух одинаковых замеров подряд:
  /// иначе на мостах и перекрёстках мелькало бы чужое название.
  bool setRoad(String? r) {
    if (r == road) {
      _roadNext = r;
      return false;
    }
    if (r != _roadNext) {
      _roadNext = r;
      return false;
    }
    road = r;
    return true;
  }

  DateTime _at = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _hit = DateTime.fromMillisecondsSinceEpoch(0);
  double? _lat, _lon;
  bool _busy = false;

  static const _roads = {
    'motorway', 'motorway_link', 'trunk', 'trunk_link', 'primary',
    'primary_link', 'secondary', 'secondary_link', 'tertiary', 'tertiary_link',
    'unclassified', 'residential', 'living_street', 'service', 'road',
  };

  /// Значение из тегов дороги или null.
  static int? fromTags(Map tags) {
    String? g(String k) => tags[k]?.toString();
    final direct = parseSpeed(g('maxspeed')) ??
        parseSpeed(g('maxspeed:forward')) ??
        parseSpeed(g('maxspeed:backward'));
    if (direct != null) return direct;
    // зона: «NL:30», «DE:30»
    final z = RegExp(r':(\d{2,3})$').firstMatch(g('zone:maxspeed') ?? '');
    if (z != null) return int.parse(z.group(1)!);
    // обозначения без числа: «NL:urban», «FR:rural»
    final t = (g('maxspeed') ?? g('maxspeed:type') ?? g('source:maxspeed') ?? '')
        .toLowerCase();
    if (t.endsWith(':urban') || t.endsWith(':zone30')) {
      return t.endsWith('zone30') ? 30 : 50;
    }
    if (t == 'nl:rural' || t == 'fr:rural') return 80;
    if (t == 'nl:motorway' || t == 'fr:motorway') return 130;
    return null;
  }

  /// Расстояние от точки до отрезка, метры.
  static double _segM(double lat, double lon, double a1, double o1, double a2,
      double o2) {
    const k = 111320.0;
    final cx = k * math.cos(lat * math.pi / 180);
    final ky = k;
    double x(double o) => (o - lon) * cx;
    double y(double a) => (a - lat) * ky;
    final px1 = x(o1), py1 = y(a1), px2 = x(o2), py2 = y(a2);
    final dx = px2 - px1, dy = py2 - py1;
    final l2 = dx * dx + dy * dy;
    var t = l2 == 0 ? 0.0 : (-(px1 * dx + py1 * dy)) / l2;
    t = t.clamp(0.0, 1.0);
    final qx = px1 + t * dx, qy = py1 + t * dy;
    return math.sqrt(qx * qx + qy * qy);
  }

  // дороги вокруг последней загрузки: запрос в OSM раз на ~700 м пути, а не каждые 10 с
  List<(Map, List)> _ways = [];
  double? _wLat, _wLon;
  DateTime _wTry = DateTime.fromMillisecondsSinceEpoch(0);
  static const _wR = 1200; // радиус загрузки, м

  Future<void> _loadWays(double lat, double lon) async {
    final now = DateTime.now();
    if (now.difference(_wTry).inSeconds < 60) return; // после неудачи не чаще раза в минуту
    _wTry = now;
    final re = _roads.join('|');
    final j = await Overpass.run(
        '[out:json][timeout:25];'
        'way(around:$_wR,$lat,$lon)["highway"~"^($re)\$"];out tags geom qt;',
        timeoutSec: 30);
    final out = <(Map, List)>[];
    for (final e in (j['elements'] as List? ?? [])) {
      final m = e as Map;
      out.add(((m['tags'] as Map?) ?? const {}, (m['geometry'] as List?) ?? const []));
    }
    _ways = out;
    _wLat = lat;
    _wLon = lon;
  }

  /// true, если значение изменилось
  Future<bool> maybeLimit(double lat, double lon) async {
    if (_busy) return false;
    final now = DateTime.now();
    final moved = _lat == null ? 1e9 : distanceM(_lat!, _lon!, lat, lon);
    if (now.difference(_at).inSeconds < 3 || moved < 25) return false;
    _busy = true;
    _at = now;
    _lat = lat;
    _lon = lon;
    try {
      if (_wLat == null || distanceM(_wLat!, _wLon!, lat, lon) > _wR - 500) {
        try {
          await _loadWays(lat, lon);
        } catch (_) {
          if (_wLat == null || distanceM(_wLat!, _wLon!, lat, lon) > _wR) return false;
        }
      }
      int? found;
      String? name;
      var best = 30.0; // дальше 30 м от дороги — не считаем
      for (final w in _ways) {
        final geom = w.$2;
        for (var i = 0; i + 1 < geom.length; i++) {
          final p = geom[i] as Map, q = geom[i + 1] as Map;
          final pa = (p['lat'] as num).toDouble(), po = (p['lon'] as num).toDouble();
          if ((pa - lat).abs() > 0.01 || (po - lon).abs() > 0.015) continue;
          final dd = _segM(lat, lon, pa, po, (q['lat'] as num).toDouble(), (q['lon'] as num).toDouble());
          if (dd < best) {
            best = dd;
            found = fromTags(w.$1);
            name = roadFromTags(w.$1);
          }
        }
      }
      final roadChanged = setRoad(name);
      if (found != null) _hit = now;
      if (found == null && limit != null && now.difference(_hit).inSeconds < 60) {
        return roadChanged;
      }
      if (found != limit) {
        limit = found;
        return true;
      }
      return roadChanged;
    } catch (_) {
      return false;
    } finally {
      _busy = false;
    }
  }
}
