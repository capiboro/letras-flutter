import 'dart:math';

import 'card.dart';
import 'catalog.dart';
import 'config.dart';

/// Arma y baraja el mazo de una partida.
///
/// [cardCount] es el tamaño de cada mano (uno por jugador, mínimo 2). Siempre
/// hay una azul y una roja por mano; el resto pueden ser efectos, así que con 2
/// cartas no se agregan efectos al mazo.
List<GameCard> buildDeck({
  required GameConfig config,
  required GameMode mode,
  required int cardCount,
  required Random random,
}) {
  final letters = <GameCard>[
    for (final color in LetterColor.values)
      for (final entry in letterFrequencies.entries)
        for (var i = 0; i < entry.value; i++) LetterCard(color, entry.key),
  ];

  final active = config.activeEffects(mode);
  final maxEffectsPerHand = max(0, cardCount - 2);
  // Misma proporción que el juego HTML: 12 % del total de letras por cada
  // espacio de efecto en la mano.
  final effectCount =
      active.isEmpty ? 0 : (letters.length * maxEffectsPerHand * 0.12).round();
  final totalWeight = active.fold<int>(0, (sum, e) => sum + e.weight);

  final effects = <GameCard>[];
  for (var i = 0; i < effectCount; i++) {
    var r = random.nextDouble() * totalWeight;
    for (final e in active) {
      r -= e.weight;
      if (r < 0) {
        effects.add(EffectCard(e));
        break;
      }
    }
  }

  return [...letters, ...effects]..shuffle(random);
}

/// ¿Quedan en el mazo una azul y una roja con letras distintas?
bool canDrawHand(List<GameCard> deck) {
  final blue = <String>{}, red = <String>{};
  for (final c in deck) {
    if (c is LetterCard) (c.color == LetterColor.blue ? blue : red).add(c.letter);
  }
  if (blue.isEmpty || red.isEmpty) return false;
  return blue.length > 1 || red.length > 1 || blue.first != red.first;
}

/// Saca una mano del mazo: 1 azul + 1 roja (letras distintas) y entre 0 y
/// `cardCount - 2` efectos sin repetir, en orden aleatorio.
///
/// Devuelve `null` si el mazo ya no permite armar una mano válida.
({List<GameCard> hand, List<GameCard> rest})? drawHand(
  List<GameCard> deck, {
  required int cardCount,
  required Random random,
}) {
  final blues = <int>[], reds = <int>[], effects = <int>[];
  for (var i = 0; i < deck.length; i++) {
    switch (deck[i]) {
      case LetterCard(color: LetterColor.blue):
        blues.add(i);
      case LetterCard(color: LetterColor.red):
        reds.add(i);
      case EffectCard():
        effects.add(i);
    }
  }
  blues.shuffle(random);
  reds.shuffle(random);

  int? blueIdx, redIdx;
  search:
  for (final b in blues) {
    final letter = (deck[b] as LetterCard).letter;
    for (final r in reds) {
      if ((deck[r] as LetterCard).letter != letter) {
        blueIdx = b;
        redIdx = r;
        break search;
      }
    }
  }
  if (blueIdx == null || redIdx == null) return null;

  final maxEffects = max(0, cardCount - 2);
  final wanted = maxEffects == 0 ? 0 : random.nextInt(maxEffects + 1);
  final pickedIdx = <int>[blueIdx, redIdx];
  final hand = <GameCard>[deck[blueIdx], deck[redIdx]];
  final chosen = <Effect>[];

  effects.shuffle(random);
  for (final i in effects) {
    if (chosen.length >= wanted) break;
    final effect = (deck[i] as EffectCard).effect;
    if (chosen.contains(effect) || chosen.any(effect.conflictsWith)) continue;
    chosen.add(effect);
    pickedIdx.add(i);
    hand.add(effect == Effect.theme
        ? EffectCard(effect, theme: themes[random.nextInt(themes.length)])
        : deck[i]);
  }

  final picked = pickedIdx.toSet();
  return (
    hand: hand..shuffle(random),
    rest: [for (var i = 0; i < deck.length; i++) if (!picked.contains(i)) deck[i]],
  );
}

/// Puntos que gana quien acierta con esta mano: 1 base + los de cada efecto.
int pointsForHand(Iterable<GameCard> hand, GameConfig config) {
  var points = 1;
  for (final c in hand) {
    if (c is EffectCard && config.setting(c.effect).active) {
      points += config.setting(c.effect).points;
    }
  }
  return points;
}
