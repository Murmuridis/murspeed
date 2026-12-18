import 'dart:async';
import 'package:flutter/material.dart';

import 'fuel_pages.dart';
import 'fuel_quiz.dart';
import 'fuel_tips.dart';
import 'fuel_state.dart';
import 'updater.dart';

/// Раздел «Бензин»: лучшая цена, заправки рядом, карта, настройки.
class FuelHome extends StatefulWidget {
  const FuelHome({super.key, required this.st, required this.active, this.upd});
  final FuelState st;
  final UpdateService? upd;

  /// true, когда вкладка открыта: цены грузятся при первом показе.
  final bool active;

  @override
  State<FuelHome> createState() => _FuelHomeState();
}

class _FuelHomeState extends State<FuelHome> {
  int _tab = 2; // 0 лучшая, 1 рядом, 2 карта, 3 настройки; по умолчанию — карта
  bool _loaded = false;
  String? _shownNotice;
  Timer? _clock;

  @override
  void initState() {
    super.initState();
    widget.st.addListener(_onState);
    _clock = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted && widget.st.themeMode == 'auto') setState(() {});
    });
    _maybeLoad();
  }

  @override
  void didUpdateWidget(FuelHome old) {
    super.didUpdateWidget(old);
    _maybeLoad();
  }

  @override
  void dispose() {
    _clock?.cancel();
    widget.st.removeListener(_onState);
    super.dispose();
  }

  void _maybeLoad() {
    if (widget.active && !_loaded) {
      _loaded = true;
      widget.st.load();
    }
  }

  bool? _lastNight;

  void _onState() {
    if (mounted && _lastNight != widget.st.night) setState(() {});
    final n = widget.st.notice;
    if (n != null && n != _shownNotice && mounted && widget.active) {
      _shownNotice = n;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(n)));
    }
  }

  List<int> _ids(FuelState st) => [if (st.showBest) 0, 1, 2, 4, 5, 3];

  int _pos(FuelState st) {
    final i = _ids(st).indexOf(_tab);
    return i < 0 ? _ids(st).indexOf(2) : i;
  }

  @override
  Widget build(BuildContext context) {
    final st = widget.st;
    final night = st.night;
    _lastNight = night;
    final accent = night ? const Color(0xFF22D3EE) : const Color(0xFF1F9D55);
    final barBg = night ? const Color(0xFF0B1014) : Colors.white;
    final barFg = night ? Colors.white : const Color(0xFF1C2A22);
    final base = night ? Brightness.dark : Brightness.light;
    final theme = ThemeData(
      useMaterial3: true,
      brightness: base,
      colorScheme: ColorScheme.fromSeed(
        seedColor: accent,
        brightness: base,
        primary: accent,
        secondary: kFuelAmber,
      ),
      scaffoldBackgroundColor: night ? const Color(0xFF0B1014) : const Color(0xFFEEF3EF),
      cardTheme: CardThemeData(
        elevation: night ? 0.5 : 0,
        color: night ? const Color(0xFF131B21) : Colors.white,
        shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(14))),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: barBg,
        indicatorColor: accent.withAlpha(40),
      ),
    );
    return Theme(
      data: theme,
      child: ListenableBuilder(
        listenable: st,
        builder: (context, _) => Scaffold(
          appBar: AppBar(
            backgroundColor: barBg,
            foregroundColor: barFg,
            toolbarHeight: 48,
            titleSpacing: 12,
            title: const Text('Бензин E10',
                style: TextStyle(fontWeight: FontWeight.w800)),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ActionChip(
                  backgroundColor: barFg.withAlpha(25),
                  side: BorderSide.none,
                  labelStyle: TextStyle(color: barFg),
                  avatar: Icon(
                      st.center?.gps == true
                          ? Icons.my_location
                          : Icons.place_outlined,
                      size: 18,
                      color: barFg),
                  label: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 150),
                    child: Text(st.center?.name ?? 'Определяю…',
                        overflow: TextOverflow.ellipsis),
                  ),
                  onPressed: () => showPlacePicker(context, st),
                ),
              ),
            ],
          ),
          body: IndexedStack(
            index: _pos(st),
            children: [
              for (final id in _ids(st))
                switch (id) {
                  0 => BestPage(st: st),
                  1 => NearPage(st: st),
                  2 => _tab == 2 ? MapPage(st: st) : const SizedBox(),
                  4 => const TipsPage(),
                  5 => const QuizPage(),
                  _ => MorePage(st: st, upd: widget.upd),
                },
            ],
          ),
          bottomNavigationBar: NavigationBar(
            height: 56,
            selectedIndex: _pos(st),
            labelBehavior: NavigationDestinationLabelBehavior.onlyShowSelected,
            onDestinationSelected: (i) => setState(() => _tab = _ids(st)[i]),
            destinations: [
              for (final id in _ids(st))
                switch (id) {
                  0 => const NavigationDestination(
                      icon: Icon(Icons.emoji_events_outlined),
                      selectedIcon: Icon(Icons.emoji_events),
                      label: 'Лучшая'),
                  1 => const NavigationDestination(
                      icon: Icon(Icons.local_gas_station_outlined),
                      selectedIcon: Icon(Icons.local_gas_station),
                      label: 'Рядом'),
                  2 => const NavigationDestination(
                      icon: Icon(Icons.map_outlined),
                      selectedIcon: Icon(Icons.map),
                      label: 'Карта'),
                  5 => const NavigationDestination(
                      icon: Icon(Icons.school_outlined),
                      selectedIcon: Icon(Icons.school),
                      label: 'ПДД'),
                  4 => const NavigationDestination(
                      icon: Icon(Icons.lightbulb_outline),
                      selectedIcon: Icon(Icons.lightbulb),
                      label: 'Советы'),
                  _ => const NavigationDestination(
                      icon: Icon(Icons.tune),
                      selectedIcon: Icon(Icons.tune),
                      label: 'Ещё'),
                },
            ],
          ),
        ),
      ),
    );
  }
}
