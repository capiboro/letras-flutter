import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform, kIsWeb;

/// Datos del proyecto Firebase `letras-juego`.
///
/// No son secretos: la configuración web ya está publicada en el juego HTML.
/// La protección la dan las reglas de seguridad (firebase/database.rules.json).
class DefaultFirebaseOptions {
  static const _projectNumber = '1024208844966';
  static const _apiKey = 'AIzaSyB1qo6n5hXiZL0GaIXv02zEa1T9Df4lpUg';
  static const _databaseURL = 'https://letras-juego-default-rtdb.firebaseio.com';

  static FirebaseOptions get currentPlatform {
    if (kIsWeb) return web;
    if (defaultTargetPlatform == TargetPlatform.android) return android;
    throw UnsupportedError('LETRAS solo funciona en Android y web');
  }

  static const web = FirebaseOptions(
    apiKey: _apiKey,
    appId: '1:$_projectNumber:web:7219c321e88e2c34911c67',
    messagingSenderId: _projectNumber,
    projectId: 'letras-juego',
    authDomain: 'letras-juego.firebaseapp.com',
    databaseURL: _databaseURL,
    storageBucket: 'letras-juego.firebasestorage.app',
  );

  /// Proyecto de prueba para los emuladores locales (`--dart-define=EMULATOR=127.0.0.1`).
  static const emulator = FirebaseOptions(
    apiKey: 'demo-key',
    appId: '1:1:web:1',
    messagingSenderId: '1',
    projectId: 'demo-letras',
    databaseURL: 'https://demo-letras-default-rtdb.firebaseio.com',
  );

  // App Android registrada en la consola con el paquete io.github.capiboro.letras.
  // Usa su propia clave (la de google-services.json): la clave web está
  // restringida a páginas web y Google la rechaza desde Android.
  static const android = FirebaseOptions(
    apiKey: 'AIzaSyD2scyVvTDyLF-JygY0LfiAlibbk3Yrs0s',
    appId: '1:$_projectNumber:android:14fe188b42d04ef2911c67',
    messagingSenderId: _projectNumber,
    projectId: 'letras-juego',
    databaseURL: _databaseURL,
    storageBucket: 'letras-juego.firebasestorage.app',
  );
}
