import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

/// Погода в одной точке впереди по курсу.
class WxPoint {
  WxPoint({required this.km, required this.temp, required this.code, required this.precip, required this.snow, required this.wind, required this.gust, required this.visibility, required this.humidity, this.windDir});
  final int km; // 0 — здесь, дальше 10/30/60 км по курсу
  final double? windDir; // откуда дует, градусы
  final double temp, precip, snow, wind, gust, humidity;
  final int code; // WMO weather code
  final double? visibility; // м

  /// Опасность для водителя или null.
  String? get hazard {
    if (code == 56 || code == 57 || code == 66 || code == 67) return 'Ледяной дождь';
    if (temp <= 1.0 && (precip > 0 || snow > 0)) return 'Гололёд';
    if (code >= 71 && code <= 77 || code == 85 || code == 86) return 'Снегопад';
    if (code == 45 || code == 48 || (visibility != null && visibility! < 300)) return 'Туман';
    if (code >= 95) return 'Гроза';
    if (code == 65 || code == 82) return 'Сильный дождь';
    if (gust >= 70) return 'Сильный ветер';
    if (temp <= 1.0 && temp >= -3 && humidity >= 92) return 'Возможен гололёд';
    return null;
  }

  String get text => wxText(code);
  IconData get icon => wxIcon(code);
  String get tempText => '${temp.round() > 0 ? '' : (temp.round() < 0 ? '−' : '')}${temp.round().abs()}°';
}

String wxText(int c) {
  if (c == 0) return 'Ясно';
  if (c <= 2) return 'Переменная облачность';
  if (c == 3) return 'Пасмурно';
  if (c == 45 || c == 48) return 'Туман';
  if (c >= 51 && c <= 55) return 'Морось';
  if (c == 56 || c == 57) return 'Ледяная морось';
  if (c >= 61 && c <= 65) return 'Дождь';
  if (c == 66 || c == 67) return 'Ледяной дождь';
  if (c >= 71 && c <= 77) return 'Снег';
  if (c >= 80 && c <= 82) return 'Ливень';
  if (c == 85 || c == 86) return 'Снегопад';
  if (c >= 95) return 'Гроза';
  return '—';
}

IconData wxIcon(int c) {
  if (c == 0) return Icons.wb_sunny_outlined;
  if (c <= 2) return Icons.wb_cloudy_outlined;
  if (c == 3) return Icons.cloud_outlined;
  if (c == 45 || c == 48) return Icons.foggy;
  if (c >= 71 && c <= 77 || c == 85 || c == 86) return Icons.ac_unit;
  if (c >= 95) return Icons.thunderstorm_outlined;
  if (c >= 51) return Icons.water_drop_outlined;
  return Icons.cloud_outlined;
}

/// Погода по курсу: здесь и в 10, 30, 60 км впереди. Open-Meteo, без ключа.
/// Обновление раз в 10 минут или после 10 км пути.
class WeatherAhead {
  List<WxPoint> points = [];
  DateTime? at;
  double? _lat, _lon;
  DateTime _try = DateTime.fromMillisecondsSinceEpoch(0);
  bool _busy = false;

  /// Ближайшая опасность (сама точка) или null.
  WxPoint? get danger {
    for (final p in points) {
      if (p.hazard != null) return p;
    }
    return null;
  }

  WxPoint? get here => points.isEmpty ? null : points.first;

  static (double, double) _ahead(double lat, double lon, double brg, double km) {
    const r = 6371.0;
    final d = km / r, b = brg * math.pi / 180, f1 = lat * math.pi / 180, l1 = lon * math.pi / 180;
    final f2 = math.asin(math.sin(f1) * math.cos(d) + math.cos(f1) * math.sin(d) * math.cos(b));
    final l2 = l1 + math.atan2(math.sin(b) * math.sin(d) * math.cos(f1), math.cos(d) - math.sin(f1) * math.sin(f2));
    return (f2 * 180 / math.pi, l2 * 180 / math.pi);
  }

  static double _distKm(double a1, double o1, double a2, double o2) {
    final p = math.pi / 180;
    final x = (o2 - o1) * p * math.cos((a1 + a2) / 2 * p), y = (a2 - a1) * p;
    return math.sqrt(x * x + y * y) * 6371;
  }

  /// true — данные обновились.
  Future<bool> tick(double lat, double lon, double? heading) async {
    final now = DateTime.now();
    final stale = at == null || now.difference(at!).inMinutes >= 10 || (_lat != null && _distKm(_lat!, _lon!, lat, lon) > 10);
    if (!stale || _busy || now.difference(_try).inSeconds < 60) return false;
    _busy = true;
    _try = now;
    try {
      final kms = heading == null ? [0] : [0, 10, 30, 60];
      final la = <String>[], lo = <String>[];
      for (final k in kms) {
        final (a, o) = k == 0 ? (lat, lon) : _ahead(lat, lon, heading!, k.toDouble());
        la.add(a.toStringAsFixed(4));
        lo.add(o.toStringAsFixed(4));
      }
      final u = Uri.parse('https://api.open-meteo.com/v1/forecast?latitude=${la.join(',')}&longitude=${lo.join(',')}'
          '&current=temperature_2m,relative_humidity_2m,precipitation,snowfall,weather_code,wind_speed_10m,wind_direction_10m,wind_gusts_10m,visibility'
          '&timezone=auto');
      final r = await http.get(u).timeout(const Duration(seconds: 20));
      if (r.statusCode != 200) return false;
      var j = jsonDecode(r.body);
      final list = j is List ? j : [j];
      final out = <WxPoint>[];
      for (var i = 0; i < list.length && i < kms.length; i++) {
        final c = (list[i] as Map)['current'] as Map;
        double n(String k) => ((c[k] as num?) ?? 0).toDouble();
        out.add(WxPoint(
          km: kms[i],
          temp: n('temperature_2m'),
          humidity: n('relative_humidity_2m'),
          precip: n('precipitation'),
          snow: n('snowfall'),
          code: ((c['weather_code'] as num?) ?? 0).toInt(),
          wind: n('wind_speed_10m'),
          gust: n('wind_gusts_10m'),
          windDir: (c['wind_direction_10m'] as num?)?.toDouble(),
          visibility: (c['visibility'] as num?)?.toDouble(),
        ));
      }
      points = out;
      at = DateTime.now();
      _lat = lat;
      _lon = lon;
      return true;
    } catch (_) {
      return false;
    } finally {
      _busy = false;
    }
  }
}

/// Значок погоды для верхней строки: значок и температура; тап — погода по курсу.
class WeatherChip extends StatelessWidget {
  const WeatherChip({super.key, required this.wx});
  final WeatherAhead? wx;

  @override
  Widget build(BuildContext context) {
    final h = wx?.here;
    if (h == null) return const SizedBox.shrink();
    final danger = wx!.danger;
    final col = danger == null ? Colors.white : const Color(0xFFFFC400);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => showWeatherSheet(context, wx!),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(h.icon, color: col, size: 26),
        const SizedBox(width: 4),
        Text(h.tempText, style: TextStyle(fontFamily: 'Roboto', color: col, fontSize: 18, fontWeight: FontWeight.w500)),
      ]),
    );
  }
}

void showWeatherSheet(BuildContext context, WeatherAhead wx) {
  showModalBottomSheet<void>(
    context: context,
    backgroundColor: const Color(0xFF0B1626),
    builder: (_) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Погода по курсу', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: Colors.white)),
          const SizedBox(height: 4),
          const Text('Точки впереди по направлению движения, без учёта поворотов. Open-Meteo.',
              style: TextStyle(fontSize: 12, color: Colors.white54)),
          const SizedBox(height: 10),
          for (final p in wx.points)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(children: [
                SizedBox(width: 70, child: Text(p.km == 0 ? 'Здесь' : '${p.km} км', style: const TextStyle(color: Colors.white70, fontSize: 15))),
                Icon(p.icon, color: Colors.white, size: 22),
                const SizedBox(width: 8),
                SizedBox(width: 44, child: Text(p.tempText, style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w600))),
                Expanded(child: Text(p.text, style: const TextStyle(color: Colors.white70, fontSize: 14))),
                if (p.hazard != null)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(10), border: Border.all(color: const Color(0xFFFFC400))),
                    child: Text(p.hazard!, style: const TextStyle(color: Color(0xFFFFC400), fontSize: 13)),
                  ),
              ]),
            ),
        ]),
      ),
    ),
  );
}
