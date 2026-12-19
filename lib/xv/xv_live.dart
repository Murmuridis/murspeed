import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Живая сцена Christmas Vision из подготовленных слоёв эталона:
/// фон (улица) медленно «едет» на зрителя со скоростью, олени покачиваются на бегу,
/// борт саней с руками почти неподвижен, сверху снег и мерцание огней.
/// Координаты — пиксели эталона 1672×941, сцена вписывается в экран «cover».
class XvLayers {
  static ui.Image? bg, deer, near;
  static bool _loading = false;

  static Future<void> load(BuildContext ctx, VoidCallback done) async {
    if (bg != null || _loading) return;
    _loading = true;
    Future<ui.Image> one(String a) {
      final c = Completer<ui.Image>();
      final s = AssetImage(a).resolve(createLocalImageConfiguration(ctx));
      late ImageStreamListener l;
      l = ImageStreamListener((info, _) {
        c.complete(info.image);
        s.removeListener(l);
      }, onError: (e, _) {
        if (!c.isCompleted) c.completeError(e);
        s.removeListener(l);
      });
      s.addListener(l);
      return c.future;
    }

    try {
      final r = await Future.wait([one('assets/xv/bg.jpg'), one('assets/xv/deer.png'), one('assets/xv/near.png')]);
      bg = r[0];
      deer = r[1];
      near = r[2];
      done();
    } catch (_) {
      _loading = false;
    }
  }

  /// Тёплые огни фона (x, y) для мерцания.
  static const lights = <int>[513,427,547,427,1648,342,1160,326,537,410,1348,446,423,473,1450,667,512,409,1666,426,1330,312,345,416,269,400,1501,474,603,377,235,314,1401,448,298,460,271,418,1431,683,351,518,1458,689,1323,510,540,444,392,516,323,417,368,396,1504,425,1226,373,227,381,238,438,547,370,1241,451,1280,436,302,420,558,407,377,263,1263,503,1384,454,1321,457,1262,132,1509,404,1338,465,1417,431,1369,470,1421,488,1647,494,383,424,1236,408,330,518,1409,673,1318,418,1120,331,1645,444,324,442,1595,410,460,379,1606,453,1268,412,508,317,548,325,1380,427,267,366,1517,438,1663,463,1477,481,354,343,337,457,866,379,270,320,1436,420,510,449,589,408,371,517,1399,425,1625,440,16,262,1345,392,1466,524,426,497,1169,359,6,314,365,247,1408,466,425,303,250,407,233,400,1666,322,1478,446,610,321,1194,386,717,304,1660,406,1438,641,1612,492,346,320,1634,419,343,438,1518,460,1493,457,377,380,1297,509,534,353,327,338,362,644,1151,343,708,324,801,417,453,421,1390,476,1462,407,1286,417,1247,300,1569,412,1498,549,1639,461,1190,295,394,255,1342,417,1349,353,1370,442,306,374,1183,274,1252,479,252,387,1288,344,1533,421,648,313,337,391,1544,485,1155,405,1368,324,1380,665,478,366,1320,395,1193,363,374,354,377,230,418,343,760,335];
}

class XvLivePainter extends CustomPainter {
  XvLivePainter({required this.phase, required this.t, required this.gait, required this.snow, required this.lights, required this.motion});
  final double phase; // 0..1, растёт со скоростью
  final double t; // время, с
  final double gait; // 0 — стоим, 1 — бег
  final int snow;
  final bool lights, motion;

  static const _vp = Offset(836, 400);
  static const _z = 0.06;

  @override
  void paint(Canvas c, Size s) {
    final bg = XvLayers.bg;
    if (bg == null) {
      c.drawRect(Offset.zero & s, Paint()..color = const Color(0xFF061326));
      return;
    }
    final sc = math.min(s.width / 1672, s.height / 941);
    c.save();
    c.translate((s.width - 1672 * sc) / 2, (s.height - 941 * sc) / 2);
    c.scale(sc);
    c.clipRect(const Rect.fromLTWH(0, 0, 1672, 941));

    // два слоя фона со сдвигом фазы: старший приближается и растворяется, младший ждёт
    final q0 = phase % 1.0, q1 = (phase + 0.5) % 1.0;
    final order = q0 < q1 ? [q0, q1] : [q1, q0];
    for (final q in order) {
      final zoom = 1 + _z * math.max(0.0, q - 0.5) * 2;
      final a = q > 0.85 ? (1 - (q - 0.85) / 0.15) : 1.0;
      if (a <= 0) continue;
      c.save();
      c.translate(_vp.dx, _vp.dy);
      c.scale(zoom);
      c.translate(-_vp.dx, -_vp.dy);
      c.drawImage(bg, Offset.zero, Paint()..filterQuality = FilterQuality.medium..color = Color.fromRGBO(255, 255, 255, a));
      if (lights) _twinkle(c, a);
      c.restore();
    }

    // олени: покачивание в такт бегу
    final deer = XvLayers.deer;
    if (deer != null) {
      final bob = motion ? math.sin(t * 9) * 2.6 * gait : 0.0;
      c.drawImage(deer, Offset(660, 360 + bob), Paint()..filterQuality = FilterQuality.medium);
    }
    final near = XvLayers.near;
    if (near != null) {
      final sway = motion ? math.sin(t * 2.3) * 1.2 * gait : 0.0;
      c.drawImage(near, Offset(0, 370 + sway), Paint()..filterQuality = FilterQuality.medium);
    }
    c.restore();

    // снег — в экранных координатах
    for (var i = 0; i < snow; i++) {
      final r1 = _h(i, 1), r2 = _h(i, 2), r3 = _h(i, 3);
      final sp = 0.05 + r3 * 0.12;
      final x = ((r1 + (motion ? t * 0.01 * (0.5 + r2) + math.sin(t * 0.7 + i) * 0.004 : 0)) % 1.0) * s.width;
      final y = ((r2 + (motion ? t * sp : 0)) % 1.0) * s.height;
      final rr = (0.8 + 2.4 * r3 * r3) * sc;
      c.drawCircle(Offset(x, y), rr, Paint()..color = Colors.white.withValues(alpha: 0.35 + 0.5 * _h(i, 4)));
    }
  }

  void _twinkle(Canvas c, double a) {
    final l = XvLayers.lights;
    for (var i = 0; i + 1 < l.length; i += 2) {
      final ph = _h(i, 7) * 6.28, f = 1.2 + _h(i, 8) * 2.5;
      final v = motion ? (0.5 + 0.5 * math.sin(t * f + ph)) : 0.5;
      if (v < 0.35) continue;
      final p = Offset(l[i].toDouble(), l[i + 1].toDouble());
      c.drawCircle(p, 7, Paint()
        ..blendMode = BlendMode.plus
        ..shader = RadialGradient(colors: [Color.fromRGBO(255, 214, 140, 0.55 * v * a), const Color(0x00FFB34F)]).createShader(Rect.fromCircle(center: p, radius: 7)));
    }
  }

  static double _h(int n, int k) {
    var x = (n * 374761393 + k * 668265263) & 0x7fffffff;
    x = ((x ^ (x >> 13)) * 1274126177) & 0x7fffffff;
    return ((x ^ (x >> 16)) & 0xffff) / 65536.0;
  }

  @override
  bool shouldRepaint(XvLivePainter o) => true;
}
