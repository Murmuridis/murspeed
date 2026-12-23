import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../designs.dart';
import '../radar_family.dart';
import '../section_panel.dart';
import 'pm_widgets.dart';

/// Вид «Christmas · Pure Minimal». Только рисует: все данные приходят из DriveController,
/// поэтому поворот экрана ничего не сбрасывает.
class PureMinimal extends StatefulWidget {
  const PureMinimal({super.key, required this.d, required this.stats, required this.status, this.animate = true});
  final DesignData d;
  final RadarStats stats;
  final RadarStatus status;
  final bool animate;
  @override
  State<PureMinimal> createState() => _PureMinimalState();
}

class _PureMinimalState extends State<PureMinimal> with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tick);
  late double _speed = widget.d.speed;
  late double? _heading = widget.d.heading;
  Duration _last = Duration.zero;

  /// Есть ли ещё что плавно доводить: без этого экран не перерисовывается зря.
  bool get _settled {
    final h = widget.d.heading;
    final dh = h == null || _heading == null ? 0.0 : (((h - _heading! + 540) % 360) - 180).abs();
    return (widget.d.speed - _speed).abs() < 0.05 && dh < 0.1 && (h == null) == (_heading == null);
  }

  void _tick(Duration t) {
    final s = math.min((t - _last).inMicroseconds / 1e6, 0.1);
    _last = t;
    setState(() {
      _speed += (widget.d.speed - _speed) * (1 - math.exp(-s * 5));
      final h = widget.d.heading;
      if (h == null || _heading == null) {
        _heading = h;
      } else {
        final diff = ((h - _heading! + 540) % 360) - 180;
        _heading = (_heading! + diff * (1 - math.exp(-s * 4)) + 360) % 360;
      }
    });
    if (_settled) {
      _speed = widget.d.speed;
      _heading = widget.d.heading;
      _ticker.stop();
    }
  }

  @override
  void didUpdateWidget(PureMinimal old) {
    super.didUpdateWidget(old);
    if (!widget.animate) {
      _speed = widget.d.speed;
      _heading = widget.d.heading;
    } else if (!_settled && !_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ColoredBox(
        color: Colors.black,
        child: LayoutBuilder(builder: (context, b) {
          final land = b.maxWidth > b.maxHeight;
          return AnimatedSwitcher(
            duration: Duration(milliseconds: widget.animate ? 250 : 0),
            child: land
                ? PureMinimalLandscape(key: const ValueKey('land'), d: widget.d, stats: widget.stats, status: widget.status, speed: _speed, heading: _heading)
                : PureMinimalPortrait(key: const ValueKey('port'), d: widget.d, stats: widget.stats, status: widget.status, speed: _speed, heading: _heading),
          );
        }),
      );
}

class PureMinimalLandscape extends StatelessWidget {
  const PureMinimalLandscape({super.key, required this.d, required this.stats, required this.status, required this.speed, required this.heading});
  final DesignData d;
  final RadarStats stats;
  final RadarStatus status;
  final double speed;
  final double? heading;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, b) {
        final u = b.maxHeight / 1080, side = b.maxWidth * 0.03;
        final sz = 37 * u;
        Widget sep(double gap) => Padding(padding: EdgeInsets.symmetric(horizontal: gap * u), child: SizedBox(height: 46 * u, child: const PmLine(vertical: true)));
        return Padding(
          padding: EdgeInsets.symmetric(horizontal: side),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SizedBox(
              height: 126 * u,
              child: Row(children: [
                PmGps(s: status, size: sz),
                sep(42),
                Text(stats.time, style: Pm.t(44 * u, w: FontWeight.w500)),
                sep(42),
                Expanded(child: PmLocationRoad(d: d, size: sz)),
                sep(42),
                PmBattery(size: sz),
                sep(24),
                PmSettingsButton(onTap: status.onSettings, size: 50 * u),
              ]),
            ),
            const PmLine(),
            Expanded(
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: 44 * u),
                child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Expanded(flex: 23, child: PmWeather(wx: status.weather)),
                  const PmLine(vertical: true),
                  Expanded(flex: 48, child: Padding(padding: EdgeInsets.symmetric(horizontal: 30 * u, vertical: 14 * u), child: PmSpeed(speed: speed, d: d, lost: status.gpsLost))),
                  const PmLine(vertical: true),
                  Expanded(flex: 23, child: PmCompass(heading: heading, magnetic: d.magnetic)),
                ]),
              ),
            ),
            const PmLine(),
            SizedBox(height: 152 * u, child: PmCameras(cams: status.gpsLost ? const [] : d.cams)),
            const PmLine(),
            SizedBox(height: 144 * u, child: _bottom(d, stats, status, false, 8 * u)),
          ]),
        );
      });
}

class PureMinimalPortrait extends StatelessWidget {
  const PureMinimalPortrait({super.key, required this.d, required this.stats, required this.status, required this.speed, required this.heading});
  final DesignData d;
  final RadarStats stats;
  final RadarStatus status;
  final double speed;
  final double? heading;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, b) {
        final u = b.maxWidth / 1080;
        return Padding(
          padding: EdgeInsets.symmetric(horizontal: 56 * u),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SizedBox(
              height: 136 * u,
              child: Row(children: [
                Expanded(child: Align(alignment: Alignment.centerLeft, child: Pm.fit(PmGps(s: status, size: 42 * u), Alignment.centerLeft))),
                Text(stats.time, style: Pm.t(52 * u, w: FontWeight.w500)),
                Expanded(
                  child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                    PmBattery(size: 42 * u),
                    PmSettingsButton(onTap: status.onSettings, size: 56 * u),
                  ]),
                ),
              ]),
            ),
            const PmLine(),
            SizedBox(height: 120 * u, child: PmLocationRoad(d: d, size: 44 * u, spread: true)),
            const PmLine(),
            Expanded(flex: 62, child: Padding(padding: EdgeInsets.symmetric(vertical: 50 * u), child: PmSpeed(speed: speed, d: d, lost: status.gpsLost))),
            const PmLine(),
            SizedBox(height: 264 * u, child: PmCameras(cams: status.gpsLost ? const [] : d.cams, twoRows: true)),
            const PmLine(),
            Expanded(
              flex: 56,
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: 36 * u),
                child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Expanded(child: PmWeather(wx: status.weather)),
                  const PmLine(vertical: true),
                  Expanded(child: PmCompass(heading: heading, magnetic: d.magnetic)),
                ]),
              ),
            ),
            const PmLine(),
            // на участке средней скорости панель выше, чтобы цифры остались крупными
            SizedBox(height: (_onSection(d, status) ? 300 : 190) * u, child: _bottom(d, stats, status, true, 22 * u)),
          ]),
        );
      });
}

bool _onSection(DesignData d, RadarStatus s) => d.section != null && !s.gpsLost;

Widget _bottom(DesignData d, RadarStats stats, RadarStatus status, bool portrait, double pad) => Padding(
      padding: EdgeInsets.symmetric(vertical: pad),
      child: _onSection(d, status)
          ? SectionPanel(v: d.section!, unit: d.unit, tall: portrait, flat: true)
          : PmStats(stats: stats, protection: status.protection, short: portrait),
    );
