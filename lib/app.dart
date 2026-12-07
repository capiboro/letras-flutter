import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'online/firebase_backend.dart';
import 'online/firebase_options.dart';
import 'ui/common.dart';
import 'ui/screens/start_screen.dart';
import 'ui/services.dart';
import 'ui/theme.dart';

/// Con `--dart-define=EMULATOR=127.0.0.1` usa los emuladores locales de
/// Firebase en vez del proyecto real.
const _emulatorHost = String.fromEnvironment('EMULATOR');

class LetrasApp extends StatefulWidget {
  const LetrasApp({super.key, this.services});

  /// Para pruebas: servicios ya armados (sin Firebase).
  final AppServices? services;

  @override
  State<LetrasApp> createState() => _LetrasAppState();
}

class _LetrasAppState extends State<LetrasApp> {
  AppServices? _services;
  String? _error;

  /// Detalle técnico del error, en letra chica (sirve para diagnosticar).
  String _detail = '';

  @override
  void initState() {
    super.initState();
    _services = widget.services;
    if (_services == null) _connect();
  }

  Future<void> _connect() async {
    setState(() {
      _error = null;
      _detail = '';
    });
    try {
      final prefs = await SharedPreferences.getInstance();
      final backend = _emulatorHost.isEmpty
          ? await FirebaseBackend.connect()
          : await FirebaseBackend.connect(
              emulatorHost: _emulatorHost, options: DefaultFirebaseOptions.emulator);
      setState(() => _services = AppServices(backend: backend, prefs: prefs));
    } on FirebaseAuthException catch (e) {
      debugPrint('Inicio de sesión: $e');
      setState(() {
        _error = e.code.contains('not-allowed') || e.code.contains('restricted')
            ? 'El inicio de sesión anónimo no está activado en Firebase.'
            : 'No se pudo conectar. Revisa tu conexión a internet.';
        _detail = '${e.code}: ${e.message ?? ''}';
      });
    } catch (e) {
      debugPrint('Conexión: $e');
      setState(() {
        _error = 'No se pudo conectar. Revisa tu conexión a internet.';
        _detail = '$e';
      });
    }
  }

  Widget _wrap(Widget home) => MaterialApp(
        title: 'LETRAS',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        navigatorObservers: [routeObserver],
        builder: (context, child) => LandscapeGuard(child: child!),
        home: home,
      );

  @override
  Widget build(BuildContext context) {
    final services = _services;
    if (services != null) {
      return Services(services: services, child: _wrap(const StartScreen()));
    }
    return _wrap(LetrasScreen(
      child: Center(
        child: _error == null
            ? const CircularProgressIndicator(color: Palette.gold)
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(_error!, textAlign: TextAlign.center, style: txt(14, color: Palette.danger)),
                  if (_detail.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 520),
                      child: Text(_detail,
                          textAlign: TextAlign.center,
                          maxLines: 4,
                          overflow: TextOverflow.ellipsis,
                          style: txt(9, color: Palette.white(.35))),
                    ),
                  ],
                  const SizedBox(height: 16),
                  PrimaryButton('REINTENTAR', small: true, onPressed: _connect),
                ],
              ),
      ),
    ));
  }
}
