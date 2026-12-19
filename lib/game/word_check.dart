import 'card.dart';
import 'catalog.dart';

/// Revisión automática de respuestas del modo Escrito.
///
/// Reglas acordadas con Boris (ver docs/modo-escrito.md):
/// - La palabra debe contener la letra obligatoria (azul) y no la prohibida (roja).
/// - Reversa intercambia los colores en todas las reglas.
/// - Comodín: la obligatoria deja de serlo.
/// - Inicia con / Termina en: la obligatoria va al principio / al final.
/// - Doble: dos palabras distintas y cada una cumple todo.
/// - Debe existir en el diccionario. Los tildes no importan; la Ñ sí.

/// Mayúsculas y sin tildes (Á→A, Ü→U), conservando la Ñ. Quita espacios de
/// los extremos y deja un solo espacio entre palabras.
///
/// Algunos teclados escriben la tilde como un signo aparte que se combina con
/// la letra anterior: una N seguida de la tilde sola es Ñ, y los demás signos
/// combinados se quitan.
String normalizeWord(String text) {
  final upper = text.trim().toUpperCase();
  final out = <String>[];
  var lastSpace = false;
  for (final rune in upper.runes) {
    if (rune >= 0x300 && rune <= 0x36F) {
      if (rune == _combiningTilde && out.isNotEmpty && out.last == 'N') out.last = 'Ñ';
      continue;
    }
    final ch = String.fromCharCode(rune);
    if (ch.trim().isEmpty) {
      if (!lastSpace && out.isNotEmpty) out.add(' ');
      lastSpace = true;
      continue;
    }
    lastSpace = false;
    out.add(_accents[ch] ?? ch);
  }
  return out.join();
}

const _combiningTilde = 0x303;

const _accents = {
  'Á': 'A', 'É': 'E', 'Í': 'I', 'Ó': 'O', 'Ú': 'U', 'Ü': 'U', //
  'À': 'A', 'È': 'E', 'Ì': 'I', 'Ò': 'O', 'Ù': 'U', //
  'Ä': 'A', 'Ë': 'E', 'Ï': 'I', 'Ö': 'O', //
  'Â': 'A', 'Ê': 'E', 'Î': 'I', 'Ô': 'O', 'Û': 'U',
};

final _onlyLetters = RegExp(r'^[A-ZÑ]+$');

/// Por qué una respuesta no vale.
enum AnswerProblem {
  /// No escribió nada.
  empty,

  /// Tiene números, signos o guiones.
  notLetters,

  /// Con Doble se piden dos palabras; sin Doble, una.
  wrongWordCount,

  /// Con Doble, las dos palabras son la misma.
  repeatedWord,

  /// No contiene la letra obligatoria.
  missingLetter,

  /// Contiene la letra prohibida.
  forbiddenLetter,

  /// Inicia con: no empieza con la letra.
  wrongStart,

  /// Termina en: no termina con la letra.
  wrongEnd,

  /// No está en el diccionario.
  notInDictionary,

  /// Llegó después de que se acabó el tiempo.
  late,
}

/// Resultado de revisar una respuesta.
class WordVerdict {
  const WordVerdict.ok() : problem = null, letter = null, word = null;
  const WordVerdict.fail(AnswerProblem this.problem, {this.letter, this.word});

  final AnswerProblem? problem;

  /// La letra involucrada (para "no contiene la T").
  final String? letter;

  /// La palabra con el problema (útil con Doble).
  final String? word;

  bool get ok => problem == null;

  /// Explicación corta para mostrar en pantalla.
  String get message => switch (problem) {
        null => 'Correcta',
        AnswerProblem.empty => 'Sin respuesta',
        AnswerProblem.notLetters => 'Solo letras',
        AnswerProblem.wrongWordCount => 'Cantidad de palabras incorrecta',
        AnswerProblem.repeatedWord => 'Las dos palabras son iguales',
        AnswerProblem.missingLetter => _about('no contiene la $letter'),
        AnswerProblem.forbiddenLetter => _about('contiene la $letter'),
        AnswerProblem.wrongStart => _about('no empieza con $letter'),
        AnswerProblem.wrongEnd => _about('no termina en $letter'),
        AnswerProblem.notInDictionary => _about('no está en el diccionario'),
        AnswerProblem.late => 'Llegó tarde',
      };

  /// "GATO: no contiene la T" (con Doble) o "No contiene la T".
  String _about(String text) =>
      word == null ? text[0].toUpperCase() + text.substring(1) : '$word: $text';


  @override
  bool operator ==(Object other) =>
      other is WordVerdict && other.problem == problem && other.letter == letter && other.word == word;

  @override
  int get hashCode => Object.hash(problem, letter, word);

  @override
  String toString() => 'WordVerdict($message)';
}

/// Revisa [text] contra las cartas de la mano.
///
/// [inDictionary] recibe una palabra ya normalizada (ver [normalizeWord]).
WordVerdict checkAnswer(
  String text,
  List<GameCard> hand, {
  required bool Function(String word) inDictionary,
}) {
  final normalized = normalizeWord(text);
  if (normalized.isEmpty) return const WordVerdict.fail(AnswerProblem.empty);

  bool has(Effect e) => hand.any((c) => c is EffectCard && c.effect == e);
  String letterOf(LetterColor color) =>
      hand.whereType<LetterCard>().firstWhere((c) => c.color == color).letter;

  final reverse = has(Effect.reverse);
  final required = letterOf(reverse ? LetterColor.red : LetterColor.blue);
  final forbidden = letterOf(reverse ? LetterColor.blue : LetterColor.red);
  final requiredIsOptional = has(Effect.wild);
  final mustStart = has(Effect.start);
  final mustEnd = has(Effect.end);

  final words = normalized.split(' ');
  final expected = has(Effect.doubleWord) ? 2 : 1;
  if (words.any((w) => !_onlyLetters.hasMatch(w))) {
    return const WordVerdict.fail(AnswerProblem.notLetters);
  }
  if (words.length != expected) return const WordVerdict.fail(AnswerProblem.wrongWordCount);
  if (expected == 2 && words[0] == words[1]) {
    return const WordVerdict.fail(AnswerProblem.repeatedWord);
  }

  // En Doble se nombra la palabra con problema; con una sola no hace falta.
  String? label(String w) => expected == 2 ? w : null;
  for (final w in words) {
    if (!requiredIsOptional && !w.contains(required)) {
      return WordVerdict.fail(AnswerProblem.missingLetter, letter: required, word: label(w));
    }
    if (w.contains(forbidden)) {
      return WordVerdict.fail(AnswerProblem.forbiddenLetter, letter: forbidden, word: label(w));
    }
    if (mustStart && !w.startsWith(required)) {
      return WordVerdict.fail(AnswerProblem.wrongStart, letter: required, word: label(w));
    }
    if (mustEnd && !w.endsWith(required)) {
      return WordVerdict.fail(AnswerProblem.wrongEnd, letter: required, word: label(w));
    }
  }
  // El diccionario al final: es la revisión más cara.
  for (final w in words) {
    if (!inDictionary(w)) {
      return WordVerdict.fail(AnswerProblem.notInDictionary, word: label(w));
    }
  }
  return const WordVerdict.ok();
}

/// Resumen corto de lo que pide la mano, para recordárselo al jugador:
/// por ejemplo `['Con T', 'Sin M', 'Empieza con T']`.
List<String> ruleSummary(List<GameCard> hand) {
  bool has(Effect e) => hand.any((c) => c is EffectCard && c.effect == e);
  final letters = hand.whereType<LetterCard>();
  if (letters.length < 2) return const [];
  String letterOf(LetterColor color) => letters.firstWhere((c) => c.color == color).letter;
  final reverse = has(Effect.reverse);
  final required = letterOf(reverse ? LetterColor.red : LetterColor.blue);
  final forbidden = letterOf(reverse ? LetterColor.blue : LetterColor.red);
  return [
    if (has(Effect.wild)) '$required opcional' else 'Con $required',
    'Sin $forbidden',
    if (has(Effect.start)) 'Empieza con $required',
    if (has(Effect.end)) 'Termina en $required',
    if (has(Effect.doubleWord)) '2 palabras',
  ];
}
