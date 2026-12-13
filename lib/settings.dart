import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class Settings extends ChangeNotifier {
  late SharedPreferences _p;

  bool voice = true;
  bool beep = true;
  bool waze = true;
  bool franceMode = false;
  int warnMeters = 500;

  Future<void> load() async {
    _p = await SharedPreferences.getInstance();
    voice = _p.getBool('voice') ?? true;
    beep = _p.getBool('beep') ?? true;
    waze = _p.getBool('waze') ?? true;
    franceMode = _p.getBool('france') ?? false;
    warnMeters = _p.getInt('warn') ?? 500;
  }

  SharedPreferences get prefs => _p;

  void update({bool? voice, bool? beep, bool? waze, bool? franceMode, int? warnMeters}) {
    if (voice != null) {
      this.voice = voice;
      _p.setBool('voice', voice);
    }
    if (beep != null) {
      this.beep = beep;
      _p.setBool('beep', beep);
    }
    if (waze != null) {
      this.waze = waze;
      _p.setBool('waze', waze);
    }
    if (franceMode != null) {
      this.franceMode = franceMode;
      _p.setBool('france', franceMode);
    }
    if (warnMeters != null) {
      this.warnMeters = warnMeters;
      _p.setInt('warn', warnMeters);
    }
    notifyListeners();
  }
}
