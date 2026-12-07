import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Sonidos y vibración. Los archivos se generan con tool/make_sounds.py.
/// Si el dispositivo no puede reproducir, el juego sigue sin sonido.
class Sfx {
  Sfx._();
  static final instance = Sfx._();

  /// En las pruebas automáticas se apaga (no hay parlantes).
  static bool enabled = true;

  final _players = <String, AudioPlayer>{};

  Future<void> _play(String name) async {
    if (!enabled) return;
    try {
      final player = _players[name] ??= AudioPlayer()..setPlayerMode(PlayerMode.lowLatency);
      await player.stop();
      await player.play(AssetSource('sounds/$name.wav'));
    } catch (e) {
      debugPrint('Sonido $name: $e');
    }
  }

  void tick({bool urgent = false}) => _play(urgent ? 'tick_urgent' : 'tick');
  void flip() => _play('flip');
  void ok() => _play('ok');
  void fail() => _play('fail');
  void buzzer() => _play('buzzer');

  void vibrate({bool strong = false}) {
    if (!enabled) return;
    strong ? HapticFeedback.heavyImpact() : HapticFeedback.mediumImpact();
  }
}
