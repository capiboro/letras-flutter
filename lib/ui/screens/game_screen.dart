import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../game/game.dart';
import '../../online/guest_session.dart';
import '../../online/host_session.dart';
import '../cards.dart';
import '../common.dart';
import '../sfx.dart';
import '../theme.dart';
import 'leader_screens.dart';
import 'rules_screen.dart';
import 'writing_screen.dart' show RoundResultsView;

/// Pantalla de juego. Con [host] es la vista del líder (con controles); con
/// [guest], la de un jugador o espectador.
class GameScreen extends StatefulWidget {
  const GameScreen({super.key, this.host, this.guest})
      : assert((host == null) != (guest == null));

  final HostSession? host;
  final GuestSession? guest;

  @override
  State<GameScreen> createState() => _GameScreenState();
}

/// Estilo de la barra superior (como las clases state-* del CSS).
enum _Bar { idle, active, myTurn, duel, done }

class _GameScreenState extends State<GameScreen> {
  HostSession? get host => widget.host;
  GuestSession? get guest => widget.guest;
  bool get isLeader => host != null;

  ValueNotifier<GameState> get _state => host?.state ?? guest!.state;
  int _now() => (host?.backend ?? guest!.backend).now();

  late GameState _previous = _state.value;
  final _floats = <_FloatItem>[];
  var _floatId = 0;

  /// Ronda en la que este jugador presionó el buzzer (para mostrarlo apretado
  /// mientras llega la respuesta del servidor).
  int? _buzzedRound;
  bool _buzzLost = false;

  /// Anuncio grande del jugador que empieza su turno.
  _FloatItem? _turnBanner;
  Timer? _turnBannerTimer;

  /// Después de calificar (✓, ☠ o ganador del Duelo) se ignoran los toques
  /// por un momento: un doble toque calificaba también al siguiente jugador.
  static const judgeCooldown = Duration(milliseconds: 700);
  Timer? _judgeLock;

  @override
  void initState() {
    super.initState();
    _state.addListener(_onChange);
  }

  @override
  void dispose() {
    _state.removeListener(_onChange);
    _turnBannerTimer?.cancel();
    _judgeLock?.cancel();
    super.dispose();
  }

  /// Sonidos al cambiar el estado (los cambios pueden venir del servidor).
  void _onChange() {
    final prev = _previous, next = _state.value;
    _previous = next;
    if (prev.phase == Phase.faceDown && next.phase != Phase.faceDown && next.round == prev.round) {
      Sfx.instance
        ..flip()
        ..vibrate();
    }
    if (next.round != prev.round) {
      _buzzedRound = null;
      _buzzLost = false;
    }
    if (_turnStarted(prev, next)) _announceTurn(next.currentPlayer!);
    if (next.phase == Phase.writing && prev.phase != Phase.writing) _announce('¡A ESCRIBIR!');
  }

  /// ¿Empezó el turno de alguien? (Normal: cada jugador; Competencia: quien buzzeó.)
  static bool _turnStarted(GameState prev, GameState next) {
    if (next.currentPlayer == null) return false;
    return switch (next.phase) {
      Phase.playerTurn => prev.phase != Phase.playerTurn ||
          prev.currentPlayerIndex != next.currentPlayerIndex ||
          prev.round != next.round,
      Phase.buzzed => prev.phase != Phase.buzzed || prev.round != next.round,
      _ => false,
    };
  }

  void _announceTurn(Player p) => _announce(p.id == guest?.myId ? '¡TU TURNO!' : p.name.toUpperCase());

  void _announce(String text) {
    _turnBannerTimer?.cancel();
    setState(() => _turnBanner = _FloatItem(++_floatId, text, true));
    _turnBannerTimer = Timer(TurnBanner.duration, () {
      if (mounted) setState(() => _turnBanner = null);
    });
  }

  void _float(String text, {required bool positive}) {
    final item = _FloatItem(++_floatId, text, positive);
    setState(() => _floats.add(item));
    Timer(const Duration(milliseconds: 950), () {
      if (mounted) setState(() => _floats.remove(item));
    });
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

  // ── Acciones del líder ──

  void _onStateButton(GameState s) => _run(() {
        switch (s.phase) {
          case Phase.faceDown:
            host!.reveal();
          case Phase.writing:
            unawaited(host!.closeWritingNow());
          case Phase.waitingToDraw when s.hasMoreRounds:
            host!.draw();
          case Phase.waitingToDraw:
            host!.finish();
          default:
        }
      });

  /// `false` si se acaba de calificar (toque repetido); si no, bloquea los
  /// siguientes por [judgeCooldown].
  bool _takeJudgeTurn() {
    if (_judgeLock?.isActive ?? false) return false;
    _judgeLock = Timer(judgeCooldown, () {});
    return true;
  }

  void _judge(bool correct) {
    if (!_takeJudgeTurn()) return;
    final s = _state.value;
    _run(() {
      final stake = s.pointsAtStake;
      host!.judge(correct: correct);
      correct ? Sfx.instance.ok() : Sfx.instance.fail();
      _float(correct ? '+$stake' : '-1', positive: correct);
    });
  }

  void _duelWinner(Player p) {
    if (!_takeJudgeTurn()) return;
    final stake = _state.value.pointsAtStake;
    _run(() {
      host!.pickDuelWinner(p.id);
      Sfx.instance.ok();
      _float('+$stake', positive: true);
    });
  }

  void _adjust(Player p, int delta) => _run(() {
        host!.adjustScore(p.id, delta);
        _float(delta > 0 ? '+$delta' : '$delta', positive: delta > 0);
      });

  Future<void> _buzz() async {
    final s = _state.value;
    setState(() => _buzzedRound = s.round);
    Sfx.instance
      ..buzzer()
      ..vibrate(strong: true);
    final first = await guest!.buzz();
    if (!first && mounted) setState(() => _buzzLost = true);
  }

  Future<void> _menu(String choice) async {
    switch (choice) {
      case 'rules':
        await Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const RulesScreen()));
      case 'end':
        _run(host!.finish);
      case 'leave':
        backToStart(context);
    }
  }

  // ── Construcción ──

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<GameState>(
        valueListenable: _state,
        builder: (context, s, _) => Scaffold(
          backgroundColor: Palette.bg,
          body: SafeArea(
            child: Stack(
              children: [
                Column(children: [
                  _topBar(s),
                  Expanded(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: Stack(children: [
                            Positioned.fill(child: _table(s)),
                            if (_turnBanner case final b?)
                              Positioned.fill(child: TurnBanner(key: ValueKey(b.id), text: b.text)),
                          ]),
                        ),
                        _panel(s),
                      ],
                    ),
                  ),
                ]),
                if (_showBuzzer(s)) _buzzer(s),
                for (final f in _floats)
                  Positioned(
                    key: ValueKey(f.id),
                    right: vw(context, 180, 22, 240) / 2 - 20,
                    top: MediaQuery.sizeOf(context).height * .35,
                    child: _FloatingPoints(item: f),
                  ),
              ],
            ),
          ),
        ),
      );

  // Zona 1: barra superior.
  Widget _topBar(GameState s) {
    final (bar, label) = _barState(s);
    final (bg, border, color) = switch (bar) {
      _Bar.active => (const Color(0x2E16A34A), const Color(0x4D16A34A), Palette.mint),
      _Bar.myTurn => (Palette.gold, Palette.white(.2), Palette.bg),
      _Bar.duel => (const Color(0x2686EFAC), const Color(0x4D86EFAC), Palette.mint),
      _Bar.idle => (Palette.white(.04), Palette.white(.06), Palette.white(.3)),
      _Bar.done => (Palette.white(.04), Palette.white(.06), Palette.white(.25)),
    };
    final dark = bar == _Bar.myTurn;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 400),
      width: double.infinity,
      height: vh(context, 36, 6, 50),
      decoration: BoxDecoration(color: bg, border: Border(bottom: BorderSide(color: border))),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned(
            left: 12,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('RONDA ${math.max(1, s.round)}',
                    style: txt(9, bold: true, spacing: 2, color: dark ? Palette.black(.35) : Palette.white(.25))),
                if (!isLeader)
                  Text('👑 ${s.leaderName}',
                      style: txt(8, spacing: 1, color: dark ? Palette.black(.35) : Palette.white(.2))),
              ],
            ),
          ),
          _Pulse(
            enabled: bar == _Bar.active,
            child: Text(label.toUpperCase(),
                style: txt(vw(context, 11, 1.8, 16), bold: true, spacing: 3, color: color)),
          ),
          Positioned(
            right: 8,
            child: PopupMenuButton<String>(
              onSelected: _menu,
              color: const Color(0xFF1A0A0A),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
                side: const BorderSide(color: Color(0xFFEF4444)),
              ),
              itemBuilder: (_) => [
                _menuItem('rules', '📖', 'Reglas', 'Cómo jugar', Palette.sky),
                if (isLeader) _menuItem('end', '⬛', 'Terminar juego', 'Ver resumen', Palette.danger),
                if (!isLeader) _menuItem('leave', '🚪', 'Salir', 'Volver al inicio', Palette.danger),
              ],
              child: Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: dark ? Palette.black(.1) : Palette.white(.08),
                  border: Border.all(color: dark ? Palette.black(.2) : Palette.white(.15)),
                  borderRadius: BorderRadius.circular(7),
                ),
                child: Icon(Icons.menu, size: 16, color: dark ? Palette.black(.5) : Palette.white(.6)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  PopupMenuItem<String> _menuItem(String value, String icon, String title, String sub, Color color) =>
      PopupMenuItem(
        value: value,
        child: Row(children: [
          Text(icon),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: txt(12, bold: true, color: color)),
              Text(sub, style: txt(9, color: color.withValues(alpha: .5))),
            ],
          ),
        ]),
      );

  (_Bar, String) _barState(GameState s) {
    final current = s.currentPlayer;
    return switch (s.phase) {
      Phase.faceDown => (_Bar.idle, isLeader ? 'Listo para revelar' : 'Cartas en la mesa'),
      Phase.playerTurn when current!.id == guest?.myId => (_Bar.myTurn, '¡Tu turno!'),
      Phase.playerTurn => (_Bar.active, current!.name),
      Phase.duel => (_Bar.duel, '⚔ Duelo'),
      Phase.buzzerOpen => (_Bar.duel, 'Buzzea primero...'),
      Phase.buzzed when current?.id == guest?.myId => (_Bar.myTurn, '¡Respondes tú!'),
      Phase.buzzed => (_Bar.duel, '${current?.name ?? ''} buzzeó'),
      Phase.writing => (_Bar.active, '✍ A escribir'),
      Phase.waitingToDraw when s.round > 0 => (
          _Bar.done,
          switch (s.lastOutcome) {
            RoundOutcome.duelWon => '✓ Duelo terminado',
            RoundOutcome.noWinner => '— Sin ganador',
            RoundOutcome.timedOut => '— Tiempo agotado',
            _ => '✓ Ronda terminada',
          }
        ),
      _ => (_Bar.idle, '—'),
    };
  }

  // Zona 3: mesa.
  Widget _table(GameState s) {
    final revealed = s.phase != Phase.faceDown && s.hand.isNotEmpty;
    final table = CardTable(
      cards: revealed ? s.hand : const [],
      faceDownCount: s.phase == Phase.faceDown ? s.hand.length : 0,
      font: s.config.font,
      message: isLeader ? 'Presiona INICIAR para comenzar' : 'Esperando al líder...',
      overlay: isLeader && s.phase == Phase.duel ? _duelOverlay(s) : null,
    );
    // Modo Escrito: al cerrar la ronda, los resultados junto a las cartas.
    if (s.phase != Phase.waitingToDraw || s.roundResults.isEmpty) return table;
    return LayoutBuilder(
      builder: (context, c) => Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Expanded(child: table),
        Container(
          width: (c.maxWidth * .5).clamp(220.0, 420.0),
          color: Palette.black(.25),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(10),
            child: RoundResultsView(state: s, myId: guest?.myId),
          ),
        ),
      ]),
    );
  }

  Widget _duelOverlay(GameState s) => Positioned.fill(
        child: ColoredBox(
          color: Palette.black(.75),
          child: Center(
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('⚔ DUELO', style: txt(vw(context, 16, 2.5, 22), color: Palette.mint, bold: true, spacing: 3)),
                  const SizedBox(height: 8),
                  Text('¿Quién llegó primero?', style: txt(11, color: Palette.white(.35))),
                  const SizedBox(height: 14),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 340),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      alignment: WrapAlignment.center,
                      children: [
                        for (final p in s.players)
                          OutlineButton(p.name,
                              color: Palette.mint,
                              borderColor: const Color(0x6622C55E),
                              background: const Color(0x1A22C55E),
                              onPressed: () => _duelWinner(p)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),
                  SmallLink('Nadie lo logró', onPressed: () => _run(host!.skipDuel)),
                ],
              ),
            ),
          ),
        ),
      );

  // Zona 2: panel derecho.
  Widget _panel(GameState s) {
    final canJudge = s.phase == Phase.playerTurn || s.phase == Phase.buzzed;
    return Container(
      width: vw(context, 180, 22, 240),
      decoration: BoxDecoration(
        color: Palette.panel,
        border: Border(left: BorderSide(color: Palette.white(.07))),
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _section(
              padding: const EdgeInsets.fromLTRB(10, 12, 10, 8),
              child: TimerView(state: s, now: _now, ticking: isLeader, label: _timerLabel(s)),
            ),
            if (isLeader && s.mode != GameMode.writing)
              _section(
                child: Row(children: [
                  Expanded(child: _actButton('✓', Palette.okButton, canJudge ? () => _judge(true) : null)),
                  const SizedBox(width: 6),
                  Expanded(child: _actButton('☠', Palette.failButton, canJudge ? () => _judge(false) : null)),
                ]),
              ),
            if (isLeader && s.phase == Phase.buzzed)
              Container(
                margin: const EdgeInsets.fromLTRB(10, 6, 10, 0),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: const Color(0x1F86EFAC),
                  border: Border.all(color: const Color(0x4D86EFAC)),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Column(children: [
                  Text('BUZZEÓ', style: txt(8, color: Palette.mint.withValues(alpha: .5), spacing: 2)),
                  Text(s.currentPlayer?.name.toUpperCase() ?? '—',
                      style: txt(13, bold: true, color: Palette.mint)),
                ]),
              ),
            if (isLeader) ?_stateButton(s),
            _section(child: _scores(s)),
            if (s.history.isNotEmpty) _section(child: _historyList(s)),
          ],
        ),
      ),
    );
  }

  String _timerLabel(GameState s) => switch (s.phase) {
        Phase.playerTurn || Phase.buzzed => s.currentPlayer?.name ?? '—',
        Phase.buzzerOpen => 'Buzzea primero',
        Phase.duel => 'Duelo',
        Phase.writing => '${s.answered.length}/${s.players.length} respondieron',
        _ => '—',
      };

  Widget _section({required Widget child, EdgeInsets? padding}) => Container(
        padding: padding ?? const EdgeInsets.fromLTRB(10, 8, 10, 8),
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: Palette.white(.05)))),
        child: child,
      );

  Widget _actButton(String icon, Color color, VoidCallback? onTap) => Opacity(
        opacity: onTap == null ? .12 : 1,
        child: Material(
          color: color,
          borderRadius: BorderRadius.circular(10),
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: onTap,
            child: SizedBox(
              height: vh(context, 44, 8, 60),
              child: Center(child: Text(icon, style: txt(vw(context, 20, 3, 28), bold: true))),
            ),
          ),
        ),
      );

  Widget? _stateButton(GameState s) {
    final (icon, label, color) = switch (s.phase) {
      Phase.faceDown => ('👁', 'REVELAR', Palette.revealBlue),
      Phase.writing => ('⏹', 'CERRAR RONDA', Palette.sky),
      Phase.waitingToDraw when !s.hasMoreRounds => ('🏁', 'RESULTADO', Palette.danger),
      Phase.waitingToDraw when s.round == 0 => ('🎮', 'INICIAR', Palette.gold),
      Phase.waitingToDraw => ('▶', 'ROBAR', Palette.green),
      _ => (null, null, null),
    };
    if (label == null) return null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      child: Material(
        color: color!.withValues(alpha: .1),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10), side: BorderSide(color: color, width: 2)),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => _onStateButton(s),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: vh(context, 52, 9, 70)),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(icon!, style: TextStyle(fontSize: vw(context, 16, 2.4, 22), color: color)),
                const SizedBox(height: 3),
                Text(label, style: txt(9, bold: true, spacing: 2, color: color)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _scores(GameState s) {
    final current = s.currentPlayer;
    final next = isLeader ? s.nextPlayer : null;
    // El líder ve el orden de turnos; los demás, el ranking con medallas.
    final list = isLeader ? s.players : s.ranking;
    const medals = ['🥇', '🥈', '🥉'];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('MARCADOR', style: txt(8, color: Palette.white(.25), spacing: 2)),
        const SizedBox(height: 7),
        for (final (i, p) in list.indexed)
          Container(
            margin: const EdgeInsets.only(bottom: 3),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
            decoration: BoxDecoration(
              color: p == current
                  ? Palette.green.withValues(alpha: .1)
                  : p == next
                      ? Palette.white(.04)
                      : Colors.transparent,
              border: p == current ? Border.all(color: Palette.green.withValues(alpha: .2)) : null,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(children: [
              Avatar(p.name, size: 22, color: p == current ? Palette.green : Palette.gold),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '${!isLeader && i < 3 && s.scoreOf(p.id) > 0 ? '${medals[i]} ' : ''}${p.name.toUpperCase()}',
                  overflow: TextOverflow.ellipsis,
                  style: txt(vw(context, 10, 1.2, 12),
                      bold: p == current,
                      color: p == current
                          ? Palette.green
                          : p == next
                              ? Palette.white(.45)
                              : p.id == guest?.myId
                                  ? Palette.gold.withValues(alpha: .8)
                                  : Palette.white(.3)),
                ),
              ),
              if (s.phase == Phase.writing && s.answered.contains(p.id))
                Padding(
                  padding: const EdgeInsets.only(right: 5),
                  child: Text('✍✓', style: txt(10, bold: true, color: Palette.mint)),
                ),
              Text('${s.scoreOf(p.id)}', style: txt(vw(context, 11, 1.4, 14), bold: true, color: Palette.gold)),
              if (isLeader) ...[
                const SizedBox(width: 4),
                _adjButton('−', () => _adjust(p, -1)),
                const SizedBox(width: 3),
                _adjButton('+', () => _adjust(p, 1)),
              ],
            ]),
          ),
      ],
    );
  }

  Widget _adjButton(String label, VoidCallback onTap) => InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Container(
          width: 20,
          height: 20,
          alignment: Alignment.center,
          decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Palette.white(.15))),
          child: Text(label, style: txt(12, color: Palette.white(.4), height: 1)),
        ),
      );

  Widget _historyList(GameState s) {
    final recent = s.history.length > 8 ? s.history.sublist(s.history.length - 8) : s.history;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('HISTORIAL', style: txt(8, color: Palette.white(.25), spacing: 2)),
        const SizedBox(height: 5),
        for (final r in recent.reversed)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(children: [
              SizedBox(width: 24, child: Text('#${r.round}', style: txt(10, color: Palette.white(.25)))),
              Expanded(
                child: Text(s.playerById(r.winnerId)?.name ?? '?',
                    overflow: TextOverflow.ellipsis, style: txt(10, color: Palette.gold, bold: true)),
              ),
            ]),
          ),
      ],
    );
  }

  // Buzzer del jugador (modo Competencia).
  bool _showBuzzer(GameState s) =>
      !isLeader &&
      guest!.status.value == JoinStatus.joined &&
      s.mode == GameMode.competition &&
      (s.phase == Phase.buzzerOpen || s.phase == Phase.buzzed);

  Widget _buzzer(GameState s) {
    final size = vw(context, 56, 10, 80);
    final mine = s.phase == Phase.buzzed && s.buzzedPlayerId == guest!.myId;
    final pressed = mine || (_buzzedRound == s.round && !_buzzLost && s.phase == Phase.buzzerOpen);
    final locked = !pressed && (s.phase == Phase.buzzed || _buzzLost);
    final (bg, border, fg) = pressed
        ? (Palette.gold.withValues(alpha: .2), Palette.gold.withValues(alpha: .4), Palette.gold.withValues(alpha: .4))
        : locked
            ? (Palette.white(.05), Palette.white(.1), Palette.white(.15))
            : (Palette.gold, Palette.gold, Palette.bg);
    return Positioned(
      right: vw(context, 12, 3, 24) + vw(context, 180, 22, 240),
      bottom: vh(context, 12, 3, 24),
      child: GestureDetector(
        onTap: pressed || locked ? null : _buzz,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 100),
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: bg,
            shape: BoxShape.circle,
            border: Border.all(color: border, width: 3),
            boxShadow: pressed || locked
                ? null
                : [BoxShadow(color: Palette.gold.withValues(alpha: .5), blurRadius: 20, offset: const Offset(0, 4))],
          ),
          child: Text('⚡', style: TextStyle(fontSize: size * .45, color: fg)),
        ),
      ),
    );
  }
}

/// Reloj circular. Calcula el tiempo con la hora del servidor, así se ve
/// igual en todos los celulares. En el del líder además suena cada segundo.
class TimerView extends StatefulWidget {
  const TimerView({super.key, required this.state, required this.now, required this.ticking, required this.label});

  final GameState state;
  final int Function() now;
  final bool ticking;
  final String label;

  @override
  State<TimerView> createState() => TimerViewState();
}

class TimerViewState extends State<TimerView> {
  Timer? _timer;
  int? _lastWhole;

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(covariant TimerView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.state.timerStartedAt != widget.state.timerStartedAt) {
      _lastWhole = null;
      _sync();
    }
  }

  void _sync() {
    _timer?.cancel();
    if (widget.state.timerStartedAt != null) {
      _timer = Timer.periodic(const Duration(milliseconds: 100), (_) => _tick());
      _tick();
    }
  }

  void _tick() {
    final left = widget.state.secondsLeft(widget.now()) ?? 0;
    final whole = left.ceil();
    if (widget.ticking && whole != _lastWhole) {
      if (whole > 0) Sfx.instance.tick(urgent: whole <= 2);
      if (whole == 0 && _lastWhole != null) Sfx.instance.vibrate(strong: true);
    }
    _lastWhole = whole;
    if (left <= 0) _timer?.cancel();
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final running = widget.state.timerStartedAt != null;
    final left = running ? widget.state.secondsLeft(widget.now()) ?? 0 : 0.0;
    final total = widget.state.timerSeconds;
    final color = !running ? Palette.white(.08) : (left > 2 ? Palette.gold : Palette.danger);
    return Column(children: [
      SizedBox(
        width: 72,
        height: 72,
        child: CustomPaint(
          painter: _RingPainter(fraction: running && total > 0 ? left / total : 0, color: color),
          child: Center(
            child: Text(
              running ? '${left.ceil()}' : '—',
              style: txt(vw(context, 18, 2.8, 28),
                  bold: true, color: running ? color : Palette.white(.15)),
            ),
          ),
        ),
      ),
      const SizedBox(height: 4),
      Text(widget.label.toUpperCase(),
          textAlign: TextAlign.center,
          style: txt(vw(context, 11, 1.5, 14), bold: true, spacing: 1, color: Palette.green)),
    ]);
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({required this.fraction, required this.color});

  final double fraction;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromCircle(center: size.center(Offset.zero), radius: 28);
    final base = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..color = Palette.white(.06);
    canvas.drawArc(rect, 0, math.pi * 2, false, base);
    if (fraction > 0) {
      canvas.drawArc(
        rect,
        -math.pi / 2,
        math.pi * 2 * fraction.clamp(0, 1),
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5
          ..strokeCap = StrokeCap.round
          ..color = color,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RingPainter old) => old.fraction != fraction || old.color != color;
}

class _FloatItem {
  _FloatItem(this.id, this.text, this.positive);
  final int id;
  final String text;
  final bool positive;
}

/// "+3" que sube y se desvanece (animación floatUp del CSS).
class _FloatingPoints extends StatelessWidget {
  const _FloatingPoints({required this.item});

  final _FloatItem item;

  @override
  Widget build(BuildContext context) {
    final color = item.positive ? Palette.green : Palette.danger;
    return IgnorePointer(
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 900),
        curve: Curves.easeOut,
        builder: (context, t, child) {
          final dy = t < .6 ? -44 * t / .6 : -44 - 32 * (t - .6) / .4;
          final scale = t < .6 ? 1 + .2 * t / .6 : 1.2 - .4 * (t - .6) / .4;
          return Opacity(
            opacity: t < .6 ? 1 : 1 - (t - .6) / .4,
            child: Transform.translate(offset: Offset(0, dy), child: Transform.scale(scale: scale, child: child)),
          );
        },
        child: Text(item.text,
            style: txt(vw(context, 20, 3, 30),
                bold: true, color: color, shadows: [Shadow(color: color.withValues(alpha: .7), blurRadius: 14)])),
      ),
    );
  }
}

/// Nombre del jugador en turno, en grande sobre la mesa: aparece, se queda un
/// momento y se desvanece. No bloquea los toques.
class TurnBanner extends StatelessWidget {
  const TurnBanner({super.key, required this.text});

  static const duration = Duration(milliseconds: 1400);

  final String text;

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: duration,
          builder: (context, t, child) {
            // 0–15 %: entra creciendo; 15–55 %: quieto; 55–100 %: se desvanece.
            final opacity = t < .15 ? t / .15 : (t < .55 ? 1.0 : 1 - (t - .55) / .45);
            final scale = t < .15 ? .7 + .3 * Curves.easeOutBack.transform(t / .15) : 1 + .08 * ((t - .15) / .85);
            return Opacity(
              opacity: opacity.clamp(0, 1),
              child: Transform.scale(scale: scale, child: child),
            );
          },
          child: Center(
            child: Container(
              padding: EdgeInsets.symmetric(horizontal: vw(context, 18, 3, 40), vertical: vw(context, 8, 1.2, 16)),
              decoration: BoxDecoration(
                color: Palette.bg.withValues(alpha: .72),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: Palette.gold.withValues(alpha: .5)),
              ),
              child: FittedBox(
                child: Text(
                  text,
                  style: txt(vw(context, 34, 7, 90), bold: true, color: Palette.gold, spacing: 3, shadows: [
                    Shadow(color: Palette.gold.withValues(alpha: .6), blurRadius: 24),
                  ]),
                ),
              ),
            ),
          ),
        ),
      );
}

/// Parpadeo suave del nombre del jugador en turno.
class _Pulse extends StatefulWidget {
  const _Pulse({required this.enabled, required this.child});

  final bool enabled;
  final Widget child;

  @override
  State<_Pulse> createState() => _PulseState();
}

class _PulseState extends State<_Pulse> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 600));

  @override
  void initState() {
    super.initState();
    if (widget.enabled) _c.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(covariant _Pulse old) {
    super.didUpdateWidget(old);
    if (widget.enabled && !_c.isAnimating) _c.repeat(reverse: true);
    if (!widget.enabled && _c.isAnimating) {
      _c
        ..stop()
        ..value = 0;
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      FadeTransition(opacity: Tween(begin: 1.0, end: .6).animate(_c), child: widget.child);
}
