import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Библиотека сцен путешествия: фоны без переднего плана, общий передний план
/// (сани, руки, поводья, олени) — один на все сцены, чтобы при смене ничего не прыгало.
/// Координаты — пиксели плашки 1672×941.
class XvLayers {
  static const scenes = ['assets/xv/scene01.jpg', 'assets/xv/scene02.jpg'];
  static const lights = <List<int>>[
    [119,584,1638,460,1310,323,1596,383,168,404,148,578,1052,367,1263,148,111,485,1639,390,86,173,241,459,402,378,192,475,1401,432,291,538,98,582,1474,414,1187,354,1070,391,1433,399,1411,292,1286,211,148,225,466,378,1406,523,963,363,1461,535,1442,341,1534,219,1506,384,168,570,1105,397,1247,163,321,373,1389,605,1266,202,1102,362,449,279,1577,429,1332,509,420,369,541,458,1232,237,154,528,1535,378,203,557,123,327,273,288,1390,283,1605,449,298,562,94,192,629,363,327,413,1012,337,205,500,1428,370,1484,220,1362,335,1386,649,638,430,145,489,964,396,1380,370,1528,349,142,280,1561,512,560,380,1652,414,1537,247,1669,387,300,344,224,107,1435,430,423,249,865,361,1562,343,834,326,1618,556,1289,490,1251,276,186,508,356,332,1506,539,1236,143,240,563,1576,459,463,126,166,335,86,368,1424,330,164,206,1528,456,196,212,1553,470,1264,491,155,549,1636,438,593,317,582,244,1228,217,1460,352,210,177,232,671,256,500,318,333,86,346,288,389,1406,625,970,330,1514,265,1659,329,1202,299,1541,273,868,323,612,394,210,677,511,454,1366,433],
    [558,342,1097,355,113,469,1214,394,1323,346,72,287,406,513,1399,415,386,395,235,307,1552,631,343,351,1501,395,359,412,584,388,1638,450,604,334,382,427,1614,421,91,357,710,305,107,233,1434,590,260,273,156,504,89,538,464,463,1274,324,1422,437,1273,393,357,276,1636,557,1441,444,135,331,1660,445,139,366,1338,439,160,201,1242,379,1654,406,1390,453,185,410,1315,561,391,374,1179,407,1608,397,1546,469,1422,306,195,446,1591,448,1431,410,127,258,1323,493,1454,427,1355,428,65,405,164,173,1462,408,1376,263,1364,457,1345,395,1573,470,1383,362,1652,485,1634,399,1279,582,636,325,326,422,1620,476,306,411,1180,332,1375,407,464,340,1254,327,1322,539,1349,497,645,275,191,311,206,534,191,217,345,394,326,378,209,323,653,394,1249,476,523,257,1499,298,102,265,370,372,341,479,1405,369,1656,363,1548,653,1275,283,1521,447,391,465,157,308,1300,290,1310,581,1402,395,528,325,496,345,1343,203,161,416,432,454,1097,506,101,412,380,266,770,479,270,376,1472,441,199,130,360,514,145,237,305,208,1375,226,1539,416,76,144,1241,350,166,368],
  ];

  static final Map<int, ui.Image> _img = {};
  static final Set<int> _loading = {};
  static ui.Image? deer, near;
  static bool _fgLoading = false;

  static ui.Image? scene(int i) => _img[i];

  static Future<ui.Image> _one(BuildContext ctx, String a) {
    final c = Completer<ui.Image>();
    final s = AssetImage(a).resolve(createLocalImageConfiguration(ctx));
    late ImageStreamListener l;
    l = ImageStreamListener((info, _) {
      if (!c.isCompleted) c.complete(info.image);
      s.removeListener(l);
    }, onError: (e, _) {
      if (!c.isCompleted) c.completeError(e);
      s.removeListener(l);
    });
    s.addListener(l);
    return c.future;
  }

  /// Передний план — один раз.
  static Future<void> loadFg(BuildContext ctx, VoidCallback done) async {
    if (deer != null || _fgLoading) return;
    _fgLoading = true;
    try {
      final r = await Future.wait([_one(ctx, 'assets/xv/deer.png'), _one(ctx, 'assets/xv/near.png')]);
      deer = r[0];
      near = r[1];
      done();
    } catch (_) {
      _fgLoading = false;
    }
  }

  /// Держим в памяти только нужные сцены (текущую и следующую), остальные отпускаем.
  static void keep(BuildContext ctx, Set<int> need, VoidCallback done) {
    for (final i in need) {
      if (_img.containsKey(i) || _loading.contains(i)) continue;
      _loading.add(i);
      _one(ctx, scenes[i]).then((im) {
        _img[i] = im;
        _loading.remove(i);
        done();
      }).catchError((_) {
        _loading.remove(i);
      });
    }
    _img.removeWhere((k, _) => !need.contains(k));
  }
}

/// Кадр путешествия: две сцены с плавной сменой и медленным приближением,
/// общий передний план, снег в три плана глубины, лёгкая дымка и мерцание огней.
class XvLivePainter extends CustomPainter {
  XvLivePainter({
    required this.cur,
    required this.next,
    required this.blend,
    required this.zoomCur,
    required this.zoomNext,
    required this.t,
    required this.gait,
    required this.snow,
    required this.lights,
    required this.motion,
    required this.speed,
  });
  final int cur, next;
  final double blend; // 0 — только текущая, 1 — только следующая
  final double zoomCur, zoomNext;
  final double t, gait, speed;
  final int snow; // 0 — снега нет
  final bool lights, motion;

  static const _vp = Offset(836, 430); // точка схода дороги

  @override
  void paint(Canvas c, Size s) {
    final sc = math.min(s.width / 1672, s.height / 941);
    c.save();
    c.translate((s.width - 1672 * sc) / 2, (s.height - 941 * sc) / 2);
    c.scale(sc);
    c.clipRect(const Rect.fromLTWH(0, 0, 1672, 941));

    final a = XvLayers.scene(cur), b = XvLayers.scene(next);
    if (a == null && b == null) {
      c.drawRect(const Rect.fromLTWH(0, 0, 1672, 941), Paint()..color = const Color(0xFF061326));
    } else {
      // нижняя сцена всегда непрозрачная — без чёрных кадров
      if (a != null) _plate(c, a, zoomCur, 1.0, cur);
      if (b != null && blend > 0) _plate(c, b, zoomNext, a == null ? 1.0 : blend, next);
    }

    // дымка у горизонта, едва заметно дышит
    if (motion) {
      final hz = 0.05 + 0.02 * math.sin(t * 0.25);
      const r = Rect.fromLTWH(0, 300, 1672, 260);
      c.drawRect(
          r,
          Paint()
            ..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [
              const Color(0x00B8D6FF),
              Color.fromRGBO(184, 214, 255, hz),
              const Color(0x00B8D6FF),
            ]).createShader(r));
    }

    final deer = XvLayers.deer;
    if (deer != null) {
      final bob = motion ? math.sin(t * 9) * 2.2 * gait : 0.0;
      c.drawImage(deer, Offset(580, 300 + bob), Paint()..filterQuality = FilterQuality.medium);
    }
    final near = XvLayers.near;
    if (near != null) {
      final sway = motion ? math.sin(t * 2.3) * 1.0 * gait : 0.0;
      c.drawImage(near, Offset(0, 400 + sway), Paint()..filterQuality = FilterQuality.medium);
    }
    c.restore();

    if (snow > 0) _snow(c, s, sc);
  }

  void _plate(Canvas c, ui.Image im, double zoom, double alpha, int idx) {
    c.save();
    c.translate(_vp.dx, _vp.dy);
    c.scale(zoom);
    c.translate(-_vp.dx, -_vp.dy);
    c.drawImage(im, Offset.zero, Paint()..filterQuality = FilterQuality.medium..color = Color.fromRGBO(255, 255, 255, alpha));
    if (lights && idx < XvLayers.lights.length) {
      final l = XvLayers.lights[idx];
      for (var i = 0; i + 1 < l.length; i += 2) {
        final ph = _h(i, 7) * 6.28, f = 1.2 + _h(i, 8) * 2.5;
        final v = motion ? (0.5 + 0.5 * math.sin(t * f + ph)) : 0.5;
        if (v < 0.35) continue;
        final p = Offset(l[i].toDouble(), l[i + 1].toDouble());
        c.drawCircle(
            p,
            7,
            Paint()
              ..blendMode = BlendMode.plus
              ..shader = RadialGradient(colors: [Color.fromRGBO(255, 214, 140, 0.45 * v * alpha), const Color(0x00FFB34F)])
                  .createShader(Rect.fromCircle(center: p, radius: 7)));
      }
    }
    c.restore();
  }

  /// Снег: дальний, средний и ближний планы, ближний крупнее и размытый.
  void _snow(Canvas c, Size s, double sc) {
    final boost = 1 + math.min(speed, 120) / 240; // в движении снег летит чуть быстрее
    final planes = [
      (n: (snow * 0.55).round(), r0: 0.6, r1: 1.2, v: 0.035, a: 0.45, blur: 0.0, seed: 1),
      (n: (snow * 0.35).round(), r0: 1.3, r1: 2.3, v: 0.07, a: 0.65, blur: 0.0, seed: 2),
      (n: (snow * 0.10).round(), r0: 3.0, r1: 5.0, v: 0.16, a: 0.5, blur: 2.5, seed: 3),
    ];
    for (final pl in planes) {
      final p = Paint()..color = Colors.white;
      if (pl.blur > 0) p.maskFilter = MaskFilter.blur(BlurStyle.normal, pl.blur * sc);
      for (var i = 0; i < pl.n; i++) {
        final k = i * 7 + pl.seed * 1000;
        final r1 = _h(k, 1), r2 = _h(k, 2), r3 = _h(k, 3);
        final tt = motion ? t : 0.0;
        final x = ((r1 + tt * 0.006 * (0.5 + r2) + (motion ? math.sin(tt * 0.6 + i) * 0.004 : 0)) % 1.0) * s.width;
        final y = ((r2 + tt * pl.v * (0.8 + 0.4 * r3) * boost) % 1.0) * s.height;
        final rr = (pl.r0 + (pl.r1 - pl.r0) * r3) * sc * 1.6;
        p.color = Color.fromRGBO(255, 255, 255, pl.a * (0.6 + 0.4 * _h(k, 4)));
        c.drawCircle(Offset(x, y), rr, p);
      }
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
