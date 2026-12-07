import 'package:flutter_test/flutter_test.dart';
import 'package:letras/game/game.dart';

void main() {
  test('valores por defecto: 5 s, bomba 3 s, todos los efectos activos', () {
    final c = GameConfig();
    expect(c.timeMax, 5);
    expect(c.timeBomb, 3);
    expect(c.roundLimit, 0);
    for (final e in Effect.values) {
      expect(c.setting(e), EffectSetting(active: true, points: e.defaultPoints));
    }
  });

  test('ajusta los valores fuera de rango', () {
    expect(GameConfig(timeMax: 1).timeMax, 3);
    expect(GameConfig(timeMax: 99).timeMax, 15);
    expect(GameConfig(timeMax: 4, timeBomb: 9).timeBomb, 4, reason: 'bomba ≤ tiempo');
    expect(GameConfig(timeBomb: 0).timeBomb, 1);
    expect(GameConfig(roundLimit: -3).roundLimit, 0);
    final c = GameConfig(effects: {
      Effect.bomb: const EffectSetting(active: true, points: 0),
      Effect.duel: const EffectSetting(active: false, points: 50),
    });
    expect(c.setting(Effect.bomb).points, 1);
    expect(c.setting(Effect.duel), const EffectSetting(active: false, points: 9));
    expect(c.effects, hasLength(Effect.values.length), reason: 'completa los que faltan');
  });

  test('activeEffects excluye el Duelo en Competencia', () {
    final c = GameConfig();
    expect(c.activeEffects(GameMode.normal), contains(Effect.duel));
    expect(c.activeEffects(GameMode.competition), isNot(contains(Effect.duel)));
  });

  test('JSON ida y vuelta', () {
    final c = GameConfig(timeMax: 9, timeBomb: 2, font: CardFont.mono, roundLimit: 12)
        .withEffect(Effect.wild, const EffectSetting(active: false, points: 4));
    final back = GameConfig.fromJson(c.toJson());
    expect(back.toJson(), c.toJson());
  });

  test('JSON incompleto usa valores por defecto', () {
    expect(GameConfig.fromJson(const {}).toJson(), GameConfig().toJson());
    expect(GameConfig.fromJson(const {'font': 'no-existe'}).font, CardFont.georgia);
  });
}
