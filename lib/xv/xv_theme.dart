import 'package:flutter/material.dart';

/// Палитра Christmas Vision (из ТЗ).
class XvTheme {
  static const night = Color(0xFF06101F);
  static const shadow = Color(0xFF02050B);
  static const ice = Color(0xFF8EDBFF);
  static const snow = Color(0xFFF5FAFF);
  static const iceBlue = Color(0xFF4FADEB);
  static const gold = Color(0xFFFFC46B);
  static const red = Color(0xFFD9363E);
  static const warn = Color(0xFFFFC400);
  static const danger = Color(0xFFFF3030);
  static const ok = Color(0xFF48E58A);
  static const text2 = Color(0xFFA9B6C5);
}

/// Геометрия сцены 16×9: всё считается в единицах u, сцена прижата к низу и центрирована.
class XvGeom {
  XvGeom(Size s)
      : u = (s.width / 16 < s.height / 9) ? s.width / 16 : s.height / 9,
        size = s {
    ox = (s.width - 16 * u) / 2;
    oy = s.height - 9 * u;
  }
  final double u;
  final Size size;
  late final double ox, oy;
  Offset p(double x, double y) => Offset(ox + x * u, oy + y * u);

  // перспектива: точка схода (8; 4.05), масштаб 3.1, высота глаз 1.6 м
  static const vx = 8.0, vy = 4.05, sc = 3.1, eye = 1.6;
  double sx(double xw, double z) => vx + xw * sc / z;
  double gy(double z) => vy + eye * sc / z;
  double hy(double hw, double z) => gy(z) - hw * sc / z;
  Offset ground(double xw, double z) => p(sx(xw, z), gy(z));
  Offset at(double xw, double hw, double z) => p(sx(xw, z), hy(hw, z));
}

int xvHash(int n) {
  var x = (n * 374761393) ^ ((n >> 3) * 668265263) ^ 0x5bd1e995;
  x = (x ^ (x >> 13)) * 1274126177;
  return (x ^ (x >> 16)) & 0x7fffffff;
}

double xvRnd(int seed, int k) => (xvHash(seed * 31 + k) % 1000) / 1000.0;
