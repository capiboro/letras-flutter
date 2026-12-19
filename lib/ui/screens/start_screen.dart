import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../online/host_session.dart';
import '../app_update.dart';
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
  /// Código de la partida que se puede retomar. La sesión se abre recién al
  /// tocar "Retomar": una sesión abierta aquí con datos viejos podía guardarse
  /// encima de la partida (por ejemplo, al llegar un pedido para unirse).
  String? _resumable;

  /// Sube en cada revisión; una revisión que termina tarde se descarta.
  int _check = 0;
  bool _resuming = false;
  bool _checked = false;
  AppUpdate? _update;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route is ModalRoute<void>) routeObserver.subscribe(this, route);
    if (!_checked) {
      _checked = true;
      _onShown();
      Services.of(context).updateCheck().then((u) {
        if (mounted && u != null) setState(() => _update = u);
      });
    }
  }

  @override
  void dispose() {
    routeObserver.unsubscribe(this);
    super.dispose();
  }

  /// Al volver al inicio (por ejemplo, el líder salió sin cerrar la partida).
  @override
  void didPopNext() => _onShown();

  /// Ofrece retomar la partida del líder y borra las que quedaron abandonadas.
  Future<void> _onShown() async {
    final services = Services.of(context);
    await _checkResume();
    await services.cleanUpHostedGames();
  }

  /// Si este celular era líder de una partida que sigue abierta, ofrece retomarla.
  Future<void> _checkResume() async {
    final services = Services.of(context);
    final check = ++_check;
    final code = services.leaderCode;
    if (code == null) {
      if (mounted) setState(() => _resumable = null);
      return;
    }
    try {
      final ok = await HostSession.isResumable(services.backend, code);
      if (check != _check || !mounted) return;
      if (!ok) services.leaderCode = null;
      setState(() => _resumable = ok ? code : null);
    } catch (_) {
      // Sin conexión: se ofrecerá la próxima vez.
    }
  }

  Future<void> _resume() async {
    final code = _resumable;
    if (code == null || _resuming) return;
    final services = Services.of(context);
    _resuming = true;
    try {
      final session = await HostSession.resume(
          backend: services.backend, code: code, random: services.random, dictionary: services.dictionary);
      if (!mounted) {
        await session?.dispose();
        return;
      }
      setState(() => _resumable = null);
      if (session == null) {
        if (services.leaderCode == code) services.leaderCode = null;
        showMessage(context, 'Esa partida ya no existe.');
        return;
      }
      await Navigator.push(context, MaterialPageRoute<void>(builder: (_) => LeaderRoot(session: session)));
    } catch (_) {
      if (mounted) showMessage(context, 'No se pudo conectar. Revisa tu conexión.');
    } finally {
      _resuming = false;
    }
  }

  /// Abre la descarga de la APK nueva; Android ofrece instalarla encima.
  Future<void> _installUpdate(AppUpdate u) async {
    final ok = await launchUrl(u.url, mode: LaunchMode.externalApplication).catchError((Object _) => false);
    if (!ok && mounted) showMessage(context, 'No se pudo abrir ${u.url}');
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
            if (_update case final u?) ...[
              Container(
                padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
                decoration: BoxDecoration(
                  color: Palette.green.withValues(alpha: .1),
                  border: Border.all(color: Palette.green.withValues(alpha: .4)),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Text('⬆ Hay una versión nueva de LETRAS', style: txt(12, bold: true, color: Palette.green)),
                  const SizedBox(width: 10),
                  PrimaryButton('ACTUALIZAR', small: true, onPressed: () => _installUpdate(u)),
                ]),
              ),
              const SizedBox(height: 12),
            ],
            if (_resumable != null) ...[
              OutlineButton(
                '▶ Retomar partida $_resumable',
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
            if (appBuild > 0) ...[
              const SizedBox(height: 10),
              Text('versión $appBuild', style: txt(9, color: Palette.white(.18))),
            ],
          ],
        ),
      ),
    );
  }
}
