import 'catalog.dart';

enum LetterColor { blue, red }

/// Una carta del mazo: de letra (azul o roja) o de efecto.
sealed class GameCard {
  const GameCard();

  Map<String, Object?> toJson();

  static GameCard fromJson(Map<dynamic, dynamic> json) {
    final type = json['t'];
    switch (type) {
      case 'blue':
      case 'red':
        return LetterCard(
          type == 'blue' ? LetterColor.blue : LetterColor.red,
          json['l'] as String,
        );
      case 'eff':
        final themeId = json['th'] as String?;
        return EffectCard(
          Effect.fromKey(json['e'] as String),
          theme: themeId == null ? null : GameTheme.fromId(themeId),
        );
      default:
        throw FormatException('Carta desconocida: $json');
    }
  }
}

final class LetterCard extends GameCard {
  const LetterCard(this.color, this.letter);

  final LetterColor color;
  final String letter;

  @override
  Map<String, Object?> toJson() => {'t': color.name, 'l': letter};

  @override
  bool operator ==(Object other) =>
      other is LetterCard && other.color == color && other.letter == letter;

  @override
  int get hashCode => Object.hash(color, letter);

  @override
  String toString() => '${color.name}:$letter';
}

final class EffectCard extends GameCard {
  const EffectCard(this.effect, {this.theme});

  final Effect effect;

  /// Solo en cartas de Tema, y se asigna al robar la mano (no en el mazo).
  final GameTheme? theme;

  @override
  Map<String, Object?> toJson() => {
        't': 'eff',
        'e': effect.key,
        if (theme != null) 'th': theme!.id,
      };

  @override
  bool operator ==(Object other) =>
      other is EffectCard && other.effect == effect && other.theme?.id == theme?.id;

  @override
  int get hashCode => Object.hash(effect, theme?.id);

  @override
  String toString() => theme == null ? 'eff:${effect.key}' : 'eff:${effect.key}(${theme!.id})';
}
