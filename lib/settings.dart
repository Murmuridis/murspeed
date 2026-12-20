import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';

class Settings extends ChangeNotifier {
  late SharedPreferences _p;

  Future<void> load() async => _p = await SharedPreferences.getInstance();
  SharedPreferences get prefs => _p;

  bool _b(String k, bool d) => _p.getBool(k) ?? d;
  int _i(String k, int d) => _p.getInt(k) ?? d;
  String _s(String k, String d) => _p.getString(k) ?? d;

  void put(String k, Object v) {
    if (v is bool) {
      _p.setBool(k, v);
    } else if (v is int) {
      _p.setInt(k, v);
    } else if (v is String) {
      _p.setString(k, v);
    }
    notifyListeners();
  }

  // оповещения
  bool get voice => _b('voice', true);
  bool get beep => _b('beep', true);
  bool get vibration => _b('vibration', true);
  bool get directionOnly => _b('dironly', true);
  bool get franceMode => _b('france', false);
  int get warnMeters => _i('warn', 500);
  int get warnSeconds => _i('warns', 14);
  String get lang => _s('lang', 'ru');

  // скорость
  bool get overspeedAlert => _b('overalert', true);
  int get tolerance => _i('tol', 2);

  /// Порог сильного превышения (красный фон и сигнал), км/ч сверх ограничения.
  int get majorOver => _i('major', 10);
  int get customLimit => _i('customlimit', 0);

  // отображение
  bool get analog => _b('analog', false);

  /// Тема экрана скорости: 0 — классика, 1–4 — см. skins.dart.
  int get skin => _i('skin', 0);

  /// Крупно показывать ограничение скорости вместо скорости (скорость — в малом кружке).
  bool get limitBig => _b('limitbig', false);
  int get layout => _i('layout', 0);

  /// Магнитный компас на стоянке и при медленном движении.
  bool get compass => _b('compass', true);

  /// Радар: север всегда вверху (иначе — по ходу движения).
  bool get northUp => _b('northup', false);

  /// Пузырь со скоростью поверх других приложений, когда «Артисты» в фоне.
  bool get bubble => _b('bubble', false);

  /// Праздничное оформление: 0 — выкл, 1 — гирлянда всегда,
  /// 2 — авто (гирлянда с 1 декабря по 14 января).
  int get festive => _i('festive', 2);
  bool get garlandNow {
    if (festive == 1) return true;
    if (festive == 0) return false;
    final n = DateTime.now();
    return n.month == 12 || (n.month == 1 && n.day <= 14);
  }
  bool get mph => _b('mph', false);
  bool get showTrip => _b('showtrip', true);
  bool get fuelOnRoad => _b('fuelonroad', true); // заправки на экране скорости
  int get hud => _i('hud', 0);
  int get theme => _i('theme', 0);
  int get radarRange => _i('radar', 1500);

  // данные
  int get nearRadiusKm => _i('nearkm', 6);
  int get autoUpdateDays => _i('autodays', 7);

  bool kindOn(HazardKind k) => _b('kind_${k.name}', true);
}
