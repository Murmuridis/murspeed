import 'dart:convert';

import 'models.dart';

const _defaultLabels = {
  HazardKind.camera: 'Камера скорости',
  HazardKind.redLight: 'Камера на светофоре',
  HazardKind.police: 'Полиция / мобильный пост',
  HazardKind.average: 'Контроль средней скорости',
};

String kindName(HazardKind k) => _defaultLabels[k]!;

int? parseSpeed(String? s) {
  if (s == null) return null;
  final m = RegExp(r'^\s*(\d{2,3})\s*(mph)?').firstMatch(s);
  if (m == null) return null;
  final v = int.parse(m.group(1)!);
  return m.group(2) != null ? (v * 1.609).round() : v;
}

double? parseDir(String? s) {
  if (s == null) return null;
  final v = double.tryParse(s.trim());
  if (v == null || v < 0 || v > 360) return null;
  return v;
}

double? _num(String? x) =>
    x == null ? null : double.tryParse(x.trim().replaceAll(',', '.'));

/// Собирает точку из набора тегов (OSM, свойства GeoJSON, колонки CSV).
Hazard? hazardFromTags(String id, double lat, double lon,
    Map<String, dynamic> tags, HazardKind def, String sourceId) {
  if (lat.isNaN || lon.isNaN || lat.abs() > 90 || lon.abs() > 180) return null;
  String t(String k) => (tags[k] ?? '').toString();
  final enf = t('enforcement');
  final text =
      '${t('type')} ${t('kind')} ${t('category')} ${t('name')} ${t('desc')}'
          .toLowerCase();
  var kind = def;
  final cls = t('class'); // MapAtlas Camera Index
  if (cls == 'signal') {
    kind = HazardKind.redLight;
  } else if (cls == 'corridor') {
    kind = HazardKind.average;
  } else if (cls == 'spot' || cls == 'adaptive') {
    kind = HazardKind.camera;
  } else if (enf == 'traffic_signals' ||
      RegExp(r'red.?light|rood|feu|светофор|rotlicht').hasMatch(text)) {
    kind = HazardKind.redLight;
  } else if (enf == 'average_speed' ||
      RegExp(r'average|section|traject|tronçon|средн|abschnitt')
          .hasMatch(text)) {
    kind = HazardKind.average;
  } else if (RegExp(r'police|politie|полиц|mobile|мобил').hasMatch(text)) {
    kind = HazardKind.police;
  }
  if (tags['reportedInactive'] == true) return null;
  var maxspeed = parseSpeed(t('limitKph')) ??
      parseSpeed(t('limitMaxKph')) ??
      parseSpeed(t('maxspeed')) ??
      parseSpeed(t('speed')) ??
      parseSpeed(t('limit')) ??
      parseSpeed(t('vmax'));
  if (maxspeed == null) {
    final m = RegExp(r'[\(@_ -](\d{2,3})\)?\s*(km/?h|kph)?\s*$')
        .firstMatch(t('name').trim());
    final v = m == null ? null : int.parse(m.group(1)!);
    if (v != null && v >= 20 && v <= 140) maxspeed = v;
  }
  final dir = parseDir(t('direction')) ??
      parseDir(t('camera:direction')) ??
      parseDir(t('heading')) ??
      parseDir(t('bearing'));
  return Hazard(
    id: id,
    lat: lat,
    lon: lon,
    kind: kind,
    label: _defaultLabels[kind]!,
    source: sourceId,
    maxspeed: maxspeed,
    direction: dir,
  );
}

/// Определяет формат сам: GeoJSON / Overpass JSON, GPX, CSV.
List<Hazard> parseCameras(String text,
    {required String sourceId,
    required HazardKind defaultKind,
    bool lonFirst = false}) {
  final s = text.trimLeft();
  if (s.startsWith('{') || s.startsWith('[')) {
    return _parseJson(s, sourceId, defaultKind);
  }
  if (s.startsWith('<')) return _parseGpx(s, sourceId, defaultKind);
  return _parseCsv(s, sourceId, defaultKind, lonFirst);
}

List<Hazard> _parseJson(String s, String sid, HazardKind def) {
  final j = jsonDecode(s);
  final out = <Hazard>[];

  void addPoint(dynamic co, Map<String, dynamic> props, String id) {
    if (co is List && co.length >= 2 && co[0] is num && co[1] is num) {
      final h = hazardFromTags(id, (co[1] as num).toDouble(),
          (co[0] as num).toDouble(), props, def, sid);
      if (h != null) out.add(h);
    }
  }

  void addFeature(Map f, int i) {
    final g = f['geometry'];
    final props = (f['properties'] as Map?)?.cast<String, dynamic>() ??
        <String, dynamic>{};
    if (g is! Map) return;
    final type = g['type'];
    final c = g['coordinates'];
    if (type == 'Point') {
      addPoint(c, props, '$sid:$i');
    } else if (type == 'LineString' && c is List && c.isNotEmpty) {
      addPoint(c.first, props, '$sid:$i'); // начало участка
    } else if (type == 'MultiPoint' && c is List) {
      for (var k = 0; k < c.length; k++) {
        addPoint(c[k], props, '$sid:$i.$k');
      }
    }
  }

  if (j is Map && j['elements'] is List) {
    for (final e in j['elements'] as List) {
      if (e is Map && e['lat'] is num && e['lon'] is num) {
        final tags = (e['tags'] as Map?)?.cast<String, dynamic>() ??
            <String, dynamic>{};
        final h = hazardFromTags('$sid:${e['id']}', (e['lat'] as num).toDouble(),
            (e['lon'] as num).toDouble(), tags, def, sid);
        if (h != null) out.add(h);
      }
    }
  } else if (j is Map && j['features'] is List) {
    final f = j['features'] as List;
    for (var i = 0; i < f.length; i++) {
      if (f[i] is Map) addFeature(f[i] as Map, i);
    }
  } else if (j is Map && j['type'] == 'Feature') {
    addFeature(j, 0);
  } else if (j is List) {
    for (var i = 0; i < j.length; i++) {
      final e = j[i];
      if (e is! Map) continue;
      final lat = _num((e['lat'] ?? e['latitude'])?.toString());
      final lon = _num((e['lon'] ?? e['lng'] ?? e['longitude'])?.toString());
      if (lat == null || lon == null) continue;
      final h = hazardFromTags(
          '$sid:$i', lat, lon, e.cast<String, dynamic>(), def, sid);
      if (h != null) out.add(h);
    }
  }
  return out;
}

String _unescape(String s) => s
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&quot;', '"')
    .replaceAll('&apos;', "'")
    .replaceAll('&amp;', '&');

List<Hazard> _parseGpx(String s, String sid, HazardKind def) {
  final out = <Hazard>[];
  final re = RegExp(r'<wpt\b([^>]*?)(/>|>(.*?)</wpt>)', dotAll: true);
  var i = 0;
  for (final m in re.allMatches(s)) {
    final attrs = m.group(1) ?? '';
    final body = m.group(3) ?? '';
    final lat = _num(RegExp(r'lat\s*=\s*"([^"]+)"').firstMatch(attrs)?.group(1));
    final lon = _num(RegExp(r'lon\s*=\s*"([^"]+)"').firstMatch(attrs)?.group(1));
    i++;
    if (lat == null || lon == null) continue;
    String tag(String n) {
      final x = RegExp('<$n[^>]*>(.*?)</$n>', dotAll: true).firstMatch(body);
      return x == null ? '' : _unescape(x.group(1)!.trim());
    }

    final h = hazardFromTags('$sid:$i', lat, lon,
        {'name': tag('name'), 'desc': tag('desc'), 'type': tag('type')}, def, sid);
    if (h != null) out.add(h);
  }
  return out;
}

String _delim(String l) {
  if (l.contains(';')) return ';';
  if (l.contains('\t')) return '\t';
  return ',';
}

List<String> _splitCsv(String line, String d) {
  final out = <String>[];
  final sb = StringBuffer();
  var q = false;
  for (var i = 0; i < line.length; i++) {
    final c = line[i];
    if (c == '"') {
      if (q && i + 1 < line.length && line[i + 1] == '"') {
        sb.write('"');
        i++;
      } else {
        q = !q;
      }
    } else if (c == d && !q) {
      out.add(sb.toString());
      sb.clear();
    } else {
      sb.write(c);
    }
  }
  out.add(sb.toString());
  return out;
}

List<Hazard> _parseCsv(String text, String sid, HazardKind def, bool lonFirst) {
  final lines = text
      .split(RegExp(r'\r?\n'))
      .where((l) => l.trim().isNotEmpty && !l.trimLeft().startsWith('#'))
      .toList();
  if (lines.isEmpty) return [];
  final d = _delim(lines.first);
  final head =
      _splitCsv(lines.first, d).map((e) => e.trim().toLowerCase()).toList();
  final headerless = _num(head.first) != null;

  int idx(List<String> names) {
    for (final n in names) {
      final i = head.indexOf(n);
      if (i >= 0) return i;
    }
    return -1;
  }

  int iLat, iLon, iName, iType, iSpeed, iDir;
  if (headerless) {
    iLon = lonFirst ? 0 : 1;
    iLat = lonFirst ? 1 : 0;
    iName = head.length > 2 && _num(head[2]) == null ? 2 : -1;
    iType = -1;
    iSpeed = -1;
    iDir = -1;
  } else {
    iLat = idx(['lat', 'latitude', 'y', 'breedtegraad']);
    iLon = idx(['lon', 'lng', 'long', 'longitude', 'x', 'lengtegraad']);
    iName = idx(['name', 'naam', 'title', 'description', 'desc']);
    iType = idx(['type', 'kind', 'category']);
    iSpeed = idx(['maxspeed', 'speed', 'limit', 'vmax']);
    iDir = idx(['direction', 'dir', 'heading', 'bearing']);
  }
  if (iLat < 0 || iLon < 0) return [];

  String col(List<String> c, int i) => i >= 0 && i < c.length ? c[i] : '';
  final out = <Hazard>[];
  for (var r = headerless ? 0 : 1; r < lines.length; r++) {
    final c = _splitCsv(lines[r], d);
    final lat = _num(col(c, iLat));
    final lon = _num(col(c, iLon));
    if (lat == null || lon == null) continue;
    final h = hazardFromTags(
        '$sid:$r',
        lat,
        lon,
        {
          'name': col(c, iName),
          'type': col(c, iType),
          'maxspeed': col(c, iSpeed),
          'direction': col(c, iDir),
        },
        def,
        sid);
    if (h != null) out.add(h);
  }
  return out;
}
