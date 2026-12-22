import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../designs.dart';
import '../radar_family.dart';
import '../wv/radar_overlay.dart';
import 'xv_hud.dart';
import 'forest_aurora.dart';
import 'nordic.dart';
import 'xv_live.dart';
import 'xv_ref.dart';
import '../wv/trip_panel.dart';
import 'xv_scene.dart';
import 'xv_sleigh.dart';
import 'xv_theme.dart';

/// Настройки режима: хранятся в SharedPreferences.
class XvSettings {
  static bool snow = true, deer = true, lights = true, reduced = false;
  static bool _loaded = false;
  static int? previewMenu; // только для тестовых снимков
  static bool demo = false; // эталонные демо-данные (снимки в CI)
  static double? demoHeading;
  static AuroraStyle aurora = AuroraStyle.compact; // вид индикатора сторон света
  static double? clockOverride; // для записи демо-ролика: часы путешествия и время
  static const sceneSecClassic = 16.0; // показ одной сцены в классическом виде
  static double sceneSec = 30.0; // показ одной сцены в Nordic (настраивается)
  static const fadeSec = 2.5; // плавная смена
  static int fixedScene = -1; // Nordic: -1 — по кругу, иначе номер выбранной сцены
  static const intervals = [15.0, 30.0, 60.0, 120.0, 300.0];
  static Future<void> load() async {
    if (_loaded) return;
    try {
      final p = await SharedPreferences.getInstance();
      snow = p.getBool('xv_snow') ?? true;
      deer = p.getBool('xv_deer') ?? true;
      lights = p.getBool('xv_lights') ?? true;
      reduced = p.getBool('xv_reduced') ?? false;
      sceneSec = p.getDouble('xv_scene_sec') ?? 30.0;
      fixedScene = p.getInt('xv_scene_fixed') ?? -1;
      aurora = AuroraStyle.values.asNameMap()[p.getString('xv_aurora')] ?? AuroraStyle.compact;
      _loaded = true;
    } catch (_) {}
  }

  static Future<void> save() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setBool('xv_snow', snow);
      await p.setBool('xv_deer', deer);
      await p.setBool('xv_lights', lights);
      await p.setBool('xv_reduced', reduced);
      await p.setDouble('xv_scene_sec', sceneSec);
      await p.setInt('xv_scene_fixed', fixedScene);
      await p.setString('xv_aurora', aurora.name);
    } catch (_) {}
  }
}

/// Экран «Christmas Vision»: вид из саней. Только рисует; данные приходят из DriveController.
/// Предупреждения о камерах рисуются поверх праздничных огней и всегда приоритетнее.
class ChristmasVision extends StatefulWidget {
  const ChristmasVision({
    super.key,
    required this.d,
    required this.blips,
    required this.range,
    required this.stats,
    required this.status,
    required this.alarm,
    this.animate = true,
    this.openMenu,
    this.nordic = false,
  });
  /// HUD в стиле Nordic Monochrome.
  final bool nordic;
  final DesignData d;
  final List<RadarBlip> blips;
  final double range;
  final RadarStats stats;
  final RadarStatus status;
  final bool alarm;
  final bool animate;
  final int? openMenu; // для превью: 0 — «Рождество», 1 — «Камеры»

  @override
  State<ChristmasVision> createState() => _XvState();
}

class _XvState extends State<ChristmasVision> with SingleTickerProviderStateMixin {
  Ticker? _ticker;
  final _frame = ValueNotifier<int>(0);
  double _speed = 0, _heading = 0, _dist = 6, _t = 1.0, _time = 0.9;
  Duration _last = Duration.zero;
  int _menu = -1;
  int? _sel;
  double _clock = 0; // часы путешествия: идут только в движении
  static bool _clockMode = false;

  bool get _lost {
    final s = widget.status;
    if (s.gpsLost) return true;
    final f = s.lastFix;
    return f != null && DateTime.now().difference(f).inSeconds > 6;
  }

  bool get _motion => widget.animate && !XvSettings.reduced;

  double? get _course => widget.d.heading == null ? null : _heading;

  @override
  void initState() {
    super.initState();
    _speed = widget.d.speed;
    _heading = widget.d.heading ?? 0;
    _menu = widget.openMenu ?? XvSettings.previewMenu ?? -1;
    XvSettings.load().then((_) {
      if (mounted) setState(() {});
    });
    if (widget.animate) _ticker = createTicker(_tick)..start();
  }

  void _tick(Duration el) {
    final dt = (el - _last).inMicroseconds / 1e6;
    if (dt < 0.033) return;
    _last = el;
    final s = math.min(dt, 0.1);
    final target = _lost ? 0.0 : widget.d.speed;
    _speed += (target - _speed) * (1 - math.exp(-s * 5));
    if (_speed < 0.3 && target == 0) _speed = 0;
    final hd = widget.d.heading;
    if (hd != null) {
      final diff = ((hd - _heading + 540) % 360) - 180;
      _heading = (_heading + diff * (1 - math.exp(-s * 4)) + 360) % 360;
    }
    // улица едет со скоростью, но не быстрее комфортного предела для глаза
    _dist += math.min(_speed, 120) / 3.6 * s * 0.5;
    _t += s;
    _time += s;
    // путешествие идёт, пока едем; темп сцен от скорости не зависит
    // классика: путешествие идёт, пока едем; Nordic: фоны меняются по времени
    if (_speed > 3 || widget.nordic) _clock += s;
    _frame.value++;
  }

  @override
  void dispose() {
    _ticker?.dispose();
    _frame.dispose();
    super.dispose();
  }

  Widget _panel({required bool grid}) => Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [
            const Color(0xFF14284A).withValues(alpha: 0.9),
            const Color(0xFF08142B).withValues(alpha: 0.94),
          ]),
          border: Border.all(color: XvTheme.ice.withValues(alpha: 0.55), width: 1.3),
          boxShadow: [BoxShadow(color: XvTheme.ice.withValues(alpha: 0.25), blurRadius: 14)],
        ),
        child: WvTripPanel(
          stats: widget.stats,
          d: widget.d,
          protection: widget.status.protection,
          showClock: _clockMode,
          grid: grid,
          onTimeTap: () => setState(() => _clockMode = !_clockMode),
        ),
      );

  Widget _speedView() {
    final lost = _lost;
    final st = widget.status;
    String? note;
    Color? noteCol;
    if (lost) {
      note = 'GPS Lost';
      noteCol = XvTheme.danger;
    } else if (!st.gpsOk) {
      note = st.gpsText.contains('слаб') ? 'Слабый GPS' : 'Поиск GPS';
      noteCol = XvTheme.warn;
    }
    return XvSpeed(speed: _speed, unit: widget.d.unit, over: widget.d.over, limit: widget.d.limit, note: note, noteColor: noteCol);
  }

  /// Сама сцена 16:9 у нижнего края области: небо, деревня, олени, радар, борт саней.
  Widget _scene(double w, double h) {
    final blips = _lost ? const <RadarBlip>[] : widget.blips;
    return Stack(clipBehavior: Clip.hardEdge, children: [
      Positioned.fill(
          child: CustomPaint(
              painter: XvScenePainter(dist: _dist, t: _t, lights: XvSettings.lights, snow: XvSettings.snow ? (XvSettings.reduced ? 40 : 110) : 0, motion: _motion))),
      if (XvSettings.deer)
        Positioned.fill(child: CustomPaint(painter: XvReindeerPainter(t: _t, speed: _speed, lights: XvSettings.lights, motion: _motion))),
      Positioned.fill(child: CustomPaint(painter: WvRadarPainter(layer: 0, range: widget.range, t: _time, blips: blips, pulse: _motion))),
      Positioned.fill(child: CustomPaint(painter: WvRadarPainter(layer: 1, range: widget.range, t: _time, blips: blips, pulse: _motion))),
      Positioned.fill(child: CustomPaint(painter: XvSleighPainter(t: _t, lights: XvSettings.lights, sway: 0))),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: widget.alarm ? const Color(0xFF1A0000) : XvTheme.shadow,
      child: LayoutBuilder(builder: (context, b) {
        if (b.maxHeight > b.maxWidth && widget.nordic) {
          return ValueListenableBuilder<int>(
            valueListenable: _frame,
            builder: (context, _, __) => NordicPortrait(
              scene: _journey(),
              topBar: _nordicTop(),
              overlay: _nordicOverlay(),
              blink: (_t * 3).floor().isEven,
              d: widget.d,
              blips: widget.blips,
              stats: XvSettings.demo ? const RadarStats(avg: '76 км/ч', path: '56,8 км', dangers: '', time: '18:42') : widget.stats,
              status: widget.status,
              speed: XvSettings.demo ? widget.d.speed : _speed,
              heading: XvSettings.demo ? XvSettings.demoHeading ?? 257 : _heading,
              aurora: XvSettings.aurora,
              demo: XvSettings.demo,
            ),
          );
        }
        if (b.maxHeight > b.maxWidth) return _portrait(b);
        if (widget.nordic) {
          return ValueListenableBuilder<int>(
            valueListenable: _frame,
            builder: (context, _, __) => NordicDashboard(
              scene: _journey(),
              d: widget.d,
              blips: widget.blips,
              stats: XvSettings.demo ? const RadarStats(avg: '76 км/ч', path: '56,8 км', dangers: '', time: '18:42') : widget.stats,
              status: widget.status,
              speed: XvSettings.demo ? widget.d.speed : _speed,
              heading: XvSettings.demo ? XvSettings.demoHeading ?? 0 : _heading,
              aurora: XvSettings.aurora,
              camCount: XvSettings.demo ? '32 103' : _camCount(widget.status.camText),
              demo: XvSettings.demo,
              // верхняя строка как в прошлом дизайне: снежинка и только значки
              topBar: _nordicTop(),
              overlay: _nordicOverlay(),
              blink: (_t * 3).floor().isEven,
            ),
          );
        }
        return ValueListenableBuilder<int>(
          valueListenable: _frame,
          builder: (context, _, __) {
            Widget? details;
            if (_menu == 0 || _menu == 1) {
              details = const Padding(padding: EdgeInsets.all(12), child: Text('Данные не загружены', style: TextStyle(fontFamily: 'Roboto', color: XvTheme.text2, fontSize: 13)));
            } else if (_menu == 2) {
              details = _christmasOptions();
            } else if (_menu == 3) {
              details = _cameraList();
            }
            return XvRef(
              d: widget.d,
              blips: _lost ? const <RadarBlip>[] : widget.blips,
              stats: widget.stats,
              status: widget.status,
              speed: XvSettings.demo ? widget.d.speed : _speed,
              course: _course,
              aurora: XvSettings.aurora,
              clockMode: _clockMode,
              onTimeTap: () => setState(() => _clockMode = !_clockMode),
              menu: _menu,
              onMenu: (i) => setState(() => _menu = i),
              demo: XvSettings.demo,
              menuDetails: details,
              selected: _sel,
              onMarker: (i) => setState(() => _sel = i),
              blink: (_t * 3).floor().isEven,
              scene: _journey(),
            );
          },
        );
      }),
    );
  }

  Widget _portrait(BoxConstraints b) {
    final w = b.maxWidth, h = b.maxHeight;
    final panelH = (h * 0.2).clamp(118.0, 170.0);
    final cs = w * 0.21;
    return Column(children: [
      Padding(padding: const EdgeInsets.fromLTRB(14, 6, 14, 0), child: SizedBox(height: 40, child: radarStatusBar(widget.status, camIcon: true))),
      Expanded(
        child: LayoutBuilder(builder: (context, bb) {
          final sh = math.min(bb.maxHeight, bb.maxWidth * 9 / 16 * 1.0);
          return ValueListenableBuilder<int>(
            valueListenable: _frame,
            builder: (context, _, __) => Stack(children: [
              Positioned.fill(child: Container(color: XvTheme.night)),
              Positioned(left: 0, right: 0, bottom: 0, height: sh, child: _scene(bb.maxWidth, sh)),
              Positioned(left: 0, right: 0, top: 0, height: bb.maxHeight * 0.62, child: _speedView()),
              Positioned(right: 6, top: 4, width: cs, height: cs * 1.25, child: NordicCompass(heading: _course, style: XvSettings.aurora)),
              Positioned(left: 8, top: math.max(bb.maxHeight * 0.34, bb.maxHeight - sh - 250), child: _menuPanel()),
            ]),
          );
        }),
      ),
      Padding(padding: const EdgeInsets.fromLTRB(14, 6, 14, 10), child: SizedBox(height: panelH, child: _panel(grid: true))),
    ]);
  }

  /// Верхняя строка Nordic: снежинка и значки, как в прошлом дизайне.
  Widget _nordicTop() => Row(children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => setState(() => _menu = _menu == 2 ? -1 : 2),
          child: Padding(padding: const EdgeInsets.only(right: 6), child: Image.asset('assets/xv/snowflake.png', height: 34)),
        ),
        Expanded(child: radarStatusBar(widget.status, camIcon: true)),
      ]);

  Widget? _nordicOverlay() => _menu == 2
      ? Material(
          color: const Color(0xEE0A1A33),
          borderRadius: BorderRadius.circular(16),
          child: Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: _christmasOptions()),
        )
      : null;

  /// «Камеры: 32103» → «32 103».
  static String _camCount(String t) {
    final m = RegExp(r'(\d+)').firstMatch(t.replaceAll(' ', ''));
    if (m == null) return t;
    final n = m.group(1)!;
    final b = StringBuffer();
    for (var i = 0; i < n.length; i++) {
      if (i > 0 && (n.length - i) % 3 == 0) b.write('\u202F');
      b.write(n[i]);
    }
    return b.toString();
  }

  /// Сцена путешествия: какая показывается, какая следующая, смена и приближение.
  Widget _journey() {
    final d = widget.nordic ? XvSettings.sceneSec : XvSettings.sceneSecClassic;
    const x = XvSettings.fadeSec;
    // Nordic — чистые зимние пейзажи, классический вид — сцены с санями
    final n = widget.nordic ? XvLayers.roads.length : XvLayers.scenes.length;
    final off = widget.nordic ? XvLayers.roadBase : 0;
    var clock = XvSettings.clockOverride ?? _clock;
    var idx = (clock / d).floor();
    var u = clock - idx * d;
    var cur = off + idx % n, next = off + (idx + 1) % n;
    // выбранная вручную сцена — без смены
    if (widget.nordic && XvSettings.fixedScene >= 0 && XvSettings.clockOverride == null) {
      cur = next = off + XvSettings.fixedScene % n;
      u = 0;
    }
    XvLayers.keep(context, {cur, next}, () {
      if (mounted) setState(() {});
    });
    // следующая сцена ещё не готова — ждём до начала смены, без пустых кадров
    if (u > d - x && XvLayers.scene(next) == null && XvSettings.clockOverride == null) {
      u = d - x;
      _clock = idx * d + u;
      clock = _clock;
    }
    double blend = 0;
    if (u > d - x) {
      final q = ((u - (d - x)) / x).clamp(0.0, 1.0);
      blend = q * q * (3 - 2 * q); // плавно в начале и в конце
    }
    final kb = XvSettings.reduced ? 0.0 : 0.02; // Ken Burns: 100% → 102% за показ сцены
    final zc = 1 + kb * ((u + x) / (d + x)).clamp(0.0, 1.0);
    final zn = 1 + kb * (math.max(0.0, u - (d - x)) / (d + x));
    final t = XvSettings.clockOverride ?? _t;
    final sp = XvSettings.clockOverride != null ? widget.d.speed : _speed;
    return CustomPaint(
      painter: XvLivePainter(
        cur: cur,
        next: next,
        blend: blend,
        zoomCur: zc,
        zoomNext: zn,
        t: t,
        speed: sp,
        gait: XvSettings.deer ? (sp / 30).clamp(0.0, 1.0) : 0.0,
        snow: XvSettings.snow ? (XvSettings.reduced ? 50 : 140) : 0,
        lights: XvSettings.lights && !widget.nordic,
        motion: _motion || XvSettings.clockOverride != null,
      ),
    );
  }

  // ---------- левая панель: Рождество / Камеры ----------

  Widget _menuPanel() {
    Widget btn(int i, IconData ic, String t) {
      final on = _menu == i;
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() => _menu = on ? -1 : i),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 3, horizontal: 4),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(ic, size: 22, color: on ? XvTheme.gold : XvTheme.ice),
            const SizedBox(height: 2),
            Text(t, textAlign: TextAlign.center, style: TextStyle(fontFamily: 'Roboto', color: on ? XvTheme.gold : XvTheme.snow, fontSize: 10, height: 1.05)),
          ]),
        ),
      );
    }

    BoxDecoration frost() => BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          color: const Color(0xFF0A1A33).withValues(alpha: 0.82),
          border: Border.all(color: XvTheme.ice.withValues(alpha: 0.6), width: 1.3),
          boxShadow: [BoxShadow(color: XvTheme.ice.withValues(alpha: 0.2), blurRadius: 10)],
        );
    final trip = widget.stats;
    final card = Container(
      width: 150,
      padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 10),
      decoration: frost(),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Row(children: [
          const Icon(Icons.route, color: XvTheme.snow, size: 24),
          const SizedBox(width: 8),
          Expanded(child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(trip.path, style: const TextStyle(fontFamily: 'Roboto', color: XvTheme.snow, fontSize: 18, fontWeight: FontWeight.w600)))),
        ]),
        Divider(height: 10, color: XvTheme.ice.withValues(alpha: 0.3)),
        Row(children: [
          const Icon(Icons.timer_outlined, color: XvTheme.gold, size: 22),
          const SizedBox(width: 8),
          Text(trip.trip ?? trip.time, style: const TextStyle(fontFamily: 'Roboto', color: XvTheme.snow, fontSize: 18, fontWeight: FontWeight.w600)),
        ]),
      ]),
    );
    final column = Container(
      width: 76,
      decoration: frost(),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        btn(0, Icons.pin_drop_outlined, 'Маршрут'),
        btn(1, Icons.location_city, 'Города\nи сёла'),
        btn(2, Icons.park, 'Рождество'),
        btn(3, Icons.photo_camera_outlined, 'Камеры'),
      ]),
    );
    Widget? details;
    if (_menu == 0 || _menu == 1) {
      details = const Padding(padding: EdgeInsets.all(12), child: Text('Данные не загружены', style: TextStyle(fontFamily: 'Roboto', color: XvTheme.text2, fontSize: 13)));
    } else if (_menu == 2) {
      details = _christmasOptions();
    } else if (_menu == 3) {
      details = _cameraList();
    }
    return Row(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      Column(mainAxisSize: MainAxisSize.min, children: [card, const SizedBox(height: 6), column]),
      if (details != null) ...[const SizedBox(width: 8), Container(width: 190, decoration: frost(), child: details)],
    ]);
  }

  Widget _toggle(String t, bool v, void Function(bool) f) => SizedBox(
        height: 34,
        child: Row(children: [
          const SizedBox(width: 12),
          Expanded(child: Text(t, style: const TextStyle(fontFamily: 'Roboto', color: XvTheme.snow, fontSize: 14))),
          Transform.scale(
              scale: 0.72,
              child: Switch(
                  value: v,
                  activeColor: XvTheme.gold,
                  onChanged: (x) {
                    setState(() => f(x));
                    XvSettings.save();
                  })),
        ]),
      );

  Widget _christmasOptions() => Column(children: [
        _toggle('Снег', XvSettings.snow, (x) => XvSettings.snow = x),
        if (!widget.nordic) _toggle('Огни и гирлянды', XvSettings.lights, (x) => XvSettings.lights = x),
        _toggle('Меньше движения', XvSettings.reduced, (x) => XvSettings.reduced = x),
        if (widget.nordic) ...[
          _stepper('Фон', XvSettings.fixedScene < 0 ? 'по кругу' : 'сцена ${XvSettings.fixedScene + 1}', (dir) {
            // -1 «по кругу» → 0..11 → снова «по кругу»
            final n = XvLayers.roads.length;
            XvSettings.fixedScene = ((XvSettings.fixedScene + 1 + dir) % (n + 1) + n + 1) % (n + 1) - 1;
          }),
          _stepper('Смена фона', _secText(XvSettings.sceneSec), (dir) {
            final l = XvSettings.intervals;
            final i = l.indexOf(XvSettings.sceneSec);
            XvSettings.sceneSec = l[((i < 0 ? 1 : i) + dir).clamp(0, l.length - 1)];
          }),
        ],
        _stepper('Стороны света', XvSettings.aurora.title, (dir) {
          const v = AuroraStyle.values;
          XvSettings.aurora = v[(XvSettings.aurora.index + dir + v.length) % v.length];
        }),
      ]);

  static String _secText(double s) => s < 60 ? '${s.round()} с' : '${(s / 60).round()} мин';

  Widget _stepper(String t, String v, void Function(int) f) {
    final label = Text(t, style: const TextStyle(fontFamily: 'Roboto', color: XvTheme.snow, fontSize: 14));
    Widget arrow(int dir) => IconButton(
        visualDensity: VisualDensity.compact,
        onPressed: () {
          setState(() => f(dir));
          XvSettings.save();
        },
        icon: Icon(dir < 0 ? Icons.chevron_left : Icons.chevron_right, color: XvTheme.text2));
    final value = FittedBox(fit: BoxFit.scaleDown, child: Text(v, maxLines: 1, style: const TextStyle(fontFamily: 'Roboto', color: XvTheme.gold, fontSize: 14)));
    return LayoutBuilder(builder: (context, b) {
      // узкая карточка меню: подпись над переключателем
      if (b.maxWidth < 240) {
        return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Padding(padding: const EdgeInsets.only(left: 12, top: 6), child: label),
          SizedBox(height: 38, child: Row(children: [arrow(-1), Expanded(child: value), arrow(1)])),
        ]);
      }
      return SizedBox(height: 38, child: Row(children: [const SizedBox(width: 12), Expanded(child: label), arrow(-1), SizedBox(width: 84, child: value), arrow(1)]));
    });
  }

  Widget _cameraList() {
    final list = widget.blips.where((b) => !b.fuel).toList()..sort((a, b) => a.dist.compareTo(b.dist));
    if (list.isEmpty || _lost) {
      return const Padding(padding: EdgeInsets.fromLTRB(12, 4, 12, 10), child: Text('Рядом камер нет', style: TextStyle(fontFamily: 'Roboto', color: XvTheme.text2, fontSize: 13)));
    }
    String dir(double rel) {
      final a = ((rel % 360) + 360) % 360;
      if (a < 22.5 || a >= 337.5) return 'прямо';
      if (a < 157.5) return 'справа';
      if (a < 202.5) return 'сзади';
      return 'слева';
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 2, 12, 8),
      child: Column(children: [
        for (final e in list.take(5))
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(children: [
              Icon(Icons.videocam, size: 15, color: e.target ? XvTheme.danger : XvTheme.warn),
              const SizedBox(width: 6),
              Expanded(child: Text(dir(e.rel), style: const TextStyle(fontFamily: 'Roboto', color: XvTheme.snow, fontSize: 14))),
              Text(e.dist >= 1000 ? '${(e.dist / 1000).toStringAsFixed(1)} км' : '${e.dist.round()} м', style: const TextStyle(fontFamily: 'Roboto', color: XvTheme.snow, fontSize: 13, fontWeight: FontWeight.w600)),
            ]),
          ),
      ]),
    );
  }
}
