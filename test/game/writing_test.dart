import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:letras/game/game.dart';

import 'helpers.dart';

/// Diccionario que acepta todo: estas pruebas son de puntaje, no de palabras.
bool anyWord(String _) => true;

/// Ronda del modo Escrito con las cartas reveladas, en Fácil (solo letras).
GameState writingRound({WritingScoring scoring = WritingScoring.allCorrect, int players = 3}) =>
    started(
      mode: GameMode.writing,
      players: players,
      config: GameConfig(difficulty: Difficulty.easy, scoring: scoring),
    ).draw(Random(1)).reveal(t0);

String blueOf(GameState s) =>
    s.hand.whereType<LetterCard>().firstWhere((c) => c.color == LetterColor.blue).letter;
String redOf(GameState s) =>
    s.hand.whereType<LetterCard>().firstWhere((c) => c.color == LetterColor.red).letter;

WrittenAnswer answer(GameState s, String text, int ms) =>
    WrittenAnswer(round: s.round, text: text, at: t0 + ms);

void main() {
  group('fases', () {
    test('al revelar se abre la escritura con el reloj', () {
      final s = writingRound();
      expect(s.phase, Phase.writing);
      expect(s.timerStartedAt, t0);
      expect(s.timerSeconds, 20);
      expect(s.currentPlayer, isNull);
    });

    test('con Bomba, la mitad del tiempo', () {
      final cfg = onlyEffect(Effect.bomb).copyWith(writeTime: 30);
      final s = drawUntil(started(mode: GameMode.writing, config: cfg), (h) => hasEffect(h, Effect.bomb));
      expect(s.timerSeconds, 15);
      expect(GameConfig(writeTime: 10).writeTimeBomb, 5);
    });

    test('ni Tema ni Duelo en el mazo', () {
      final deck = buildDeck(
          config: GameConfig(), mode: GameMode.writing, cardCount: 5, random: Random(3));
      final effects = deck.whereType<EffectCard>().map((c) => c.effect).toSet();
      expect(effects, isNotEmpty);
      expect(effects.contains(Effect.theme), isFalse);
      expect(effects.contains(Effect.duel), isFalse);
      expect(Effect.duel.allowedIn(GameMode.competition), isFalse);
      expect(Effect.theme.allowedIn(GameMode.competition), isTrue);
    });

    test('solo se cierra mientras se escribe', () {
      final s = started(mode: GameMode.writing).draw(Random(1));
      expect(() => s.closeWriting(answers: const {}, inDictionary: anyWord),
          throwsA(isA<GameRuleException>()));
    });

    test('¿respondieron todos?', () {
      final s = writingRound(players: 2);
      final one = {'p0': answer(s, 'x', 1000)};
      expect(s.everyoneAnswered(one), isFalse);
      expect(s.everyoneAnswered({...one, 'p1': answer(s, 'y', 2000)}), isTrue);
      final old = {...one, 'p1': WrittenAnswer(round: s.round - 1, text: 'y', at: t0)};
      expect(s.everyoneAnswered(old), isFalse, reason: 'respuesta de la ronda anterior');
    });
  });

  group('cierre y puntaje', () {
    test('orden de llegada; incorrecta resta (mínimo 0); se guarda el ganador', () {
      final s = writingRound();
      final stake = s.pointsAtStake;
      final end = s.closeWriting(answers: {
        'p0': answer(s, blueOf(s), 2000),
        'p1': answer(s, blueOf(s), 1000),
        'p2': answer(s, redOf(s), 500),
      }, inDictionary: anyWord);

      expect(end.phase, Phase.waitingToDraw);
      expect(end.lastOutcome, RoundOutcome.completed);
      expect(end.roundResults.map((r) => (r.playerId, r.order)), [('p2', 1), ('p1', 2), ('p0', 3)]);
      expect(end.roundResults.first.verdict.problem, isNotNull);
      expect(end.scores, {'p0': stake, 'p1': stake + 1, 'p2': 0});
      expect(end.history.single.winnerId, 'p1');
    });

    test('solo el primero', () {
      final s = writingRound(scoring: WritingScoring.firstOnly);
      final end = s.closeWriting(answers: {
        'p0': answer(s, blueOf(s), 2000),
        'p1': answer(s, blueOf(s), 1000),
      }, inDictionary: anyWord);
      expect(end.scoreOf('p1'), s.pointsAtStake);
      expect(end.scoreOf('p0'), 0);
    });

    test('por rapidez: +2 al primero, +1 al segundo', () {
      final s = writingRound(scoring: WritingScoring.speed);
      final stake = s.pointsAtStake;
      final end = s.closeWriting(answers: {
        'p0': answer(s, blueOf(s), 3000),
        'p1': answer(s, blueOf(s), 1000),
        'p2': answer(s, blueOf(s), 2000),
      }, inDictionary: anyWord);
      expect(end.scores, {'p1': stake + 2, 'p2': stake + 1, 'p0': stake});
    });

    test('sin respuesta o tarde: 0 puntos', () {
      final s = writingRound().adjustScore('p2', 3);
      final late = s.timerSeconds * 1000 + GameState.answerGraceMs + 1;
      final end = s.closeWriting(answers: {'p1': answer(s, redOf(s), late)}, inDictionary: anyWord);
      final byId = {for (final r in end.roundResults) r.playerId: r};
      expect(byId['p1']!.verdict.problem, AnswerProblem.late);
      expect(byId['p1']!.points, 0);
      expect(byId['p0']!.answered, isFalse);
      expect(byId['p0']!.verdict.problem, AnswerProblem.empty);
      expect(end.roundResults.last.answered, isFalse, reason: 'los que no respondieron, al final');
      expect(end.scores, {'p0': 0, 'p1': 0, 'p2': 3});
      expect(end.lastOutcome, RoundOutcome.noWinner);
      expect(end.history, isEmpty);
    });

    test('ignora respuestas de otra ronda y de desconocidos', () {
      final s = writingRound();
      final end = s.closeWriting(answers: {
        'p0': WrittenAnswer(round: s.round - 1, text: blueOf(s), at: t0),
        'intruso': answer(s, blueOf(s), 100),
      }, inDictionary: anyWord);
      expect(end.roundResults.where((r) => r.answered), isEmpty);
      expect(end.scores.keys, ['p0', 'p1', 'p2']);
    });

    test('usa el diccionario', () {
      final s = writingRound(players: 2);
      final end = s.closeWriting(
        answers: {'p0': answer(s, blueOf(s), 1000)},
        inDictionary: (_) => false,
      );
      expect(end.roundResults.first.verdict.problem, AnswerProblem.notInDictionary);
      expect(end.roundResults.first.points, -1);
    });

    test('al robar se borran los resultados', () {
      final s = writingRound();
      final end = s.closeWriting(answers: {'p0': answer(s, blueOf(s), 1000)}, inDictionary: anyWord);
      expect(end.roundResults, isNotEmpty);
      expect(end.draw(Random(2)).roundResults, isEmpty);
    });
  });

  test('los resultados sobreviven a Firebase', () {
    final s = writingRound();
    final end = s.closeWriting(answers: {
      'p0': answer(s, blueOf(s), 1000),
      'p1': answer(s, '${redOf(s)}x', 1500),
    }, inDictionary: anyWord);
    final back = GameState.fromJson(jsonDecode(jsonEncode(end.toJson())) as Map<String, dynamic>);
    expect(back.toJson(), end.toJson());
    expect(back.roundResults.map((r) => r.verdict), end.roundResults.map((r) => r.verdict));
    expect(back.config.scoring, WritingScoring.allCorrect);
    expect(GameState.fromJson(jsonDecode(jsonEncode(lobby().toJson()..remove('results'))) as Map<String, dynamic>)
        .roundResults, isEmpty);
  });
}
