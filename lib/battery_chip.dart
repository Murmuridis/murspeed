import 'dart:async';

import 'package:battery_plus/battery_plus.dart';
import 'package:flutter/material.dart';

import 'xv/nordic.dart';

/// Заряд батареи телефона для строки статуса: значок и проценты.
/// Зарядка — зелёный со значком молнии, ≤30% — янтарный, ≤15% — красный.
class BatteryChip extends StatefulWidget {
  const BatteryChip({super.key, this.large = false, this.nordic = false, this.okColor});
  final Color? okColor; // цвет заполнения при нормальном заряде (для nordic)
  /// Стиль Nordic: горизонтальный значок и проценты белым.
  final bool nordic;
  /// Крупный значок для строки значков Wireframe: зелёный — норма.
  final bool large;

  @override
  State<BatteryChip> createState() => _BatteryChipState();
}

class _BatteryChipState extends State<BatteryChip> {
  final _battery = Battery();
  int? _level;
  BatteryState _state = BatteryState.unknown;
  StreamSubscription<BatteryState>? _sub;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _read();
    _sub = _battery.onBatteryStateChanged.listen((s) {
      _state = s;
      _read();
    });
    // уровень без потока событий — опрашиваем раз в минуту
    _timer = Timer.periodic(const Duration(seconds: 60), (_) => _read());
  }

  Future<void> _read() async {
    try {
      final l = await _battery.batteryLevel;
      if (mounted) setState(() => _level = l);
    } catch (_) {}
  }

  @override
  void dispose() {
    _sub?.cancel();
    _timer?.cancel();
    super.dispose();
  }

  IconData _icon(int l, bool charging) {
    if (charging) return Icons.battery_charging_full;
    if (l >= 90) return Icons.battery_full;
    if (l >= 75) return Icons.battery_6_bar;
    if (l >= 60) return Icons.battery_5_bar;
    if (l >= 45) return Icons.battery_4_bar;
    if (l >= 30) return Icons.battery_3_bar;
    if (l >= 15) return Icons.battery_2_bar;
    return Icons.battery_1_bar;
  }

  @override
  Widget build(BuildContext context) {
    final l = _level;
    if (l == null) return const SizedBox.shrink();
    final charging =
        _state == BatteryState.charging || _state == BatteryState.full;
    if (widget.nordic) {
      return Row(mainAxisSize: MainAxisSize.min, children: [
        NordicBatteryIcon(level: l, charging: charging, okColor: charging ? null : widget.okColor),
        const SizedBox(width: 8),
        Text('$l%', style: NordicTheme.t(20)),
      ]);
    }
    final big = widget.large;
    final color = charging
        ? (big ? const Color(0xFF00E600) : Colors.lightGreenAccent)
        : l <= 15
            ? const Color(0xFFFF5252)
            : l <= 30
                ? Colors.amberAccent
                : (big ? const Color(0xFF00E600) : Colors.white54);
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(_icon(l, charging), size: big ? 28 : 18, color: color),
      if (!big) ...[
        const SizedBox(width: 2),
        Text('$l%', style: TextStyle(fontSize: 13, color: color)),
      ],
    ]);
  }
}
