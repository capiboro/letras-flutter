import 'package:material_ui/material_ui.dart';

import '../../online/host_session.dart';
import '../common.dart';
import '../services.dart';
import '../theme.dart';
import 'feedback_screen.dart';
import 'join_screen.dart';
import 'leader_screens.dart';
import 'rules_screen.dart';

class StartScreen extends StatefulWidget {
  const StartScreen({super.key});

  @override
  State<StartScreen> createState() => _StartScreenState();
}

class _StartScreenState extends State<StartScreen> with RouteAware {
  HostSession? _resumable;
  bool _checked = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route is ModalRoute<void>) routeObserver.subscribe(this, route);
    if (!_checked) {
      _checked = true;
      _checkResume();
    }
  }

  @override
  void dispose() {
    routeObserver.unsubscribe(this);
    _resumable?.dispose();
    super.dispose();
  }

  /// Al volver al inicio (por ejemplo, el líder salió sin cerrar la partida).
  @override
  void didPopNext() => _checkResume();

  /// Si este celular era líder de una partida que sigue abierta, ofrece retomarla.
  Future<void> _checkResume() async {
    final services = Services.of(context);
    final code = services.leaderCode;
    final previous = _resumable;
    if (previous != null) {
      _resumable = null;
      await previous.dispose();
    }
    if (code == null) {
      if (mounted) setState(() {});
      return;
    }
    try {
      final session = await HostSession.resume(
          backend: services.backend, code: code, random: services.random, dictionary: services.dictionary);
      if (session == null) {
        services.leaderCode = null;
      } else if (mounted) {
        setState(() => _resumable = session);
      } else {
        await session.dispose();
      }
    } catch (_) {
      // Sin conexión: se ofrecerá la próxima vez.
    }
  }

  void _resume() {
    final session = _resumable!;
    setState(() => _resumable = null);
    Navigator.push(context, MaterialPageRoute<void>(builder: (_) => LeaderRoot(session: session)));
  }

  void _join({required bool asPlayer}) => Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => JoinScreen(asPlayer: asPlayer, initialCode: AppServices.codeFromLink),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final link = AppServices.codeFromLink;
    final title = vw(context, 38, 7, 68);
    TextSpan letter(String l, Color c) =>
        TextSpan(text: l, style: txt(title, color: c, bold: true, spacing: 2, height: 1));
    return LetrasScreen(
      scroll: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_resumable != null) ...[
              OutlineButton(
                '▶ Retomar partida ${_resumable!.code}',
                onPressed: _resume,
                color: Palette.gold,
                borderColor: Palette.gold.withValues(alpha: .5),
                background: Palette.gold.withValues(alpha: .08),
              ),
              const SizedBox(height: 12),
            ] else if (link != null) ...[
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(color: const Color(0xFF1565C0), borderRadius: BorderRadius.circular(8)),
                child: Text('📩 Sesión $link · Elige tu rol para unirte', style: txt(12, bold: true)),
              ),
              const SizedBox(height: 12),
            ],
            Text.rich(TextSpan(children: [
              letter('L', Palette.gold),
              letter('E', Palette.gold),
              letter('T', Palette.gold),
              letter('R', Palette.titleRed),
              letter('A', Palette.titleBlue),
              letter('S', Palette.gold),
            ])),
            Text('EL JUEGO DE CARTAS', style: txt(10, color: Palette.white(.22), spacing: 4)),
            const SizedBox(height: 14),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Text.rich(
                TextSpan(
                  style: txt(11, color: Palette.white(.3), height: 1.8),
                  children: [
                    const TextSpan(text: 'Di palabras que '),
                    TextSpan(text: 'contengan', style: txt(11, color: Palette.blueText, height: 1.8)),
                    const TextSpan(text: ' la letra azul y '),
                    TextSpan(text: 'eviten', style: txt(11, color: Palette.redText, height: 1.8)),
                    const TextSpan(text: ' la roja.\nLas cartas de efecto modifican la regla del turno.'),
                  ],
                ),
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: 16),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 500),
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: ChoiceCard(
                        icon: '👑',
                        title: 'Líder',
                        description: 'Crea la sesión y controla el juego',
                        color: Palette.gold,
                        onTap: () => Navigator.push(
                            context, MaterialPageRoute<void>(builder: (_) => const LeaderNameScreen())),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ChoiceCard(
                        icon: '🎮',
                        title: 'Jugador',
                        description: 'Ve las cartas en tiempo real',
                        color: Palette.green,
                        onTap: () => _join(asPlayer: true),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ChoiceCard(
                        icon: '👁️',
                        title: 'Espectador',
                        description: 'Vista limpia para TV o monitor',
                        color: Palette.sky,
                        onTap: () => _join(asPlayer: false),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                OutlineButton('📖 Cómo jugar',
                    fontSize: 11,
                    onPressed: () => Navigator.push(
                        context, MaterialPageRoute<void>(builder: (_) => const RulesScreen()))),
                OutlineButton('💬 Comentarios',
                    fontSize: 11,
                    onPressed: () => Navigator.push(
                        context, MaterialPageRoute<void>(builder: (_) => const FeedbackScreen()))),
                if (AppServices.appLink.isNotEmpty)
                  OutlineButton('📤 Compartir',
                      fontSize: 11,
                      onPressed: () => AppServices.share(context, 'LETRAS ${AppServices.appLink}')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
