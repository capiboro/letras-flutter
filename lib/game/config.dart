import 'catalog.dart';

enum CardFont { georgia, sans, mono, times }

/// Modo Escrito: cómo se reparten los puntos entre las respuestas correctas.
enum WritingScoring {
  /// Todas las correctas suman; la primera, 1 punto extra.
  allCorrect,

  /// Solo suma la primera correcta.
  firstOnly,

  /// Todas suman, más un bono por orden: 1.ª +2, 2.ª +1.
  speed;

  /// Puntos para la respuesta correcta número [correctIndex] (desde 0).
  int pointsFor({required int stake, required int correctIndex}) => switch (this) {
        allCorrect => stake + (correctIndex == 0 ? 1 : 0),
        firstOnly => correctIndex == 0 ? stake : 0,
        speed => stake + (correctIndex == 0 ? 2 : (correctIndex == 1 ? 1 : 0)),
      };
}

/// Cuántos efectos puede traer cada mano, además de la letra azul y la roja.
enum Difficulty {
  easy(0),
  normal(1),
  hard(2),
  extreme(3);

  const Difficulty(this.maxEffects);

  final int maxEffects;

  /// Cartas por mano: azul + roja + efectos.
  int get cardCount => 2 + maxEffects;
}

class EffectSetting {
  const EffectSetting({required this.active, required this.points});

  final bool active;
  final int points;

  EffectSetting copyWith({bool? active, int? points}) =>
      EffectSetting(active: active ?? this.active, points: points ?? this.points);

  @override
  bool operator ==(Object other) =>
      other is EffectSetting && other.active == active && other.points == points;

  @override
  int get hashCode => Object.hash(active, points);
}

/// Configuración que el líder elige antes de jugar.
///
/// Los valores fuera de rango se ajustan al límite más cercano, así la
/// configuración siempre es válida, venga de la pantalla o de Firebase.
class GameConfig {
  static const minTime = 3, maxTime = 15;
  static const minBomb = 1, maxBomb = 10;
  static const minPoints = 1, maxPoints = 9;
  static const minWriteTime = 10, maxWriteTime = 60;

  factory GameConfig({
    int timeMax = 5,
    int timeBomb = 3,
    CardFont font = CardFont.georgia,
    Difficulty difficulty = Difficulty.normal,
    WritingScoring scoring = WritingScoring.allCorrect,
    int writeTime = 20,
    int roundLimit = 0,
    Map<Effect, EffectSetting>? effects,
  }) {
    final t = timeMax.clamp(minTime, maxTime);
    final b = timeBomb.clamp(minBomb, maxBomb).clamp(minBomb, t);
    return GameConfig._(
      timeMax: t,
      timeBomb: b,
      font: font,
      difficulty: difficulty,
      scoring: scoring,
      writeTime: writeTime.clamp(minWriteTime, maxWriteTime),
      roundLimit: roundLimit < 0 ? 0 : roundLimit,
      effects: Map.unmodifiable({
        for (final e in Effect.values)
          e: _clampSetting(
              effects?[e] ?? EffectSetting(active: true, points: e.defaultPoints)),
      }),
    );
  }

  const GameConfig._({
    required this.timeMax,
    required this.timeBomb,
    required this.font,
    required this.difficulty,
    required this.scoring,
    required this.writeTime,
    required this.roundLimit,
    required this.effects,
  });

  /// Segundos por turno.
  final int timeMax;

  /// Segundos por turno cuando sale la carta Bomba. Nunca mayor que [timeMax].
  final int timeBomb;
  final CardFont font;
  final Difficulty difficulty;

  /// Modo Escrito: reparto de puntos.
  final WritingScoring scoring;

  /// Modo Escrito: segundos para escribir (con Bomba, la mitad, mínimo 5).
  final int writeTime;

  int get writeTimeBomb => (writeTime ~/ 2).clamp(5, writeTime);

  /// Máximo de rondas; 0 = sin límite (se juega hasta que se acaba el mazo).
  final int roundLimit;

  /// Siempre trae los 8 efectos.
  final Map<Effect, EffectSetting> effects;

  static EffectSetting _clampSetting(EffectSetting s) =>
      s.copyWith(points: s.points.clamp(minPoints, maxPoints));

  EffectSetting setting(Effect e) => effects[e]!;

  /// Efectos que pueden entrar al mazo en este modo.
  List<Effect> activeEffects(GameMode mode) => [
        for (final e in Effect.values)
          if (effects[e]!.active && e.allowedIn(mode)) e,
      ];

  GameConfig copyWith({
    int? timeMax,
    int? timeBomb,
    CardFont? font,
    Difficulty? difficulty,
    WritingScoring? scoring,
    int? writeTime,
    int? roundLimit,
    Map<Effect, EffectSetting>? effects,
  }) =>
      GameConfig(
        timeMax: timeMax ?? this.timeMax,
        timeBomb: timeBomb ?? this.timeBomb,
        font: font ?? this.font,
        difficulty: difficulty ?? this.difficulty,
        scoring: scoring ?? this.scoring,
        writeTime: writeTime ?? this.writeTime,
        roundLimit: roundLimit ?? this.roundLimit,
        effects: effects ?? this.effects,
      );

  GameConfig withEffect(Effect e, EffectSetting s) =>
      copyWith(effects: {...effects, e: s});

  Map<String, Object?> toJson() => {
        'timeMax': timeMax,
        'timeBomb': timeBomb,
        'font': font.name,
        'difficulty': difficulty.name,
        'scoring': scoring.name,
        'writeTime': writeTime,
        'roundLimit': roundLimit,
        'effects': {
          for (final e in Effect.values)
            e.key: {'active': effects[e]!.active, 'pts': effects[e]!.points},
        },
      };

  factory GameConfig.fromJson(Map<dynamic, dynamic> json) {
    final raw = (json['effects'] as Map?) ?? const {};
    return GameConfig(
      timeMax: (json['timeMax'] as num?)?.toInt() ?? 5,
      timeBomb: (json['timeBomb'] as num?)?.toInt() ?? 3,
      font: CardFont.values.asNameMap()[json['font']] ?? CardFont.georgia,
      difficulty: Difficulty.values.asNameMap()[json['difficulty']] ?? Difficulty.normal,
      scoring: WritingScoring.values.asNameMap()[json['scoring']] ?? WritingScoring.allCorrect,
      writeTime: (json['writeTime'] as num?)?.toInt() ?? 20,
      roundLimit: (json['roundLimit'] as num?)?.toInt() ?? 0,
      effects: {
        for (final e in Effect.values)
          if (raw[e.key] is Map)
            e: EffectSetting(
              active: (raw[e.key] as Map)['active'] as bool? ?? true,
              points: ((raw[e.key] as Map)['pts'] as num?)?.toInt() ?? e.defaultPoints,
            ),
      },
    );
  }
}
