import 'package:material_ui/material_ui.dart';

import '../game/game.dart';
import 'theme.dart';

/// Una carta en la mesa. [height] manda: el ancho es 2/3 del alto y todos
/// los tamaños de letra son proporcionales, como en el juego HTML.
class PlayingCard extends StatelessWidget {
  const PlayingCard({super.key, required this.card, required this.height, required this.font});

  /// `null` = boca abajo.
  final GameCard? card;
  final double height;
  final CardFont font;

  double get width => height * 2 / 3;

  @override
  Widget build(BuildContext context) {
    final h = height;
    return Container(
      width: width,
      height: h,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(h * .07),
        border: Border.all(color: Colors.white, width: 3),
        boxShadow: const [
          BoxShadow(color: Color(0xB3000000), blurRadius: 32, offset: Offset(0, 8)),
          BoxShadow(color: Color(0x80000000), blurRadius: 8, offset: Offset(0, 2)),
        ],
      ),
      child: switch (card) {
        null => _back(),
        LetterCard c => _letter(c),
        EffectCard(effect: Effect.reverse) => _reverse(),
        EffectCard(effect: Effect.theme, :final theme) => _theme(theme),
        EffectCard c => _effect(c.effect),
      },
    );
  }

  static const _shine = RadialGradient(
    center: Alignment(-.3, -.3),
    radius: .9,
    colors: [Color(0x33FFFFFF), Color(0x00FFFFFF)],
  );

  Widget _layers(Gradient background, List<Widget> children) => Stack(
        fit: StackFit.expand,
        children: [
          DecoratedBox(decoration: BoxDecoration(gradient: background)),
          const DecoratedBox(decoration: BoxDecoration(gradient: _shine)),
          ...children,
        ],
      );

  Widget _letter(LetterCard c) {
    final blue = c.color == LetterColor.blue;
    final corner = txt(height * .085,
        bold: true,
        color: Palette.white(.95),
        family: cardFontFamily(font),
        shadows: const [Shadow(color: Color(0x80000000), blurRadius: 3, offset: Offset(0, 1))]);
    return _layers(
      LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: blue
            ? const [Color(0xFF1976D2), Color(0xFF42A5F5), Color(0xFF1565C0)]
            : const [Color(0xFFC62828), Color(0xFFEF5350), Color(0xFFB71C1C)],
        stops: const [0, .55, 1],
      ),
      [
        Positioned(top: height * .04, left: height * .055, child: Text(c.letter, style: corner)),
        Center(
          child: Text(
            c.letter,
            style: txt(height * .55,
                bold: true,
                height: 1,
                family: cardFontFamily(font),
                shadows: const [
                  Shadow(color: Color(0x66000000), blurRadius: 14, offset: Offset(2, 4)),
                  Shadow(color: Color(0x33FFFFFF), blurRadius: 40),
                ]),
          ),
        ),
        Positioned(
          bottom: height * .04,
          right: height * .055,
          child: RotatedBox(quarterTurns: 2, child: Text(c.letter, style: corner)),
        ),
      ],
    );
  }

  Widget _reverse() => Stack(
        fit: StackFit.expand,
        children: [
          Row(children: [
            Expanded(
              child: DecoratedBox(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0xFF1976D2), Color(0xFF1565C0)]),
                ),
              ),
            ),
            Expanded(
              child: DecoratedBox(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0xFFEF5350), Color(0xFFC62828)]),
                ),
              ),
            ),
          ]),
          Center(
            child: Text(Effect.reverse.icon,
                style: txt(height * .42, bold: true, height: 1, shadows: const [
                  Shadow(color: Color(0x80000000), blurRadius: 10, offset: Offset(2, 4)),
                ])),
          ),
        ],
      );

  Widget _effect(Effect e) {
    final style = EffectStyle.of(e);
    return _layers(
      LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [style.card.withValues(alpha: .87), style.card],
      ),
      [
        Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(e.icon, style: TextStyle(fontSize: height * .40, height: 1.1, color: Colors.white)),
            SizedBox(height: height * .03),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: width * .06),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(e.label.toUpperCase(),
                    style: txt(height * .075, bold: true, color: style.name, spacing: 2)),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _theme(GameTheme? theme) {
    final icon = theme?.icon ?? Effect.theme.icon;
    final corner = TextStyle(fontSize: width * .11, height: 1);
    return _layers(
      const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFFF59F00), Color(0xFFFFD43B), Color(0xFFE67700)],
        stops: [0, .55, 1],
      ),
      [
        Positioned(top: height * .04, left: height * .04, child: Text(icon, style: corner)),
        Center(
          child: SizedBox(
            width: width * .88,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(icon, style: TextStyle(fontSize: width * .32, height: 1.1)),
                SizedBox(height: width * .04),
                Text('TEMA', style: txt(width * .09, bold: true, spacing: 1, color: Palette.black(.5))),
                SizedBox(height: width * .04),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    (theme?.word ?? 'Tema').toUpperCase(),
                    style: txt(width * .155,
                        bold: true,
                        height: 1.1,
                        color: const Color(0xFF3D1A00),
                        shadows: const [Shadow(color: Color(0x4DFFFFFF), offset: Offset(0, 1))]),
                  ),
                ),
              ],
            ),
          ),
        ),
        Positioned(
          bottom: height * .04,
          right: height * .04,
          child: RotatedBox(quarterTurns: 2, child: Text(icon, style: corner)),
        ),
      ],
    );
  }

  Widget _back() => Stack(
        fit: StackFit.expand,
        children: [
          const CustomPaint(painter: _StripesPainter()),
          Center(
            child: Text('✦', style: TextStyle(fontSize: width * .45, color: Palette.white(.22), height: 1)),
          ),
        ],
      );
}

/// Dorso a rayas diagonales verdes.
class _StripesPainter extends CustomPainter {
  const _StripesPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFF1B3A1B));
    final paint = Paint()
      ..color = const Color(0xFF224022)
      ..strokeWidth = 8 / 1.4142;
    for (var x = -size.height; x < size.width + size.height; x += 16 / 1.4142 * 2) {
      canvas.drawLine(Offset(x, size.height), Offset(x + size.height, 0), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// La mesa verde (zona 3): mensaje, cartas boca abajo o cartas reveladas.
class CardTable extends StatelessWidget {
  const CardTable({
    super.key,
    required this.cards,
    required this.faceDownCount,
    required this.message,
    required this.font,
    this.overlay,
  });

  /// Cartas visibles; vacío si no hay.
  final List<GameCard> cards;

  /// Si es mayor que 0 y no hay [cards], se muestran dorsos.
  final int faceDownCount;
  final String message;
  final CardFont font;
  final Widget? overlay;

  @override
  Widget build(BuildContext context) {
    final count = cards.isNotEmpty ? cards.length : faceDownCount;
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: RadialGradient(
          radius: 1.1,
          colors: [Color(0xFF1A4A1A), Color(0xFF0D2E0D), Color(0xFF071A07)],
          stops: [0, .6, 1],
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(
            child: Container(
              margin: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Palette.white(.04)),
              ),
            ),
          ),
          if (count == 0)
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('✦', style: TextStyle(fontSize: vw(context, 28, 5, 44), color: Palette.white(.2))),
                  const SizedBox(height: 12),
                  Text(message.toUpperCase(),
                      textAlign: TextAlign.center,
                      style: txt(vw(context, 11, 1.6, 14), color: Palette.white(.18), spacing: 3)),
                ],
              ),
            )
          else
            LayoutBuilder(builder: (context, c) {
              final h = cardHeight(width: c.maxWidth, height: c.maxHeight, count: count);
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Wrap(
                    alignment: WrapAlignment.center,
                    runAlignment: WrapAlignment.center,
                    spacing: vw(context, 6, 1.2, 14),
                    runSpacing: vw(context, 6, 1.2, 14),
                    children: [
                      for (var i = 0; i < count; i++)
                        _FlipIn(
                          key: ValueKey('${cards.isEmpty ? 'back' : cards[i]}-$i-$count'),
                          child: PlayingCard(
                            card: cards.isEmpty ? null : cards[i],
                            height: h,
                            font: font,
                          ),
                        ),
                    ],
                  ),
                ),
              );
            }),
          ?overlay,
        ],
      ),
    );
  }
}

/// Animación de entrada de carta (rotateY 90° → 0°, como `.flip`).
class _FlipIn extends StatelessWidget {
  const _FlipIn({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
        builder: (context, t, child) => Opacity(
          opacity: t,
          child: Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..setEntry(3, 2, 0.001)
              ..rotateY((1 - t) * 1.5708)
              ..scaleByDouble(0.85 + .15 * t, 0.85 + .15 * t, 1, 1),
            child: child,
          ),
        ),
        child: child,
      );
}
