import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:letras/game/game.dart';

import 'helpers.dart';

void main() {
  final config = GameConfig();

  List<GameCard> deckFor(int cardCount,
          {GameMode mode = GameMode.normal, GameConfig? cfg, int seed = 1}) =>
      buildDeck(config: cfg ?? config, mode: mode, cardCount: cardCount, random: Random(seed));

  group('letras', () {
    test('120 por color: las 114 del juego HTML más 6 R', () {
      expect(letterFrequencies.values.fold<int>(0, (a, b) => a + b), 120);
    });

    test('la R está, con tantas cartas como I, D, L y C', () {
      expect(letterFrequencies['R'], 6);
      expect(letterFrequencies['I'], 6);
    });
  });

  group('buildDeck', () {
    test('con 2 cartas por mano no hay efectos', () {
      final deck = deckFor(2);
      expect(deck, hasLength(240));
      expect(deck.whereType<EffectCard>(), isEmpty);
    });

    test('con 4 cartas por mano agrega 12 % por espacio de efecto', () {
      final deck = deckFor(4);
      expect(deck.whereType<LetterCard>(), hasLength(240));
      expect(deck.whereType<EffectCard>(), hasLength((240 * 2 * 0.12).round()));
    });

    test('en Competencia no hay Duelo', () {
      final deck = deckFor(8, mode: GameMode.competition, cfg: onlyEffect(Effect.duel));
      expect(deck.whereType<EffectCard>(), isEmpty);
      final mixed = deckFor(8, mode: GameMode.competition);
      expect(mixed.whereType<EffectCard>().where((c) => c.effect == Effect.duel), isEmpty);
      expect(mixed.whereType<EffectCard>(), isNotEmpty);
    });

    test('los efectos desactivados no aparecen', () {
      final deck = deckFor(10, cfg: onlyEffect(Effect.bomb));
      final effects = deck.whereType<EffectCard>().toList();
      expect(effects, isNotEmpty);
      expect(effects.every((c) => c.effect == Effect.bomb), isTrue);
    });

    test('sin efectos activos, solo letras', () {
      final none = GameConfig(effects: {
        for (final e in Effect.values) e: EffectSetting(active: false, points: 1),
      });
      expect(deckFor(10, cfg: none), hasLength(240));
    });

    test('misma semilla, mismo mazo', () {
      expect(deckFor(5, seed: 42), deckFor(5, seed: 42));
      expect(deckFor(5, seed: 42), isNot(deckFor(5, seed: 43)));
    });
  });

  group('drawHand', () {
    test('cumple las reglas de la mano en 2000 robos', () {
      for (var seed = 0; seed < 2000; seed++) {
        final cardCount = 2 + seed % 9; // de 2 a 10 cartas
        final deck = deckFor(cardCount, seed: seed);
        final drawn = drawHand(deck, cardCount: cardCount, random: Random(seed))!;
        final hand = drawn.hand;

        final blues = hand.whereType<LetterCard>().where((c) => c.color == LetterColor.blue);
        final reds = hand.whereType<LetterCard>().where((c) => c.color == LetterColor.red);
        final effects = hand.whereType<EffectCard>().map((c) => c.effect).toList();

        expect(blues, hasLength(1), reason: 'seed $seed');
        expect(reds, hasLength(1), reason: 'seed $seed');
        expect(blues.single.letter, isNot(reds.single.letter), reason: 'seed $seed');
        expect(hand.length, inInclusiveRange(2, cardCount), reason: 'seed $seed');
        expect(effects.toSet(), hasLength(effects.length), reason: 'efectos repetidos, seed $seed');
        expect(effects.contains(Effect.start) && effects.contains(Effect.end), isFalse,
            reason: 'Inicia con + Termina en, seed $seed');
        expect(effects.contains(Effect.wild) && (effects.contains(Effect.start) || effects.contains(Effect.end)),
            isFalse,
            reason: 'Comodín + Inicia con / Termina en, seed $seed');
        for (final c in hand.whereType<EffectCard>()) {
          expect(c.theme != null, c.effect == Effect.theme, reason: 'seed $seed');
        }
        expect(drawn.rest.length + hand.length, deck.length, reason: 'seed $seed');
      }
    });

    test('a veces salen efectos y a veces no', () {
      final sizes = <int>{};
      for (var seed = 0; seed < 200; seed++) {
        final deck = deckFor(5, seed: seed);
        sizes.add(drawHand(deck, cardCount: 5, random: Random(seed))!.hand.length);
      }
      expect(sizes, containsAll([2, 3, 4, 5]));
    });

    test('sin azul y roja de letras distintas no hay mano', () {
      const sameLetter = [
        LetterCard(LetterColor.blue, 'A'),
        LetterCard(LetterColor.red, 'A'),
        EffectCard(Effect.bomb),
      ];
      expect(canDrawHand(sameLetter), isFalse);
      expect(drawHand(sameLetter, cardCount: 3, random: Random(1)), isNull);
      expect(canDrawHand(const [EffectCard(Effect.bomb)]), isFalse);
      expect(canDrawHand(const []), isFalse);
      expect(
        canDrawHand(const [...sameLetter, LetterCard(LetterColor.red, 'B')]),
        isTrue,
      );
    });

    test('el mazo se agota y canDrawHand lo detecta a tiempo', () {
      var deck = deckFor(4, seed: 7);
      final random = Random(7);
      var rounds = 0;
      while (canDrawHand(deck)) {
        final drawn = drawHand(deck, cardCount: 4, random: random);
        expect(drawn, isNotNull, reason: 'canDrawHand dijo que sí, ronda $rounds');
        deck = drawn!.rest;
        rounds++;
      }
      expect(drawHand(deck, cardCount: 4, random: random), isNull);
      expect(rounds, inInclusiveRange(100, 120));
    });
  });

  group('pointsForHand', () {
    test('1 punto base más los de cada efecto', () {
      expect(pointsForHand(const [LetterCard(LetterColor.blue, 'A')], config), 1);
      expect(
        pointsForHand(const [EffectCard(Effect.bomb), EffectCard(Effect.doubleWord)], config),
        5,
      );
    });

    test('usa los puntos configurados', () {
      final cfg = config.withEffect(Effect.bomb, const EffectSetting(active: true, points: 7));
      expect(pointsForHand(const [EffectCard(Effect.bomb)], cfg), 8);
    });
  });
}
