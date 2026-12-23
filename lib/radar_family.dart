import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'battery_chip.dart';
import 'designs.dart';
import 'pm/pure_minimal.dart';
import 'weather.dart';
import 'wifi_chip.dart';
import 'wv/wireframe_screen.dart';
import 'xv/xv_screen.dart';

/// Три альбомных вида «Радара» по макетам: 0 — стекло, 1 — контур, 2 — неон.
/// Размеры считаются от высоты блоков, поэтому пропорции держатся на любом экране.

const _neon = Color(0xFF39FF7A);

class RadarStatus {
  const RadarStatus({
    required this.gpsOk,
    required this.gpsText,
    required this.camText,
    required this.camError,
    required this.update,
    required this.battery,
    this.onSources,
    this.onUpdate,
    this.onFuel,
    this.onSettings,
    this.gpsLost = false,
    this.protection = 0,
    this.lastFix,
    this.weather,
  });
  final bool gpsLost; // сигнала нет
  final int protection; // 0 активна, 1 ограничена, 2 не работает
  final DateTime? lastFix; // время последней точки GPS
  final WeatherAhead? weather; // погода по курсу
  final bool gpsOk;
  final String gpsText;
  final String camText;
  final bool camError;
  final bool update;
  final Widget battery;
  final VoidCallback? onSources;
  final VoidCallback? onUpdate;
  final VoidCallback? onFuel;
  final VoidCallback? onSettings;
}

class RadarScreen extends StatelessWidget {
  const RadarScreen({
    super.key,
    required this.variant,
    required this.d,
    required this.blips,
    required this.range,
    required this.stats,
    required this.status,
    required this.alarm,
    this.garland,
    this.animate = true,
  });
  final bool animate;
  final int variant;
  final DesignData d;
  final List<RadarBlip> blips;
  final double range;
  final RadarStats stats;
  final RadarStatus status;
  final bool alarm; // сильное превышение: красный фон
  final Widget? garland;

  bool get _glass => variant == 0;

  @override
  Widget build(BuildContext context) {
    if (variant == 3) return _minimal();
    if (variant == 7) return PureMinimal(d: d, stats: stats, status: status, animate: animate);
    if (variant == 6) {
      return ChristmasVision(
          d: d, blips: blips, range: range, stats: stats, status: status, alarm: alarm, animate: animate, nordic: true);
    }
    if (variant == 5) {
      return ChristmasVision(
          d: d, blips: blips, range: range, stats: stats, status: status, alarm: alarm, animate: animate);
    }
    if (variant == 4) {
      return WireframeVision(
          d: d, blips: blips, range: range, stats: stats, status: status, alarm: alarm, animate: animate);
    }
    final bg = _glass
        ? BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: alarm
                  ? const [Color(0xFF2A0A12), Color(0xFF4A1020)]
                  : const [Color(0xFF0A0F2E), Color(0xFF1E1A5A), Color(0xFF5B2D78), Color(0xFF101A44)],
              stops: alarm ? null : const [0.0, 0.42, 0.62, 1.0],
            ),
          )
        : BoxDecoration(color: alarm ? const Color(0xFF3A0A0A) : Colors.black);
    return Container(
      decoration: bg,
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
      child: Column(children: [
        _StatusBar(s: status, glass: _glass),
        garland ?? const SizedBox(height: 8),
        Expanded(child: _body()),
      ]),
    );
  }

  Widget _body() {
    final top = Row(children: [
      Expanded(flex: 10, child: _glass ? _glassSpeed() : _flatSpeed()),
      SizedBox(width: _glass ? 14 : 8),
      Expanded(flex: 17, child: _radar()),
      SizedBox(width: _glass ? 14 : 8),
      Expanded(flex: 10, child: _glass ? _glassCompass() : _flatCompass()),
    ]);
    return Column(children: [
      Expanded(flex: 66, child: variant == 1 ? _frame(top) : top),
      SizedBox(height: _glass ? 12 : 6),
      if (!_glass) _rule(),
      Expanded(flex: 30, child: _glass ? _glassBottom() : _flatBottom()),
    ]);
  }


  // ---------- «Минимал»: макет «Вариант 4 — Крупная скорость» ----------

  static const _mGreen = Color(0xFF00E600);
  static const _mGray = Color(0xFFA0A0A0);

  Widget _minimal() {
    return Container(
      color: alarm ? const Color(0xFF200000) : Colors.black,
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 8),
      child: LayoutBuilder(builder: (context, b) {
        return Container(
          padding: EdgeInsets.fromLTRB(b.maxHeight * 0.03, 6, b.maxHeight * 0.03, b.maxHeight * 0.03),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(b.maxHeight * 0.1),
            border: Border.all(color: Colors.white.withValues(alpha: 0.35), width: 1.6),
          ),
          child: Column(children: [
            _StatusBar(s: status, glass: false),
            const SizedBox(height: 4),
            Expanded(
              flex: 62,
              child: Row(children: [
                Expanded(flex: 12, child: _mSpeed()),
                Expanded(flex: 15, child: _radarMin()),
                Container(width: 1.4, margin: const EdgeInsets.symmetric(vertical: 10, horizontal: 6), color: Colors.white38),
                Expanded(flex: 10, child: _mCompass()),
              ]),
            ),
            const SizedBox(height: 6),
            Expanded(flex: 24, child: _mBottom()),
          ]),
        );
      }),
    );
  }

  Widget _radarMin() => LayoutBuilder(
        builder: (context, b) => CustomPaint(
          size: Size(b.maxWidth, b.maxHeight),
          painter: _DomePainter(
              blips: blips, range: range, mode: 3, col: _mGreen, flatMin: true),
        ),
      );

  Widget _mSpeed() => LayoutBuilder(builder: (context, b) {
        final sz = math.min(b.maxWidth, b.maxHeight);
        final maxV = d.unit == 'mph' ? 155.0 : 250.0;
        return Center(
          child: SizedBox(
            width: sz,
            height: sz,
            child: Stack(alignment: Alignment.center, children: [
              Positioned.fill(
                  child: CustomPaint(painter: _MinArcPainter(d.speed / maxV, d.over))),
              Column(mainAxisSize: MainAxisSize.min, children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text('${d.speed.round()}',
                      style: TextStyle(
                          fontFamily: 'Roboto',
                          color: d.over ? const Color(0xFFFF3330) : Colors.white,
                          fontSize: sz * 0.58,
                          fontWeight: FontWeight.w700,
                          height: 1.0)),
                ),
                Text(d.unit.toUpperCase(),
                    style: TextStyle(
                        fontFamily: 'Roboto',
                        color: Colors.white,
                        fontSize: sz * 0.14,
                        fontWeight: FontWeight.w600,
                        height: 1.0)),
              ]),
            ]),
          ),
        );
      });

  Widget _mCompass() => Column(children: [
        Expanded(
          child: LayoutBuilder(builder: (context, b) {
            final sz = math.min(b.maxWidth, b.maxHeight);
            return Center(
              child: SizedBox(
                width: sz,
                height: sz,
                child: CustomPaint(painter: _MinCompassPainter(d.heading ?? 0)),
              ),
            );
          }),
        ),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(headingText(d.heading),
              style: const TextStyle(
                  fontFamily: 'Roboto', color: Colors.white, fontSize: 36, fontWeight: FontWeight.w500, height: 1.1)),
        ),
      ]);

  Widget _mBottom() => LayoutBuilder(builder: (context, b) {
        final h = b.maxHeight;
        Widget div() => Container(width: 1.2, height: h * 0.6, color: Colors.white38);
        Widget stat(int flex, IconData icon, String label, String value) => Expanded(
              flex: flex,
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(icon, color: Colors.white, size: h * 0.46),
                    SizedBox(width: h * 0.1),
                    Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                      Text(label, style: TextStyle(fontFamily: 'Roboto', color: Colors.white, fontSize: h * 0.17, height: 1.1)),
                      Text(value,
                          style: TextStyle(
                              fontFamily: 'Roboto', color: Colors.white, fontSize: h * 0.42, fontWeight: FontWeight.w700, height: 1.05)),
                    ]),
                  ]),
                ),
              ),
            );
        final active = d.camLabel != null;
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(h * 0.45),
            border: Border.all(color: Colors.white.withValues(alpha: 0.45), width: 1.4),
            color: const Color(0xFF0A0A0A),
          ),
          child: Row(children: [
            stat(10, Icons.speed, 'Средняя скорость', stats.avg),
            div(),
            stat(8, Icons.route, 'Путь', stats.path),
            div(),
            stat(8, Icons.timer_outlined, 'Время', stats.time),
            div(),
            Expanded(
              flex: active ? 4 : 3,
              child: Center(
                child: active
                    ? Padding(padding: const EdgeInsets.all(4), child: CameraStrip(d: d))
                    : Icon(Icons.gpp_good_outlined, color: _mGreen, size: h * 0.6),
              ),
            ),
          ]),
        );
      });

  // ---------- общие мелочи ----------

  Widget _frame(Widget child) => LayoutBuilder(
        builder: (context, b) => Container(
          padding: EdgeInsets.symmetric(horizontal: b.maxHeight * 0.06, vertical: 4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(b.maxHeight * 0.2),
            border: Border.all(color: Colors.white.withValues(alpha: 0.9), width: 1.2),
          ),
          child: child,
        ),
      );

  Widget _rule() => Container(
        height: 1.4,
        margin: const EdgeInsets.fromLTRB(6, 0, 6, 4),
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: [
            Colors.white.withValues(alpha: 0.15),
            Colors.white,
            Colors.white.withValues(alpha: 0.15),
          ]),
        ),
      );

  Color get _digit => d.over ? const Color(0xFFFF5252) : Colors.white;

  Widget _dash(double w, {Color? color}) => Container(
        width: w,
        height: math.max(3, w * 0.07),
        decoration: BoxDecoration(
          color: color ?? Colors.white70,
          borderRadius: BorderRadius.circular(3),
        ),
      );

  // ---------- скорость ----------

  Widget _speedColumn(double h) => FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text('${d.speed.round()}',
              style: TextStyle(
                  color: _digit,
                  fontSize: h * (_glass ? 0.6 : 0.72),
                  fontWeight: _glass ? FontWeight.w500 : FontWeight.w400,
                  height: 1.0)),
        Text(d.unit,
            style: TextStyle(
                color: Colors.white, fontSize: h * 0.1, fontWeight: FontWeight.w500, height: 1.1)),
        SizedBox(height: h * 0.03),
        if (d.limit != null)
          limitSign(d.limit, h * 0.15)
        else
          _dash(h * 0.13, color: variant == 2 ? _neon : Colors.white70),
      ]));

  Widget _glassSpeed() => _Glass(
        child: LayoutBuilder(builder: (context, b) {
          final h = math.min(b.maxHeight, b.maxWidth);
          final maxV = d.unit == 'mph' ? 112.0 : 180.0;
          return Stack(alignment: Alignment.center, children: [
            Positioned.fill(child: CustomPaint(painter: _ArcPainter(d.speed / maxV, d.over))),
            Padding(padding: EdgeInsets.all(h * 0.06), child: _speedColumn(h * 0.88)),
          ]);
        }),
      );

  Widget _flatSpeed() => LayoutBuilder(builder: (context, b) => _speedColumn(b.maxHeight));

  // ---------- компас ----------

  Widget _compass(Color accent, {double scale = 1}) => LayoutBuilder(builder: (context, b) {
        final sz = math.min(b.maxWidth, b.maxHeight) * scale;
        return Center(
          child: SizedBox(
            width: sz,
            height: sz,
            child: CustomPaint(painter: _CompassPainter(d.heading ?? 0, accent)),
          ),
        );
      });

  Widget _glassCompass() => _Glass(child: _compass(const Color(0xFFFF4A4A), scale: 0.98));

  Widget _flatCompass() => _compass(variant == 2 ? _neon : const Color(0xFFFF4A4A), scale: 0.96);

  // ---------- радар ----------

  Widget _radar() => LayoutBuilder(
        builder: (context, b) => CustomPaint(
          size: Size(b.maxWidth, b.maxHeight),
          painter: _DomePainter(
            blips: blips,
            range: range,
            mode: variant,
            col: d.over ? const Color(0xFFFF5252) : _neon,
          ),
        ),
      );

  // ---------- нижняя строка ----------

  Widget _stat(double h, int flex, IconData icon, String label, String value) => Expanded(
        flex: flex,
        child: Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(icon, color: Colors.white.withValues(alpha: 0.85), size: h * 0.42),
              SizedBox(width: h * 0.1),
              Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text(label,
                    style: TextStyle(color: Colors.white.withValues(alpha: 0.8), fontSize: h * 0.15, height: 1.1)),
                Text(value,
                    style: TextStyle(color: Colors.white, fontSize: h * 0.4, fontWeight: FontWeight.w400, height: 1.05)),
              ]),
            ]),
          ),
        ),
      );

  Widget _shield(double h) {
    final active = d.camLabel != null;
    return Expanded(
      flex: active ? 4 : 3,
      child: Center(
        child: active
            ? Padding(padding: const EdgeInsets.all(4), child: CameraStrip(d: d))
            : Icon(variant == 2 ? Icons.gpp_good_outlined : Icons.verified_user,
                color: _neon, size: h * 0.56),
      ),
    );
  }

  Widget _bottomRow(double h, Color divider) {
    Widget div() => Container(width: 1.2, height: h * 0.62, color: divider);
    return Row(children: [
      _stat(h, 10, Icons.speed, 'Средняя скорость', stats.avg),
      div(),
      _stat(h, 8, Icons.route, 'Путь', stats.path),
      div(),
      _stat(h, 8, Icons.timer_outlined, 'Время', stats.time),
      div(),
      _shield(h),
    ]);
  }

  Widget _glassBottom() => _Glass(
        pad: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        radiusFactor: 0.48,
        child: LayoutBuilder(builder: (context, b) => _bottomRow(b.maxHeight, Colors.white30)),
      );

  Widget _flatBottom() => LayoutBuilder(builder: (context, b) => _bottomRow(b.maxHeight, Colors.white54));
}

// ---------------------------------------------------------------------------

class _Glass extends StatelessWidget {
  const _Glass({required this.child, this.pad = const EdgeInsets.all(8), this.radiusFactor = 0.18});
  final Widget child;
  final EdgeInsets pad;
  final double radiusFactor;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, b) => Container(
          width: b.maxWidth,
          height: b.maxHeight,
          padding: pad,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(math.min(b.maxWidth, b.maxHeight) * radiusFactor),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                const Color(0xFF9DB2FF).withValues(alpha: 0.22),
                const Color(0xFF1B2A6B).withValues(alpha: 0.40),
                const Color(0xFF9B59FF).withValues(alpha: 0.20),
              ],
            ),
            border: Border.all(color: const Color(0xFFA9BEFF).withValues(alpha: 0.6), width: 1.4),
            boxShadow: [BoxShadow(color: const Color(0xFF6C7BFF).withValues(alpha: 0.30), blurRadius: 16)],
          ),
          child: child,
        ),
      );
}

/// Верхняя строка статуса для других экранов этого семейства.
Widget radarStatusBar(RadarStatus s, {bool camIcon = false}) =>
    _StatusBar(s: s, glass: false, camIcon: camIcon);

class _StatusBar extends StatelessWidget {
  const _StatusBar({required this.s, required this.glass, this.camIcon = false});
  final bool camIcon; // вместо числа камер — значок состояния базы
  final RadarStatus s;
  final bool glass;

  Widget _pill(Widget w) => glass
      ? Container(
          height: 38,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(30),
            gradient: LinearGradient(colors: [
              const Color(0xFF8FA6FF).withValues(alpha: 0.22),
              const Color(0xFF1B2A6B).withValues(alpha: 0.45),
            ]),
            border: Border.all(color: const Color(0xFFA9BEFF).withValues(alpha: 0.55)),
          ),
          child: w)
      : w;

  /// Значок связи с GPS: зелёный — есть, жёлтый — ловит, красный — нет связи.
  Widget _gpsPin() {
    final col = s.gpsOk ? const Color(0xFF00E600) : (s.gpsLost ? const Color(0xFFFF3030) : const Color(0xFFFFC400));
    return CustomPaint(size: const Size(26, 28), painter: _PinPainter(col));
  }

  /// Значок защиты: зелёный — активна, жёлтый — ограничена, красный — не работает.
  Widget _shield() {
    final p = s.protection;
    final col = p == 0 ? const Color(0xFF00E600) : (p == 1 ? const Color(0xFFFFC400) : const Color(0xFFFF3030));
    return Icon(p == 0 ? Icons.verified_user : (p == 1 ? Icons.gpp_maybe : Icons.gpp_bad), color: col, size: 28);
  }

  /// Значок базы камер: зелёный — загружена, жёлтый — обновляется, красный — ошибка или пусто.
  // ignore: unused_element
  Widget _camState() {
    final busy = s.camText.contains('обновл');
    final bad = s.camError || s.camText.trim().endsWith(': 0');
    final col = bad ? const Color(0xFFFF3030) : (busy ? const Color(0xFFFFC400) : const Color(0xFF00E600));
    return Icon(Icons.videocam, color: col, size: 28);
  }

  Widget _sep() => Container(width: 1.2, height: 22, margin: const EdgeInsets.symmetric(horizontal: 12), color: Colors.white54);

  @override
  Widget build(BuildContext context) {
    final logo = glass
        ? ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Image.asset('assets/icon/ic_launcher_xxhdpi.png', width: 28, height: 28))
        : Container(
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.white70, width: 1.3),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(7),
              child: Image.asset('assets/icon/ic_launcher_xxhdpi.png', width: 28, height: 28),
            ));
    const txt = TextStyle(fontSize: 16, color: Colors.white);
    return SizedBox(
      height: 40,
      child: Row(children: [
        _pill(Row(mainAxisSize: MainAxisSize.min, children: [
          if (camIcon) GestureDetector(onTap: s.onSettings, child: logo) else logo,
          if (glass) const SizedBox(width: 12) else _sep(),
          if (camIcon)
            _gpsPin()
          else ...[
            Icon(Icons.circle,
              size: 11,
              color: s.gpsOk ? _neon : (s.gpsLost ? const Color(0xFFFF3030) : const Color(0xFFFFC400))),
          const SizedBox(width: 8),
          Text(s.gpsText, style: txt),
          ],
          if (glass)
            Container(width: 1.2, height: 20, margin: const EdgeInsets.symmetric(horizontal: 14), color: Colors.white38)
          else
            _sep(),
          GestureDetector(
            onTap: s.onSources,
            child: camIcon
                ? _shield()
                : Text(s.camText, style: txt.copyWith(color: s.camError ? Colors.orangeAccent : Colors.white)),
          ),
          if (camIcon) ...[_sep(), const WifiChip(), _sep(), const BatteryChip(large: true)],
          if (camIcon && s.weather?.here != null) ...[_sep(), WeatherChip(wx: s.weather)],
          if (s.update)
            GestureDetector(
              onTap: s.onUpdate,
              child: const Padding(
                padding: EdgeInsets.only(left: 12),
                child: Text('⬆', style: TextStyle(fontSize: 16, color: Colors.lightGreenAccent)),
              ),
            ),
        ])),
        const Spacer(),
        _pill(Row(mainAxisSize: MainAxisSize.min, children: [
          if (!glass && !camIcon) _sep(),
          if (!camIcon) s.battery,
          IconButton(
            tooltip: 'Бензин',
            visualDensity: VisualDensity.compact,
            onPressed: s.onFuel,
            icon: Icon(Icons.local_gas_station, color: Colors.white, size: camIcon ? 30 : null),
          ),
          if (!camIcon)
            IconButton(
              visualDensity: VisualDensity.compact,
              onPressed: s.onSettings,
              icon: const Icon(Icons.settings, color: Colors.white),
            ),
        ])),
      ]),
    );
  }
}

// ---------------------------------------------------------------------------

class _ArcPainter extends CustomPainter {
  _ArcPainter(this.frac, this.over);
  final double frac;
  final bool over;

  @override
  void paint(Canvas c, Size s) {
    final r = math.min(s.width, s.height) / 2 - 8;
    if (r <= 20) return;
    final rect = Rect.fromCircle(center: s.center(Offset.zero), radius: r);
    const start = 125 * math.pi / 180, sweep = 290 * math.pi / 180;
    final w = math.max(5.0, r * 0.075);
    c.drawArc(rect, start, sweep, false,
        Paint()..color = Colors.white.withValues(alpha: 0.12)..style = PaintingStyle.stroke..strokeWidth = w..strokeCap = StrokeCap.round);
    final f = frac.clamp(0.04, 1.0);
    final cols = over
        ? const [Color(0xFFFF8A80), Color(0xFFFF1744)]
        : const [Color(0xFF38D9FF), Color(0xFF7C6CFF)];
    c.drawArc(
        rect,
        start,
        sweep * f,
        false,
        Paint()
          ..shader = SweepGradient(
            startAngle: start,
            endAngle: start + sweep,
            colors: cols,
          ).createShader(rect)
          ..style = PaintingStyle.stroke
          ..strokeWidth = w
          ..strokeCap = StrokeCap.round);
  }

  @override
  bool shouldRepaint(_ArcPainter o) => o.frac != frac || o.over != over;
}

class _CompassPainter extends CustomPainter {
  _CompassPainter(this.h, this.accent);
  final double h;
  final Color accent;

  @override
  void paint(Canvas c, Size s) {
    final ctr = s.center(Offset.zero);
    final r = math.min(s.width, s.height) / 2 - 2;
    if (r <= 20) return;
    Offset dir(double deg) {
      final a = (deg - h) * math.pi / 180;
      return Offset(math.sin(a), -math.cos(a));
    }

    // кольцо чёрточек: частые тусклые, каждые 15° ярче, каждые 30° длиннее
    for (var d = 0; d < 360; d += 3) {
      final big = d % 30 == 0, mid = d % 15 == 0;
      final len = r * (big ? 0.13 : (mid ? 0.1 : 0.05));
      c.drawLine(
          ctr + dir(d.toDouble()) * (r * 0.93),
          ctr + dir(d.toDouble()) * (r * 0.93 - len),
          Paint()
            ..color = big || mid ? Colors.white : Colors.white.withValues(alpha: 0.5)
            ..strokeWidth = math.max(1.4, r * (big ? 0.03 : 0.018))
            ..strokeCap = StrokeCap.round);
    }
    // тонкий крест, вращается вместе со сторонами света
    final cross = Paint()
      ..color = Colors.white.withValues(alpha: 0.55)
      ..strokeWidth = math.max(1.2, r * 0.012);
    c.drawLine(ctr + dir(0) * r * 0.62, ctr + dir(180) * r * 0.62, cross);
    c.drawLine(ctr + dir(90) * r * 0.62, ctr + dir(270) * r * 0.62, cross);
    // стороны света
    const names = {0: 'С', 90: 'В', 180: 'Ю', 270: 'З'};
    names.forEach((deg, n) {
      final tp = TextPainter(
        text: TextSpan(
            text: n,
            style: TextStyle(fontFamily: 'Roboto', color: Colors.white, fontSize: r * 0.22, fontWeight: FontWeight.w500)),
        textDirection: TextDirection.ltr,
      )..layout();
      final p = ctr + dir(deg.toDouble()) * (r * 0.5);
      // подложка под букву, чтобы крест не пересекал её
      c.drawRect(Rect.fromCenter(center: p, width: tp.width + 6, height: tp.height * 0.8),
          Paint()..color = Colors.black.withValues(alpha: 0.0));
      tp.paint(c, p - Offset(tp.width / 2, tp.height / 2));
    });
    // красный (зелёный) треугольник севера у кольца
    final nd = dir(0);
    final pd = Offset(-nd.dy, nd.dx);
    final tip = ctr + nd * (r * 1.0);
    final b1 = ctr + nd * (r * 0.82) + pd * (r * 0.075);
    final b2 = ctr + nd * (r * 0.82) - pd * (r * 0.075);
    c.drawPath(Path()..moveTo(tip.dx, tip.dy)..lineTo(b1.dx, b1.dy)..lineTo(b2.dx, b2.dy)..close(),
        Paint()..color = accent);
    // неподвижная метка курса сверху
    c.drawPath(
        Path()
          ..moveTo(ctr.dx, ctr.dy - r - 1)
          ..lineTo(ctr.dx - r * 0.04, ctr.dy - r + r * 0.05)
          ..lineTo(ctr.dx + r * 0.04, ctr.dy - r + r * 0.05)
          ..close(),
        Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(_CompassPainter o) => o.h != h || o.accent != accent;
}


class _MinArcPainter extends CustomPainter {
  _MinArcPainter(this.frac, this.over);
  final double frac;
  final bool over;

  @override
  void paint(Canvas c, Size s) {
    final r = math.min(s.width, s.height) / 2 - 8;
    if (r <= 20) return;
    final rect = Rect.fromCircle(center: s.center(Offset.zero), radius: r);
    const start = 128 * math.pi / 180, sweep = 284 * math.pi / 180;
    final w = math.max(8.0, r * 0.11);
    c.drawArc(rect, start, sweep, false,
        Paint()..color = const Color(0xFF2A2A2A)..style = PaintingStyle.stroke..strokeWidth = w..strokeCap = StrokeCap.butt);
    final f = frac.clamp(0.0, 1.0);
    if (f <= 0) return;
    c.drawArc(rect, start, sweep * math.max(f, 0.03), false,
        Paint()
          ..color = over ? const Color(0xFFFF3330) : const Color(0xFF00E600)
          ..style = PaintingStyle.stroke
          ..strokeWidth = w
          ..strokeCap = StrokeCap.butt);
  }

  @override
  bool shouldRepaint(_MinArcPainter o) => o.frac != frac || o.over != over;
}

/// Компас «Минимал»: неподвижные буквы и деления, зелёный треугольник — север
/// относительно направления движения.
class _MinCompassPainter extends CustomPainter {
  _MinCompassPainter(this.h);
  final double h;

  @override
  void paint(Canvas c, Size s) {
    final ctr = s.center(Offset.zero);
    final r = math.min(s.width, s.height) / 2 - 2;
    if (r <= 20) return;
    Offset dir(double deg) {
      final a = deg * math.pi / 180;
      return Offset(math.sin(a), -math.cos(a));
    }

    for (var d = 0; d < 360; d += 5) {
      final big = d % 30 == 0;
      c.drawLine(
          ctr + dir(d.toDouble()) * (r * 0.97),
          ctr + dir(d.toDouble()) * (r * (big ? 0.84 : 0.9)),
          Paint()
            ..color = Colors.white.withValues(alpha: big ? 1 : 0.8)
            ..strokeWidth = math.max(1.4, r * (big ? 0.03 : 0.02)));
    }
    final cross = Paint()..color = Colors.white.withValues(alpha: 0.6)..strokeWidth = math.max(1.2, r * 0.012);
    c.drawLine(ctr + dir(0) * r * 0.2, ctr - dir(0) * r * 0.2, cross);
    c.drawLine(ctr + dir(90) * r * 0.2, ctr - dir(90) * r * 0.2, cross);
    const names = {0: 'С', 90: 'В', 180: 'Ю', 270: 'З'};
    names.forEach((deg, n) {
      final tp = TextPainter(
        text: TextSpan(
            text: n,
            style: TextStyle(fontFamily: 'Roboto', color: Colors.white, fontSize: r * 0.25, fontWeight: FontWeight.w500)),
        textDirection: TextDirection.ltr,
      )..layout();
      final p = ctr + dir(deg.toDouble()) * (r * 0.62);
      tp.paint(c, p - Offset(tp.width / 2, tp.height / 2));
    });
    final nd = dir(-h);
    final pd = Offset(-nd.dy, nd.dx);
    final base = ctr + nd * (r * 0.8);
    final tip = ctr + nd * (r * 1.04);
    c.drawPath(
        Path()
          ..moveTo(tip.dx, tip.dy)
          ..lineTo((base + pd * r * 0.08).dx, (base + pd * r * 0.08).dy)
          ..lineTo((base - pd * r * 0.08).dx, (base - pd * r * 0.08).dy)
          ..close(),
        Paint()..color = const Color(0xFF00E600));
  }

  @override
  bool shouldRepaint(_MinCompassPainter o) => o.h != h;
}

class _DomePainter extends CustomPainter {
  _DomePainter({required this.blips, required this.range, required this.mode, required this.col, this.flatMin = false});
  final bool flatMin;
  final List<RadarBlip> blips;
  final double range;
  final int mode; // 0 стекло, 1 контур, 2 неон
  final Color col;

  @override
  void paint(Canvas c, Size s) {
    final pad = s.height * (flatMin ? 0.1 : (mode == 0 ? 0.2 : 0.16));
    final cx = s.width / 2, cy = s.height - pad;
    final R = math.min(cy - 4, s.width / 2 - 3);
    if (R <= 30) return;
    final ctr = Offset(cx, cy);
    final glassy = mode == 0;
    final hc = mode == 2 ? _neon : (glassy ? const Color(0xFF38D9FF) : Colors.white);

    if (glassy) {
      final dome = Rect.fromCircle(center: ctr, radius: R);
      c.drawArc(
          dome, math.pi, math.pi, true,
          Paint()
            ..shader = RadialGradient(colors: [
              const Color(0xFF3A6BFF).withValues(alpha: 0.04),
              const Color(0xFF4F7CFF).withValues(alpha: 0.26),
            ], stops: const [0.55, 1.0]).createShader(dome));
      c.drawArc(dome, math.pi, math.pi, false,
          Paint()..color = const Color(0xFF8FB0FF).withValues(alpha: 0.7)..style = PaintingStyle.stroke..strokeWidth = 2.4);
    }
    if (!flatMin) {
    // свечение и линия горизонта под радаром
    final hy = cy + R * 0.12;
    final glow = Rect.fromCenter(center: Offset(cx, hy), width: R * 1.9, height: R * 0.3);
    c.drawOval(glow,
        Paint()..shader = RadialGradient(colors: [hc.withValues(alpha: glassy ? 0.55 : 0.6), Colors.transparent]).createShader(glow));
    final lineRect = Rect.fromLTWH(cx - R * 1.0, hy - 6, R * 2.0, 12);
    c.drawLine(Offset(cx - R, hy), Offset(cx + R, hy),
        Paint()
          ..shader = LinearGradient(colors: [Colors.transparent, hc, Colors.transparent], stops: const [0.0, 0.5, 1.0]).createShader(lineRect)
          ..strokeWidth = 2.2);
    }

    // сектор по ходу движения
    final half = 11 * math.pi / 180;
    final cone = Path()
      ..moveTo(cx, cy)
      ..lineTo(cx - math.sin(half) * R, cy - math.cos(half) * R)
      ..arcTo(Rect.fromCircle(center: ctr, radius: R), -math.pi / 2 - half, half * 2, false)
      ..close();
    c.drawPath(cone, Paint()..color = flatMin ? const Color(0xFF1B6B1B) : col.withValues(alpha: glassy ? 0.55 : 0.42));

    // дуги и подписи дальности
    final line = Paint()
      ..color = Colors.white.withValues(alpha: glassy ? 0.7 : 0.92)
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.4, R * 0.007);
    for (var i = 1; i <= 3; i++) {
      final rr = R * i / 3;
      c.drawArc(Rect.fromCircle(center: ctr, radius: rr), math.pi, math.pi, false, line);
      final tp = TextPainter(
        text: TextSpan(
            text: '${(range * i / 3).round()} м',
            style: TextStyle(fontFamily: 'Roboto', color: Colors.white, fontSize: R * 0.105, fontWeight: FontWeight.w500)),
        textDirection: TextDirection.ltr,
      )..layout();
      final at = Offset(cx, cy - rr);
      final rect = Rect.fromCenter(center: at, width: tp.width + R * 0.1, height: tp.height + 2);
      c.drawRRect(RRect.fromRectAndRadius(rect, Radius.circular(R * 0.05)),
          Paint()..color = Colors.black.withValues(alpha: glassy ? 0.55 : 1.0));
      tp.paint(c, at - Offset(tp.width / 2, tp.height / 2));
    }

    // камеры
    for (final b in blips) {
      if (b.dist > range) continue;
      final a = b.rel * math.pi / 180;
      final dy = -math.cos(a);
      if (dy > 0.05) continue;
      final p = ctr + Offset(math.sin(a), dy) * (R * (b.dist / range));
      final bc = flatMin
          ? (b.target ? const Color(0xFFFF3330) : const Color(0xFFFFC400))
          : (mode == 2 ? (b.target ? _neon : Colors.white) : b.color);
      final rad = R * (b.target ? 0.085 : 0.075);
      c.drawCircle(p, rad, Paint()..color = bc.withValues(alpha: 0.25));
      c.drawCircle(p, rad,
          Paint()..color = bc..style = PaintingStyle.stroke..strokeWidth = R * (b.target ? 0.022 : 0.016));
      c.drawCircle(p, rad * 0.32, Paint()..color = Colors.white);
    }

    // стрелка автомобиля
    c.drawPath(
        Path()
          ..moveTo(cx, cy - R * 0.2)
          ..lineTo(cx - R * 0.115, cy + R * 0.075)
          ..lineTo(cx, cy + R * 0.015)
          ..lineTo(cx + R * 0.115, cy + R * 0.075)
          ..close(),
        Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(_DomePainter o) => true;
}


class _PinPainter extends CustomPainter {
  _PinPainter(this.color);
  final Color color;

  @override
  void paint(Canvas c, Size s) {
    final w = s.width, h = s.height;
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.11
      ..strokeJoin = StrokeJoin.round
      ..color = color;
    final path = Path()
      ..moveTo(w * 0.5, h * 0.96)
      ..lineTo(w * 0.14, h * 0.58)
      ..arcToPoint(Offset(w * 0.86, h * 0.58), radius: Radius.circular(w * 0.38), largeArc: true, clockwise: true)
      ..close();
    c.drawPath(path, p);
    c.drawCircle(Offset(w * 0.5, h * 0.4), w * 0.15, p);
  }

  @override
  bool shouldRepaint(_PinPainter o) => o.color != color;
}
