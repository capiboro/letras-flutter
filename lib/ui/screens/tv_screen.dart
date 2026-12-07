import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../game/game.dart';
import '../../online/guest_session.dart';
import '../cards.dart';
import '../common.dart';
import '../services.dart';
import '../theme.dart';
import 'game_screen.dart' show TurnBanner;
import 'leader_screens.dart';

/// Vista para TV o monitor (espectador): se lee desde lejos y no tiene
/// controles. Todo se mide en [_u], el 1 % del alto, para verse igual en una
/// TV, un monitor o una tablet.
class TvScreen extends StatefulWidget {
  const TvScreen({super.key, required this.session, this.joinLink});

  final GuestSession session;

  /// Enlace del QR para unirse; por defecto, el de la versión web.
  final String? joinLink;

  @override
  State<TvScreen> createState() => _TvScreenState();
}

class _TvScreenState extends State<TvScreen> {
  GuestSession get session => widget.session;
  late GameState _previous = session.state.value;

  String? _banner;
  int _bannerId = 0;
  Timer? _bannerTimer;

  @override
  void initState() {
    super.initState();
    session.state.addListener(_onChange);
    _keepAwake(true);
  }

  @override
  void dispose() {
    session.state.removeListener(_onChange);
    _bannerTimer?.cancel();
    _keepAwake(false);
    super.dispose();
  }

  /// Que la TV no apague la pantalla en medio de la partida.
  static Future<void> _keepAwake(bool on) async {
    try {
      await WakelockPlus.toggle(enable: on);
    } catch (_) {
      // Sin soporte (algunos navegadores): no es grave.
    }
  }

  void _onChange() {
    final prev = _previous, next = session.state.value;
    _previous = next;
    final current = next.currentPlayer;
    final turnStarted = current != null &&
        switch (next.phase) {
          Phase.playerTurn => prev.phase != Phase.playerTurn ||
              prev.currentPlayerIndex != next.currentPlayerIndex ||
              prev.round != next.round,
          Phase.buzzed => prev.phase != Phase.buzzed || prev.round != next.round,
          _ => false,
        };
    if (turnStarted) _announce(current.name.toUpperCase());
    if (next.phase == Phase.writing && prev.phase != Phase.writing) _announce('¡A ESCRIBIR!');
  }

  void _announce(String text) {
    _bannerTimer?.cancel();
    setState(() {
      _banner = text;
      _bannerId++;
    });
    _bannerTimer = Timer(TurnBanner.duration, () {
      if (mounted) setState(() => _banner = null);
    });
  }

  double get _u {
    final size = MediaQuery.sizeOf(context);
    return math.min(size.height / 100, size.width / 170);
  }

  @override
  Widget build(BuildContext context) => CallbackShortcuts(
        bindings: {const SingleActivator(LogicalKeyboardKey.escape): () => backToStart(context)},
        child: Focus(
          autofocus: true,
          child: Scaffold(
            backgroundColor: Palette.bg,
            body: ValueListenableBuilder<GameState>(
              valueListenable: session.state,
              builder: (context, s, _) => Stack(children: [
                Positioned.fill(child: s.phase == Phase.setup ? _lobby(s) : _game(s)),
                // Salida discreta (en la TV se usa el botón "atrás" o Esc).
                Positioned(
                  top: _u,
                  right: _u,
                  child: Opacity(
                    opacity: .25,
                    child: InkWell(
                      onTap: () => backToStart(context),
                      child: Padding(
                        padding: EdgeInsets.all(_u * .6),
                        child: Text('✕', style: txt(_u * 2.2, color: Palette.white(.6))),
                      ),
                    ),
                  ),
                ),
              ]),
            ),
          ),
        ),
      );

  // ── Sala de espera ──

  Widget _lobby(GameState s) {
    final u = _u;
    final remote = s.mode.playersJoinRemotely;
    final link = remote ? (widget.joinLink ?? AppServices.joinLink(session.code)) : '';
    final shortLink = link.replaceFirst(RegExp('^https?://'), '');
    return Padding(
      padding: EdgeInsets.all(u * 6),
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text('LETRAS', style: txt(u * 5, bold: true, spacing: u * 1.5, color: Palette.white(.85))),
                SizedBox(height: u * .8),
                Text('${modeLabel(s.mode).toUpperCase()}  ·  👑 ${s.leaderName}',
                    style: txt(u * 2.4, spacing: u * .3, color: Palette.white(.45))),
                SizedBox(height: u * 5),
                Text('CÓDIGO', style: txt(u * 2, spacing: u * .8, color: Palette.white(.35))),
                Text(session.code,
                    style: txt(u * 15, bold: true, spacing: u * 3, color: Palette.gold, height: 1.1, shadows: [
                      Shadow(color: Palette.gold.withValues(alpha: .35), blurRadius: u * 4),
                    ])),
                SizedBox(height: u * 1.5),
                Text(
                  remote
                      ? (link.isEmpty ? 'Únete desde la app con este código' : 'Escanea el QR o entra a $shortLink')
                      : 'El líder agrega a los jugadores',
                  textAlign: TextAlign.center,
                  style: txt(u * 2.2, color: Palette.white(.5)),
                ),
                SizedBox(height: u * 5),
                Text(s.players.isEmpty ? 'ESPERANDO JUGADORES...' : 'JUGADORES · ${s.players.length}',
                    style: txt(u * 2, spacing: u * .6, color: Palette.white(.35))),
                SizedBox(height: u * 1.5),
                Wrap(
                  spacing: u * 1.2,
                  runSpacing: u * 1.2,
                  alignment: WrapAlignment.center,
                  children: [
                    for (final p in s.players)
                      Container(
                        padding: EdgeInsets.symmetric(horizontal: u * 2.4, vertical: u * .8),
                        decoration: BoxDecoration(
                          color: Palette.gold.withValues(alpha: .08),
                          border: Border.all(color: Palette.gold.withValues(alpha: .35), width: u * .15),
                          borderRadius: BorderRadius.circular(u * 4),
                        ),
                        child: Text(p.name, style: txt(u * 3, bold: true, color: Palette.gold)),
                      ),
                  ],
                ),
              ],
            ),
          ),
          if (link.isNotEmpty) ...[
            SizedBox(width: u * 6),
            Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  padding: EdgeInsets.all(u * 2),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(u * 2)),
                  child: QrImageView(data: link, size: u * 44, padding: EdgeInsets.zero),
                ),
                SizedBox(height: u * 1.5),
                Text('ÚNETE CON TU CELULAR', style: txt(u * 2, spacing: u * .5, color: Palette.white(.45))),
              ],
            ),
          ],
        ],
      ),
    );
  }

  // ── Juego ──

  Widget _game(GameState s) {
    final u = _u;
    final results = s.phase == Phase.waitingToDraw && s.roundResults.isNotEmpty;
    final table = Stack(children: [
      Positioned.fill(
        child: CardTable(
          cards: s.phase == Phase.faceDown ? const [] : s.hand,
          faceDownCount: s.phase == Phase.faceDown ? s.hand.length : 0,
          font: s.config.font,
          message: 'Esperando al líder...',
        ),
      ),
      if (_banner case final text?) Positioned.fill(child: TurnBanner(key: ValueKey(_bannerId), text: text)),
    ]);
    return Column(children: [
      _topBar(s),
      Expanded(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(
            child: results
                ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    SizedBox(height: u * 26, child: table),
                    Expanded(child: _TvResults(key: ValueKey('results-${s.round}'), state: s, u: u)),
                  ])
                : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Expanded(child: table),
                    if (s.mode == GameMode.writing && s.phase == Phase.writing) _rules(s),
                  ]),
          ),
          _sidebar(s),
        ]),
      ),
    ]);
  }

  Widget _topBar(GameState s) {
    final u = _u;
    final (label, color) = _phaseLabel(s);
    return Container(
      height: u * 8,
      padding: EdgeInsets.symmetric(horizontal: u * 2.5),
      decoration: BoxDecoration(
        color: Palette.white(.03),
        border: Border(bottom: BorderSide(color: Palette.white(.06))),
      ),
      child: Row(children: [
        SizedBox(
          width: u * 30,
          child: Text('RONDA ${math.max(1, s.round)}',
              style: txt(u * 2.4, bold: true, spacing: u * .5, color: Palette.white(.35))),
        ),
        Expanded(
          child: Center(
            child: FittedBox(
              child: Text(label.toUpperCase(),
                  style: txt(u * 3.6, bold: true, spacing: u * .6, color: color)),
            ),
          ),
        ),
        SizedBox(
          width: u * 30,
          child: s.mode.playersJoinRemotely
              ? Text('CÓDIGO ${session.code}',
                  textAlign: TextAlign.right, style: txt(u * 2.2, spacing: u * .4, color: Palette.gold.withValues(alpha: .6)))
              : null,
        ),
        SizedBox(width: u * 4), // espacio para la ✕
      ]),
    );
  }

  (String, Color) _phaseLabel(GameState s) {
    final current = s.currentPlayer;
    return switch (s.phase) {
      Phase.faceDown => ('Cartas en la mesa', Palette.white(.5)),
      Phase.playerTurn => ('Turno de ${current?.name ?? ''}', Palette.mint),
      Phase.duel => ('⚔ Duelo', Palette.mint),
      Phase.buzzerOpen => ('⚡ ¡Buzzea primero!', Palette.gold),
      Phase.buzzed => ('${current?.name ?? ''} responde', Palette.mint),
      Phase.writing => ('✍ ¡A escribir!', Palette.mint),
      Phase.waitingToDraw when s.round > 0 => (
          switch (s.lastOutcome) {
            RoundOutcome.duelWon => '✓ Duelo terminado',
            RoundOutcome.noWinner => '— Sin ganador',
            RoundOutcome.timedOut => '— Tiempo agotado',
            _ => '✓ Ronda terminada',
          },
          Palette.white(.5)
        ),
      _ => ('Esperando al líder...', Palette.white(.4)),
    };
  }

  /// Modo Escrito: lo que pide la mano, bajo las cartas.
  Widget _rules(GameState s) {
    final u = _u;
    return Container(
      color: const Color(0xFF071A07),
      padding: EdgeInsets.symmetric(vertical: u * 1.6, horizontal: u * 2),
      child: Wrap(
        alignment: WrapAlignment.center,
        spacing: u * 1.2,
        runSpacing: u,
        children: [
          for (final r in ruleSummary(s.hand))
            Container(
              padding: EdgeInsets.symmetric(horizontal: u * 2, vertical: u * .6),
              decoration: BoxDecoration(
                color: (r.startsWith('Sin ') ? Palette.redText : Palette.blueText).withValues(alpha: .12),
                border: Border.all(
                    color: (r.startsWith('Sin ') ? Palette.redText : Palette.blueText).withValues(alpha: .5),
                    width: u * .15),
                borderRadius: BorderRadius.circular(u * 4),
              ),
              child: Text(r,
                  style: txt(u * 3, bold: true, color: r.startsWith('Sin ') ? Palette.redText : Palette.blueText)),
            ),
        ],
      ),
    );
  }

  Widget _sidebar(GameState s) {
    final u = _u;
    final current = s.currentPlayer;
    final clockLabel = switch (s.phase) {
      Phase.writing => '${s.answered.length}/${s.players.length} respondieron',
      Phase.playerTurn || Phase.buzzed => current?.name ?? '',
      _ => '',
    };
    const medals = ['🥇', '🥈', '🥉'];
    final ranking = s.ranking;
    return Container(
      width: u * 52,
      padding: EdgeInsets.fromLTRB(u * 2.5, u * 3, u * 2.5, u * 2),
      decoration: BoxDecoration(
        color: Palette.panel,
        border: Border(left: BorderSide(color: Palette.white(.07))),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _TvClock(state: s, now: session.backend.now, size: u * 20),
          SizedBox(height: u * 1.2),
          SizedBox(
            height: u * 4,
            child: FittedBox(
              child: Text(clockLabel.toUpperCase(),
                  style: txt(u * 3, bold: true, spacing: u * .3, color: Palette.green)),
            ),
          ),
          SizedBox(height: u * 2),
          Text('MARCADOR', style: txt(u * 1.8, spacing: u * .6, color: Palette.white(.3))),
          SizedBox(height: u),
          Expanded(
            child: LayoutBuilder(builder: (context, c) {
              // Las filas se achican si hay muchos jugadores: la TV no se desplaza.
              final rowH = math.min(u * 7, c.maxHeight / math.max(1, ranking.length));
              return Column(children: [
                for (final (i, p) in ranking.indexed)
                  SizedBox(
                    height: rowH,
                    child: Padding(
                      padding: EdgeInsets.only(bottom: rowH * .12),
                      child: Container(
                        padding: EdgeInsets.symmetric(horizontal: u * 1.4),
                        decoration: BoxDecoration(
                          color: p == current ? Palette.green.withValues(alpha: .12) : Palette.white(.03),
                          border: Border.all(
                              color: p == current ? Palette.green.withValues(alpha: .4) : Palette.white(.05),
                              width: u * .12),
                          borderRadius: BorderRadius.circular(u * 1.2),
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: SizedBox(
                            width: u * 44,
                            child: Row(children: [
                              SizedBox(
                                width: u * 5,
                                child: Text(
                                    i < 3 && s.scoreOf(p.id) > 0 ? medals[i] : '${i + 1}',
                                    style: txt(u * 2.6, bold: true, color: Palette.white(.35))),
                              ),
                              Expanded(
                                child: Text(p.name.toUpperCase(),
                                    overflow: TextOverflow.ellipsis,
                                    style: txt(u * 3,
                                        bold: true, color: p == current ? Palette.green : Palette.white(.8))),
                              ),
                              if (s.phase == Phase.writing && s.answered.contains(p.id))
                                Padding(
                                  padding: EdgeInsets.only(right: u * 1.2),
                                  child: Text('✓', style: txt(u * 3, bold: true, color: Palette.mint)),
                                ),
                              Text('${s.scoreOf(p.id)}',
                                  style: txt(u * 3.6, bold: true, color: Palette.gold)),
                            ]),
                          ),
                        ),
                      ),
                    ),
                  ),
              ]);
            }),
          ),
        ],
      ),
    );
  }
}

/// Reloj grande, con la hora del servidor (igual en todas las pantallas).
class _TvClock extends StatefulWidget {
  const _TvClock({required this.state, required this.now, required this.size});

  final GameState state;
  final int Function() now;
  final double size;

  @override
  State<_TvClock> createState() => _TvClockState();
}

class _TvClockState extends State<_TvClock> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(covariant _TvClock oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.state.timerStartedAt != widget.state.timerStartedAt) _sync();
  }

  void _sync() {
    _timer?.cancel();
    if (widget.state.timerStartedAt == null) return;
    _timer = Timer.periodic(const Duration(milliseconds: 100), (t) {
      if ((widget.state.secondsLeft(widget.now()) ?? 0) <= 0) t.cancel();
      if (mounted) setState(() {});
    });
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
    final color = !running ? Palette.white(.08) : (left > 3 ? Palette.gold : Palette.danger);
    return Center(
      child: SizedBox.square(
        dimension: widget.size,
        child: CustomPaint(
          painter: _Ring(fraction: running && total > 0 ? left / total : 0, color: color, width: widget.size * .07),
          child: Center(
            child: Text(running ? '${left.ceil()}' : '—',
                style: txt(widget.size * .4, bold: true, color: running ? color : Palette.white(.15))),
          ),
        ),
      ),
    );
  }
}

class _Ring extends CustomPainter {
  _Ring({required this.fraction, required this.color, required this.width});

  final double fraction;
  final Color color;
  final double width;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromCircle(center: size.center(Offset.zero), radius: size.shortestSide / 2 - width / 2);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, 0, math.pi * 2, false, paint..color = Palette.white(.06));
    if (fraction > 0) canvas.drawArc(rect, -math.pi / 2, math.pi * 2 * fraction, false, paint..color = color);
  }

  @override
  bool shouldRepaint(_Ring old) => old.fraction != fraction || old.color != color || old.width != width;
}

/// Resultados del modo Escrito en grande: las respuestas aparecen una a una,
/// en orden de llegada.
class _TvResults extends StatefulWidget {
  const _TvResults({super.key, required this.state, required this.u});

  final GameState state;
  final double u;

  static const step = Duration(milliseconds: 700);
  static const fade = Duration(milliseconds: 450);

  @override
  State<_TvResults> createState() => _TvResultsState();
}

class _TvResultsState extends State<_TvResults> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: _TvResults.step * widget.state.roundResults.length + _TvResults.fade,
  )..forward();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final u = widget.u;
    final s = widget.state;
    final results = s.roundResults;
    final total = _c.duration!.inMilliseconds;
    return Container(
      color: Palette.black(.25),
      padding: EdgeInsets.fromLTRB(u * 3, u * 2, u * 3, u * 1.5),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('RESULTADOS · RONDA ${s.round}', style: txt(u * 2.2, bold: true, spacing: u * .6, color: Palette.gold)),
        SizedBox(height: u * 1.2),
        Expanded(
          child: LayoutBuilder(builder: (context, c) {
            // Con muchos jugadores, todas las filas se achican por igual.
            final rowH = math.min(u * 9, c.maxHeight / math.max(1, results.length));
            final k = rowH / (u * 9);
            return Column(children: [
              for (final (i, r) in results.indexed)
                AnimatedBuilder(
                  animation: _c,
                  builder: (context, child) {
                    final start = _TvResults.step.inMilliseconds * i / total;
                    final end = (_TvResults.step.inMilliseconds * i + _TvResults.fade.inMilliseconds) / total;
                    final t = Curves.easeOut.transform(((_c.value - start) / (end - start)).clamp(0.0, 1.0));
                    return Opacity(
                      opacity: t,
                      child: Transform.translate(offset: Offset((1 - t) * u * 8, 0), child: child),
                    );
                  },
                  child: SizedBox(height: rowH, child: _row(s, r, u * k)),
                ),
            ]);
          }),
        ),
      ]),
    );
  }

  Widget _row(GameState s, AnswerResult r, double u) {
    final ok = r.verdict.ok;
    final accent = ok
        ? Palette.mint
        : r.answered
            ? Palette.redText
            : Palette.white(.3);
    return Padding(
      padding: EdgeInsets.only(bottom: u * .8),
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: u * 2),
        decoration: BoxDecoration(
          color: accent.withValues(alpha: .07),
          border: Border.all(color: accent.withValues(alpha: .3), width: u * .15),
          borderRadius: BorderRadius.circular(u * 1.4),
        ),
        child: Row(children: [
              SizedBox(
                width: u * 6,
                child: Text(r.order == null ? '—' : '${r.order}.º',
                    style: txt(u * 3, bold: true, color: Palette.white(.35))),
              ),
              SizedBox(
                width: u * 22,
                child: Text(s.playerById(r.playerId)?.name ?? '?',
                    overflow: TextOverflow.ellipsis, style: txt(u * 3, color: Palette.white(.7))),
              ),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(r.answered ? r.text.toUpperCase() : 'Sin respuesta',
                        overflow: TextOverflow.ellipsis,
                        style: txt(u * (r.answered ? 4.2 : 3), bold: r.answered, color: accent, spacing: u * .2, height: 1.1)),
                    if (r.answered && !ok)
                      Text(r.verdict.message,
                          style: txt(u * 2, color: Palette.redText.withValues(alpha: .85), height: 1.1)),
                  ],
                ),
              ),
              if (r.answered)
                SizedBox(
                  width: u * 6,
                  child: Text(ok ? '✓' : '✗',
                      textAlign: TextAlign.center,
                      style: txt(u * 4.4, bold: true, color: ok ? Palette.mint : Palette.danger)),
                ),
              SizedBox(
                width: u * 9,
                child: Text(r.points > 0 ? '+${r.points}' : '${r.points}',
                    textAlign: TextAlign.right,
                    style: txt(u * 4.2,
                        bold: true,
                        color: r.points > 0
                            ? Palette.gold
                            : r.points < 0
                                ? Palette.danger
                                : Palette.white(.3))),
              ),
            ]),
      ),
    );
  }
}
