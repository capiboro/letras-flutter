import 'package:flutter_test/flutter_test.dart';
import 'package:letras/game/game.dart';

/// Diccionario de prueba (palabras ya normalizadas).
const _words = {
  'PATO', 'GATO', 'TAZA', 'MAPA', 'MESA', 'TOMATE', 'CANCION', 'NIÑO', 'PINGUINO', //
  'TREN', 'TORO', 'ARBOL', 'SOL', 'LUNA', 'ROSA', 'PERRO',
};
bool inDict(String w) => _words.contains(w);

/// Mano con azul [blue], roja [red] y los efectos indicados.
List<GameCard> hand(String blue, String red, [List<Effect> effects = const []]) => [
      LetterCard(LetterColor.blue, blue),
      LetterCard(LetterColor.red, red),
      for (final e in effects) EffectCard(e),
    ];

WordVerdict check(String text, List<GameCard> h) => checkAnswer(text, h, inDictionary: inDict);

Matcher fails(AnswerProblem p, {String? letter}) => isA<WordVerdict>()
    .having((v) => v.problem, 'problem', p)
    .having((v) => v.letter, 'letter', letter);

void main() {
  group('normalizeWord', () {
    test('mayúsculas, sin tildes, con Ñ', () {
      expect(normalizeWord('canción'), 'CANCION');
      expect(normalizeWord('Pingüino'), 'PINGUINO');
      expect(normalizeWord('niño'), 'NIÑO');
      expect(normalizeWord('ÁRBOL'), 'ARBOL');
    });

    test('tildes escritas como signo aparte (algunos teclados)', () {
      // n + tilde combinada, o + acento combinado, u + diéresis combinada.
      expect(normalizeWord('nin\u0303o'), 'NIÑO');
      expect(normalizeWord('N\u0303ANDU\u0301'), 'ÑANDU');
      expect(normalizeWord('cancio\u0301n'), 'CANCION');
      expect(normalizeWord('pingu\u0308ino'), 'PINGUINO');
      expect(normalizeWord('\u0303ala'), 'ALA', reason: 'sin letra antes, el signo se quita');
      expect(normalizeWord('ni\u0303o'), 'NIO', reason: 'la tilde de la Ñ solo sobre la N');
    });

    test('espacios de sobra', () {
      expect(normalizeWord('  gato   pato  '), 'GATO PATO');
      expect(normalizeWord('   '), '');
    });
  });

  group('regla base: contiene la azul, no la roja', () {
    final h = hand('T', 'M');

    test('vale', () {
      expect(check('pato', h).ok, isTrue);
      expect(check('Gato', h).ok, isTrue);
    });

    test('falta la azul', () => expect(check('luna', h), fails(AnswerProblem.missingLetter, letter: 'T')));
    test('tiene la roja', () => expect(check('tomate', h), fails(AnswerProblem.forbiddenLetter, letter: 'M')));
    test('no está en el diccionario', () => expect(check('tatata', h), fails(AnswerProblem.notInDictionary)));
    test('vacía', () => expect(check('  ', h), fails(AnswerProblem.empty)));
    test('con números o signos', () {
      expect(check('pato1', h), fails(AnswerProblem.notLetters));
      expect(check('pa-to', h), fails(AnswerProblem.notLetters));
    });
    test('dos palabras sin Doble', () => expect(check('pato gato', h), fails(AnswerProblem.wrongWordCount)));

    test('los tildes no importan; la Ñ sí', () {
      expect(check('canción', hand('C', 'M')).ok, isTrue);
      expect(check('niño', hand('Ñ', 'T')).ok, isTrue);
      expect(check('niño', hand('N', 'T')).ok, isTrue, reason: 'NIÑO también tiene N');
      expect(check('luna', hand('Ñ', 'T')), fails(AnswerProblem.missingLetter, letter: 'Ñ'));
    });
  });

  group('efectos', () {
    test('Reversa: hay que usar la roja y evitar la azul', () {
      final h = hand('T', 'M', [Effect.reverse]);
      expect(check('mesa', h).ok, isTrue);
      expect(check('pato', h), fails(AnswerProblem.missingLetter, letter: 'M'));
      expect(check('tomate', h), fails(AnswerProblem.forbiddenLetter, letter: 'T'));
    });

    test('Comodín: la azul es opcional, la roja sigue prohibida', () {
      final h = hand('T', 'M', [Effect.wild]);
      expect(check('luna', h).ok, isTrue);
      expect(check('pato', h).ok, isTrue);
      expect(check('mapa', h), fails(AnswerProblem.forbiddenLetter, letter: 'M'));
    });

    test('Inicia con', () {
      final h = hand('T', 'M', [Effect.start]);
      expect(check('taza', h).ok, isTrue);
      expect(check('pato', h), fails(AnswerProblem.wrongStart, letter: 'T'));
    });

    test('Termina en', () {
      final h = hand('O', 'M', [Effect.end]);
      expect(check('pato', h).ok, isTrue);
      expect(check('sol', h), fails(AnswerProblem.wrongEnd, letter: 'O'));
    });

    test('Reversa invierte Inicia con y Termina en', () {
      expect(check('mesa', hand('T', 'M', [Effect.reverse, Effect.start])).ok, isTrue);
      expect(check('rosa', hand('T', 'A', [Effect.reverse, Effect.end])).ok, isTrue);
      expect(check('mapa', hand('T', 'A', [Effect.reverse, Effect.end])).ok, isTrue);
      expect(check('arbol', hand('T', 'A', [Effect.reverse, Effect.end])),
          fails(AnswerProblem.wrongEnd, letter: 'A'));
    });

    test('Doble: dos palabras distintas, ambas cumplen', () {
      final h = hand('T', 'M', [Effect.doubleWord]);
      expect(check('pato gato', h).ok, isTrue);
      expect(check('pato', h), fails(AnswerProblem.wrongWordCount));
      expect(check('pato pato', h), fails(AnswerProblem.repeatedWord));
      final v = check('pato tomate', h);
      expect(v, fails(AnswerProblem.forbiddenLetter, letter: 'M'));
      expect(v.word, 'TOMATE');
      expect(v.message, 'TOMATE: contiene la M');
      expect(check('pato tatata', h), fails(AnswerProblem.notInDictionary));
    });

    test('Bomba no cambia las letras', () {
      expect(check('pato', hand('T', 'M', [Effect.bomb])).ok, isTrue);
    });
  });

  test('mensajes', () {
    expect(check('luna', hand('T', 'M')).message, 'No contiene la T');
    expect(check('tatata', hand('T', 'M')).message, 'No está en el diccionario');
    expect(const WordVerdict.ok().message, 'Correcta');
  });

  test('resumen de la regla para el jugador', () {
    expect(ruleSummary(hand('T', 'M')), ['Con T', 'Sin M']);
    expect(ruleSummary(hand('T', 'M', [Effect.reverse, Effect.start])), ['Con M', 'Sin T', 'Empieza con M']);
    expect(ruleSummary(hand('T', 'M', [Effect.wild, Effect.doubleWord])), ['T opcional', 'Sin M', '2 palabras']);
    expect(ruleSummary(hand('O', 'M', [Effect.end, Effect.bomb])), ['Con O', 'Sin M', 'Termina en O']);
  });

  test('Comodín no sale con Inicia con ni Termina en', () {
    expect(Effect.wild.conflictsWith(Effect.start), isTrue);
    expect(Effect.end.conflictsWith(Effect.wild), isTrue);
    expect(Effect.start.conflictsWith(Effect.end), isTrue);
    expect(Effect.wild.conflictsWith(Effect.reverse), isFalse);
    expect(Effect.wild.conflictsWith(Effect.wild), isFalse);
  });
}