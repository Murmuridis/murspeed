import 'dart:async';

import 'package:app_settings/app_settings.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';

/// Значок Wi-Fi: зелёный — подключён, красный — нет. Нажатие открывает настройки Wi-Fi телефона.
class WifiChip extends StatefulWidget {
  const WifiChip({super.key, this.size = 28});
  final double size;
  @override
  State<WifiChip> createState() => _WifiChipState();
}

class _WifiChipState extends State<WifiChip> {
  bool? _on;
  StreamSubscription<List<ConnectivityResult>>? _sub;

  void _set(List<ConnectivityResult> r) {
    if (mounted) setState(() => _on = r.contains(ConnectivityResult.wifi));
  }

  @override
  void initState() {
    super.initState();
    try {
      Connectivity().checkConnectivity().then(_set).catchError((_) {});
      _sub = Connectivity().onConnectivityChanged.listen(_set, onError: (_) {});
    } catch (_) {}
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final on = _on == true;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        try {
          AppSettings.openAppSettings(type: AppSettingsType.wifi);
        } catch (_) {}
      },
      child: Icon(on ? Icons.wifi : Icons.wifi_off,
          size: widget.size, color: on ? const Color(0xFF00E600) : const Color(0xFFFF3030)),
    );
  }
}
