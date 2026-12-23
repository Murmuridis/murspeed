import 'dart:convert';
import 'dart:math' as math;

import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';
import 'sources.dart';

/// Положение на линии участка.
class LinePos {
  const LinePos(this.s, this.lateral, this.bearing, this.over);
  final double s; // метров от въезда; меньше нуля — ещё не въехали
  final double lateral; // метров в сторону от линии
  final double bearing; // направление дороги в этом месте
  final double over; // метров за выездом
}

/// Участок контроля средней скорости: въезд, выезд и линия дороги между ними.
class SpeedSection {
  SpeedSection({required this.id, required this.name, required this.line, required this.exact, this.maxspeed, this.conditional, this.devices = const []})
      : cum = _cumulate(line);

  final String id, name;
  final List<(double, double)> line; // от въезда к выезду
  final bool exact; // false — дороги в данных нет, известны только въезд и выезд
  final int? maxspeed;
  final String? conditional; // «130 @ (19:00-06:00)»
  final List<(double, double)> devices;
  final List<double> cum;

  double get length => cum.last;
  (double, double) get start => line.first;
  double get startBearing => bearingDeg(line[0].$1, line[0].$2, line[1].$1, line[1].$2);

  static List<double> _cumulate(List<(double, double)> l) {
    final out = <double>[0];
    for (var i = 1; i < l.length; i++) {
      out.add(out.last + distanceM(l[i - 1].$1, l[i - 1].$2, l[i].$1, l[i].$2));
    }
    return out;
  }

  /// Лимит с учётом простого расписания; сложные условия не разбираем — остаётся основной.
  int? limitAt(DateTime t) {
    final m = RegExp(r'^\s*(\d{2,3})\s*@\s*\(?\s*(\d{1,2}):(\d{2})\s*-\s*(\d{1,2}):(\d{2})\s*\)?\s*$').firstMatch(conditional ?? '');
    if (m == null) return maxspeed;
    int g(int i) => int.parse(m.group(i)!);
    final a = g(2) * 60 + g(3), b = g(4) * 60 + g(5), n = t.hour * 60 + t.minute;
    final inside = a <= b ? (n >= a && n < b) : (n >= a || n < b);
    return inside ? g(1) : maxspeed;
  }

  /// Ближайшее место на линии. [from]/[to] ограничивают поиск, если линия проходит рядом с собой.
  LinePos project(double lat, double lon, {double? from, double? to}) {
    const k = 111320.0;
    final cx = k * math.cos(lat * math.pi / 180);
    LinePos? best;
    for (var i = 0; i + 1 < line.length; i++) {
      if (from != null && cum[i + 1] < from) continue;
      if (to != null && cum[i] > to) break;
      final x1 = (line[i].$2 - lon) * cx, y1 = (line[i].$1 - lat) * k;
      final x2 = (line[i + 1].$2 - lon) * cx, y2 = (line[i + 1].$1 - lat) * k;
      final dx = x2 - x1, dy = y2 - y1, l2 = dx * dx + dy * dy;
      if (l2 == 0) continue;
      var t = -(x1 * dx + y1 * dy) / l2;
      // первый отрезок продолжаем назад, последний — вперёд
      if (t < 0 && i > 0) t = 0;
      if (t > 1 && i + 2 < line.length) t = 1;
      final qx = x1 + t * dx, qy = y1 + t * dy;
      final lat2 = math.sqrt(qx * qx + qy * qy);
      if (best == null || lat2 < best.lateral) {
        final seg = cum[i + 1] - cum[i];
        final s = cum[i] + t * seg;
        best = LinePos(math.min(s, length), lat2, (math.atan2(dx, dy) * 180 / math.pi + 360) % 360, math.max(0, s - length));
      }
    }
    return best ?? const LinePos(0, double.infinity, 0, 0);
  }

  Map<String, dynamic> toJson() => {
        'id': id, 'name': name, 'exact': exact, 'max': maxspeed, 'cond': conditional,
        'line': [for (final p in line) ...[p.$1, p.$2]],
        'dev': [for (final p in devices) ...[p.$1, p.$2]],
      };

  static List<(double, double)> _pts(dynamic l) => [
        for (var i = 0; i + 1 < (l as List).length; i += 2) ((l[i] as num).toDouble(), (l[i + 1] as num).toDouble()),
      ];

  factory SpeedSection.fromJson(Map j) => SpeedSection(
      id: j['id'], name: j['name'], exact: j['exact'], maxspeed: j['max'], conditional: j['cond'], line: _pts(j['line']), devices: _pts(j['dev']));

  /// Участок из отношения OpenStreetMap (out body geom) или null, если его нельзя измерить.
  static SpeedSection? fromRelation(Map e) {
    (double, double)? pt(Map m) => m['lat'] is num && m['lon'] is num ? ((m['lat'] as num).toDouble(), (m['lon'] as num).toDouble()) : null;
    final tags = (e['tags'] as Map?) ?? const {};
    (double, double)? a, b;
    final dev = <(double, double)>[];
    var ways = <List<(double, double)>>[];
    for (final m in (e['members'] as List? ?? const [])) {
      m as Map;
      final role = m['role'];
      if (m['type'] == 'node') {
        final p = pt(m);
        if (p == null) continue;
        if (role == 'from') a ??= p;
        if (role == 'to') b ??= p;
        if (role == 'device') dev.add(p);
      } else if (m['type'] == 'way') {
        final g = [for (final q in (m['geometry'] as List? ?? const [])) if (q is Map && pt(q) != null) pt(q)!];
        if (g.length > 1) ways.add(g);
      }
    }
    if (a == null) return null;
    double d((double, double) p, (double, double) q) => distanceM(p.$1, p.$2, q.$1, q.$2);
    if (b == null) {
      // выезд не отмечен: берём самую дальнюю рамку с камерой
      for (final q in dev) {
        if (d(a, q) > 300 && (b == null || d(a, q) > d(a, b))) b = q;
      }
    }
    final first = ways.isEmpty ? null : ways.first;
    // склеиваем куски дороги по совпадающим концам
    while (ways.length > 1) {
      var bd = 30.0, bi = -1, bj = -1, bc = 0;
      for (var i = 0; i < ways.length; i++) {
        for (var j = i + 1; j < ways.length; j++) {
          final x = ways[i], y = ways[j];
          final v = [d(x.last, y.first), d(y.last, x.first), d(x.last, y.last), d(x.first, y.first)];
          for (var c = 0; c < 4; c++) {
            if (v[c] < bd) (bd, bi, bj, bc) = (v[c], i, j, c);
          }
        }
      }
      if (bi < 0) break;
      final x = ways[bi], y = ways[bj];
      final merged = switch (bc) {
        0 => [...x, ...y.skip(1)],
        1 => [...y, ...x.skip(1)],
        2 => [...x, ...y.reversed.skip(1)],
        _ => [...x.reversed, ...y.skip(1)],
      };
      ways = [for (var i = 0; i < ways.length; i++) if (i != bi && i != bj) ways[i], merged];
    }
    int? max;
    final mm = RegExp(r'^\s*(\d{2,3})\s*$').firstMatch(tags['maxspeed']?.toString() ?? '');
    if (mm != null) max = int.parse(mm.group(1)!);
    SpeedSection make(List<(double, double)> l, bool ex) => SpeedSection(
        id: '${e['id']}', name: tags['name']?.toString() ?? '', line: l, exact: ex, maxspeed: max,
        conditional: tags['maxspeed:conditional']?.toString(), devices: dev);

    SpeedSection? tryLine(List<(double, double)> l) {
      var s = make(l, true);
      var pa = s.project(a!.$1, a.$2);
      if (pa.lateral > 60) return null;
      if (b != null) {
        var pb = s.project(b.$1, b.$2);
        if (pb.lateral > 60) return null;
        if (pb.s + pb.over < pa.s) {
          s = make(l.reversed.toList(), true);
          pa = s.project(a.$1, a.$2);
          pb = s.project(b.$1, b.$2);
        }
        final cut = _cut(s, pa, a, pb, b);
        // разрыв в данных: линия короче расстояния по прямой
        if (cut.length < 2) return null;
        final r = make(cut, true);
        return r.length < d(a, b) * 0.95 || r.length < 150 ? null : r;
      }
      // выезд не отмечен: направление берём у самой дороги, конец — конец линии
      if (first != null) {
        final p1 = s.project(first.first.$1, first.first.$2), p2 = s.project(first.last.$1, first.last.$2);
        if (p2.s < p1.s) {
          s = make(l.reversed.toList(), true);
          pa = s.project(a.$1, a.$2);
        }
      }
      final cut = _cut(s, pa, a, null, null);
      if (cut.length < 2) return null;
      final r = make(cut, true);
      return r.length < 150 ? null : r;
    }

    for (final w in ways) {
      final r = tryLine(w);
      if (r != null) return r;
    }
    if (b == null || d(a, b) < 150) return null;
    return make([a, b], false);
  }

  static List<(double, double)> _cut(SpeedSection s, LinePos pa, (double, double) a, LinePos? pb, (double, double)? b) => [
        a,
        for (var i = 0; i < s.line.length; i++)
          if (s.cum[i] > pa.s + 1 && (pb == null || s.cum[i] < pb.s - 1)) s.line[i],
        if (b != null) b,
      ];
}

/// Что показать на панели.
class SectionView {
  const SectionView({required this.avg, required this.limit, required this.leftKm, required this.frac, this.advice, this.early = false, this.done = false});
  final int avg;
  final int? limit;
  final double leftKm, frac;
  final int? advice; // «не быстрее» — чтобы к выезду уложиться; null — нельзя или не нужно
  final bool early, done; // early — средняя ещё не показательна
  bool get over => limit != null && avg > limit!;
}

/// Считает среднюю на участке: длина пройденного пути, делённая на время от въезда.
class SectionTracker {
  SpeedSection? cur;
  late DateTime _in;
  double _s = 0, _gone = 0, _elapsed = 0;
  int _off = 0;
  double? _lat, _lon;
  DateTime? _at;
  /// Въезд сразу за концом текущего участка (на A2 они идут подряд): отдельно не предупреждаем.
  bool continues(Hazard h) {
    final c = cur;
    return c != null && h.id.startsWith('section:') && distanceM(c.line.last.$1, c.line.last.$2, h.lat, h.lon) < 150;
  }

  (SpeedSection, double, DateTime)? _done; // участок, средняя, когда

  void reset() {
    cur = null;
    _done = null;
  }

  void update(double lat, double lon, double? heading, double speedKmh, DateTime now, List<SpeedSection> all) {
    final v = math.max(speedKmh / 3.6, 0.5);
    final step = _lat == null ? 0.0 : distanceM(_lat!, _lon!, lat, lon);
    final dt = _at == null ? 0.0 : now.difference(_at!).inMilliseconds / 1000;
    _lat = lat;
    _lon = lon;
    _at = now;
    final c = cur;
    if (c != null) {
      _gone += step;
      final p = c.project(lat, lon, from: _s - 200, to: _s + dt * 60 + 200);
      final elapsed = now.difference(_in).inMilliseconds / 1000;
      if (p.s >= c.length - 0.5 && p.lateral < 80 && p.over < 500) {
        final t = math.max(elapsed - p.over / v, 1.0);
        _done = (c, (c.exact ? c.length : math.max(_gone - p.over, c.length)) / t * 3.6, now);
        cur = null;
      } else {
        // без линии дороги отклонение от прямой ни о чём не говорит
        final far = c.exact ? p.lateral > 60 : _gone > c.length * 2 + 1500;
        _off = far ? _off + 1 : 0;
        if (_off >= 4 || (c.exact && p.s < _s - 100) || elapsed > 5400) {
          cur = null; // съехали
        } else if (!far) {
          _s = math.max(_s, p.s);
          _elapsed = elapsed;
        }
      }
    }
    if (cur != null || heading == null || speedKmh < 15) return;
    SpeedSection? best;
    LinePos? bp;
    for (final s in all) {
      if ((s.start.$1 - lat).abs() > 0.003 || (s.start.$2 - lon).abs() > 0.006) continue;
      final p = s.project(lat, lon, to: 200);
      if (p.s <= 0 || p.s > 150 || p.lateral > 35 || angleDiff(p.bearing, heading) > (s.exact ? 40 : 70)) continue;
      if (bp == null || p.lateral < bp.lateral) {
        best = s;
        bp = p;
      }
    }
    if (best == null) return;
    cur = best;
    _s = _gone = bp!.s;
    _elapsed = bp.s / v;
    _in = now.subtract(Duration(milliseconds: (_elapsed * 1000).round()));
    _off = 0;
  }

  /// [k] — перевод км/ч в единицы экрана.
  SectionView? view(DateTime now, {double k = 1}) {
    int? lim(SpeedSection s) {
      final l = s.limitAt(now);
      return l == null ? null : (l * k).round();
    }

    final f = _done;
    if (f != null && now.difference(f.$3).inMilliseconds < 5000) {
      return SectionView(avg: (f.$2 * k).round(), limit: lim(f.$1), leftKm: 0, frac: 1, done: true);
    }
    final c = cur;
    if (c == null) return null;
    final path = c.exact ? _s : _gone;
    final avg = (path / math.max(_elapsed, 0.5) * 3.6 * k).round();
    final left = math.max(0.0, c.length - _s);
    final l = lim(c);
    int? advice;
    if (l != null && avg > l && left > 0) {
      // сколько секунд ещё есть, чтобы средняя на выезде была не выше лимита
      final spare = (path + left) / (l / k / 3.6) - _elapsed;
      final need = spare <= 0 ? 0.0 : left / spare * 3.6 * k;
      final r = (need / 5).floor() * 5;
      if (r >= l * 0.6) advice = math.min(r, l);
    }
    return SectionView(avg: avg, limit: l, leftKm: left / 1000 * k, frac: (_s / c.length).clamp(0.0, 1.0), advice: advice, early: path < 150);
  }
}

/// Участки вокруг: загружаются из OpenStreetMap раз в неделю или через 30 км пути.
class SectionStore {
  SectionStore(this._p) {
    try {
      final j = jsonDecode(_p.getString(_key) ?? 'null');
      if (j is Map) _set([for (final e in j['s'] as List) SpeedSection.fromJson(e as Map)], (j['lat'] as num).toDouble(), (j['lon'] as num).toDouble(), DateTime.fromMillisecondsSinceEpoch(j['t'] as int));
    } catch (_) {}
  }
  static const _key = 'sections_v1';
  final SharedPreferences _p;
  List<SpeedSection> all = [];
  double? _lat, _lon;
  DateTime _at = DateTime(2000), _try = DateTime(2000);
  bool _busy = false;

  void _set(List<SpeedSection> l, double lat, double lon, DateTime t) {
    all = l;
    _lat = lat;
    _lon = lon;
    _at = t;
  }

  Future<void> tick(double lat, double lon) async {
    final now = DateTime.now();
    final fresh = _lat != null && distanceM(_lat!, _lon!, lat, lon) < 30000 && now.difference(_at).inDays < 7;
    if (_busy || fresh || now.difference(_try).inMinutes < 5) return;
    _busy = true;
    _try = now;
    try {
      final j = await Overpass.run('[out:json][timeout:60];relation(around:60000,$lat,$lon)["enforcement"="average_speed"];out body geom;', timeoutSec: 70);
      final out = <SpeedSection>[];
      for (final e in (j['elements'] as List? ?? const [])) {
        try {
          final s = SpeedSection.fromRelation(e as Map);
          if (s != null) out.add(s);
        } catch (_) {}
        await Future<void>.delayed(Duration.zero); // не подвешиваем экран
      }
      _set(out, lat, lon, now);
      await _p.setString(_key, jsonEncode({'lat': lat, 'lon': lon, 't': now.millisecondsSinceEpoch, 's': [for (final s in out) s.toJson()]}));
    } catch (_) {
      // останутся прежние участки, повтор через 5 минут
    } finally {
      _busy = false;
    }
  }

  /// Въезды — как камеры: предупреждают заранее.
  Iterable<Hazard> starts(DateTime now) => all.map((s) => Hazard(
      id: 'section:${s.id}', lat: s.start.$1, lon: s.start.$2, kind: HazardKind.average,
      label: 'Контроль средней скорости', source: 'osm', maxspeed: s.limitAt(now), direction: s.startBearing));

  /// Точка уже представлена участком: камера с его рамки или отметка «середина участка».
  bool covers(Hazard h, double? heading) {
    if (heading == null || (h.kind != HazardKind.average && h.kind != HazardKind.camera) || h.id.startsWith('section:')) return false;
    for (final s in all) {
      final dLat = s.length / 111000 + 0.002;
      if ((s.start.$1 - h.lat).abs() > dLat || (s.start.$2 - h.lon).abs() > dLat * 2.2) continue;
      final p = s.project(h.lat, h.lon);
      if (p.s < -60 || p.over > 60 || angleDiff(p.bearing, heading) > 60) continue;
      if (h.kind == HazardKind.average && s.exact && p.lateral < 80) return true;
      if (s.devices.any((d) => distanceM(d.$1, d.$2, h.lat, h.lon) < 25)) return true;
    }
    return false;
  }
}
