import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';
import 'parsers.dart';
import 'sources.dart';

enum SrcType { osmNear, osmCountry, url, file }

class CamSource {
  CamSource({
    required this.id,
    required this.name,
    required this.type,
    this.url = '',
    this.iso = '',
    this.enabled = true,
    this.lonFirst = false,
    this.defaultKind = HazardKind.camera,
    this.updated,
    this.count = 0,
    this.error,
    this.auto = true,
  });

  final String id;
  String name;
  final SrcType type;
  String url;
  String iso;
  bool enabled;
  bool lonFirst;
  HazardKind defaultKind;
  DateTime? updated;
  int count;
  String? error;
  bool auto;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'type': type.index,
        'url': url,
        'iso': iso,
        'enabled': enabled,
        'lonFirst': lonFirst,
        'kind': defaultKind.index,
        'updated': updated?.toIso8601String(),
        'count': count,
        'error': error,
        'auto': auto,
      };

  factory CamSource.fromJson(Map<String, dynamic> j) => CamSource(
        id: j['id'] as String,
        name: j['name'] as String,
        type: SrcType.values[j['type'] as int],
        url: (j['url'] as String?) ?? '',
        iso: (j['iso'] as String?) ?? '',
        enabled: (j['enabled'] as bool?) ?? true,
        lonFirst: (j['lonFirst'] as bool?) ?? false,
        defaultKind: HazardKind.values[(j['kind'] as int?) ?? 0],
        updated: j['updated'] == null
            ? null
            : DateTime.tryParse(j['updated'] as String),
        count: (j['count'] as int?) ?? 0,
        error: j['error'] as String?,
        auto: (j['auto'] as bool?) ?? true,
      );
}

/// Разбирает загруженные байты. Zip-архивы распаковываются: берутся файлы
/// GPX (иначе GeoJSON, иначе CSV), файлы про заправки пропускаются.
List<Hazard> parseBytes(Uint8List bytes, CamSource s) {
  final isZip = bytes.length > 3 && bytes[0] == 0x50 && bytes[1] == 0x4B;
  if (!isZip) {
    return parseCameras(utf8.decode(bytes, allowMalformed: true),
        sourceId: s.id, defaultKind: s.defaultKind, lonFirst: s.lonFirst);
  }
  final arc = ZipDecoder().decodeBytes(bytes);
  final skip = RegExp(r'fuel|gas|station|carbur|tank', caseSensitive: false);
  final groups = <String, List<ArchiveFile>>{'gpx': [], 'json': [], 'csv': []};
  for (final f in arc.files) {
    if (!f.isFile || skip.hasMatch(f.name)) continue;
    final n = f.name.toLowerCase();
    if (n.endsWith('.gpx')) {
      groups['gpx']!.add(f);
    } else if (n.endsWith('.geojson') || n.endsWith('.json')) {
      groups['json']!.add(f);
    } else if (n.endsWith('.csv')) {
      groups['csv']!.add(f);
    }
  }
  final chosen = groups['gpx']!.isNotEmpty
      ? groups['gpx']!
      : groups['json']!.isNotEmpty
          ? groups['json']!
          : groups['csv']!;
  final out = <Hazard>[];
  var n = 0;
  for (final f in chosen) {
    n++;
    out.addAll(parseCameras(
        utf8.decode(f.content as List<int>, allowMalformed: true),
        sourceId: '${s.id}_$n',
        defaultKind: s.defaultKind,
        lonFirst: s.lonFirst));
  }
  return out;
}

/// Набор MapAtlas Camera Index по стране (CC BY 4.0,
/// «MapAtlas / MapMetrics driver reports», https://mapatlas.eu/camera-index).
CamSource mapAtlasSource(String code) => CamSource(
      id: 'mapatlas_${code.toLowerCase()}',
      name: 'MapAtlas: $code',
      type: SrcType.url,
      url: 'https://mapatlas.eu/data/camera-index/$code.geojson',
    );

/// Все источники камер: хранение на диске, обновление из сети, объединение.
class CameraStore extends ChangeNotifier {
  CameraStore(this.prefs);
  final SharedPreferences prefs;

  late Directory _dir;
  List<CamSource> sources = [];
  final Map<String, List<Hazard>> _data = {};
  List<Hazard> all = [];
  final Set<String> busy = {};
  final Map<String, DateTime> _lastTry = {};
  final Set<String> _autoTried = {};

  double? lastLat, lastLon;
  double? _nearLat, _nearLon;

  Future<void> init() async {
    _dir = await getApplicationSupportDirectory();
    final s = prefs.getString('cam_sources');
    if (s != null) {
      try {
        sources = (jsonDecode(s) as List)
            .map((e) => CamSource.fromJson(e as Map<String, dynamic>))
            .toList();
      } catch (_) {}
    }
    if (!sources.any((e) => e.type == SrcType.osmNear)) {
      sources.insert(
          0,
          CamSource(
              id: 'osm_near',
              name: 'OpenStreetMap рядом',
              type: SrcType.osmNear));
    }
    if (!(prefs.getBool('presets_v1') ?? false)) {
      sources.add(CamSource(
        id: 'gatso',
        name: 'Open-GATSO-POI (камеры ЕС, GPX)',
        type: SrcType.url,
        url: 'https://1e1.github.io/Open-GATSO-POI/RELEASES/gpx_files.zip',
      ));
      await prefs.setBool('presets_v1', true);
      await _persist();
    }
    if (!(prefs.getBool('presets_v2') ?? false)) {
      for (final code in const ['NL', 'BE', 'DE', 'FR', 'LU']) {
        sources.add(mapAtlasSource(code));
      }
      await prefs.setBool('presets_v2', true);
      await _persist();
    }
    _nearLat = prefs.getDouble('near_lat');
    _nearLon = prefs.getDouble('near_lon');
    for (final src in sources) {
      await _load(src);
    }
    _rebuild();
  }

  File _file(String id) => File('${_dir.path}/cams_$id.json');

  Future<void> _load(CamSource s) async {
    try {
      final f = _file(s.id);
      if (!await f.exists()) return;
      final list = jsonDecode(await f.readAsString()) as List;
      _data[s.id] =
          list.map((e) => Hazard.fromJson(e as Map<String, dynamic>)).toList();
      s.count = _data[s.id]!.length;
    } catch (_) {}
  }

  Future<void> _save(String id) async {
    try {
      final list = (_data[id] ?? []).map((h) => h.toJson()).toList();
      await _file(id).writeAsString(jsonEncode(list));
    } catch (_) {}
  }

  Future<void> _persist() async {
    await prefs.setString(
        'cam_sources', jsonEncode(sources.map((s) => s.toJson()).toList()));
  }

  void _rebuild() {
    final seen = <String>{};
    final out = <Hazard>[];
    for (final s in sources) {
      if (!s.enabled) continue;
      for (final h in _data[s.id] ?? const <Hazard>[]) {
        // одна и та же камера из двух источников считается один раз
        final key =
            '${(h.lat * 3000).round()}_${(h.lon * 3000).round()}_${h.kind == HazardKind.police ? 'p' : 'c'}';
        if (seen.add(key)) out.add(h);
      }
    }
    all = out;
    notifyListeners();
  }

  // ---- управление списком ----------------------------------------------

  Future<void> addSource(CamSource s) async {
    sources.add(s);
    await _persist();
    notifyListeners();
  }

  Future<void> removeSource(CamSource s) async {
    sources.remove(s);
    _data.remove(s.id);
    try {
      await _file(s.id).delete();
    } catch (_) {}
    await _persist();
    _rebuild();
  }

  Future<void> setEnabled(CamSource s, bool v) async {
    s.enabled = v;
    await _persist();
    _rebuild();
  }

  Future<void> saveEdits() async {
    await _persist();
    notifyListeners();
  }

  // ---- загрузка ----------------------------------------------------------

  /// Запросы к одному серверу идут по очереди: параллельные загрузки mapatlas.eu
  /// сбрасывал («Connection reset by peer»).
  static final Map<String, Future<void>> _hostQueue = {};

  Future<http.Response> _fetch(String url) {
    final host = Uri.parse(url).host;
    final prev = _hostQueue[host] ?? Future<void>.value();
    final done = Completer<void>();
    _hostQueue[host] = done.future;
    return prev.catchError((_) {}).then((_) async {
      try {
        Object? last;
        for (var i = 0; i < 3; i++) {
          if (i > 0) await Future<void>.delayed(Duration(seconds: i * 4));
          try {
            return await http
                .get(Uri.parse(url), headers: {'User-Agent': kUserAgent})
                .timeout(const Duration(seconds: 90));
          } catch (e) {
            last = e; // сеть оборвалась — пробуем ещё раз
          }
        }
        throw last!;
      } finally {
        done.complete();
      }
    });
  }

  /// Загружает/обновляет источник. Ошибка попадает в s.error.
  Future<void> update(CamSource s, {double? lat, double? lon, int radiusKm = 6}) async {
    if (busy.contains(s.id) || s.type == SrcType.file) return;
    busy.add(s.id);
    notifyListeners();
    try {
      List<Hazard> list;
      switch (s.type) {
        case SrcType.osmNear:
          final la = lat ?? lastLat;
          final lo = lon ?? lastLon;
          if (la == null || lo == null) throw 'нет GPS, подожди первую точку';
          list = await Overpass.around(la, lo, radiusKm * 1000, s.id);
          _nearLat = la;
          _nearLon = lo;
          await prefs.setDouble('near_lat', la);
          await prefs.setDouble('near_lon', lo);
        case SrcType.osmCountry:
          list = await Overpass.country(s.iso, s.id);
        case SrcType.url:
          final r = await _fetch(s.url);
          if (r.statusCode != 200) throw 'HTTP ${r.statusCode}';
          if (r.bodyBytes.length > 40 * 1024 * 1024) throw 'файл больше 40 МБ';
          list = parseBytes(r.bodyBytes, s);
          if (list.isEmpty) throw 'в файле нет точек (проверь формат)';
        case SrcType.file:
          return;
      }
      _data[s.id] = list;
      await _save(s.id);
      s.count = list.length;
      s.updated = DateTime.now();
      s.error = null;
      await _persist();
      _rebuild();
    } catch (e) {
      // короткое понятное сообщение; старые точки источника остаются в работе
      final t = (e is String ? e : 'сервер ${Uri.tryParse(s.url)?.host ?? ''}: ${Overpass.shortNetError(e)}')
          .replaceAll(RegExp(r'\s+'), ' ');
      final kept = s.count > 0 ? ' Работают загруженные ранее точки, повторю позже.' : '';
      s.error = (t.length > 300 ? t.substring(0, 300) : t) + kept;
      await _persist();
    } finally {
      busy.remove(s.id);
      notifyListeners();
    }
  }

  /// Импорт из файла: разбираем сразу, возвращаем ошибку или null.
  Future<String?> addFile(CamSource s, Uint8List bytes) async {
    try {
      final list = parseBytes(bytes, s);
      if (list.isEmpty) return 'в файле нет точек (проверь формат)';
      _data[s.id] = list;
      await _save(s.id);
      s.count = list.length;
      s.updated = DateTime.now();
      sources.add(s);
      await _persist();
      _rebuild();
      return null;
    } catch (e) {
      return e.toString();
    }
  }

  Future<void> updateAll({int radiusKm = 6}) async {
    await Future.wait([
      for (final s in List<CamSource>.from(sources))
        if (s.enabled) update(s, radiusKm: radiusKm),
    ]);
  }

  /// Вызывается при движении: подгружает «рядом» и обновляет устаревшие источники.
  void autoTick(double lat, double lon, {required int days, required int radiusKm}) {
    lastLat = lat;
    lastLon = lon;
    final now = DateTime.now();
    for (final s in List<CamSource>.from(sources)) {
      if (!s.enabled || busy.contains(s.id)) continue;
      // после ошибки ждём 10 минут, чтобы не долбить упавшие серверы
      final pause = s.error != null ? 600 : 30;
      if (now.difference(_lastTry[s.id] ?? DateTime.fromMillisecondsSinceEpoch(0)).inSeconds < pause) {
        continue;
      }
      var due = false;
      switch (s.type) {
        case SrcType.osmNear:
          due = _nearLat == null ||
              s.error != null ||
              distanceM(_nearLat!, _nearLon!, lat, lon) > radiusKm * 1000 * 0.6;
        case SrcType.osmCountry:
        case SrcType.url:
          due = s.auto &&
              !_autoTried.contains(s.id) &&
              (s.updated == null ||
                  (days > 0 && now.difference(s.updated!).inDays >= days));
        case SrcType.file:
          due = false;
      }
      if (due) {
        _lastTry[s.id] = now;
        _autoTried.add(s.id);
        unawaited(update(s, lat: lat, lon: lon, radiusKm: radiusKm));
      }
    }
  }

  bool get anyError => sources.any((s) => s.enabled && s.error != null);
}
