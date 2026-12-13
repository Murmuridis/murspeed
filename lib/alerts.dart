import 'dart:math' as math;
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';

import 'settings.dart';

/// Голос + двойной сигнал. Музыка и навигатор приглушаются на время оповещения.
class AlertService {
  AlertService(this.settings);
  final Settings settings;

  final FlutterTts _tts = FlutterTts();
  final AudioPlayer _player = AudioPlayer();
  late final Uint8List _beep = _buildBeep();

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
      await _tts.setLanguage('ru-RU');
      await _tts.setSpeechRate(0.5);
      await _tts.setVolume(1.0);
      await _tts.awaitSpeakCompletion(true);
      await _tts.setAudioAttributesForNavigation();
    } catch (_) {}
  }

  Future<void> warn(String phrase) async {
    HapticFeedback.heavyImpact();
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
        // плавное нарастание/затухание, чтобы не щёлкало
        final env = math.min(1.0, math.min(k, tone - k) / 200.0);
        v = math.sin(2 * math.pi * 1000 * k / rate) * 0.9 * env;
      }
      data.setInt16(44 + i * 2, (v * 32767).round(), Endian.little);
    }
    return data.buffer.asUint8List();
  }
}
