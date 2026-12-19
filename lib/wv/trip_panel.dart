import 'package:flutter/material.dart';

import '../designs.dart';
import 'wv_theme.dart';

/// Нижняя панель: средняя скорость, путь, время поездки, статус защиты.
/// [protection]: 0 — активна, 1 — ограничена, 2 — не работает.
class WvTripPanel extends StatelessWidget {
  const WvTripPanel({super.key, required this.stats, required this.trip, required this.d, required this.protection});
  final RadarStats stats;
  final String trip;
  final DesignData d;
  final int protection;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, b) {
      final h = b.maxHeight;
      Widget div() => Container(width: 1, height: h * 0.6, color: WvTheme.cyan.withValues(alpha: 0.35));
      Widget stat(int flex, IconData icon, String label, String value) => Expanded(
            flex: flex,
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
          );
      final active = d.camLabel != null;
      final col = protection == 0 ? WvTheme.ok : (protection == 1 ? WvTheme.warn : WvTheme.danger);
      final txt = protection == 0 ? 'Защита\nактивна' : (protection == 1 ? 'Защита\nограничена' : 'Защита\nне работает');
      final icon = protection == 0 ? Icons.verified_user_outlined : (protection == 1 ? Icons.gpp_maybe_outlined : Icons.gpp_bad_outlined);
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(h * 0.3),
          gradient: LinearGradient(colors: [
            const Color(0xFF0A2A55).withValues(alpha: 0.88),
            const Color(0xFF06142C).withValues(alpha: 0.92),
          ]),
          border: Border.all(color: WvTheme.cyan.withValues(alpha: 0.5), width: 1.2),
          boxShadow: [BoxShadow(color: WvTheme.blue.withValues(alpha: 0.25), blurRadius: 14)],
        ),
        child: Row(children: [
          stat(10, Icons.speed, 'Средняя скорость', stats.avg),
          div(),
          stat(8, Icons.route, 'Путь', stats.path),
          div(),
          stat(8, Icons.timer_outlined, 'Время', trip),
          div(),
          Expanded(
            flex: active ? 8 : 8,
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
          ),
        ]),
      );
    });
  }
}
