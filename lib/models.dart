import 'dart:math' as math;

enum HazardKind { camera, redLight, police, average }

class Hazard {
  Hazard({
    required this.id,
    required this.lat,
    required this.lon,
    required this.kind,
    required this.label,
    required this.source,
    this.maxspeed,
    this.direction,
  });

  final String id;
  final double lat;
  final double lon;
  final HazardKind kind;
  final String label;

  /// id источника
  final String source;
  final int? maxspeed;

  /// Направление контроля в градусах (если известно)
  final double? direction;

  Map<String, dynamic> toJson() => {
        'id': id,
        'lat': lat,
        'lon': lon,
        'kind': kind.index,
        'label': label,
        'source': source,
        'maxspeed': maxspeed,
        'direction': direction,
      };

  factory Hazard.fromJson(Map<String, dynamic> j) => Hazard(
        id: j['id'] as String,
        lat: (j['lat'] as num).toDouble(),
        lon: (j['lon'] as num).toDouble(),
        kind: HazardKind.values[j['kind'] as int],
        label: j['label'] as String,
        source: j['source'] as String,
        maxspeed: j['maxspeed'] as int?,
        direction: (j['direction'] as num?)?.toDouble(),
      );
}

const double _r = 6371000;
double _rad(double d) => d * math.pi / 180;
double _deg(double r) => r * 180 / math.pi;

/// Расстояние в метрах.
double distanceM(double lat1, double lon1, double lat2, double lon2) {
  final dLat = _rad(lat2 - lat1);
  final dLon = _rad(lon2 - lon1);
  final a = math.pow(math.sin(dLat / 2), 2) +
      math.cos(_rad(lat1)) * math.cos(_rad(lat2)) * math.pow(math.sin(dLon / 2), 2);
  return 2 * _r * math.asin(math.min(1.0, math.sqrt(a.toDouble())));
}

/// Азимут от точки 1 к точке 2, 0..360.
double bearingDeg(double lat1, double lon1, double lat2, double lon2) {
  final dLon = _rad(lon2 - lon1);
  final y = math.sin(dLon) * math.cos(_rad(lat2));
  final x = math.cos(_rad(lat1)) * math.sin(_rad(lat2)) -
      math.sin(_rad(lat1)) * math.cos(_rad(lat2)) * math.cos(dLon);
  return (_deg(math.atan2(y, x)) + 360) % 360;
}

/// Наименьшая разница углов, 0..180.
double angleDiff(double a, double b) {
  final d = (a - b).abs() % 360;
  return d > 180 ? 360 - d : d;
}
