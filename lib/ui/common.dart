import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../game/game.dart';
import 'theme.dart';

/// Que la pantalla no se apague mientras hay una partida abierta (líder,
/// jugador o TV). Lleva la cuenta: la pantalla puede apagarse recién cuando
/// sueltan todas las que la pidieron (la TV va dentro de la del espectador).
abstract final class ScreenAwake {
  static int _holders = 0;

  static void hold() {
    if (_holders++ == 0) _set(true);
  }

  static void release() {
    if (_holders == 0) return;
    if (--_holders == 0) _set(false);
  }

  static Future<void> _set(bool on) async {
    try {
      await WakelockPlus.toggle(enable: on);
    } catch (_) {
      // Sin soporte (algunos navegadores, las pruebas): no es grave.
    }
  }
}

/// Fondo oscuro de todas las pantallas, con margen para el notch.
class LetrasScreen extends StatelessWidget {
  const LetrasScreen({super.key, required this.child, this.scroll = false});

  final Widget child;
  final bool scroll;

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Palette.bg,
        resizeToAvoidBottomInset: true,
        body: SafeArea(
          child: scroll
              ? LayoutBuilder(
                  builder: (context, c) => SingleChildScrollView(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(minHeight: c.maxHeight),
                      child: Center(child: child),
                    ),
                  ),
                )
              : child,
        ),
      );
}

/// Botón amarillo redondeado (ENTRAR, CONTINUAR, JUGAR).
class PrimaryButton extends StatelessWidget {
  const PrimaryButton(this.label, {super.key, required this.onPressed, this.small = false});

  final String label;
  final VoidCallback? onPressed;
  final bool small;

  @override
  Widget build(BuildContext context) => Opacity(
        opacity: onPressed == null ? 0.3 : 1,
        child: Material(
          color: Palette.gold,
          shape: const StadiumBorder(),
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: onPressed,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: small ? 22 : 28, vertical: small ? 9 : 12),
              child: Center(
                widthFactor: 1,
                child: Text(label,
                    style: txt(small ? 12 : 13, color: Palette.bg, bold: true, spacing: small ? 1 : 2)),
              ),
            ),
          ),
        ),
      );
}

/// Botón con borde tenue (Volver, Cancelar, Salir).
class OutlineButton extends StatelessWidget {
  const OutlineButton(
    this.label, {
    super.key,
    required this.onPressed,
    this.color,
    this.borderColor,
    this.background,
    this.fontSize = 12,
  });

  final String label;
  final VoidCallback? onPressed;
  final Color? color;
  final Color? borderColor;
  final Color? background;
  final double fontSize;

  @override
  Widget build(BuildContext context) => Material(
        color: background ?? Colors.transparent,
        shape: StadiumBorder(side: BorderSide(color: borderColor ?? Palette.white(.15))),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onPressed,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            child: Center(
              widthFactor: 1,
              child: Text(label,
                  textAlign: TextAlign.center,
                  style: txt(fontSize, color: color ?? Palette.white(.4), spacing: 1)),
            ),
          ),
        ),
      );
}

/// Enlace chico ("← Volver").
class SmallLink extends StatelessWidget {
  const SmallLink(this.label, {super.key, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => TextButton(
        onPressed: onPressed,
        child: Text(label, style: txt(11, color: Palette.white(.3))),
      );
}

/// Campo de texto del juego.
class LetrasField extends StatelessWidget {
  const LetrasField({
    super.key,
    required this.controller,
    this.hint,
    this.maxLength,
    this.fontSize = 14,
    this.center = false,
    this.code = false,
    this.onSubmitted,
    this.onChanged,
    this.autofocus = false,
    this.maxLines = 1,
    this.caps = false,
    this.enabled = true,
  });

  final TextEditingController controller;
  final String? hint;
  final int? maxLength;
  final double fontSize;
  final bool center;

  /// Campo de código: mayúsculas, espaciado y centrado.
  final bool code;
  final ValueChanged<String>? onSubmitted;
  final ValueChanged<String>? onChanged;
  final bool autofocus;
  final int maxLines;

  /// Teclado en mayúsculas (sin cambiar el texto, para no molestar al
  /// autocorrector).
  final bool caps;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: BorderSide(color: Palette.white(.14)),
    );
    return TextField(
      controller: controller,
      autofocus: autofocus,
      enabled: enabled,
      maxLines: maxLines,
      textAlign: center || code ? TextAlign.center : TextAlign.start,
      textCapitalization: code || caps ? TextCapitalization.characters : TextCapitalization.sentences,
      inputFormatters: [
        if (maxLength != null) LengthLimitingTextInputFormatter(maxLength),
        if (code) _UpperCase(),
      ],
      onSubmitted: onSubmitted,
      onChanged: onChanged,
      style: txt(code ? 24 : fontSize, bold: code, spacing: code ? 6 : 0),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: txt(code ? 24 : fontSize, color: Palette.white(.2), spacing: code ? 6 : 0),
        filled: true,
        fillColor: Palette.white(.06),
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        enabledBorder: border,
        border: border,
        focusedBorder: border.copyWith(borderSide: const BorderSide(color: Palette.gold)),
      ),
    );
  }
}

class _UpperCase extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) =>
      newValue.copyWith(text: newValue.text.toUpperCase());
}

/// Tarjeta de elección (Líder / Jugador / Espectador, Normal / Competencia).
class ChoiceCard extends StatelessWidget {
  const ChoiceCard({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
    required this.color,
    required this.onTap,
  });

  final String icon;
  final String title;
  final String description;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: color.withValues(alpha: .06),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(13),
          side: BorderSide(color: color.withValues(alpha: .4)),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(13),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(icon, style: TextStyle(fontSize: vw(context, 18, 3, 28))),
                const SizedBox(height: 4),
                Text(title, style: txt(vw(context, 10, 1.5, 13), color: color, bold: true)),
                const SizedBox(height: 2),
                Text(description,
                    textAlign: TextAlign.center,
                    style: txt(vw(context, 8, 1, 10), color: color.withValues(alpha: .55), height: 1.4)),
              ],
            ),
          ),
        ),
      );
}

/// Interruptor verde/gris del juego.
class LetrasToggle extends StatelessWidget {
  const LetrasToggle({super.key, required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onChanged == null ? null : () => onChanged!(!value),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          width: 34,
          height: 18,
          padding: const EdgeInsets.all(2),
          alignment: value ? Alignment.centerRight : Alignment.centerLeft,
          decoration: BoxDecoration(
            color: value ? Palette.okButton : Palette.white(.12),
            borderRadius: BorderRadius.circular(9),
          ),
          child: Container(
            width: 14,
            height: 14,
            decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
          ),
        ),
      );
}

/// Círculo amarillo con la inicial del jugador.
class Avatar extends StatelessWidget {
  const Avatar(this.name, {super.key, this.size = 26, this.color = Palette.gold});

  final String name;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        child: Text(
          name.isEmpty ? '?' : name.characters.first.toUpperCase(),
          style: txt(size * .42, color: Palette.bg, bold: true),
        ),
      );
}

/// Opción de un cuadro de diálogo.
String modeLabel(GameMode mode) => switch (mode) {
      GameMode.normal => 'Normal',
      GameMode.competition => 'Competencia',
      GameMode.writing => 'Escrito',
    };

class DialogOption {
  const DialogOption(this.label, {this.primary = false, required this.value});
  final String label;
  final bool primary;
  final String value;
}

/// Cuadro de diálogo con el estilo del juego (Revancha, Nueva partida…).
Future<String?> showLetrasDialog(
  BuildContext context, {
  required String title,
  String? subtitle,
  required List<DialogOption> options,
}) =>
    showDialog<String>(
      context: context,
      barrierColor: Palette.black(.75),
      builder: (context) => Dialog(
        backgroundColor: Palette.modal,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: Palette.white(.15)),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(title,
                    textAlign: TextAlign.center,
                    style: txt(17, color: Palette.gold, bold: true, spacing: 2)),
                if (subtitle != null) ...[
                  const SizedBox(height: 10),
                  Text(subtitle,
                      textAlign: TextAlign.center,
                      style: txt(11, color: Palette.white(.35), height: 1.6)),
                ],
                const SizedBox(height: 14),
                for (final o in options) ...[
                  o.primary
                      ? PrimaryButton(o.label, onPressed: () => Navigator.pop(context, o.value))
                      : OutlineButton(o.label, onPressed: () => Navigator.pop(context, o.value)),
                  const SizedBox(height: 9),
                ],
              ],
            ),
          ),
        ),
      ),
    );

void showMessage(BuildContext context, String message) {
  ScaffoldMessenger.maybeOf(context)
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

/// Orientación de la pantalla. El juego es horizontal, salvo el jugador del
/// modo Escrito, que escribe con el celular vertical.
abstract final class AppOrientation {
  static final portraitAllowed = ValueNotifier(false);

  static Future<void> usePortrait(bool portrait) async {
    portraitAllowed.value = portrait;
    await SystemChrome.setPreferredOrientations(portrait
        ? [DeviceOrientation.portraitUp]
        : [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
  }
}

/// Si el celular está vertical (y no se permite), tapa el juego con un aviso
/// para girarlo.
///
/// El juego queda debajo, siempre en el mismo lugar: si el aviso lo
/// reemplazara, se perdería toda la navegación (al girar de vuelta se vería el
/// inicio y no la partida). Pasa en la web, donde no se puede bloquear la
/// orientación, y en Android al volver a horizontal después del modo Escrito,
/// mientras el celular termina de girar.
class LandscapeGuard extends StatelessWidget {
  const LandscapeGuard({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
        valueListenable: AppOrientation.portraitAllowed,
        builder: (context, portraitAllowed, _) {
          final size = MediaQuery.sizeOf(context);
          final covered = !portraitAllowed && size.height > size.width && size.width < 600;
          return Stack(
            fit: StackFit.expand,
            children: [
              // Mientras está tapado, el juego no recibe toques ni anima.
              TickerMode(
                enabled: !covered,
                child: IgnorePointer(
                  ignoring: covered,
                  child: ExcludeSemantics(excluding: covered, child: child),
                ),
              ),
              if (covered) _guard(),
            ],
          );
        },
      );

  Widget _guard() {
    return ColoredBox(
      color: Palette.bg,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('📱', style: TextStyle(fontSize: 52)),
            const SizedBox(height: 18),
            Text('Gira tu celular', style: txt(20, color: Palette.gold, bold: true)),
            const SizedBox(height: 18),
            Text('LETRAS se juega en modo horizontal',
                textAlign: TextAlign.center, style: txt(14, color: Palette.white(.4), height: 1.7)),
          ],
        ),
      ),
    );
  }
}
