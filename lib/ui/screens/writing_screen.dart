import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../game/game.dart';
import '../../online/backend.dart';
import '../../online/guest_session.dart';
import '../cards.dart';
import '../common.dart';
import '../sfx.dart';
import '../theme.dart';
import 'game_screen.dart' show TimerView;
import 'join_screen.dart' show rejectionText;
import 'leader_screens.dart';
import 'rules_screen.dart';

/// Modo Escrito, celular del jugador (vertical): las cartas, el reloj, el
/// campo para escribir y, al cerrar la ronda, los resultados.
class WritingGuestScreen extends StatefulWidget {
  const WritingGuestScreen({super.key, required this.session});

  final GuestSession session;

  @override
  State<WritingGuestScreen> createState() => _WritingGuestScreenState();
}

class _WritingGuestScreenState extends State<WritingGuestScreen> {
  final _text = TextEditingController();
  bool _sending = false;

  /// Redibuja mientras corre el reloj, para bloquear el envío al llegar a 0.
  Timer? _clock;
  late GameState _previous = session.state.value;

  GuestSession get session => widget.session;

  @override
  void initState() {
    super.initState();
    session.state.addListener(_onState);
    _syncClock();
  }

  @override
  void dispose() {
    session.state.removeListener(_onState);
    _clock?.cancel();
    _text.dispose();
    super.dispose();
  }

  void _onState() {
    final prev = _previous, next = session.state.value;
    _previous = next;
    if (next.round != prev.round) _text.clear();
    if (prev.phase != Phase.writing && next.phase == Phase.writing) {
      Sfx.instance
        ..flip()
        ..vibrate();
    }
    if (prev.phase == Phase.writing && next.phase == Phase.waitingToDraw) {
      final mine = next.roundResults.where((r) => r.playerId == session.myId).firstOrNull;
      if (mine != null && mine.answered) mine.verdict.ok ? Sfx.instance.ok() : Sfx.instance.fail();
    }
    _syncClock();
  }

  void _syncClock() {
    _clock?.cancel();
    if (session.state.value.phase != Phase.writing) return;
    _clock = Timer.periodic(const Duration(milliseconds: 250), (t) {
      if ((session.secondsLeft() ?? 0) <= 0) t.cancel();
      if (mounted) setState(() {});
    });
  }

  bool get _timeLeft => (session.secondsLeft() ?? 0) > 0;

  Future<void> _send() async {
    if (_text.text.trim().isEmpty || _sending) return;
    setState(() => _sending = true);
    bool ok;
    try {
      ok = await session.submitAnswer(_text.text);
    } catch (_) {
      ok = false;
    }
    if (!mounted) return;
    setState(() => _sending = false);
    if (ok) {
      Sfx.instance.vibrate();
      FocusScope.of(context).unfocus();
    } else if (session.state.value.phase == Phase.writing) {
      showMessage(context, 'No se pudo enviar. Revisa tu conexión.');
    }
  }

  Future<void> _menu(String choice) async {
    switch (choice) {
      case 'rules':
        await Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const RulesScreen()));
      case 'leave':
        backToStart(context);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([session.state, session.sent, session.status]),
        builder: (context, _) {
          final s = session.state.value;
          return Scaffold(
            backgroundColor: Palette.bg,
            body: SafeArea(
              child: Column(children: [
                _topBar(s),
                Expanded(
                  child: LayoutBuilder(builder: (context, c) {
                    final content = SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
                      child: _content(s),
                    );
                    // Si el celular quedó horizontal (por ejemplo, en la web),
                    // las cartas van a la izquierda.
                    if (c.maxWidth > c.maxHeight) {
                      return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        Expanded(child: _cards(s)),
                        SizedBox(width: (c.maxWidth * .45).clamp(280, 420), child: content),
                      ]);
                    }
                    // Con el teclado abierto queda menos alto: las cartas se achican.
                    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      SizedBox(height: (c.maxHeight * .3).clamp(96, 240), child: _cards(s)),
                      Expanded(child: content),
                    ]);
                  }),
                ),
              ]),
            ),
          );
        },
      );

  Widget _topBar(GameState s) => Container(
        height: 46,
        padding: const EdgeInsets.only(left: 12, right: 8),
        decoration: BoxDecoration(
          color: Palette.white(.04),
          border: Border(bottom: BorderSide(color: Palette.white(.06))),
        ),
        child: Row(children: [
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('RONDA ${s.round < 1 ? 1 : s.round}',
                    style: txt(9, bold: true, spacing: 2, color: Palette.white(.3))),
                Text('👑 ${s.leaderName}',
                    overflow: TextOverflow.ellipsis, style: txt(8, spacing: 1, color: Palette.white(.2))),
              ],
            ),
          ),
          Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text('TUS PUNTOS', style: txt(7, spacing: 1.5, color: Palette.white(.25))),
              Text('${s.scoreOf(session.myId)}', style: txt(17, bold: true, color: Palette.gold, height: 1.1)),
            ],
          ),
          const SizedBox(width: 10),
          PopupMenuButton<String>(
            onSelected: _menu,
            color: const Color(0xFF1A0A0A),
            itemBuilder: (_) => [
              PopupMenuItem(value: 'rules', child: Text('📖  Reglas', style: txt(12, color: Palette.sky))),
              PopupMenuItem(value: 'leave', child: Text('🚪  Salir', style: txt(12, color: Palette.danger))),
            ],
            child: Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: Palette.white(.08),
                border: Border.all(color: Palette.white(.15)),
                borderRadius: BorderRadius.circular(7),
              ),
              child: Icon(Icons.menu, size: 16, color: Palette.white(.6)),
            ),
          ),
        ]),
      );

  Widget _cards(GameState s) => CardTable(
        cards: s.phase == Phase.faceDown ? const [] : s.hand,
        faceDownCount: s.phase == Phase.faceDown ? s.hand.length : 0,
        font: s.config.font,
        message: 'Esperando al líder...',
      );

  Widget _content(GameState s) {
    if (session.status.value != JoinStatus.joined) {
      return _note(session.status.value == JoinStatus.rejected
          ? rejectionText(session.rejection.value)
          : 'Esperando que el líder te agregue...');
    }
    return switch (s.phase) {
      Phase.writing => _writing(s),
      Phase.waitingToDraw when s.roundResults.isNotEmpty => _results(s),
      Phase.faceDown => _note('El líder va a revelar las cartas.\n¡Prepárate!'),
      _ => _note(s.round == 0 ? 'Esperando que el líder empiece...' : 'Esperando la siguiente ronda...'),
    };
  }

  Widget _note(String text) => Padding(
        padding: const EdgeInsets.only(top: 24),
        child: Text(text, textAlign: TextAlign.center, style: txt(13, color: Palette.white(.35), height: 1.5)),
      );

  Widget _writing(GameState s) {
    final answered = session.answeredThisRound;
    final sent = session.sent.value;
    final rules = ruleSummary(s.hand);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(children: [
          SizedBox(
            width: 80,
            child: TimerView(state: s, now: session.backend.now, ticking: false, label: ''),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('TU PALABRA DEBE IR', style: txt(8, spacing: 2, color: Palette.white(.3))),
                const SizedBox(height: 5),
                Wrap(spacing: 5, runSpacing: 5, children: [for (final r in rules) _RuleChip(r)]),
                const SizedBox(height: 6),
                Text('Respondieron ${s.answered.length} de ${s.players.length}',
                    style: txt(10, color: Palette.white(.35))),
              ],
            ),
          ),
        ]),
        const SizedBox(height: 14),
        if (answered)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
            decoration: BoxDecoration(
              color: Palette.green.withValues(alpha: .07),
              border: Border.all(color: Palette.green.withValues(alpha: .3)),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(children: [
              Text('ENVIADA ✓', style: txt(11, bold: true, spacing: 3, color: Palette.mint)),
              if (sent != null && sent.round == s.round) ...[
                const SizedBox(height: 6),
                Text(sent.text.toUpperCase(),
                    textAlign: TextAlign.center, style: txt(24, bold: true, color: Colors.white, spacing: 2)),
              ],
              const SizedBox(height: 6),
              Text('Esperando a los demás...', style: txt(10, color: Palette.white(.3))),
            ]),
          )
        else if (!_timeLeft)
          _note('⏱ Se acabó el tiempo')
        else ...[
          LetrasField(
            controller: _text,
            hint: rules.contains('2 palabras') ? 'Dos palabras' : 'Escribe tu palabra',
            maxLength: GameBackend.maxAnswerLength,
            fontSize: 24,
            center: true,
            caps: true,
            autofocus: true,
            enabled: !_sending,
            onSubmitted: (_) => _send(),
          ),
          const SizedBox(height: 10),
          PrimaryButton(_sending ? 'ENVIANDO...' : 'ENVIAR', onPressed: _sending ? null : _send),
          const SizedBox(height: 8),
          Text('Solo puedes enviar una vez · las tildes no importan',
              textAlign: TextAlign.center, style: txt(9, color: Palette.white(.25))),
        ],
      ],
    );
  }

  Widget _results(GameState s) {
    final mine = s.roundResults.where((r) => r.playerId == session.myId).firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (mine != null) ...[
          Text(
            mine.verdict.ok
                ? '¡CORRECTA! +${mine.points}'
                : mine.answered
                    ? '✗ ${mine.verdict.message}'
                    : 'No respondiste',
            textAlign: TextAlign.center,
            style: txt(mine.verdict.ok ? 20 : 15,
                bold: true, color: mine.verdict.ok ? Palette.mint : Palette.danger),
          ),
          const SizedBox(height: 12),
        ],
        RoundResultsView(state: s, myId: session.myId),
      ],
    );
  }
}

class _RuleChip extends StatelessWidget {
  const _RuleChip(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final forbidden = text.startsWith('Sin ');
    final color = forbidden ? Palette.redText : Palette.blueText;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .1),
        border: Border.all(color: color.withValues(alpha: .4)),
        borderRadius: BorderRadius.circular(50),
      ),
      child: Text(text, style: txt(11, bold: true, color: color)),
    );
  }
}

/// Tabla con el resultado de la ronda del modo Escrito: orden de llegada,
/// palabra, ✓ o ✗ con el motivo, y puntos. La usan el jugador y el líder.
class RoundResultsView extends StatelessWidget {
  const RoundResultsView({super.key, required this.state, this.myId});

  final GameState state;

  /// Jugador que mira (se resalta su fila).
  final String? myId;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('RESULTADOS · RONDA ${state.round}', style: txt(9, bold: true, spacing: 2, color: Palette.gold)),
          const SizedBox(height: 6),
          for (final r in state.roundResults) _row(r),
        ],
      );

  Widget _row(AnswerResult r) {
    final mine = r.playerId == myId;
    final ok = r.verdict.ok;
    return Container(
      margin: const EdgeInsets.only(bottom: 4),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: mine ? Palette.gold.withValues(alpha: .08) : Palette.white(.04),
        border: Border.all(color: mine ? Palette.gold.withValues(alpha: .35) : Palette.white(.06)),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(children: [
        SizedBox(
          width: 28,
          child: Text(r.order == null ? '—' : '${r.order}.º',
              style: txt(11, bold: true, color: Palette.white(.35))),
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(state.playerById(r.playerId)?.name ?? '?',
                  overflow: TextOverflow.ellipsis, style: txt(9, color: Palette.white(.45))),
              Text(r.answered ? r.text.toUpperCase() : 'Sin respuesta',
                  overflow: TextOverflow.ellipsis,
                  style: txt(r.answered ? 15 : 12,
                      bold: r.answered,
                      color: ok
                          ? Palette.mint
                          : r.answered
                              ? Palette.redText
                              : Palette.white(.25))),
              if (r.answered && !ok)
                Text(r.verdict.message, style: txt(9, color: Palette.redText.withValues(alpha: .8))),
            ],
          ),
        ),
        if (r.answered)
          Text(ok ? '✓' : '✗', style: txt(18, bold: true, color: ok ? Palette.mint : Palette.danger)),
        SizedBox(
          width: 36,
          child: Text(r.points > 0 ? '+${r.points}' : '${r.points}',
              textAlign: TextAlign.right,
              style: txt(14,
                  bold: true,
                  color: r.points > 0
                      ? Palette.gold
                      : r.points < 0
                          ? Palette.danger
                          : Palette.white(.25))),
        ),
      ]),
    );
  }
}
