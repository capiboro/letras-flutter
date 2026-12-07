import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../game/game.dart';

/// Colores del juego HTML (mismos valores del CSS).
abstract final class Palette {
  static const bg = Color(0xFF0F0F1A);
  static const panel = Color(0xFF111820);
  static const modal = Color(0xFF1A1A2E);
  static const gold = Color(0xFFF0D060);
  static const green = Color(0xFF76FF76);
  static const mint = Color(0xFF86EFAC);
  static const sky = Color(0xFF93C5FD);
  static const blueText = Color(0xFF6AB0FF);
  static const redText = Color(0xFFFF7070);
  static const danger = Color(0xFFF87171);
  static const revealBlue = Color(0xFF60A5FA);
  static const okButton = Color(0xFF16A34A);
  static const failButton = Color(0xFF7C3AED);
  static const titleRed = Color(0xFFE53935);
  static const titleBlue = Color(0xFF1565C0);

  /// Blanco con opacidad, como los `rgba(255,255,255,x)` del CSS.
  static Color white(double opacity) => Colors.white.withValues(alpha: opacity);
  static Color black(double opacity) => Colors.black.withValues(alpha: opacity);
}

/// Fuente de la interfaz (equivalente libre de Georgia).
const uiFont = 'Gelasio';

String cardFontFamily(CardFont f) => switch (f) {
      CardFont.georgia => 'Gelasio',
      CardFont.sans => 'Arimo',
      CardFont.mono => 'Cousine',
      CardFont.times => 'Tinos',
    };

String cardFontLabel(CardFont f) => switch (f) {
      CardFont.georgia => 'Georgia',
      CardFont.sans => 'Sin serifa',
      CardFont.mono => 'Mono',
      CardFont.times => 'Times NR',
    };

/// Texto con la fuente del juego.
TextStyle txt(
  double size, {
  Color color = Colors.white,
  bool bold = false,
  double spacing = 0,
  double? height,
  String family = uiFont,
  List<Shadow>? shadows,
}) =>
    TextStyle(
      fontFamily: family,
      fontSize: size,
      color: color,
      fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
      letterSpacing: spacing,
      height: height,
      shadows: shadows,
    );

/// Equivalente a `clamp(min, vw%, max)` del CSS.
double vw(BuildContext context, double min, double percent, double max) =>
    (MediaQuery.sizeOf(context).width * percent / 100).clamp(min, max);

double vh(BuildContext context, double min, double percent, double max) =>
    (MediaQuery.sizeOf(context).height * percent / 100).clamp(min, max);

/// Colores de cada efecto (fondo de fila, borde, texto y fondo de carta).
class EffectStyle {
  const EffectStyle({
    required this.bg,
    required this.border,
    required this.name,
    required this.card,
  });

  final Color bg;
  final Color border;
  final Color name;
  final Color card;

  static EffectStyle of(Effect e) => switch (e) {
        Effect.reverse => const EffectStyle(
            bg: Color(0xFF0F254A), border: Color(0x801565C0), name: Color(0xFF90CAF9), card: Color(0xFF1565C0)),
        Effect.bomb => const EffectStyle(
            bg: Color(0x667F1D1D), border: Color(0x80EF4444), name: Color(0xFFFCA5A5), card: Color(0xFF7F1D1D)),
        Effect.start => const EffectStyle(
            bg: Color(0x661E3A5F), border: Color(0x6660A5FA), name: Color(0xFF93C5FD), card: Color(0xFF1E3A5F)),
        Effect.end => const EffectStyle(
            bg: Color(0x663D1F00), border: Color(0x66F97316), name: Color(0xFFFDBA74), card: Color(0xFF3D1F00)),
        Effect.doubleWord => const EffectStyle(
            bg: Color(0x661A2E1A), border: Color(0x664ADE80), name: Color(0xFF86EFAC), card: Color(0xFF1A2E1A)),
        Effect.wild => const EffectStyle(
            bg: Color(0x662D1A00), border: Color(0x66FBBF24), name: Color(0xFFFCD34D), card: Color(0xFF2D1A00)),
        Effect.duel => const EffectStyle(
            bg: Color(0x661C2A1C), border: Color(0x6622C55E), name: Color(0xFF86EFAC), card: Color(0xFF1C2A1C)),
        Effect.theme => const EffectStyle(
            bg: Color(0x66785500), border: Color(0x66FDD43B), name: Color(0xFFFFD43B), card: Color(0xFF78551E)),
      };
}

ThemeData buildTheme() => ThemeData(
      brightness: Brightness.dark,
      scaffoldBackgroundColor: Palette.bg,
      fontFamily: uiFont,
      colorScheme: const ColorScheme.dark(primary: Palette.gold, surface: Palette.bg),
      textSelectionTheme: const TextSelectionThemeData(cursorColor: Palette.gold),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: Palette.modal,
        contentTextStyle: txt(13),
        behavior: SnackBarBehavior.floating,
      ),
    );

/// Alto de carta según el espacio disponible (misma lógica que calcCardH):
/// primero intenta una fila; si las cartas quedan chicas, usa dos.
double cardHeight({required double width, required double height, required int count}) {
  const pad = 24.0, gap = 12.0;
  final areaW = width - pad * 2, areaH = height - pad * 2;
  if (count <= 0 || areaW <= 0 || areaH <= 0) return 0;
  final single = math.min(areaH, (areaW - (count - 1) * gap) * 3 / (count * 2)) * 0.92;
  if (single >= areaH * 0.60) return single.floorToDouble();
  final cols = (count / 2).ceil();
  final two = math.min((areaH - gap) / 2, (areaW - (cols - 1) * gap) * 3 / (cols * 2)) * 0.90;
  return math.max(single, two).floorToDouble();
}
