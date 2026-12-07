import 'card.dart';
import 'config.dart';
import 'deck.dart';
import 'player.dart';
import 'word_check.dart';

/// Lo que un jugador envió en una ronda del modo Escrito.
class WrittenAnswer {
  const WrittenAnswer({required this.round, required this.text, required this.at});

  final int round;
  final String text;

  /// Hora del servidor (ms) en que llegó: decide el orden.
  final int at;
}

/// Resultado de un jugador en una ronda del modo Escrito.
class AnswerResult {
  const AnswerResult({
    required this.playerId,
    required this.text,
    required this.order,
    required this.verdict,
    required this.points,
  });

  final String playerId;

  /// Lo que escribió (vacío si no respondió).
  final String text;

  /// Orden de llegada desde 1; `null` si no respondió.
  final int? order;
  final WordVerdict verdict;

  /// Cambio de puntaje (antes de aplicar el mínimo de 0).
  final int points;

  bool get answered => order != null;

  Map<String, Object?> toJson() => {
        'player': playerId,
        'text': text,
        'order': order,
        'problem': verdict.problem?.name,
        'letter': verdict.letter,
        'word': verdict.word,
        'points': points,
      };

  factory AnswerResult.fromJson(Map<dynamic, dynamic> json) {
    final problem = switch (json['problem']) {
      final String name => AnswerProblem.values.byName(name),
      _ => null,
    };
    return AnswerResult(
      playerId: json['player'] as String,
      text: json['text'] as String? ?? '',
      order: (json['order'] as num?)?.toInt(),
      verdict: problem == null
          ? const WordVerdict.ok()
          : WordVerdict.fail(problem, letter: json['letter'] as String?, word: json['word'] as String?),
      points: (json['points'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Revisa y puntúa las respuestas de una ronda.
///
/// - Las respuestas se ordenan por hora de llegada al servidor.
/// - Correcta: suma según [WritingScoring]. Incorrecta: −1. Tarde o sin
///   respuesta: 0.
/// - Devuelve primero las que llegaron (en orden) y después quienes no
///   respondieron (en el orden de la lista de jugadores).
List<AnswerResult> scoreWritingRound({
  required List<Player> players,
  required Map<String, WrittenAnswer> answers,
  required List<GameCard> hand,
  required GameConfig config,
  required int round,
  required int deadline,
  required bool Function(String word) inDictionary,
}) {
  final stake = pointsForHand(hand, config);
  final ids = {for (final p in players) p.id};
  final arrived = [
    for (final MapEntry(key: id, value: a) in answers.entries)
      if (ids.contains(id) && a.round == round) (id: id, answer: a),
  ]..sort((x, y) {
      final byTime = x.answer.at.compareTo(y.answer.at);
      return byTime != 0 ? byTime : x.id.compareTo(y.id);
    });

  final results = <AnswerResult>[];
  var correctSoFar = 0;
  for (final (i, (:id, :answer)) in arrived.indexed) {
    final verdict = answer.at > deadline
        ? const WordVerdict.fail(AnswerProblem.late)
        : checkAnswer(answer.text, hand, inDictionary: inDictionary);
    final int points;
    if (verdict.ok) {
      points = config.scoring.pointsFor(stake: stake, correctIndex: correctSoFar++);
    } else {
      points = verdict.problem == AnswerProblem.late ? 0 : -1;
    }
    results.add(AnswerResult(
      playerId: id,
      text: answer.text.trim(),
      order: i + 1,
      verdict: verdict,
      points: points,
    ));
  }
  final answeredIds = {for (final a in arrived) a.id};
  for (final p in players) {
    if (!answeredIds.contains(p.id)) {
      results.add(AnswerResult(
        playerId: p.id,
        text: '',
        order: null,
        verdict: const WordVerdict.fail(AnswerProblem.empty),
        points: 0,
      ));
    }
  }
  return results;
}
