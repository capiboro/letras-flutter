import 'package:material_ui/material_ui.dart';

import '../../game/game.dart';
import '../cards.dart';
import '../common.dart';
import '../theme.dart';

/// "Cómo jugar", con pestañas Normal y Competencia.
class RulesScreen extends StatefulWidget {
  const RulesScreen({super.key});

  @override
  State<RulesScreen> createState() => _RulesScreenState();
}

class _RulesScreenState extends State<RulesScreen> {
  bool _competition = false;

  @override
  Widget build(BuildContext context) => LetrasScreen(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(children: [
                Expanded(child: Text('📖 CÓMO JUGAR', style: txt(16, color: Palette.gold, bold: true, spacing: 2))),
                OutlineButton('← Volver', fontSize: 11, onPressed: () => Navigator.pop(context)),
              ]),
              const SizedBox(height: 16),
              Row(children: [
                Expanded(child: _tab('🎯 Modo Normal', !_competition, Palette.gold, false)),
                const SizedBox(width: 6),
                Expanded(child: _tab('⚡ Competencia', _competition, Palette.green, true)),
              ]),
              const SizedBox(height: 16),
              ...(_competition ? _competitionRules() : _normalRules()),
            ],
          ),
        ),
      );

  Widget _tab(String label, bool selected, Color color, bool competition) => Material(
        color: selected ? color.withValues(alpha: .08) : Palette.white(.03),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(color: selected ? color : Palette.white(.1)),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () => setState(() => _competition = competition),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 9),
            child: Text(label,
                textAlign: TextAlign.center,
                style: txt(11, bold: true, spacing: 1, color: selected ? color : Palette.white(.3))),
          ),
        ),
      );

  Widget _title(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(t, style: txt(10, color: Palette.gold, bold: true, spacing: 2)),
      );

  TextStyle get _body => txt(11, color: Palette.white(.4), height: 1.7);

  Widget _section(String title, Widget body) => Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [_title(title), body]),
      );

  List<Widget> _normalRules() => [
        _section(
          'REGLAS BÁSICAS',
          Text.rich(TextSpan(style: _body, children: [
            const TextSpan(text: 'Cada jugador en orden debe decir una palabra que '),
            TextSpan(text: 'contenga la letra azul', style: _body.copyWith(color: Palette.blueText)),
            const TextSpan(text: ' y '),
            TextSpan(text: 'no contenga la roja', style: _body.copyWith(color: Palette.redText)),
            const TextSpan(text: '.\nSi hay carta de '),
            TextSpan(text: 'Tema', style: _body.copyWith(color: const Color(0xFFFFD43B))),
            const TextSpan(text: ', la palabra también debe pertenecer a ese tema. El líder evalúa con ✓ o ☠.'),
          ])),
        ),
        _section(
          'CARTAS POR TURNO',
          Text(
              'Siempre 1 azul + 1 roja. Según la dificultad, pueden sumarse efectos: '
              'Fácil, ninguno; Normal, hasta 1; Difícil, hasta 2; Extremo, hasta 3.',
              style: _body),
        ),
        _section(
          'EJEMPLOS',
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: _example(
                'SIN EFECTOS',
                Palette.white(.4),
                Palette.white(.1),
                const [LetterCard(LetterColor.blue, 'T'), LetterCard(LetterColor.red, 'M')],
                'Contener T, evitar M',
                '✓ PATO · GATO',
                '✗ MAPA',
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _example(
                'CON TEMA',
                const Color(0xFFFFD43B),
                const Color(0x4DFDD43B),
                [const LetterCard(LetterColor.blue, 'A'), EffectCard(Effect.theme, theme: GameTheme.fromId('paises'))],
                'País con A',
                '✓ CANADÁ',
                '✗ CHILE',
              ),
            ),
          ]),
        ),
        _section(
          'EFECTOS',
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final e in Effect.values) _effectChip(e),
          ]),
        ),
        _section(
          'PUNTUACIÓN',
          Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Base: 1 punto. Los efectos activos suman sus puntos. Error: -1 punto.', style: _body),
            const SizedBox(height: 8),
            Wrap(spacing: 5, runSpacing: 5, children: [
              _pointsChip('📝 Sin efecto', 1, Palette.white(.5), Palette.white(.15), Palette.white(.03)),
              for (final e in Effect.values)
                _pointsChip('${e.icon} ${e.label}', e.defaultPoints, EffectStyle.of(e).name,
                    EffectStyle.of(e).border, EffectStyle.of(e).bg),
            ]),
          ]),
        ),
      ];

  List<Widget> _competitionRules() => [
        _section(
          'CÓMO FUNCIONA',
          Text(
            'Todos compiten a la vez. Cada jugador necesita su celular.\n\n'
            '1. El líder revela las cartas\n'
            '2. Todos ven el botón ⚡ en su pantalla\n'
            '3. El primero en presionar gana el turno\n'
            '4. El líder evalúa con ✓ o ☠\n'
            '5. Si nadie presiona antes de que se acabe el tiempo, la ronda se anula',
            style: _body,
          ),
        ),
        _section(
          'CARTAS Y REGLAS',
          Text(
              'Las mismas reglas de letras y efectos que el Modo Normal. El efecto Duelo no aparece '
              'en este modo (todo turno ya es un duelo).',
              style: _body),
        ),
        _section(
          'PUNTUACIÓN',
          Text(
              'El jugador que presionó y respondió bien suma los puntos. Error: -1 punto. '
              'Tiempo agotado sin buzzer: nadie pierde puntos.',
              style: _body),
        ),
      ];

  Widget _example(String label, Color color, Color border, List<GameCard> cards, String hint, String ok,
          String no) =>
      Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: color.withValues(alpha: .05),
          border: Border.all(color: border),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(children: [
          for (final c in cards) ...[
            PlayingCard(card: c, height: 66, font: CardFont.georgia),
            const SizedBox(width: 4),
          ],
          const SizedBox(width: 6),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: txt(9, bold: true, spacing: 1, color: color)),
              const SizedBox(height: 4),
              Text(hint, style: txt(9, color: Palette.white(.35))),
              Text(ok, style: txt(11, color: Palette.green)),
              Text(no, style: txt(11, color: Palette.danger)),
            ]),
          ),
        ]),
      );

  Widget _effectChip(Effect e) {
    final s = EffectStyle.of(e);
    return Container(
      width: 200,
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 6),
      decoration: BoxDecoration(color: s.bg, border: Border.all(color: s.border), borderRadius: BorderRadius.circular(7)),
      child: Row(children: [
        Container(
          width: 26,
          height: 26,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: s.card, borderRadius: BorderRadius.circular(5)),
          child: Text(e.icon, style: const TextStyle(fontSize: 12, color: Colors.white)),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(e.label, style: txt(10, bold: true, color: s.name)),
            Text(e.description, style: txt(9, color: Palette.white(.4), height: 1.3)),
          ]),
        ),
      ]),
    );
  }

  Widget _pointsChip(String name, int pts, Color color, Color border, Color bg) => Container(
        width: 112,
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
        decoration: BoxDecoration(color: bg, border: Border.all(color: border), borderRadius: BorderRadius.circular(7)),
        child: Column(children: [
          Text(name, textAlign: TextAlign.center, style: txt(9, bold: true, color: color)),
          Text('+${pts}pt', style: txt(12, bold: true, color: Palette.gold)),
        ]),
      );
}
