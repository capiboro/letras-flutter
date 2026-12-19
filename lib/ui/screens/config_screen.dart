import 'package:material_ui/material_ui.dart';

import '../../game/game.dart';
import '../../online/host_session.dart';
import '../common.dart';
import '../services.dart';
import '../theme.dart';
import 'leader_screens.dart';

/// Configuración antes de jugar: jugadores, tiempos y efectos.
class ConfigScreen extends StatefulWidget {
  const ConfigScreen({super.key, required this.session});

  final HostSession session;

  @override
  State<ConfigScreen> createState() => _ConfigScreenState();
}

class _ConfigScreenState extends State<ConfigScreen> {
  int _step = 1;
  final _newPlayer = TextEditingController();
  late final _rounds = TextEditingController(
      text: '${widget.session.state.value.config.roundLimit > 0 ? widget.session.state.value.config.roundLimit : 10}');
  bool _bombNote = false;

  HostSession get session => widget.session;

  @override
  void dispose() {
    _newPlayer.dispose();
    _rounds.dispose();
    super.dispose();
  }

  void _run(VoidCallback action) {
    try {
      action();
    } on GameRuleException catch (e) {
      debugPrint('$e'); // con el detalle técnico
      showMessage(context, e.message);
    } catch (e) {
      // Un error de programación: se muestra para no fallar en silencio.
      showMessage(context, 'Error inesperado: $e');
    }
  }

  void _addPlayer() {
    final name = _newPlayer.text.trim();
    if (name.isEmpty) return;
    _run(() {
      session.addLocalPlayer(name);
      _newPlayer.clear();
    });
  }

  void _setConfig(GameConfig Function(GameConfig) change) =>
      _run(() => session.updateConfig(change(session.state.value.config)));

  Future<void> _back() async {
    if (_step > 1) {
      setState(() => _step--);
      return;
    }
    final choice = await showLetrasDialog(
      context,
      title: '¿CANCELAR?',
      subtitle: 'Se cierra la sesión y los jugadores vuelven al inicio.',
      options: const [
        DialogOption('Cerrar sesión', value: 'close', primary: true),
        DialogOption('Seguir configurando', value: 'stay'),
      ],
    );
    if (choice == 'close' && mounted) await closeSession(context, session);
  }

  void _next() {
    if (_step < 3) {
      setState(() => _step++);
    } else {
      _run(() {
        session.start();
        Services.of(context).lastConfig = session.state.value.config;
      });
    }
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<GameState>(
        valueListenable: session.state,
        builder: (context, state, _) {
          final canContinue = _step != 1 || state.players.length >= GameState.minPlayers;
          return LetrasScreen(
            child: Column(
              children: [
                _Steps(current: _step),
                Expanded(
                  child: SingleChildScrollView(
                    // Cada paso empieza desde arriba (sin la posición del anterior).
                    key: ValueKey(_step),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    child: switch (_step) {
                      1 => _playersStep(state),
                      2 => _timesStep(state),
                      _ => _effectsStep(state),
                    },
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  decoration: BoxDecoration(border: Border(top: BorderSide(color: Palette.white(.05)))),
                  child: Row(
                    children: [
                      OutlineButton(_step == 1 ? '← Salir' : '← Atrás', onPressed: _back, fontSize: 12),
                      const Spacer(),
                      PrimaryButton(_step == 3 ? 'JUGAR →' : 'SIGUIENTE →',
                          small: true, onPressed: canContinue ? _next : null),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      );

  // ── Paso 1: jugadores ──

  Widget _playersStep(GameState state) {
    final remote = state.mode.playersJoinRemotely;
    final link = AppServices.joinLink(session.code);
    final enough = state.players.length >= GameState.minPlayers;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: Palette.gold.withValues(alpha: .08),
            border: Border.all(color: Palette.gold.withValues(alpha: .25)),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Column(children: [
            Text(session.code, style: txt(26, color: Palette.gold, bold: true, spacing: 8)),
            Text('CÓDIGO DE SESIÓN', style: txt(8, color: Palette.white(.28), spacing: 1)),
          ]),
        ),
        const SizedBox(height: 8),
        OutlineButton(
          '📤 Compartir ${link.isEmpty ? 'código' : 'enlace'}',
          fontSize: 11,
          color: Palette.green,
          borderColor: Palette.green.withValues(alpha: .3),
          background: Palette.green.withValues(alpha: .08),
          onPressed: () => AppServices.share(
            context,
            link.isEmpty
                ? '¡Únete a LETRAS! Código: ${session.code}'
                : '¡Únete a LETRAS! Código: ${session.code}\n$link',
          ),
        ),
        const SizedBox(height: 10),
        _header('JUGADORES'),
        for (final p in state.players) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
            decoration: BoxDecoration(
              color: Palette.white(.05),
              border: Border.all(color: Palette.white(.07)),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(children: [
              Avatar(p.name),
              const SizedBox(width: 7),
              Expanded(child: Text(p.name, style: txt(12))),
              if (!p.id.startsWith('local-')) Text('📱 ', style: txt(10, color: Palette.white(.3))),
              InkWell(
                onTap: () => _run(() => session.removePlayer(p.id)),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Text('×', style: txt(18, color: const Color(0x8CFF6464))),
                ),
              ),
            ]),
          ),
          const SizedBox(height: 5),
        ],
        Text(
          remote
              ? switch (state.players.length) {
                  0 => 'Los jugadores se unirán con su dispositivo · se necesitan al menos ${GameState.minPlayers}',
                  final n when n < GameState.minPlayers =>
                    '$n conectado · falta${GameState.minPlayers - n == 1 ? '' : 'n'} '
                        '${GameState.minPlayers - n} más para empezar',
                  final n => '$n conectados · se unen con su dispositivo',
                }
              : (enough ? '${state.players.length} jugadores listos' : 'Agrega al menos 2 jugadores'),
          textAlign: TextAlign.center,
          style: txt(10, color: Palette.white(.3)),
        ),
        if (!remote) ...[
          const SizedBox(height: 6),
          Row(children: [
            Expanded(
              child: LetrasField(
                controller: _newPlayer,
                hint: 'Nombre del jugador...',
                maxLength: GameState.maxNameLength,
                onSubmitted: (_) => _addPlayer(),
              ),
            ),
            const SizedBox(width: 5),
            Material(
              color: Palette.gold.withValues(alpha: .1),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8), side: const BorderSide(color: Palette.gold)),
              child: InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: _addPlayer,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  child: Text('+', style: txt(20, color: Palette.gold, bold: true)),
                ),
              ),
            ),
          ]),
        ],
      ],
    );
  }

  // ── Paso 2: dificultad, tiempos y tipografía ──

  Widget _timesStep(GameState state) {
    final cfg = state.config;
    final writing = state.mode == GameMode.writing;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
          _header('DIFICULTAD'),
          Row(children: [
            for (final d in Difficulty.values) ...[
              if (d != Difficulty.values.first) const SizedBox(width: 8),
              Expanded(
                child: _DifficultyOption(
                  difficulty: d,
                  selected: cfg.difficulty == d,
                  onTap: () => _setConfig((c) => c.copyWith(difficulty: d)),
                ),
              ),
            ],
          ]),
          const SizedBox(height: 10),
          if (writing) ...[
            _header('PUNTAJE'),
            Row(children: [
              for (final s in WritingScoring.values) ...[
                if (s != WritingScoring.values.first) const SizedBox(width: 8),
                Expanded(
                  child: _ScoringOption(
                    scoring: s,
                    selected: cfg.scoring == s,
                    onTap: () => _setConfig((c) => c.copyWith(scoring: s)),
                  ),
                ),
              ],
            ]),
            const SizedBox(height: 10),
          ],
          _timesAndFont(cfg, writing: writing),
      ],
    );
  }

  Widget _timesAndFont(GameConfig cfg, {required bool writing}) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (writing) ...[
                  _label('TIEMPO PARA ESCRIBIR'),
                  _slider(
                    value: cfg.writeTime,
                    min: GameConfig.minWriteTime,
                    max: GameConfig.maxWriteTime,
                    color: Palette.gold,
                    onChanged: (v) => _setConfig((c) => c.copyWith(writeTime: v)),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text('Con Bomba 💣: ${cfg.writeTimeBomb} s',
                        style: txt(9, color: Palette.danger.withValues(alpha: .7))),
                  ),
                ] else ...[
                _label('TIEMPO POR JUGADOR'),
                _slider(
                  value: cfg.timeMax,
                  min: GameConfig.minTime,
                  max: GameConfig.maxTime,
                  color: Palette.gold,
                  onChanged: (v) => _setConfig((c) => c.copyWith(timeMax: v)),
                ),
                _label('TIEMPO CON BOMBA 💣'),
                _slider(
                  value: cfg.timeBomb,
                  min: GameConfig.minBomb,
                  max: GameConfig.maxBomb,
                  color: Palette.danger,
                  bomb: true,
                  onChanged: (v) {
                    setState(() => _bombNote = v > cfg.timeMax);
                    _setConfig((c) => c.copyWith(timeBomb: v));
                  },
                ),
                if (_bombNote)
                  Text('* No puede superar el tiempo máximo',
                      style: txt(9, color: Palette.danger.withValues(alpha: .6))),
                ],
                const SizedBox(height: 8),
                _label('LÍMITE DE RONDAS'),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  decoration: BoxDecoration(color: Palette.white(.04), borderRadius: BorderRadius.circular(8)),
                  child: Row(children: [
                    Expanded(child: Text('Activar límite', style: txt(11, color: Palette.white(.5)))),
                    LetrasToggle(
                      value: cfg.roundLimit > 0,
                      onChanged: (on) => _setConfig(
                          (c) => c.copyWith(roundLimit: on ? (int.tryParse(_rounds.text) ?? 10).clamp(1, 99) : 0)),
                    ),
                  ]),
                ),
                if (cfg.roundLimit > 0)
                  Container(
                    margin: const EdgeInsets.only(top: 4),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(color: Palette.white(.03), borderRadius: BorderRadius.circular(8)),
                    child: Row(children: [
                      Expanded(child: Text('Rondas máx.', style: txt(10, color: Palette.white(.3)))),
                      SizedBox(
                        width: 56,
                        child: TextField(
                          controller: _rounds,
                          keyboardType: TextInputType.number,
                          textAlign: TextAlign.center,
                          style: txt(14, color: Palette.gold, bold: true),
                          decoration: const InputDecoration(isDense: true, border: OutlineInputBorder()),
                          onChanged: (t) {
                            final n = int.tryParse(t);
                            if (n != null && n >= 1 && n <= 99) _setConfig((c) => c.copyWith(roundLimit: n));
                          },
                        ),
                      ),
                    ]),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _header('TIPOGRAFÍA DE LAS CARTAS'),
                GridView.count(
                  crossAxisCount: 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 7,
                  crossAxisSpacing: 7,
                  childAspectRatio: 2.7,
                  children: [
                    for (final f in CardFont.values)
                      _FontOption(
                        font: f,
                        selected: cfg.font == f,
                        onTap: () => _setConfig((c) => c.copyWith(font: f)),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      );

  Widget _slider({
    required int value,
    required int min,
    required int max,
    required Color color,
    required ValueChanged<int> onChanged,
    bool bomb = false,
  }) =>
      Container(
        padding: const EdgeInsets.fromLTRB(4, 2, 10, 2),
        decoration: BoxDecoration(
          color: bomb ? const Color(0x1F7F1D1D) : Palette.white(.04),
          border: bomb ? Border.all(color: const Color(0x1FEF4444)) : null,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(children: [
          Expanded(
            child: SliderTheme(
              data: SliderThemeData(
                activeTrackColor: color,
                thumbColor: color,
                inactiveTrackColor: Palette.white(.12),
                trackHeight: 4,
                overlayShape: SliderComponentShape.noOverlay,
              ),
              child: Slider(
                value: value.toDouble(),
                min: min.toDouble(),
                max: max.toDouble(),
                divisions: max - min,
                onChanged: (v) => onChanged(v.round()),
              ),
            ),
          ),
          SizedBox(
            width: 34,
            child: Text('$value s', textAlign: TextAlign.right, style: txt(12, color: color, bold: true)),
          ),
        ]),
      );

  // ── Paso 3: efectos ──

  Widget _effectsStep(GameState state) {
    final cfg = state.config;
    Widget row(Effect e) => _EffectRow(
          effect: e,
          setting: cfg.setting(e),
          unavailable: !e.allowedIn(state.mode),
          onToggle: (on) => _setConfig((c) => c.withEffect(e, c.setting(e).copyWith(active: on))),
          onPoints: (d) => _setConfig(
              (c) => c.withEffect(e, c.setting(e).copyWith(points: c.setting(e).points + d))),
        );
    void setAll(bool on) => _setConfig((c) => c.copyWith(effects: {
          for (final e in Effect.values) e: c.setting(e).copyWith(active: on),
        }));
    const effects = Effect.values;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(children: [
          Expanded(child: _header('EFECTOS · toca para activar o desactivar')),
          SmallLink('Todos', onPressed: () => setAll(true)),
          SmallLink('Ninguno', onPressed: () => setAll(false)),
        ]),
        // Dos columnas, para que quepan sin desplazarse en un celular horizontal.
        for (var i = 0; i < effects.length; i += 2) ...[
          IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(child: row(effects[i])),
              const SizedBox(width: 8),
              Expanded(child: i + 1 < effects.length ? row(effects[i + 1]) : const SizedBox()),
            ]),
          ),
          const SizedBox(height: 6),
        ],
        Text('Sin efecto: 1 pt base · Los efectos suman puntos adicionales',
            textAlign: TextAlign.center, style: txt(10, color: Palette.white(.25))),
      ],
    );
  }

  Widget _header(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 5),
        child: Text(text, style: txt(10, color: Palette.gold, bold: true, spacing: 2)),
      );

  Widget _label(String text) => Padding(
        padding: const EdgeInsets.only(top: 6, bottom: 3),
        child: Text(text, style: txt(9, color: Palette.white(.35), spacing: 1.5)),
      );
}

class _Steps extends StatelessWidget {
  const _Steps({required this.current});

  final int current;

  @override
  Widget build(BuildContext context) {
    const labels = ['Jugadores', 'Reglas', 'Efectos'];
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 1; i <= 3; i++) ...[
            Column(children: [
              Container(
                width: 26,
                height: 26,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: i <= current ? Palette.gold : Palette.white(.06),
                  border: i <= current ? null : Border.all(color: Palette.white(.15)),
                ),
                child: Text('$i',
                    style: txt(11, bold: true, color: i <= current ? Palette.bg : Palette.white(.3))),
              ),
              const SizedBox(height: 3),
              Text(labels[i - 1],
                  style: txt(8, color: i == current ? Palette.gold : Palette.white(.3), spacing: .5)),
            ]),
            if (i < 3)
              Container(
                width: vw(context, 30, 6, 80),
                height: 1,
                margin: const EdgeInsets.only(top: 13),
                color: Palette.white(.1),
              ),
          ],
        ],
      ),
    );
  }
}

/// Mismos textos y colores que el selector del juego HTML.
({String label, String description, Color color}) _difficultyInfo(Difficulty d) => switch (d) {
      Difficulty.easy => (label: 'FÁCIL', description: 'Solo letras', color: Palette.green),
      Difficulty.normal => (label: 'NORMAL', description: 'Hasta 1 efecto', color: Palette.gold),
      Difficulty.hard => (label: 'DIFÍCIL', description: 'Hasta 2 efectos', color: const Color(0xE6FF8C00)),
      Difficulty.extreme => (label: 'EXTREMO', description: 'Hasta 3 efectos', color: const Color(0xE6EF4444)),
    };

class _DifficultyOption extends StatelessWidget {
  const _DifficultyOption({required this.difficulty, required this.selected, required this.onTap});

  final Difficulty difficulty;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final info = _difficultyInfo(difficulty);
    return Material(
      color: selected ? Palette.gold.withValues(alpha: .07) : Palette.white(.03),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(11),
        side: BorderSide(color: selected ? Palette.gold : Palette.white(.1)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(11),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 5),
          child: Column(children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text('${difficulty.cardCount}', style: txt(20, color: info.color, bold: true, height: 1)),
                const SizedBox(width: 6),
                Text(info.label, style: txt(10, color: info.color, bold: true, spacing: 1)),
              ],
            ),
            const SizedBox(height: 2),
            Text(info.description, style: txt(8, color: Palette.white(.4))),
          ]),
        ),
      ),
    );
  }
}

({String label, String description}) _scoringInfo(WritingScoring s) => switch (s) {
      WritingScoring.allCorrect => (label: 'TODOS', description: 'Suman todas las correctas · +1 a la primera'),
      WritingScoring.firstOnly => (label: 'EL PRIMERO', description: 'Solo suma la primera correcta'),
      WritingScoring.speed => (label: 'RAPIDEZ', description: 'Suman todas · +2 a la 1.ª y +1 a la 2.ª'),
    };

class _ScoringOption extends StatelessWidget {
  const _ScoringOption({required this.scoring, required this.selected, required this.onTap});

  final WritingScoring scoring;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final info = _scoringInfo(scoring);
    return Material(
      color: selected ? Palette.sky.withValues(alpha: .08) : Palette.white(.03),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(11),
        side: BorderSide(color: selected ? Palette.sky : Palette.white(.1)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(11),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          child: Column(children: [
            Text(info.label,
                style: txt(10, color: selected ? Palette.sky : Palette.white(.6), bold: true, spacing: 1)),
            const SizedBox(height: 2),
            Text(info.description, textAlign: TextAlign.center, style: txt(8, color: Palette.white(.4))),
          ]),
        ),
      ),
    );
  }
}

class _FontOption extends StatelessWidget {
  const _FontOption({required this.font, required this.selected, required this.onTap});

  final CardFont font;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: selected ? Palette.gold.withValues(alpha: .06) : Palette.white(.03),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(9),
          side: BorderSide(color: selected ? Palette.gold : Palette.white(.08)),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(9),
          onTap: onTap,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text('AaÑ', style: txt(20, bold: true, height: 1, family: cardFontFamily(font))),
              const SizedBox(height: 2),
              Text(cardFontLabel(font),
                  style: txt(9, color: selected ? Palette.gold : Palette.white(.3))),
            ],
          ),
        ),
      );
}

class _EffectRow extends StatelessWidget {
  const _EffectRow({
    required this.effect,
    required this.setting,
    required this.unavailable,
    required this.onToggle,
    required this.onPoints,
  });

  final Effect effect;
  final EffectSetting setting;
  final bool unavailable;
  final ValueChanged<bool> onToggle;
  final ValueChanged<int> onPoints;

  @override
  Widget build(BuildContext context) {
    final style = EffectStyle.of(effect);
    final on = setting.active && !unavailable;
    // Botones de puntos grandes y con su propio toque (no cambian el interruptor).
    Widget ptsButton(String label, int delta) => InkResponse(
          radius: 20,
          onTap: () => onPoints(delta),
          child: Container(
            width: 30,
            height: 30,
            alignment: Alignment.center,
            decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Palette.white(.25))),
            child: Text(label, style: txt(16, color: Palette.white(.7), height: 1)),
          ),
        );
    return Opacity(
      opacity: unavailable ? .35 : 1,
      child: Material(
        color: on ? style.bg : Palette.white(.03),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(9),
          side: BorderSide(color: on ? style.border : Palette.white(.08)),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: unavailable ? null : () => onToggle(!setting.active),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
            child: Row(children: [
              Opacity(
                opacity: on ? 1 : .4,
                child: Container(
                  width: 26,
                  height: 26,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: style.card, borderRadius: BorderRadius.circular(6)),
                  child: Text(effect.icon, style: const TextStyle(fontSize: 13, color: Colors.white)),
                ),
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(effect.label,
                        style: txt(11, color: on ? style.name : Palette.white(.35), bold: true)),
                    Text(
                      unavailable ? 'No se usa en Competencia' : (on ? effect.description : 'Desactivado'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: txt(9, color: Palette.white(on ? .4 : .25)),
                    ),
                  ],
                ),
              ),
              LetrasToggle(value: on, onChanged: unavailable ? null : onToggle),
              const SizedBox(width: 6),
              if (on) ...[
                ptsButton('−', -1),
                SizedBox(
                  width: 22,
                  child: Text('${setting.points}',
                      textAlign: TextAlign.center, style: txt(14, color: Palette.gold, bold: true)),
                ),
                ptsButton('+', 1),
              ] else
                // Mismo ancho, para que las filas no salten al activar.
                const SizedBox(width: 82),
            ]),
          ),
        ),
      ),
    );
  }
}
