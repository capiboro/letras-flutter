import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:letras/game/game.dart';

import 'helpers.dart';

Matcher violates(RuleViolation v) =>
    throwsA(isA<GameRuleException>().having((e) => e.violation, 'violation', v));

void main() {
  group('jugadores', () {
    test('el líder necesita nombre', () {
      expect(() => GameState.newSession(mode: GameMode.normal, leaderName: '  '),
          violates(RuleViolation.nameEmpty));
    });

    test('limpia espacios y valida el nombre', () {
      final s = lobby(players: 0);
      expect(s.addPlayer(id: 'a', name: '  Ana  ').players.single.name, 'Ana');
      expect(() => s.addPlayer(id: 'a', name: ' '), violates(RuleViolation.nameEmpty));
      expect(() => s.addPlayer(id: 'a', name: 'x' * 17), violates(RuleViolation.nameTooLong));
      expect(s.addPlayer(id: 'a', name: 'x' * 16).players, hasLength(1));
    });

    test('no permite nombres repetidos, sin importar mayúsculas', () {
      final s = lobby(players: 0).addPlayer(id: 'a', name: 'Ana');
      expect(() => s.addPlayer(id: 'b', name: 'ana'), violates(RuleViolation.nameTaken));
    });

    test('acepta cualquier carácter en el nombre (antes rompía el juego)', () {
      const name = "D'Arcy <b>.#\$/";
      final s = lobby(players: 0).addPlayer(id: 'a', name: name);
      expect(s.players.single.name, name);
      expect(s.scores.keys.single, 'a', reason: 'la clave en Firebase es el id');
    });

    test('rechaza ids que Firebase no acepta como clave', () {
      expect(() => lobby().addPlayer(id: 'a.b', name: 'X'), violates(RuleViolation.invalidId));
      expect(() => lobby().addPlayer(id: '', name: 'X'), violates(RuleViolation.invalidId));
    });

    test('máximo 10 jugadores', () {
      final s = lobby(players: 10);
      expect(() => s.addPlayer(id: 'z', name: 'Once'), violates(RuleViolation.tooManyPlayers));
    });

    test('quien se reconecta con su id conserva sus puntos', () {
      final s = started().adjustScore('p1', 5);
      final again = s.addPlayer(id: 'p1', name: 'Jugador 1');
      expect(identical(again, s), isTrue);
      expect(again.scoreOf('p1'), 5);
    });

    test('en Competencia se puede unir alguien a mitad de partida', () {
      final s = started(mode: GameMode.competition).addPlayer(id: 'nuevo', name: 'Nuevo');
      expect(s.players.last.name, 'Nuevo');
      expect(s.scoreOf('nuevo'), 0);
    });

    test('solo se quita jugadores antes de empezar', () {
      expect(lobby().removePlayer('p1').players.map((p) => p.id), ['p0', 'p2']);
      expect(lobby().removePlayer('p1').scores.containsKey('p1'), isFalse);
      expect(() => started().removePlayer('p1'), violates(RuleViolation.wrongPhase));
      expect(() => lobby().removePlayer('zz'), violates(RuleViolation.unknownPlayer));
    });
  });

  group('inicio', () {
    test('se necesitan 2 jugadores', () {
      expect(() => lobby(players: 1).start(Random(1)), violates(RuleViolation.notEnoughPlayers));
    });

    test('arma el mazo y deja todo en 0', () {
      final s = started(players: 4);
      expect(s.phase, Phase.waitingToDraw);
      expect(s.round, 0);
      // Dificultad Normal (por defecto): 1 espacio de efecto, aunque haya 4 jugadores.
      expect(s.deck, hasLength(240 + (240 * 0.12).round()));
      expect(s.scores, {'p0': 0, 'p1': 0, 'p2': 0, 'p3': 0});
    });

    test('la configuración no se cambia en plena partida', () {
      expect(() => started().withConfig(GameConfig()), violates(RuleViolation.wrongPhase));
      expect(lobby().withConfig(GameConfig(timeMax: 9)).config.timeMax, 9);
    });
  });

  group('ronda en modo Normal', () {
    // Sin efectos activos la mano siempre vale 1 punto y nunca hay Duelo.
    final noEffects = GameConfig(effects: {
      for (final e in Effect.values) e: EffectSetting(active: false, points: 1),
    });

    test('ROBAR → REVELAR → turno de cada jugador → fin de ronda', () {
      var s = started(config: noEffects).draw(Random(3));
      expect(s.phase, Phase.faceDown);
      expect(s.round, 1);
      expect(s.hand, hasLength(2));
      expect(s.timerStartedAt, isNull);
      expect(s.deck, hasLength(240 - 2));

      s = s.reveal(t0);
      expect(s.phase, Phase.playerTurn);
      expect(s.currentPlayer!.id, 'p0');
      expect(s.timerStartedAt, t0);

      s = s.judge(correct: true, now: t0 + 3000);
      expect(s.scoreOf('p0'), 1);
      expect(s.currentPlayer!.id, 'p1');
      expect(s.timerStartedAt, t0 + 3000, reason: 'el reloj parte de nuevo para cada jugador');

      s = s.judge(correct: false, now: t0 + 6000);
      expect(s.scoreOf('p1'), 0, reason: 'el error no baja de 0');
      expect(s.currentPlayer!.id, 'p2');

      s = s.judge(correct: true, now: t0 + 9000);
      expect(s.phase, Phase.waitingToDraw);
      expect(s.lastOutcome, RoundOutcome.completed);
      expect(s.currentPlayer, isNull);
      expect(s.timerStartedAt, isNull);
      expect(s.scores, {'p0': 1, 'p1': 0, 'p2': 1});
      expect(s.history.map((r) => (r.round, r.winnerId)), [(1, 'p0'), (1, 'p2')]);
    });

    test('cada ronda la empieza el siguiente jugador', () {
      var s = started(config: noEffects);
      final random = Random(4);
      List<String> playRound() {
        s = s.draw(random).reveal(t0);
        final order = <String>[];
        while (s.phase == Phase.playerTurn) {
          order.add(s.currentPlayer!.id);
          expect(s.nextPlayer?.id, order.length < 3 ? isNotNull : isNull);
          s = s.judge(correct: true, now: t0);
        }
        return order;
      }

      expect(playRound(), ['p0', 'p1', 'p2']);
      expect(playRound(), ['p1', 'p2', 'p0']);
      expect(playRound(), ['p2', 'p0', 'p1']);
      expect(playRound(), ['p0', 'p1', 'p2']);
    });

    test('un error resta 1 punto', () {
      final s = started(config: noEffects).adjustScore('p0', 4).draw(Random(1)).reveal(t0);
      expect(s.judge(correct: false, now: t0).scoreOf('p0'), 3);
    });

    test('acertar suma los puntos de los efectos en la mesa', () {
      final s = drawUntil(started(players: 5), (h) => hasEffect(h, Effect.bomb) && !hasEffect(h, Effect.duel));
      final expected = pointsForHand(s.hand, s.config);
      expect(expected, greaterThanOrEqualTo(3));
      expect(s.pointsAtStake, expected);
      expect(s.reveal(t0).judge(correct: true, now: t0).scoreOf('p0'), expected);
    });

    test('con Bomba el reloj usa el tiempo de bomba', () {
      final cfg = onlyEffect(Effect.bomb).copyWith(timeMax: 10, timeBomb: 2);
      final withBomb = drawUntil(started(players: 4, config: cfg), (h) => hasEffect(h, Effect.bomb));
      expect(withBomb.timerSeconds, 2);
      final without = drawUntil(started(players: 4, config: cfg), (h) => !hasEffect(h, Effect.bomb));
      expect(without.timerSeconds, 10);
    });

    test('en modo Normal el reloj en 0 no hace nada: decide el líder', () {
      final s = started(config: noEffects).draw(Random(1)).reveal(t0);
      expect(identical(s.expireTimer(t0 + 60000), s), isTrue);
    });

    test('Duelo: sin reloj, el líder elige ganador o lo salta', () {
      final cfg = onlyEffect(Effect.duel);
      final s = drawUntil(started(players: 4, config: cfg), (h) => hasEffect(h, Effect.duel)).reveal(t0);
      expect(s.phase, Phase.duel);
      expect(s.timerStartedAt, isNull);
      expect(() => s.judge(correct: true, now: t0), violates(RuleViolation.wrongPhase));

      final won = s.pickDuelWinner('p2');
      expect(won.phase, Phase.waitingToDraw);
      expect(won.lastOutcome, RoundOutcome.duelWon);
      expect(won.scoreOf('p2'), 1 + 3);
      expect(won.history.single.winnerId, 'p2');

      final skipped = s.skipDuel();
      expect(skipped.lastOutcome, RoundOutcome.noWinner);
      expect(skipped.scores.values.every((v) => v == 0), isTrue);
      expect(skipped.history, isEmpty);
    });
  });

  group('ronda en modo Competencia', () {
    GameState open() => started(mode: GameMode.competition).draw(Random(5)).reveal(t0);

    test('al revelar se abre el buzzer y corre el reloj', () {
      final s = open();
      expect(s.phase, Phase.buzzerOpen);
      expect(s.timerStartedAt, t0);
      expect(s.currentPlayer, isNull);
    });

    test('gana el primero que presiona; los siguientes no cambian nada', () {
      final first = open().buzz('p1');
      expect(first.phase, Phase.buzzed);
      expect(first.currentPlayer!.id, 'p1');
      expect(first.timerStartedAt, isNull, reason: 'el reloj se detiene');
      expect(identical(first.buzz('p2'), first), isTrue);
    });

    test('un id desconocido no puede buzzear', () {
      final s = open();
      expect(identical(s.buzz('intruso'), s), isTrue);
    });

    test('el líder juzga solo a quien presionó y la ronda termina', () {
      final s = open().buzz('p2');
      final ok = s.judge(correct: true, now: t0);
      expect(ok.scoreOf('p2'), s.pointsAtStake);
      expect(ok.phase, Phase.waitingToDraw);
      expect(ok.lastOutcome, RoundOutcome.completed);
      final bad = s.adjustScore('p2', 2).judge(correct: false, now: t0);
      expect(bad.scoreOf('p2'), 1);
      expect(bad.phase, Phase.waitingToDraw);
    });

    test('si nadie presiona antes del tiempo, la ronda se anula', () {
      final s = open();
      final seconds = s.timerSeconds;
      expect(identical(s.expireTimer(t0 + seconds * 1000 - 1), s), isTrue, reason: 'aún no');
      final expired = s.expireTimer(t0 + seconds * 1000);
      expect(expired.phase, Phase.waitingToDraw);
      expect(expired.lastOutcome, RoundOutcome.timedOut);
      expect(expired.scores.values.every((v) => v == 0), isTrue);
    });

    test('si el aviso de tiempo llega después de un buzz, se ignora', () {
      final s = open().buzz('p0');
      expect(identical(s.expireTimer(t0 + 999999), s), isTrue);
    });

    test('nunca reparte cartas de Duelo', () {
      var s = started(mode: GameMode.competition, players: 10, seed: 9);
      final random = Random(9);
      while (s.hasMoreRounds) {
        s = s.draw(random);
        expect(hasEffect(s.hand, Effect.duel), isFalse);
        s = s.reveal(t0).expireTimer(t0 + 60000);
      }
    });
  });

  group('acciones fuera de su momento', () {
    test('cada botón solo funciona en su fase', () {
      final s = started();
      expect(() => s.reveal(t0), violates(RuleViolation.wrongPhase));
      expect(() => s.judge(correct: true, now: t0), violates(RuleViolation.wrongPhase));
      expect(() => s.pickDuelWinner('p0'), violates(RuleViolation.wrongPhase));
      final down = s.draw(Random(1));
      expect(() => down.draw(Random(1)), violates(RuleViolation.wrongPhase));
      expect(() => lobby().draw(Random(1)), violates(RuleViolation.wrongPhase));
    });

    test('el mensaje para la pantalla no trae nombres internos', () {
      final s = started();
      final errors = <GameRuleException>[];
      for (final action in [
        () => s.reveal(t0),
        () => s.adjustScore('p9', 1),
        () => lobby().addPlayer(id: 'con espacio', name: 'Ana'),
      ]) {
        try {
          action();
        } on GameRuleException catch (e) {
          errors.add(e);
        }
      }
      expect(errors.map((e) => e.message), [
        'Eso no se puede hacer en este momento',
        'Ese jugador ya no está en la partida',
        'No se pudo agregar al jugador',
      ]);
      expect(errors.first.toString(), contains('waitingToDraw'), reason: 'el detalle queda en los registros');
    });
  });

  group('fin de partida', () {
    test('con límite de rondas, después de la última ya no se roba', () {
      var s = started(config: GameConfig(roundLimit: 2));
      for (var i = 0; i < 2; i++) {
        expect(s.hasMoreRounds, isTrue);
        s = drawUntil(s, (h) => !hasEffect(h, Effect.duel)).reveal(t0);
        for (var p = 0; p < 3; p++) {
          s = s.judge(correct: true, now: t0);
        }
      }
      expect(s.round, 2);
      expect(s.hasMoreRounds, isFalse);
      expect(() => s.draw(Random(1)), violates(RuleViolation.noMoreRounds));
      expect(s.finish().phase, Phase.ended);
    });

    test('sin límite se juega hasta agotar el mazo', () {
      // Fácil: solo letras, sin Duelo.
      var s = started(players: 2, config: GameConfig(difficulty: Difficulty.easy));
      final random = Random(2);
      while (s.hasMoreRounds) {
        s = s.draw(random).reveal(t0).judge(correct: true, now: t0).judge(correct: false, now: t0);
      }
      expect(s.round, inInclusiveRange(100, 120));
      // Acierta siempre el primero del turno, que se va alternando.
      expect(s.history.map((r) => r.winnerId), [for (var i = 0; i < s.round; i++) 'p${i % 2}']);
    });

    test('se puede terminar desde el menú en cualquier momento', () {
      final mid = started().draw(Random(1)).reveal(t0);
      final ended = mid.finish();
      expect(ended.phase, Phase.ended);
      expect(ended.timerStartedAt, isNull);
      expect(identical(ended.finish(), ended), isTrue);
      expect(() => lobby().finish(), violates(RuleViolation.wrongPhase));
      expect(() => ended.adjustScore('p0', 1), violates(RuleViolation.wrongPhase));
    });

    test('revancha: mismos jugadores, todo en 0 y mazo nuevo', () {
      final ended = started().adjustScore('p0', 7).draw(Random(1)).finish();
      final again = ended.rematch(Random(2));
      expect(again.phase, Phase.waitingToDraw);
      expect(again.players, ended.players);
      expect(again.scores.values.every((v) => v == 0), isTrue);
      expect(again.round, 0);
      expect(again.history, isEmpty);
      expect(again.hand, isEmpty);
      // Mazo completo otra vez: 240 letras + 29 efectos (Normal = 1 espacio de efecto).
      expect(again.deck, hasLength(240 + (240 * 0.12).round()));
    });

    test('revancha con otras reglas vuelve a la configuración', () {
      final s = started().adjustScore('p0', 7).finish().backToSetup();
      expect(s.phase, Phase.setup);
      expect(s.scores.values.every((v) => v == 0), isTrue);
      expect(s.withConfig(GameConfig(timeMax: 12)).config.timeMax, 12);
    });
  });

  group('consultas', () {
    test('ajuste manual de puntos nunca baja de 0', () {
      final s = started().adjustScore('p0', 2).adjustScore('p0', -5);
      expect(s.scoreOf('p0'), 0);
      expect(() => lobby().adjustScore('p0', 1), violates(RuleViolation.wrongPhase));
      expect(() => started().adjustScore('x', 1), violates(RuleViolation.unknownPlayer));
    });

    test('ranking por puntos; en empate, por orden de llegada', () {
      final s = started(players: 4).adjustScore('p2', 3).adjustScore('p3', 1).adjustScore('p1', 1);
      expect(s.ranking.map((p) => p.id), ['p2', 'p1', 'p3', 'p0']);
    });

    test('reloj restante a partir de la hora del servidor', () {
      final s = started(config: GameConfig(timeMax: 5)).draw(Random(1));
      expect(s.secondsLeft(t0), isNull, reason: 'boca abajo no corre');
      final r = drawUntil(started(config: onlyEffect(Effect.reverse)), (h) => true).reveal(t0);
      expect(r.secondsLeft(t0), 5);
      expect(r.secondsLeft(t0 + 1500), 3.5);
      expect(r.secondsLeft(t0 + 9000), 0);
    });

    test('cartas por mano: según la dificultad, no según los jugadores', () {
      expect(lobby(players: 7).cardCount, 3); // Normal, por defecto
      expect(lobby(players: 2).cardCount, 3);
      expect(Difficulty.values.map((d) => lobby(config: GameConfig(difficulty: d)).cardCount),
          [2, 3, 4, 5]);
    });

    test('la dificultad decide cuántos efectos trae cada mano', () {
      for (final d in Difficulty.values) {
        var s = started(config: GameConfig(difficulty: d));
        final random = Random(5);
        final sizes = <int>{};
        for (var i = 0; i < 40; i++) {
          s = s.draw(random);
          sizes.add(s.hand.length);
          s = s.finish().rematch(random); // mano nueva desde un mazo completo
        }
        expect(sizes.reduce(max), d.cardCount, reason: '$d');
        expect(sizes.reduce(min), 2, reason: '$d');
      }
    });
  });

  test('los estados son inmutables', () {
    final before = started();
    final after = before.draw(Random(1));
    expect(before.phase, Phase.waitingToDraw);
    expect(before.round, 0);
    expect(after.round, 1);
    expect(() => (before.players as List).add(const Player(id: 'x', name: 'x')), throwsUnsupportedError);
    expect(() => (before.scores as Map)['p0'] = 99, throwsUnsupportedError);
  });
}
