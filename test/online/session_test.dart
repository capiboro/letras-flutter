import 'dart:math';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:letras/game/game.dart';
import 'package:letras/online/backend.dart';
import 'package:letras/online/guest_session.dart';
import 'package:letras/online/host_session.dart';

import '../game/helpers.dart' show t0, onlyEffect;
import 'memory_backend.dart';

/// Deja que lleguen los cambios pendientes (la "red" del servidor simulado).
Future<void> settle() => pumpEventQueue();

Matcher throwsJoin(JoinFailure f) =>
    throwsA(isA<JoinException>().having((e) => e.reason, 'reason', f));

void main() {
  late MemoryServer server;

  setUp(() => server = MemoryServer());

  Future<HostSession> host({
    GameMode mode = GameMode.competition,
    GameConfig? config,
    DictionaryLoader? dictionary,
  }) =>
      HostSession.create(
        backend: server.client('leader'),
        mode: mode,
        leaderName: 'Boris',
        config: config,
        random: Random(1),
        dictionary: dictionary,
      );

  Future<GuestSession> guest(HostSession h, String uid, [String? name]) =>
      GuestSession.join(backend: server.client(uid), code: h.code, name: name);

  group('crear y unirse', () {
    test('el líder crea la partida con un código válido', () async {
      final h = await host();
      expect(GameCodes.isValid(h.code), isTrue);
      expect(server.record(h.code)!.leaderId, 'leader');
      expect(server.record(h.code)!.state.phase, Phase.setup);
    });

    test('si el código está ocupado, prueba otro', () async {
      final first = await host();
      final second = await host(); // misma semilla: primero intenta el mismo código
      expect(second.code, isNot(first.code));
    });

    test('un jugador pide entrar y el líder lo agrega', () async {
      final h = await host();
      final g = await guest(h, 'alice', 'Alice');
      expect(g.status.value, JoinStatus.pending);
      await settle();
      expect(h.state.value.playerById('alice')!.name, 'Alice');
      expect(g.status.value, JoinStatus.joined);
      expect(g.state.value.players.single.id, 'alice');
    });

    test('si sale de la sala de espera, el líder lo saca de la lista', () async {
      final h = await host();
      h.addLocalPlayer('Uno');
      final g = await guest(h, 'alice', 'Alice');
      await guest(h, 'bob', 'Bob');
      await settle();
      expect(h.state.value.players.map((p) => p.name), ['Uno', 'Alice', 'Bob']);
      await g.leave();
      await settle();
      expect(h.state.value.players.map((p) => p.name), ['Uno', 'Bob']);
      expect(server.record(h.code)!.state.players.map((p) => p.name), ['Uno', 'Bob']);

      // Puede volver a entrar.
      await guest(h, 'alice', 'Alice');
      await settle();
      expect(h.state.value.players.map((p) => p.name), ['Uno', 'Bob', 'Alice']);
    });

    test('si sale mientras busca, no queda en la partida', () async {
      final h = await host();
      final g = await guest(h, 'alice', 'Alice');
      await g.leave(); // antes de que el líder alcance a verlo
      await settle();
      expect(h.state.value.players, isEmpty);
    });

    test('después de empezar, quien sale sigue en la partida', () async {
      final h = await host();
      final g = await guest(h, 'alice', 'Alice');
      await guest(h, 'bob', 'Bob');
      await settle();
      h.start();
      await settle();
      await g.leave();
      await settle();
      expect(h.state.value.players, hasLength(2));
    });

    test('nombre repetido: se rechaza y puede reintentar con otro', () async {
      final h = await host();
      await guest(h, 'alice', 'Ana');
      await settle();
      final g = await guest(h, 'bob', 'ana');
      await settle();
      expect(g.status.value, JoinStatus.rejected);
      expect(g.rejection.value, RuleViolation.nameTaken.name);
      await g.retryJoin('Bob');
      await settle();
      expect(g.status.value, JoinStatus.joined);
      expect(h.state.value.players.map((p) => p.name), ['Ana', 'Bob']);
    });

    test('quien vuelve a entrar con el mismo celular conserva sus puntos', () async {
      final h = await host();
      await guest(h, 'alice', 'Alice');
      await guest(h, 'bob', 'Bob');
      await settle();
      h.start();
      h.adjustScore('alice', 4);
      await settle();
      final again = await guest(h, 'alice', 'Alice');
      await settle();
      expect(again.status.value, JoinStatus.joined);
      expect(h.state.value.scoreOf('alice'), 4);
      expect(h.state.value.players, hasLength(2));
    });

    test('errores al entrar', () async {
      final h = await host();
      await expectLater(GuestSession.join(backend: server.client('x'), code: 'A0', name: 'X'),
          throwsJoin(JoinFailure.invalidCode));
      await expectLater(GuestSession.join(backend: server.client('x'), code: 'ZZZZ', name: 'X'),
          throwsJoin(JoinFailure.notFound));
      h.addLocalPlayer('Uno');
      h.addLocalPlayer('Dos');
      h.start();
      h.finish();
      await h.flush();
      await expectLater(GuestSession.join(backend: server.client('x'), code: h.code, name: 'X'),
          throwsJoin(JoinFailure.alreadyEnded));
    });

    test('el código se acepta en minúsculas y con espacios', () async {
      final h = await host();
      final g = await GuestSession.join(
          backend: server.client('alice'), code: ' ${h.code.toLowerCase()} ', name: 'Alice');
      expect(g.code, h.code);
    });

    test('el espectador solo mira', () async {
      final h = await host();
      final s = await guest(h, 'tv');
      await settle();
      expect(s.status.value, JoinStatus.watching);
      expect(h.state.value.players, isEmpty);
      expect(s.canBuzz, isFalse);
    });

    test('si el líder saca a alguien, no vuelve a entrar solo', () async {
      final h = await host();
      final g = await guest(h, 'alice', 'Alice');
      await settle();
      h.removePlayer('alice');
      await settle();
      h.updateConfig(GameConfig(timeMax: 9)); // otro cambio cualquiera
      await settle();
      expect(h.state.value.players, isEmpty);
      expect(g.status.value, JoinStatus.rejected);
    });
  });

  group('ronda en Competencia', () {
    Future<(HostSession, GuestSession, GuestSession)> ready() async {
      final h = await host(config: onlyEffect(Effect.reverse));
      final a = await guest(h, 'alice', 'Alice');
      final b = await guest(h, 'bob', 'Bob');
      await settle();
      h.start();
      h.draw();
      h.reveal();
      await settle();
      return (h, a, b);
    }

    test('los jugadores ven las cartas y el reloj del líder', () async {
      final (h, a, _) = await ready();
      expect(a.state.value.phase, Phase.buzzerOpen);
      expect(a.state.value.hand, h.state.value.hand);
      expect(a.secondsLeft(), h.state.value.timerSeconds);
    });

    test('gana el primero en presionar', () async {
      final (h, a, b) = await ready();
      final results = await Future.wait([b.buzz(), a.buzz()]);
      expect(results, [true, false]);
      await settle();
      expect(h.state.value.phase, Phase.buzzed);
      expect(h.state.value.currentPlayer!.id, 'bob');
      expect(a.state.value.currentPlayer!.id, 'bob');
      expect(a.canBuzz, isFalse);
    });

    test('el líder juzga y todos ven el puntaje', () async {
      final (h, a, b) = await ready();
      await a.buzz();
      await settle();
      final stake = h.state.value.pointsAtStake;
      h.judge(correct: true);
      await settle();
      expect(b.state.value.scoreOf('alice'), stake);
      expect(b.state.value.phase, Phase.waitingToDraw);
    });

    test('un buzz de la ronda anterior no cuenta en la siguiente', () async {
      final (h, a, _) = await ready();
      await a.buzz();
      await settle();
      h.judge(correct: false);
      h.draw();
      h.reveal();
      await settle();
      expect(h.state.value.phase, Phase.buzzerOpen, reason: 'el buzz viejo sigue guardado');
    });

    test('sin buzz, la ronda se anula cuando se acaba el tiempo', () {
      fakeAsync((async) {
        server.now = () => t0 + async.elapsed.inMilliseconds;
        late HostSession h;
        late GuestSession a;
        host().then((v) => h = v);
        async.flushMicrotasks();
        guest(h, 'alice', 'Alice').then((v) => a = v);
        async.flushMicrotasks();
        h.addLocalPlayer('Mesa');
        h.start();
        h.draw();
        h.reveal();
        async.flushMicrotasks();
        final seconds = h.state.value.timerSeconds;

        async.elapse(Duration(milliseconds: seconds * 1000 - 100));
        expect(h.state.value.phase, Phase.buzzerOpen);
        async.elapse(const Duration(milliseconds: 200));
        expect(h.state.value.phase, Phase.waitingToDraw);
        expect(h.state.value.lastOutcome, RoundOutcome.timedOut);
        expect(a.state.value.lastOutcome, RoundOutcome.timedOut);
      });
    });

    test('si alguien presiona a tiempo, el reloj no anula la ronda', () {
      fakeAsync((async) {
        server.now = () => t0 + async.elapsed.inMilliseconds;
        late HostSession h;
        late GuestSession a;
        host().then((v) => h = v);
        async.flushMicrotasks();
        guest(h, 'alice', 'Alice').then((v) => a = v);
        async.flushMicrotasks();
        h.addLocalPlayer('Mesa');
        h.start();
        h.draw();
        h.reveal();
        async.flushMicrotasks();
        async.elapse(const Duration(seconds: 1));
        a.buzz();
        async.flushMicrotasks();
        async.elapse(const Duration(seconds: 30));
        expect(h.state.value.phase, Phase.buzzed);
      });
    });
  });

  group('ronda en modo Escrito', () {
    // Diccionario de prueba: acepta las palabras de menos de 5 letras.
    Future<bool Function(String)> dictionary() async => (String w) => w.length < 5;

    Future<(HostSession, GuestSession, GuestSession)> ready() async {
      final h = await host(
        mode: GameMode.writing,
        config: GameConfig(difficulty: Difficulty.easy),
        dictionary: dictionary,
      );
      final a = await guest(h, 'alice', 'Alice');
      final b = await guest(h, 'bob', 'Bob');
      await settle();
      h.start();
      h.draw();
      h.reveal();
      await settle();
      return (h, a, b);
    }

    String letter(GameState s, LetterColor color) =>
        s.hand.whereType<LetterCard>().firstWhere((c) => c.color == color).letter;

    test('cada uno envía una respuesta; al responder todos se cierra la ronda', () async {
      final (h, a, b) = await ready();
      expect(a.state.value.phase, Phase.writing);
      expect(a.canAnswer, isTrue);
      final blue = letter(h.state.value, LetterColor.blue);
      final red = letter(h.state.value, LetterColor.red);

      expect(await a.submitAnswer(blue), isTrue);
      await settle();
      expect(a.canAnswer, isFalse);
      expect(await a.submitAnswer('otra'), isFalse, reason: 'una sola por ronda');
      expect(h.state.value.phase, Phase.writing, reason: 'falta Bob');
      expect(h.answers.value.keys, ['alice']);
      expect(b.state.value.answered, ['alice'], reason: 'Bob ve que Alice respondió...');
      expect(() => server.client('bob').watchAnswers(h.code), throwsA(anything),
          reason: '...pero no puede leer qué escribió');
      expect(a.sent.value?.text, blue);

      expect(await b.submitAnswer(red), isTrue);
      await settle();
      final s = h.state.value;
      expect(s.phase, Phase.waitingToDraw);
      expect(s.roundResults.map((r) => (r.playerId, r.verdict.ok)), [('alice', true), ('bob', false)]);
      expect(s.scoreOf('alice'), s.pointsAtStake + 1);
      expect(b.state.value.roundResults, hasLength(2), reason: 'los jugadores ven el resultado');
    });

    test('no se puede responder fuera de la ronda ni sin ser jugador', () async {
      final (h, a, _) = await ready();
      final viewer = await GuestSession.join(backend: server.client('carol'), code: h.code);
      expect(viewer.canAnswer, isFalse);
      expect(await server.client('carol').submitAnswer(h.code, h.state.value.round, 'x'), isFalse);
      await h.closeWritingNow();
      await settle();
      expect(await a.submitAnswer('tarde'), isFalse);
    });

    test('el líder puede cerrar antes; quien no respondió no suma', () async {
      final (h, a, _) = await ready();
      await a.submitAnswer(letter(h.state.value, LetterColor.blue) * 6); // cumple letras, no existe
      await settle();
      await h.closeWritingNow();
      await settle();
      final byId = {for (final r in h.state.value.roundResults) r.playerId: r};
      expect(byId['alice']!.verdict.problem, AnswerProblem.notInDictionary);
      expect(byId['bob']!.answered, isFalse);
    });

    test('se cierra sola cuando se acaba el tiempo', () {
      fakeAsync((async) {
        server.now = () => t0 + async.elapsed.inMilliseconds;
        late HostSession h;
        late GuestSession a;
        host(mode: GameMode.writing, config: GameConfig(difficulty: Difficulty.easy), dictionary: dictionary)
            .then((v) => h = v);
        async.flushMicrotasks();
        guest(h, 'alice', 'Alice').then((v) => a = v);
        async.flushMicrotasks();
        h.addLocalPlayer('Mesa'); // nunca responde
        h.start();
        h.draw();
        h.reveal();
        async.flushMicrotasks();
        a.submitAnswer(letter(h.state.value, LetterColor.blue));
        async.flushMicrotasks();
        final ms = h.state.value.timerSeconds * 1000;

        async.elapse(Duration(milliseconds: ms));
        expect(h.state.value.phase, Phase.writing, reason: 'margen para respuestas en camino');
        async.elapse(const Duration(milliseconds: GameState.answerGraceMs + 100));
        expect(h.state.value.phase, Phase.waitingToDraw);
        expect(h.state.value.history.single.winnerId, 'alice');
      });
    });

    test('si el diccionario no carga, avisa y no cierra', () async {
      final h = await host(
        mode: GameMode.writing,
        config: GameConfig(difficulty: Difficulty.easy),
        dictionary: () async => throw StateError('sin diccionario'),
      );
      await guest(h, 'alice', 'Alice');
      await guest(h, 'bob', 'Bob');
      await settle();
      h
        ..start()
        ..draw()
        ..reveal();
      await h.closeWritingNow();
      expect(h.state.value.phase, Phase.writing);
      expect(h.saveError.value, isA<StateError>());
    });
  });

  group('líder', () {
    test('modo Normal con jugadores escritos por el líder', () async {
      final h = await host(mode: GameMode.normal, config: onlyEffect(Effect.reverse));
      h.addLocalPlayer('Ana');
      h.addLocalPlayer('Beto');
      final tv = await guest(h, 'tv');
      h.start();
      h.draw();
      h.reveal();
      h.judge(correct: true);
      await settle();
      expect(tv.state.value.currentPlayer!.name, 'Beto');
      expect(tv.state.value.ranking.first.name, 'Ana');
    });

    test('muchas acciones seguidas se guardan en orden', () async {
      final h = await host(mode: GameMode.normal);
      for (final n in ['A', 'B', 'C', 'D']) {
        h.addLocalPlayer(n);
      }
      h.start();
      for (var i = 0; i < 5; i++) {
        h.adjustScore(h.state.value.players[i % 4].id, 1);
      }
      await h.flush();
      expect(server.record(h.code)!.state.toJson(), h.state.value.toJson());
    });

    test('si recarga la página, retoma la partida donde estaba', () async {
      final h = await host(mode: GameMode.normal);
      h.addLocalPlayer('Ana');
      h.addLocalPlayer('Beto');
      h.start();
      h.draw();
      await h.dispose();

      final back = await HostSession.resume(backend: server.client('leader'), code: h.code);
      expect(back, isNotNull);
      expect(back!.state.value.toJson(), h.state.value.toJson());
      back.reveal();
      expect(back.state.value.phase, Phase.playerTurn);

      expect(await HostSession.resume(backend: server.client('otro'), code: h.code), isNull);
      expect(await HostSession.resume(backend: server.client('leader'), code: 'ZZZZ'), isNull);
    });

    test('si falla el guardado, avisa', () async {
      final h = await host();
      server.failWrites = true;
      h.addLocalPlayer('Ana');
      await h.flush();
      expect(h.saveError.value, isNotNull);
      server.failWrites = false;
      h.addLocalPlayer('Beto');
      await h.flush();
      expect(h.saveError.value, isNull);
    });

    test('cuando el líder cierra, los jugadores se enteran', () async {
      final h = await host();
      final a = await guest(h, 'alice', 'Alice');
      await settle();
      await h.close();
      await settle();
      expect(a.leaderLeft.value, isTrue);
      expect(server.raw(h.code), isNull);
    });

    group('partidas abandonadas', () {
      test('borra las propias, con sus respuestas, y avisa a los jugadores', () async {
        final h = await host();
        final a = await guest(h, 'alice', 'Alice');
        await settle();
        server.seedAnswer(h.code, 'alice', {'round': 1, 'text': 'PATO', 'at': t0});
        await h.dispose(); // el líder salió sin cerrar

        final done = await HostSession.deleteAbandoned(server.client('leader'), [h.code]);
        await settle();
        expect(done, {h.code});
        expect(server.raw(h.code), isNull);
        expect(server.hasAnswers(h.code), isFalse);
        expect(a.leaderLeft.value, isTrue);
      });

      test('si la partida ya no está, borra las respuestas que quedaron', () async {
        final h = await host();
        server.seedAnswer(h.code, 'alice', {'round': 1, 'text': 'PATO', 'at': t0});
        await h.dispose();
        server.dropGameKeepingAnswers(h.code);

        expect(await HostSession.deleteAbandoned(server.client('leader'), [h.code]), {h.code});
        expect(server.hasAnswers(h.code), isFalse);
      });

      test('no toca un código que ahora es de otro líder', () async {
        final h = await HostSession.create(
            backend: server.client('otro'), mode: GameMode.normal, leaderName: 'Otro', random: Random(1));
        expect(await HostSession.deleteAbandoned(server.client('leader'), [h.code]), {h.code},
            reason: 'ya no hay que revisarlo');
        expect(server.raw(h.code), isNotNull);
      });

      test('sin conexión, lo deja para la próxima', () async {
        final h = await host();
        await h.dispose();
        server.failWrites = true;
        expect(await HostSession.deleteAbandoned(server.client('leader'), [h.code]), isEmpty);
        expect(server.raw(h.code), isNotNull);
        server.failWrites = false;
        expect(await HostSession.deleteAbandoned(server.client('leader'), [h.code]), {h.code});
        expect(server.raw(h.code), isNull);
      });
    });

    test('un jugador no puede modificar el estado aunque lo intente', () async {
      final h = await host();
      final alice = server.client('alice');
      await expectLater(
        alice.saveState(h.code, h.state.value.addPlayer(id: 'alice', name: 'Yo')),
        throwsStateError,
      );
    });
  });
}
