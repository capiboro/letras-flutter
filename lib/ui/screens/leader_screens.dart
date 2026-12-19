import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../game/game.dart';
import '../../online/host_session.dart';
import '../common.dart';
import '../services.dart';
import '../theme.dart';
import 'config_screen.dart';
import 'end_screen.dart';
import 'game_screen.dart';

void backToStart(BuildContext context) => Navigator.of(context).popUntil((r) => r.isFirst);

class LeaderNameScreen extends StatefulWidget {
  const LeaderNameScreen({super.key});

  @override
  State<LeaderNameScreen> createState() => _LeaderNameScreenState();
}

class _LeaderNameScreenState extends State<LeaderNameScreen> {
  late final _name = TextEditingController(text: Services.of(context).lastLeaderName);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _next() {
    final name = _name.text.trim();
    if (name.isEmpty) return;
    Services.of(context).lastLeaderName = name;
    Navigator.push(context, MaterialPageRoute<void>(builder: (_) => ModeScreen(leaderName: name)));
  }

  @override
  Widget build(BuildContext context) => LetrasScreen(
        scroll: true,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('TU NOMBRE LÍDER', style: txt(10, color: Palette.white(.25), spacing: 3)),
            const SizedBox(height: 16),
            SizedBox(
              width: 320,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  LetrasField(
                    controller: _name,
                    hint: '¿Cómo te llamas?',
                    maxLength: GameState.maxNameLength,
                    fontSize: 18,
                    center: true,
                    autofocus: true,
                    onChanged: (_) => setState(() {}),
                    onSubmitted: (_) => _next(),
                  ),
                  const SizedBox(height: 8),
                  PrimaryButton('CONTINUAR →', onPressed: _name.text.trim().isEmpty ? null : _next),
                ],
              ),
            ),
            const SizedBox(height: 12),
            SmallLink('← Volver', onPressed: () => Navigator.pop(context)),
          ],
        ),
      );
}

class ModeScreen extends StatefulWidget {
  const ModeScreen({super.key, required this.leaderName});

  final String leaderName;

  @override
  State<ModeScreen> createState() => _ModeScreenState();
}

class _ModeScreenState extends State<ModeScreen> {
  bool _busy = false;

  Future<void> _create(GameMode mode) async {
    if (_busy) return;
    setState(() => _busy = true);
    final services = Services.of(context);
    try {
      final session = await HostSession.create(
          backend: services.backend,
          mode: mode,
          leaderName: widget.leaderName,
          config: services.lastConfig,
          random: services.random,
          dictionary: services.dictionary);
      services.leaderCode = session.code;
      await services.rememberHosted(session.code);
      if (!mounted) return;
      await Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute<void>(builder: (_) => LeaderRoot(session: session)),
        (r) => r.isFirst,
      );
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        showMessage(context, 'No se pudo crear la sesión. Revisa tu conexión.');
      }
    }
  }

  @override
  Widget build(BuildContext context) => LetrasScreen(
        scroll: true,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('SELECCIONA EL MODO', style: txt(10, color: Palette.white(.25), spacing: 3)),
            const SizedBox(height: 18),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: ChoiceCard(
                        icon: '🎯',
                        title: 'Normal',
                        description: 'Turnos por jugador, el líder asigna puntos',
                        color: Palette.gold,
                        onTap: () => _create(GameMode.normal),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: ChoiceCard(
                        icon: '⚡',
                        title: 'Competencia',
                        description: 'El primero en buzzear responde y gana el turno',
                        color: Palette.green,
                        onTap: () => _create(GameMode.competition),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: ChoiceCard(
                        icon: '✍',
                        title: 'Escrito',
                        description: 'Todos escriben su palabra; la app la revisa sola',
                        color: Palette.sky,
                        onTap: () => _create(GameMode.writing),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 18),
            if (_busy)
              const SizedBox(
                  width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Palette.gold))
            else
              SmallLink('← Volver', onPressed: () => Navigator.pop(context)),
          ],
        ),
      );
}

/// Contenedor de la partida del líder: muestra configuración, juego o
/// resultados según la fase.
class LeaderRoot extends StatefulWidget {
  const LeaderRoot({super.key, required this.session});

  final HostSession session;

  @override
  State<LeaderRoot> createState() => _LeaderRootState();
}

class _LeaderRootState extends State<LeaderRoot> {
  HostSession get session => widget.session;

  @override
  void initState() {
    super.initState();
    session.closed.addListener(_onClosed);
    ScreenAwake.hold();
  }

  @override
  void dispose() {
    ScreenAwake.release();
    session.closed.removeListener(_onClosed);
    unawaited(session.dispose());
    super.dispose();
  }

  void _onClosed() {
    if (!session.closed.value || !mounted) return;
    Services.of(context).leaderCode = null;
    showMessage(context, 'La sesión se cerró.');
    backToStart(context);
  }

  /// Botón "atrás" del sistema: preguntar antes de salir.
  Future<void> _askLeave() async {
    final choice = await showLetrasDialog(
      context,
      title: '¿SALIR?',
      subtitle: 'Puedes cerrar la partida para todos, o salir y retomarla después desde el inicio.',
      options: const [
        DialogOption('Cerrar partida', value: 'close', primary: true),
        DialogOption('Salir sin cerrar', value: 'leave'),
        DialogOption('Cancelar', value: 'cancel'),
      ],
    );
    if (!mounted) return;
    if (choice == 'close') await closeSession(context, session);
    if (choice == 'leave' && mounted) backToStart(context);
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _askLeave();
        },
        child: Stack(
          children: [
            ValueListenableBuilder<GameState>(
              valueListenable: session.state,
              builder: (context, state, _) => switch (state.phase) {
                Phase.setup => ConfigScreen(session: session),
                Phase.ended => EndScreen(host: session),
                _ => GameScreen(host: session),
              },
            ),
            ListenableBuilder(
              listenable: Listenable.merge([session.backend.connected, session.saveError]),
              builder: (context, _) {
                if (!session.backend.connected.value) return const SaveErrorBanner.offline();
                final error = session.saveError.value;
                return error == null ? const SizedBox.shrink() : SaveErrorBanner(error: error);
              },
            ),
          ],
        ),
      );
}

/// Aviso de que los cambios del líder no llegan al servidor, así que los demás
/// jugadores no los ven:
/// - [SaveErrorBanner.offline]: sin conexión. Los cambios quedan en espera y
///   se envían solos al volver; el aviso se va con la conexión.
/// - Con [error]: el servidor rechazó un cambio. Se va cuando un guardado
///   vuelve a resultar.
class SaveErrorBanner extends StatelessWidget {
  const SaveErrorBanner({super.key, required Object this.error});
  const SaveErrorBanner.offline({super.key}) : error = null;

  final Object? error;

  static const offlineText = '⚠ Sin conexión: los cambios se guardarán al volver';
  static const errorText = '⚠ No se pudo guardar: los jugadores no ven los cambios';

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.topCenter,
        child: SafeArea(
          child: Material(
            color: const Color(0xEE7F1D1D),
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(error == null ? offlineText : errorText,
                      style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold)),
                  Text(error == null ? 'Los jugadores no ven lo que pasa hasta entonces.' : '$error',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Palette.redText, fontSize: 10)),
                ],
              ),
            ),
          ),
        ),
      );
}

/// Cuánto se espera, con conexión, a que el servidor confirme el borrado
/// antes de volver igual al inicio.
const closeWait = Duration(seconds: 5);

/// Cierra la partida para todos y vuelve al inicio.
///
/// Sin conexión, Firebase no da error: deja el borrado en espera hasta que
/// vuelva. Por eso no se espera la confirmación sin conexión, ni más de
/// [closeWait] con ella. Si la app se cierra antes de que llegue el borrado,
/// lo termina la limpieza del inicio ([AppServices.cleanUpHostedGames]).
Future<void> closeSession(BuildContext context, HostSession session) async {
  final services = Services.of(context);
  services.leaderCode = null;
  var pending = false;
  final closing = session.close();
  if (session.backend.connected.value) {
    try {
      await closing.timeout(closeWait);
    } on TimeoutException {
      pending = true;
    } catch (_) {
      // Otro error: se reintenta en la limpieza del inicio.
    }
  } else {
    pending = true;
    unawaited(closing.then((_) {}, onError: (Object _) {}));
  }
  if (!context.mounted) return;
  if (pending) showMessage(context, 'Sin conexión: la partida se borrará cuando vuelva.');
  backToStart(context);
}
