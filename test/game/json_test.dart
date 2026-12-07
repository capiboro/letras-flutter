import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:letras/game/game.dart';

import 'helpers.dart';

/// Simula lo que hace Firebase al guardar: pasa por JSON, borra los `null` y
/// las listas o mapas vacíos.
Object? firebaseStore(Object? value) {
  Object? prune(Object? v) => switch (v) {
        final Map<String, dynamic> m => () {
            final out = <String, dynamic>{};
            m.forEach((k, x) {
              final p = prune(x);
              if (p != null) out[k] = p;
            });
            return out.isEmpty ? null : out;
          }(),
        final List<dynamic> l => l.isEmpty ? null : l.map(prune).toList(),
        _ => v,
      };
  return prune(jsonDecode(jsonEncode(value)));
}

GameState reload(GameState s) =>
    GameState.fromJson(firebaseStore(s.toJson())! as Map<String, dynamic>);

void main() {
  test('el estado sobrevive a Firebase en cada fase', () {
    final states = <String, GameState>{
      'setup vacío': lobby(players: 0),
      'setup': lobby(),
      'esperando': started(players: 5),
      'boca abajo': started(players: 5).draw(Random(1)),
      'turno': drawUntil(started(players: 5), (h) => !hasEffect(h, Effect.duel)).reveal(t0),
      'duelo': drawUntil(started(players: 5), (h) => hasEffect(h, Effect.duel)).reveal(t0),
      'tema': drawUntil(started(players: 5), (h) => hasEffect(h, Effect.theme)),
      'buzzer': started(mode: GameMode.competition).draw(Random(1)).reveal(t0),
      'buzzeó': started(mode: GameMode.competition).draw(Random(1)).reveal(t0).buzz('p1'),
      'fin de ronda': started(mode: GameMode.competition)
          .draw(Random(1))
          .reveal(t0)
          .buzz('p1')
          .judge(correct: true, now: t0),
      'terminada': started().adjustScore('p0', 3).finish(),
    };
    for (final MapEntry(key: name, value: s) in states.entries) {
      final back = reload(s);
      expect(back.toJson(), s.toJson(), reason: name);
      expect(back.phase, s.phase, reason: name);
    }
  });

  test('la dificultad se guarda; si falta, es Normal', () {
    final hard = lobby(config: GameConfig(difficulty: Difficulty.extreme));
    expect(reload(hard).config.difficulty, Difficulty.extreme);
    final json = jsonDecode(jsonEncode(lobby().toJson())) as Map<String, dynamic>;
    (json['config'] as Map).remove('difficulty');
    expect(GameState.fromJson(json).config.difficulty, Difficulty.normal);
  });

  test('tolera una lista que Firebase devuelve como mapa', () {
    final json = jsonDecode(jsonEncode(lobby().toJson())) as Map<String, dynamic>;
    final list = json['players'] as List;
    json['players'] = {'0': list[0], '2': list[2], '1': list[1]};
    expect(GameState.fromJson(json).players.map((p) => p.id), ['p0', 'p1', 'p2']);
  });

  test('una partida recargada a mitad de ronda sigue igual', () {
    final s = drawUntil(started(players: 4), (h) => !hasEffect(h, Effect.duel))
        .reveal(t0)
        .judge(correct: true, now: t0 + 2000);
    final back = reload(s);
    expect(back.currentPlayer, s.currentPlayer);
    final next = back.judge(correct: true, now: t0 + 4000);
    expect(next.toJson(), s.judge(correct: true, now: t0 + 4000).toJson());
  });

  test('las cartas guardan el tema', () {
    final card = EffectCard(Effect.theme, theme: GameTheme.fromId('frutas'));
    expect(GameCard.fromJson(card.toJson()), card);
    expect(card.toJson(), {'t': 'eff', 'e': 'theme', 'th': 'frutas'});
    expect(const LetterCard(LetterColor.red, 'Ñ').toJson(), {'t': 'red', 'l': 'Ñ'});
  });

  test('un dato desconocido falla con un error claro', () {
    expect(() => GameCard.fromJson(const {'t': 'verde'}), throwsFormatException);
    expect(() => GameCard.fromJson(const {'t': 'eff', 'e': 'nada'}), throwsFormatException);
  });
}
