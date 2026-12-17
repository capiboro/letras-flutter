import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../common.dart';
import '../services.dart';
import '../theme.dart';

class FeedbackScreen extends StatefulWidget {
  const FeedbackScreen({super.key});

  @override
  State<FeedbackScreen> createState() => _FeedbackScreenState();
}

class _FeedbackScreenState extends State<FeedbackScreen> {
  final _name = TextEditingController();
  final _text = TextEditingController();
  String _status = '';
  bool _ok = false;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _text.dispose();
    super.dispose();
  }

  /// Sin conexión, Firebase no da error: deja el envío en espera hasta que
  /// vuelva. Pasado este tiempo se avisa, en vez de quedar "enviando".
  static const sendWait = Duration(seconds: 10);

  Future<void> _send() async {
    final text = _text.text.trim();
    if (text.isEmpty || _busy) return;
    setState(() => _busy = true);
    final sending = Services.of(context).backend.sendFeedback(
          name: _name.text.trim().isEmpty ? 'Anónimo' : _name.text.trim(),
          text: text,
        );
    String status;
    var ok = false;
    try {
      await sending.timeout(sendWait);
      ok = true;
      status = '✓ ¡Gracias por tu comentario!';
    } on TimeoutException {
      // Queda en espera: se envía solo si vuelve la conexión con la app
      // abierta. No se borra el texto, por si hay que mandarlo de nuevo.
      status = 'Sin conexión: se enviará cuando vuelva.';
    } catch (_) {
      status = 'Error al enviar. Intenta de nuevo.';
    }
    if (!mounted) return;
    if (ok) {
      _name.clear();
      _text.clear();
    }
    setState(() {
      _ok = ok;
      _status = status;
      _busy = false;
    });
  }

  @override
  Widget build(BuildContext context) => LetrasScreen(
        scroll: true,
        child: SizedBox(
          width: 360,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('💬 COMENTARIOS',
                  textAlign: TextAlign.center, style: txt(14, color: Palette.gold, bold: true, spacing: 2)),
              const SizedBox(height: 6),
              Text('Tus sugerencias nos ayudan a mejorar el juego',
                  textAlign: TextAlign.center, style: txt(10, color: Palette.white(.3))),
              const SizedBox(height: 10),
              LetrasField(controller: _name, hint: 'Tu nombre (opcional)', maxLength: 20),
              const SizedBox(height: 10),
              LetrasField(
                controller: _text,
                hint: '¿Qué mejorarías? ¿Encontraste algún problema?',
                maxLength: 2000,
                maxLines: 4,
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 10),
              PrimaryButton('ENVIAR', onPressed: _text.text.trim().isEmpty || _busy ? null : _send),
              const SizedBox(height: 8),
              Text(_status,
                  textAlign: TextAlign.center, style: txt(11, color: _ok ? Palette.green : Palette.danger)),
              SmallLink('← Volver', onPressed: () => Navigator.pop(context)),
            ],
          ),
        ),
      );
}
