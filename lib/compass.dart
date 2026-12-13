import 'dart:async';
import 'dart:math' as math;

import 'package:sensors_plus/sensors_plus.dart';

/// Магнитный компас телефона с поправкой на наклон.
/// Работает и когда телефон лежит, и когда стоит в держателе:
/// в вертикальном положении направление берётся по задней камере.
class Compass {
  StreamSubscription<AccelerometerEvent>? _acc;
  StreamSubscription<MagnetometerEvent>? _mag;
  List<double>? _g;
  List<double>? _m;
  double? _sin, _cos;

  /// Текущий азимут, градусы от севера по часовой, или null.
  double? heading;
  bool get available => heading != null;

  void start() {
    const period = SensorInterval.uiInterval;
    _acc = accelerometerEventStream(samplingPeriod: period).listen((e) {
      _g = _lp(_g, [e.x, e.y, e.z], 0.15);
    }, onError: (_) {});
    _mag = magnetometerEventStream(samplingPeriod: period).listen((e) {
      _m = _lp(_m, [e.x, e.y, e.z], 0.15);
      _compute();
    }, onError: (_) {});
  }

  void stop() {
    _acc?.cancel();
    _mag?.cancel();
    _acc = null;
    _mag = null;
  }

  static List<double> _lp(List<double>? old, List<double> v, double a) =>
      old == null ? v : [for (var i = 0; i < 3; i++) old[i] + a * (v[i] - old[i])];

  static List<double> _cross(List<double> a, List<double> b) => [
        a[1] * b[2] - a[2] * b[1],
        a[2] * b[0] - a[0] * b[2],
        a[0] * b[1] - a[1] * b[0],
      ];

  static double _dot(List<double> a, List<double> b) =>
      a[0] * b[0] + a[1] * b[1] + a[2] * b[2];

  static double _len(List<double> a) => math.sqrt(_dot(a, a));

  void _compute() {
    final g = _g, m = _m;
    if (g == null || m == null) return;
    final gl = _len(g);
    if (gl < 1) return;
    final east = _cross(m, g);
    final el = _len(east);
    if (el < 0.1) return;
    final e = [east[0] / el, east[1] / el, east[2] / el];
    final up = [g[0] / gl, g[1] / gl, g[2] / gl];
    final n = _cross(up, e);
    // телефон лежит — смотрим по верхнему краю, стоит — по задней камере
    final flat = up[2].abs() > 0.7;
    final v = flat ? const [0.0, 1.0, 0.0] : const [0.0, 0.0, -1.0];
    final az = math.atan2(_dot(v, e), _dot(v, n));
    // сглаживание по кругу, чтобы стрелка не дрожала
    const a = 0.2;
    _sin = _sin == null ? math.sin(az) : _sin! + a * (math.sin(az) - _sin!);
    _cos = _cos == null ? math.cos(az) : _cos! + a * (math.cos(az) - _cos!);
    var deg = math.atan2(_sin!, _cos!) * 180 / math.pi;
    if (deg < 0) deg += 360;
    heading = deg;
  }
}
