import 'package:flutter/material.dart';

import '../designs.dart';
import 'wv_theme.dart';

/// Нижняя панель: средняя скорость, путь, время (поездки или текущее, по нажатию) и защита.
/// [protection]: 0 — активна, 1 — ограничена, 2 — не работает.
/// [grid] — компоновка 2×2 для портрета.
class WvTripPanel extends StatelessWidget {
  const WvTripPanel({
    super.key,
    required this.stats,
    required this.d,
    required this.protection,
    required this.showClock,
    required this.onTimeTap,
    this.grid = false,
    this.speed,
    this.alert,
    this.camLimit,
    this.speedRed = false,
    this.speedDim = false,
  });
  /// Рамка ячейки скорости при приближении к камере.
  final Color? alert;
  /// Ограничение камеры — заменяет знак дороги.
  final int? camLimit;
  /// Быстрее лимита камеры: цифры красные и мигают ([speedDim] — фаза мигания).
  final bool speedRed, speedDim;
  /// Если задана — последняя ячейка показывает текущую скорость вместо защиты.
  final double? speed;
  final RadarStats stats;
  final DesignData d;
  final int protection;
  final bool showClock;
  final VoidCallback onTimeTap;
  final bool grid;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, b) {
      final h = grid ? b.maxHeight / 2 : b.maxHeight; // высота одной ячейки
      Widget vdiv() => Container(width: 1, height: h * 0.6, color: WvTheme.cyan.withValues(alpha: 0.35));
      Widget stat(int flex, IconData icon, String label, String value, {VoidCallback? onTap}) => Expanded(
            flex: flex,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onTap,
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(icon, color: WvTheme.text, size: h * 0.46),
                    SizedBox(width: h * 0.1),
                    Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                      Text(label, style: TextStyle(fontFamily: 'Roboto', color: WvTheme.text, fontSize: h * 0.17, height: 1.1)),
                      Text(value,
                          style: TextStyle(fontFamily: 'Roboto', color: WvTheme.text, fontSize: h * 0.34, fontWeight: FontWeight.w500, height: 1.05)),
                    ]),
                  ]),
                ),
              ),
            ),
          );
      final active = d.camLabel != null;
      final col = protection == 0 ? WvTheme.ok : (protection == 1 ? WvTheme.warn : WvTheme.danger);
      final txt = protection == 0 ? 'Защита\nактивна' : (protection == 1 ? 'Защита\nограничена' : 'Защита\nне работает');
      final icon = protection == 0 ? Icons.verified_user_outlined : (protection == 1 ? Icons.gpp_maybe_outlined : Icons.gpp_bad_outlined);
      final guard = Expanded(
        flex: 8,
        child: Center(
          child: active
              ? Padding(padding: const EdgeInsets.all(4), child: CameraStrip(d: d))
              : FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(icon, color: col, size: h * 0.62),
                    SizedBox(width: h * 0.1),
                    Text(txt, style: TextStyle(fontFamily: 'Roboto', color: col, fontSize: h * 0.23, height: 1.15, fontWeight: FontWeight.w500)),
                  ]),
                ),
        ),
      );
      final sp = speed;
      final lim = camLimit ?? d.limit;
      final red = speedRed || d.over;
      final Widget last = sp == null
          ? guard
          : Expanded(
              flex: 8,
              child: Container(
                margin: EdgeInsets.symmetric(vertical: h * 0.1, horizontal: 4),
                decoration: alert == null
                    ? null
                    : BoxDecoration(
                        borderRadius: BorderRadius.circular(h * 0.2),
                        border: Border.all(color: alert!, width: 2.4),
                        color: alert!.withValues(alpha: 0.12),
                        boxShadow: [BoxShadow(color: alert!.withValues(alpha: 0.45), blurRadius: 12)],
                      ),
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: h * 0.12),
                      child: Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.center, children: [
                        Opacity(
                          opacity: speedRed && speedDim ? 0.35 : 1.0,
                          child: Text('${sp.round()}',
                              style: TextStyle(fontFamily: 'Roboto', color: red ? WvTheme.danger : WvTheme.text, fontSize: h * 0.56,
                                  fontWeight: FontWeight.w700, height: 1.0)),
                        ),
                        SizedBox(width: h * 0.06),
                        Text(d.unit == 'mph' ? 'mph' : 'км/ч', style: TextStyle(fontFamily: 'Roboto', color: WvTheme.text2, fontSize: h * 0.2)),
                        if (lim != null) ...[SizedBox(width: h * 0.14), limitSign(lim, h * 0.52)],
                      ]),
                    ),
                  ),
                ),
              ),
            );
      final avg = stat(10, Icons.speed, 'Средняя скорость', stats.avg);
      final path = stat(8, Icons.route, 'Путь', stats.path);
      final time = showClock
          ? stat(8, Icons.access_time, 'Время', stats.time, onTap: onTimeTap)
          : stat(8, Icons.timer_outlined, 'В пути', stats.trip ?? stats.time, onTap: onTimeTap);

      final Widget content = grid
          ? Column(children: [
              Expanded(child: Row(children: [avg, vdiv(), path])),
              Container(height: 1, margin: const EdgeInsets.symmetric(horizontal: 8), color: WvTheme.cyan.withValues(alpha: 0.3)),
              Expanded(child: Row(children: [time, vdiv(), last])),
            ])
          : Row(children: [avg, vdiv(), path, vdiv(), time, vdiv(), last]);
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(h * (grid ? 0.4 : 0.3)),
          gradient: LinearGradient(colors: [
            const Color(0xFF0A2A55).withValues(alpha: 0.88),
            const Color(0xFF06142C).withValues(alpha: 0.92),
          ]),
          border: Border.all(color: WvTheme.cyan.withValues(alpha: 0.5), width: 1.2),
          boxShadow: [BoxShadow(color: WvTheme.blue.withValues(alpha: 0.25), blurRadius: 14)],
        ),
        child: content,
      );
    });
  }
}
