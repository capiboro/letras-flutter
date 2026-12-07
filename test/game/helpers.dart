import 'dart:math';

import 'package:letras/game/game.dart';

const t0 = 1700000000000; // "ahora" fijo para las pruebas, en ms

GameState lobby({
  GameMode mode = GameMode.normal,
  int players = 3,
  GameConfig? config,
}) {
  var s = GameState.newSession(mode: mode, leaderName: 'Boris', config: config);
  for (var i = 0; i < players; i++) {
    s = s.addPlayer(id: 'p$i', name: 'Jugador $i');
  }
  return s;
}

GameState started({
  GameMode mode = GameMode.normal,
  int players = 3,
  GameConfig? config,
  int seed = 1,
}) =>
    lobby(mode: mode, players: players, config: config).start(Random(seed));

/// Roba con distintas semillas hasta que la mano cumpla [test].
GameState drawUntil(GameState s, bool Function(List<GameCard> hand) test) {
  for (var seed = 0; seed < 5000; seed++) {
    final d = s.draw(Random(seed));
    if (test(d.hand)) return d;
  }
  throw StateError('Ninguna semilla produjo la mano buscada');
}

bool hasEffect(List<GameCard> hand, Effect e) =>
    hand.any((c) => c is EffectCard && c.effect == e);

/// Configuración con un solo efecto activo.
GameConfig onlyEffect(Effect only) => GameConfig(effects: {
      for (final e in Effect.values)
        e: EffectSetting(active: e == only, points: e.defaultPoints),
    });
