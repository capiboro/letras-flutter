import 'package:material_ui/material_ui.dart';

import '../../game/game.dart';
import '../../online/guest_session.dart';
import '../../online/host_session.dart';
import '../common.dart';
import '../services.dart';
import '../theme.dart';
import 'leader_screens.dart';

/// Resultados: podio, rondas, historial y revancha (solo el líder).
class EndScreen extends StatelessWidget {
  const EndScreen({super.key, this.host, this.guest}) : assert((host == null) != (guest == null));

  final HostSession? host;
  final GuestSession? guest;

  static const _medals = ['🥇', '🥈', '🥉'];

  GameState get _state => host?.state.value ?? guest!.state.value;

  String _shareText(GameState s) {
    final lines = [
      for (final (i, p) in s.ranking.indexed)
        '${i < 3 ? _medals[i] : '${i + 1}.'} ${p.name}: ${s.scoreOf(p.id)} pts',
    ];
    final link = AppServices.appLink;
    return '🎴 LETRAS — Resultados\n${lines.join('\n')}\n\nRondas: ${s.round}'
        '${link.isEmpty ? '' : '\n¡Juega en $link'}';
  }

  Future<void> _revenge(BuildContext context) async {
    final choice = await showLetrasDialog(
      context,
      title: '🏆 REVANCHA',
      subtitle: '¿Con qué reglas?',
      options: const [
        DialogOption('Mismas reglas', value: 'same', primary: true),
        DialogOption('Cambiar reglas', value: 'change'),
        DialogOption('Cancelar', value: 'cancel'),
      ],
    );
    if (choice == 'same') host!.rematch();
    if (choice == 'change') host!.backToSetup();
  }

  Future<void> _newGame(BuildContext context) async {
    final choice = await showLetrasDialog(
      context,
      title: '👥 NUEVA PARTIDA',
      options: const [
        DialogOption('Mismos jugadores', value: 'same', primary: true),
        DialogOption('Nuevos jugadores', value: 'new'),
        DialogOption('Cancelar', value: 'cancel'),
      ],
    );
    if (choice == 'same') host!.rematch();
    if (choice == 'new' && context.mounted) await closeSession(context, host!);
  }

  @override
  Widget build(BuildContext context) {
    final s = _state;
    final ranking = s.ranking;
    final recent = s.history.length > 6 ? s.history.sublist(s.history.length - 6) : s.history;
    return LetrasScreen(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (i, p) in ranking.indexed) ...[
                    if (i > 0) const SizedBox(width: 6),
                    Expanded(child: _podiumCard(context, s, p, i)),
                  ],
                ],
              ),
            ),
            Container(
              width: vw(context, 120, 17, 170),
              margin: const EdgeInsets.only(left: 12),
              padding: const EdgeInsets.only(left: 12),
              decoration: BoxDecoration(border: Border(left: BorderSide(color: Palette.white(.05)))),
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('${s.round}',
                        textAlign: TextAlign.center, style: txt(22, bold: true, color: Palette.white(.5))),
                    Text('RONDAS',
                        textAlign: TextAlign.center, style: txt(8, color: Palette.white(.25), spacing: 1)),
                    const SizedBox(height: 6),
                    for (final r in recent)
                      Text.rich(
                        TextSpan(children: [
                          TextSpan(text: '#${r.round} ', style: txt(9, color: Palette.white(.25))),
                          TextSpan(
                              text: s.playerById(r.winnerId)?.name ?? '?',
                              style: txt(9, color: Palette.gold, bold: true)),
                        ]),
                      ),
                    const SizedBox(height: 8),
                    OutlineButton('📤 Compartir',
                        fontSize: 10,
                        color: Palette.green,
                        borderColor: Palette.green.withValues(alpha: .25),
                        background: Palette.green.withValues(alpha: .08),
                        onPressed: () => AppServices.share(context, _shareText(s))),
                    const SizedBox(height: 7),
                    if (host != null) ...[
                      PrimaryButton('REVANCHA', small: true, onPressed: () => _revenge(context)),
                      const SizedBox(height: 7),
                      OutlineButton('Nueva partida', fontSize: 10, onPressed: () => _newGame(context)),
                      const SizedBox(height: 7),
                      OutlineButton('Salir', fontSize: 10, onPressed: () => closeSession(context, host!)),
                    ] else ...[
                      Text('El líder puede iniciar una revancha',
                          textAlign: TextAlign.center, style: txt(9, color: Palette.white(.25))),
                      const SizedBox(height: 7),
                      OutlineButton('Salir', fontSize: 10, onPressed: () => backToStart(context)),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _podiumCard(BuildContext context, GameState s, Player p, int i) {
    final winner = i == 0;
    final me = p.id == guest?.myId;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 8),
      decoration: BoxDecoration(
        color: winner ? Palette.gold.withValues(alpha: .07) : Palette.white(.03),
        border: Border.all(color: winner ? Palette.gold : (me ? Palette.gold.withValues(alpha: .3) : Palette.white(.06))),
        borderRadius: BorderRadius.circular(13),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(i < 3 ? _medals[i] : '#${i + 1}',
                style: txt(vw(context, 19, 3.5, 34), color: Palette.white(.5))),
            const SizedBox(height: 6),
            Avatar(p.name, size: vw(context, 36, 6, 54)),
            const SizedBox(height: 6),
            Text(p.name, style: txt(vw(context, 10, 1.6, 15), bold: true)),
            const SizedBox(height: 6),
            Text('${s.scoreOf(p.id)}', style: txt(vw(context, 19, 3.3, 30), bold: true, color: Palette.gold)),
            Text('puntos', style: txt(8, color: Palette.gold.withValues(alpha: .4))),
          ],
        ),
      ),
    );
  }
}
