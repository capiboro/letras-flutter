import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../game/game.dart';
import '../../online/guest_session.dart';
import '../common.dart';
import '../services.dart';
import '../theme.dart';
import 'end_screen.dart';
import 'game_screen.dart';
import 'tv_screen.dart';
import 'writing_screen.dart';
import 'leader_screens.dart';

String joinFailureText(JoinFailure f) => switch (f) {
      JoinFailure.invalidCode => 'El código tiene 4 letras o números.',
      JoinFailure.notFound => 'Código no encontrado.',
      JoinFailure.alreadyEnded => 'Esa sesión ya terminó.',
    };

String rejectionText(String? reason) => switch (reason) {
      'nameTaken' => 'Ya hay alguien con ese nombre. Elige otro.',
      'tooManyPlayers' => 'La sesión está llena (máximo 10 jugadores).',
      'nameTooLong' => 'El nombre es muy largo.',
      'removed' => 'El líder te sacó de la partida.',
      'wrongPhase' => 'La partida ya terminó.',
      _ => 'El líder no pudo agregarte.',
    };

class JoinScreen extends StatefulWidget {
  const JoinScreen({super.key, required this.asPlayer, this.initialCode});

  final bool asPlayer;
  final String? initialCode;

  @override
  State<JoinScreen> createState() => _JoinScreenState();
}

class _JoinScreenState extends State<JoinScreen> {
  late final _name = TextEditingController(text: Services.of(context).lastPlayerName);
  late final _code = TextEditingController(text: widget.initialCode ?? '');
  String _error = '';
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _code.dispose();
    super.dispose();
  }

  bool get _ready =>
      !_busy && (!widget.asPlayer || _name.text.trim().isNotEmpty) && _code.text.trim().length == 4;

  Future<void> _join() async {
    if (!_ready) return;
    final services = Services.of(context);
    final name = _name.text.trim();
    setState(() {
      _busy = true;
      _error = 'Buscando...';
    });
    try {
      final session = await GuestSession.join(
        backend: services.backend,
        code: _code.text,
        name: widget.asPlayer ? name : null,
      );
      if (widget.asPlayer) services.lastPlayerName = name;
      if (!mounted) {
        // Salió mientras decía "Buscando…": no debe quedar en la partida.
        unawaited(session.leave());
        return;
      }
      await Navigator.pushReplacement(
          context, MaterialPageRoute<void>(builder: (_) => GuestRoot(session: session)));
    } on JoinException catch (e) {
      setState(() => _error = joinFailureText(e.reason));
    } catch (_) {
      setState(() => _error = 'No se pudo conectar. Revisa tu conexión.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => LetrasScreen(
        scroll: true,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(widget.asPlayer ? 'UNIRSE COMO JUGADOR' : 'UNIRSE COMO ESPECTADOR',
                style: txt(vw(context, 13, 2, 18), color: Palette.gold, bold: true, spacing: 2)),
            const SizedBox(height: 14),
            SizedBox(
              width: 320,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (widget.asPlayer) ...[
                    Text('TU NOMBRE', style: txt(9, color: Palette.white(.3), spacing: 1)),
                    const SizedBox(height: 6),
                    LetrasField(
                      controller: _name,
                      hint: '¿Cómo te llamas?',
                      maxLength: GameState.maxNameLength,
                      onChanged: (_) => setState(() {}),
                    ),
                    const SizedBox(height: 12),
                  ],
                  Text('CÓDIGO DE SESIÓN', style: txt(9, color: Palette.white(.3), spacing: 1)),
                  const SizedBox(height: 6),
                  LetrasField(
                    controller: _code,
                    hint: 'XXXX',
                    maxLength: 4,
                    code: true,
                    onChanged: (_) => setState(() {}),
                    onSubmitted: (_) => _join(),
                  ),
                  const SizedBox(height: 10),
                  PrimaryButton('ENTRAR', onPressed: _ready ? _join : null),
                ],
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 18,
              child: Text(_error, style: txt(11, color: _busy ? Palette.white(.4) : Palette.danger)),
            ),
            SmallLink('← Volver', onPressed: () => Navigator.pop(context)),
          ],
        ),
      );
}

/// Contenedor de la partida de un jugador o espectador.
class GuestRoot extends StatefulWidget {
  const GuestRoot({super.key, required this.session});

  final GuestSession session;

  @override
  State<GuestRoot> createState() => _GuestRootState();
}

class _GuestRootState extends State<GuestRoot> {
  GuestSession get session => widget.session;

  bool _portrait = false;

  @override
  void initState() {
    super.initState();
    ScreenAwake.hold();
    session.leaderLeft.addListener(_onLeaderLeft);
    session.state.addListener(_syncOrientation);
    session.status.addListener(_syncOrientation);
    // La orientación redibuja LandscapeGuard, que está más arriba: no se puede
    // cambiar mientras se construye esta pantalla.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _syncOrientation();
    });
  }

  @override
  void dispose() {
    ScreenAwake.release();
    session.leaderLeft.removeListener(_onLeaderLeft);
    session.state.removeListener(_syncOrientation);
    session.status.removeListener(_syncOrientation);
    if (_portrait) scheduleMicrotask(() => AppOrientation.usePortrait(false));
    unawaited(session.leave());
    super.dispose();
  }

  /// En el modo Escrito el jugador escribe con el celular vertical (desde la
  /// sala de espera, para no girarlo justo al empezar). El resumen final se ve
  /// horizontal, como en los otros modos.
  bool get _wantsPortrait => _writingPlayer && session.state.value.phase != Phase.ended;

  bool get _writingPlayer =>
      session.state.value.mode == GameMode.writing && session.status.value != JoinStatus.watching;

  void _syncOrientation() {
    final want = _wantsPortrait;
    if (want == _portrait) return;
    _portrait = want;
    unawaited(AppOrientation.usePortrait(want));
  }

  void _onLeaderLeft() {
    if (!session.leaderLeft.value || !mounted) return;
    showMessage(context, 'El líder cerró la sesión.');
    backToStart(context);
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<GameState>(
        valueListenable: session.state,
        builder: (context, state, _) => switch (state.phase) {
          Phase.ended => EndScreen(guest: session),
          _ when session.status.value == JoinStatus.watching => TvScreen(session: session),
          Phase.setup => LobbyScreen(session: session),
          _ when _writingPlayer => WritingGuestScreen(session: session),
          _ => GameScreen(guest: session),
        },
      );
}

/// Sala de espera mientras el líder configura.
class LobbyScreen extends StatefulWidget {
  const LobbyScreen({super.key, required this.session});

  final GuestSession session;

  @override
  State<LobbyScreen> createState() => _LobbyScreenState();
}

class _LobbyScreenState extends State<LobbyScreen> {
  final _retryName = TextEditingController();

  @override
  void dispose() {
    _retryName.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    return LetrasScreen(
      scroll: true,
      child: ListenableBuilder(
        listenable: Listenable.merge([session.state, session.status]),
        builder: (context, _) {
          final state = session.state.value;
          final status = session.status.value;
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(status == JoinStatus.watching ? 'ESPECTADOR' : 'JUGADOR',
                  style: txt(10, color: Palette.white(.25), spacing: 3)),
              Text(session.code,
                  style: txt(vw(context, 36, 7, 66), color: Palette.gold, bold: true, spacing: 8)),
              Text('👑 ${state.leaderName} · ${modeLabel(state.mode)}',
                  style: txt(11, color: Palette.white(.35))),
              const SizedBox(height: 8),
              Text(
                switch (status) {
                  JoinStatus.pending => 'Esperando que el líder te agregue...',
                  JoinStatus.rejected => rejectionText(session.rejection.value),
                  _ => 'Esperando que el líder inicie',
                },
                style: txt(11, color: status == JoinStatus.rejected ? Palette.danger : Palette.white(.3)),
              ),
              if (status == JoinStatus.rejected && session.rejection.value == 'nameTaken') ...[
                const SizedBox(height: 10),
                SizedBox(
                  width: 300,
                  child: Row(children: [
                    Expanded(
                      child: LetrasField(
                          controller: _retryName, hint: 'Otro nombre', maxLength: GameState.maxNameLength),
                    ),
                    const SizedBox(width: 6),
                    PrimaryButton('OK', small: true, onPressed: () {
                      final n = _retryName.text.trim();
                      if (n.isNotEmpty) session.retryJoin(n);
                    }),
                  ]),
                ),
              ],
              const SizedBox(height: 16),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Wrap(
                  spacing: 7,
                  runSpacing: 7,
                  alignment: WrapAlignment.center,
                  children: [
                    for (final p in state.players)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                        decoration: BoxDecoration(
                          color: p.id == session.myId ? Palette.gold.withValues(alpha: .1) : Palette.white(.05),
                          border: Border.all(
                              color: p.id == session.myId ? Palette.gold.withValues(alpha: .4) : Palette.white(.09)),
                          borderRadius: BorderRadius.circular(50),
                        ),
                        child: Text(p.name,
                            style: txt(11,
                                color: p.id == session.myId ? Palette.gold : Palette.white(.5))),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              const _Blink(),
              SmallLink('← Salir', onPressed: () => backToStart(context)),
            ],
          );
        },
      ),
    );
  }
}

class _Blink extends StatefulWidget {
  const _Blink();

  @override
  State<_Blink> createState() => _BlinkState();
}

class _BlinkState extends State<_Blink> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(seconds: 2))..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: Tween(begin: 1.0, end: .3).animate(_c),
        child: Text('● esperando...', style: txt(10, color: Palette.white(.25), spacing: 1)),
      );
}
