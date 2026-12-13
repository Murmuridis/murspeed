import 'dart:math' as math;
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';

import 'models.dart';
import 'settings.dart';

const ttsCodes = {
  'ru': 'ru-RU',
  'en': 'en-US',
  'nl': 'nl-NL',
  'fr': 'fr-FR',
};

/// Тексты голосовых оповещений на четырёх языках.
class Phrases {
  static const _danger = {
    'ru': 'Зона опасности',
    'en': 'Danger zone',
    'nl': 'Gevarenzone',
    'fr': 'Zone de danger',
  };

  static const _kind = {
    'ru': {
      HazardKind.camera: 'Камера',
      HazardKind.redLight: 'Камера на светофоре',
      HazardKind.average: 'Контроль средней скорости',
      HazardKind.police: 'Впереди полиция',
    },
    'en': {
      HazardKind.camera: 'Speed camera',
      HazardKind.redLight: 'Red light camera',
      HazardKind.average: 'Average speed check',
      HazardKind.police: 'Police ahead',
    },
    'nl': {
      HazardKind.camera: 'Flitser',
      HazardKind.redLight: 'Roodlichtcamera',
      HazardKind.average: 'Trajectcontrole',
      HazardKind.police: 'Politie voor je',
    },
    'fr': {
      HazardKind.camera: 'Zone de danger',
      HazardKind.redLight: 'Zone de danger',
      HazardKind.average: 'Zone de danger',
      HazardKind.police: 'Zone de danger',
    },
  };

  static String _in(String l, String what, int m) => switch (l) {
        'en' => '$what in $m meters',
        'nl' => '$what over $m meter',
        'fr' => '$what dans $m mètres',
        _ => '$what через $m метров',
      };

  static String _lim(String l, int lim, bool slow) => switch (l) {
        'en' => ', limit $lim${slow ? ', slow down' : ''}',
        'nl' => ', limiet $lim${slow ? ', rem af' : ''}',
        'fr' => ', limite $lim${slow ? ', ralentissez' : ''}',
        _ => ', ограничение $lim${slow ? ', снизьте скорость' : ''}',
      };

  static String hazard(Settings s, Hazard h, double dist,
      {int? limit, bool slow = false}) {
    final l = _kind.containsKey(s.lang) ? s.lang : 'ru';
    final what = s.franceMode ? _danger[l]! : _kind[l]![h.kind]!;
    final m = math.max(50, (dist / 50).round() * 50);
    var t = _in(l, what, m);
    if (limit != null) t += _lim(l, limit, slow);
    return t;
  }

  static String over(String l) => switch (l) {
        'en' => 'Speed limit exceeded',
        'nl' => 'Je rijdt te snel',
        'fr' => 'Vitesse excessive',
        _ => 'Превышение скорости',
      };

  static String test(Settings s) {
    final l = _kind.containsKey(s.lang) ? s.lang : 'ru';
    final what = s.franceMode ? _danger[l]! : _kind[l]![HazardKind.camera]!;
    return _in(l, what, 400) + _lim(l, 50, false);
  }
}

/// Голос + двойной сигнал + вибрация. Музыка и навигатор приглушаются.
class AlertService {
  AlertService(this.settings) {
    settings.addListener(_langChanged);
  }
  final Settings settings;

  final FlutterTts _tts = FlutterTts();
  final AudioPlayer _player = AudioPlayer();
  late final Uint8List _beep = _buildBeep();
  String _lang = '';

  Future<void> init() async {
    try {
      await AudioPlayer.global.setAudioContext(AudioContext(
        android: const AudioContextAndroid(
          audioFocus: AndroidAudioFocus.gainTransientMayDuck,
          usageType: AndroidUsageType.assistanceNavigationGuidance,
          contentType: AndroidContentType.speech,
        ),
      ));
    } catch (_) {}
    try {
      await _tts.setSpeechRate(0.5);
      await _tts.setVolume(1.0);
      await _tts.awaitSpeakCompletion(true);
      await _tts.setAudioAttributesForNavigation();
    } catch (_) {}
    await _applyLang();
  }

  void _langChanged() {
    if (settings.lang != _lang) _applyLang();
  }

  Future<void> _applyLang() async {
    _lang = settings.lang;
    try {
      await _tts.setLanguage(ttsCodes[_lang] ?? 'ru-RU');
    } catch (_) {}
  }

  Future<void> warn(String phrase) async {
    if (settings.vibration) HapticFeedback.heavyImpact();
    if (settings.beep) {
      try {
        await _player.play(BytesSource(_beep, mimeType: 'audio/wav'));
        await Future.delayed(const Duration(milliseconds: 700));
      } catch (_) {}
    }
    if (settings.voice) {
      try {
        await _tts.stop();
        await _tts.speak(phrase);
      } catch (_) {}
    }
  }

  void dispose() {
    settings.removeListener(_langChanged);
    _player.dispose();
    _tts.stop();
  }

  /// Два коротких тона 1 кГц, 16 бит, 22050 Гц, моно.
  static Uint8List _buildBeep() {
    const rate = 22050;
    const toneMs = 220;
    const gapMs = 120;
    final tone = rate * toneMs ~/ 1000;
    final gap = rate * gapMs ~/ 1000;
    final total = tone * 2 + gap;
    final data = ByteData(44 + total * 2);
    void str(int off, String s) {
      for (var i = 0; i < s.length; i++) {
        data.setUint8(off + i, s.codeUnitAt(i));
      }
    }

    str(0, 'RIFF');
    data.setUint32(4, 36 + total * 2, Endian.little);
    str(8, 'WAVE');
    str(12, 'fmt ');
    data.setUint32(16, 16, Endian.little);
    data.setUint16(20, 1, Endian.little);
    data.setUint16(22, 1, Endian.little);
    data.setUint32(24, rate, Endian.little);
    data.setUint32(28, rate * 2, Endian.little);
    data.setUint16(32, 2, Endian.little);
    data.setUint16(34, 16, Endian.little);
    str(36, 'data');
    data.setUint32(40, total * 2, Endian.little);
    for (var i = 0; i < total; i++) {
      var v = 0.0;
      final inFirst = i < tone;
      final inSecond = i >= tone + gap;
      if (inFirst || inSecond) {
        final k = inFirst ? i : i - tone - gap;
        final env = math.min(1.0, math.min(k, tone - k) / 200.0);
        v = math.sin(2 * math.pi * 1000 * k / rate) * 0.9 * env;
      }
      data.setInt16(44 + i * 2, (v * 32767).round(), Endian.little);
    }
    return data.buffer.asUint8List();
  }
}
