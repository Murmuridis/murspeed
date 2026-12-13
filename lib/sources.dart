import 'dart:convert';

import 'package:http/http.dart' as http;

import 'models.dart';
import 'parsers.dart';

const kUserAgent =
    'MurSpeed/1.2 (Android; +https://github.com/Murmuridis/murspeed)';

/// Запросы к Overpass API (данные OpenStreetMap). Если один сервер недоступен
/// или отвечает ошибкой, пробуется следующий.
class Overpass {
  static const endpoints = [
    'https://overpass-api.de/api/interpreter',
    'https://lz4.overpass-api.de/api/interpreter',
    'https://z.overpass-api.de/api/interpreter',
    'https://overpass.private.coffee/api/interpreter',
    'https://overpass.kumi.systems/api/interpreter',
    'https://maps.mail.ru/osm/tools/overpass/api/interpreter',
  ];

  static Future<Map<String, dynamic>> run(String query,
      {int timeoutSec = 30}) async {
    final errs = <String>[];
    String? lastMsg;
    String prevHost = '';
    for (final url in endpoints) {
      if (lastMsg != null) errs.add('$prevHost: $lastMsg');
      lastMsg = null;
      prevHost = Uri.parse(url).host;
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
          lastMsg = 'HTTP ${r.statusCode}'
              '${r.statusCode == 429 ? ' (слишком часто)' : r.statusCode == 403 ? ' (запрещено)' : r.statusCode == 504 || r.statusCode == 502 ? ' (перегружен)' : ''}';
          continue;
        }
        final t = utf8.decode(r.bodyBytes);
        final head = t.trimLeft();
        if (!head.startsWith('{')) {
          lastMsg = _htmlError(head);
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
      }
    }
    if (lastMsg != null) errs.add('$prevHost: $lastMsg');
    throw errs.isEmpty
        ? 'нет связи'
        : 'Серверы OSM сейчас не отвечают (${errs.length} из ${endpoints.length}), '
            'повторю позже. Камеры из других источников работают.\n'
            '${errs.join('\n')}';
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

/// Ограничение скорости на текущей дороге (OSM, тег maxspeed).
class SpeedLimitSource {
  int? limit;
  DateTime _at = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _hit = DateTime.fromMillisecondsSinceEpoch(0);
  double? _lat, _lon;
  bool _busy = false;

  /// true, если значение изменилось
  Future<bool> maybeLimit(double lat, double lon) async {
    if (_busy) return false;
    final now = DateTime.now();
    final moved =
        _lat == null ? 1e9 : distanceM(_lat!, _lon!, lat, lon);
    if (now.difference(_at).inSeconds < 15 || moved < 100) return false;
    _busy = true;
    _at = now;
    _lat = lat;
    _lon = lon;
    try {
      final j = await Overpass.run(
          '[out:json][timeout:10];'
          'way(around:25,$lat,$lon)["highway"]["maxspeed"];out tags 5;',
          timeoutSec: 12);
      int? found;
      for (final e in (j['elements'] as List? ?? [])) {
        final tags = (e as Map)['tags'] as Map?;
        final v = parseSpeed(tags?['maxspeed']?.toString());
        if (v != null) {
          found = v;
          break;
        }
      }
      if (found != null) _hit = now;
      if (found == null && limit != null && now.difference(_hit).inSeconds < 60) {
        return false;
      }
      if (found != limit) {
        limit = found;
        return true;
      }
      return false;
    } catch (_) {
      return false;
    } finally {
      _busy = false;
    }
  }
}
