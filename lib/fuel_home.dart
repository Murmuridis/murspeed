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

  @override
  void initState() {
    super.initState();
    widget.st.addListener(_onState);
    _maybeLoad();
  }

  @override
  void didUpdateWidget(FuelHome old) {
    super.didUpdateWidget(old);
    _maybeLoad();
  }

  @override
  void dispose() {
    widget.st.removeListener(_onState);
    super.dispose();
  }

  void _maybeLoad() {
    if (widget.active && !_loaded) {
      _loaded = true;
      widget.st.load();
    }
  }

  void _onState() {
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
    final theme = ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: ColorScheme.fromSeed(
        seedColor: kFuelGreen,
        brightness: Brightness.dark,
        secondary: kFuelAmber,
      ),
      scaffoldBackgroundColor: const Color(0xFF0E1412),
      cardTheme: const CardThemeData(
        elevation: 0.5,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(14))),
      ),
    );
    return Theme(
      data: theme,
      child: ListenableBuilder(
        listenable: st,
        builder: (context, _) => Scaffold(
          appBar: AppBar(
            backgroundColor: kFuelGreen,
            foregroundColor: Colors.white,
            toolbarHeight: 48,
            titleSpacing: 12,
            title: const Text('Бензин E10',
                style: TextStyle(fontWeight: FontWeight.w800)),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ActionChip(
                  backgroundColor: Colors.white.withAlpha(30),
                  side: BorderSide.none,
                  labelStyle: const TextStyle(color: Colors.white),
                  avatar: Icon(
                      st.center?.gps == true
                          ? Icons.my_location
                          : Icons.place_outlined,
                      size: 18,
                      color: Colors.white),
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
            height: 60,
            selectedIndex: _pos(st),
            labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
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
                      label: 'Настройки'),
                },
            ],
          ),
        ),
      ),
    );
  }
}
