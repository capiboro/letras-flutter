import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/foundation.dart' show ValueNotifier;

import '../game/game.dart';
import 'backend.dart';
import 'firebase_options.dart';

/// [GameBackend] sobre Firebase Realtime Database.
///
/// Las partidas del juego nuevo van en `games/{código}`, separadas de
/// `sessions/` (juego HTML), para que ambos convivan durante la transición.
///
/// ```
/// games/{CODE}
///   leader:    uid del líder
///   createdAt: hora del servidor
///   state:     GameState.toJson()        ← solo lo escribe el líder
///   joins/{uid}: {name, error?}          ← el jugador pide entrar
///   buzz:      {uid, round}              ← el primero en presionar
///
/// answers/{CODE}/{uid}: {round, text, at} ← modo Escrito, una por ronda.
///   Fuera de la partida: solo las lee el líder (y cada uno la suya), así
///   nadie ve las palabras de los demás mientras se escribe.
/// ```
class FirebaseBackend implements GameBackend {
  FirebaseBackend._(this._db, this.userId);

  static const root = 'games';

  final FirebaseDatabase _db;
  int _offset = 0;
  StreamSubscription<DatabaseEvent>? _offsetSub;
  StreamSubscription<DatabaseEvent>? _connectedSub;

  @override
  final String userId;

  @override
  final ValueNotifier<bool> connected = ValueNotifier(true);

  /// Conecta e inicia sesión anónima (se conserva entre aperturas de la app).
  ///
  /// Para pruebas: [emulatorHost] usa los emuladores locales en vez del
  /// proyecto real, [options] apunta a un proyecto de prueba y [appName]
  /// permite simular varios celulares (cada uno con su usuario) en un proceso.
  static Future<FirebaseBackend> connect({
    String? emulatorHost,
    FirebaseOptions? options,
    String? appName,
  }) async {
    final opts = options ?? DefaultFirebaseOptions.currentPlatform;
    final existing = Firebase.apps.where((a) => a.name == (appName ?? defaultFirebaseAppName));
    final app = existing.isNotEmpty
        ? existing.first
        : await Firebase.initializeApp(name: appName, options: opts);
    final auth = FirebaseAuth.instanceFor(app: app);
    final db = FirebaseDatabase.instanceFor(app: app, databaseURL: opts.databaseURL);
    if (emulatorHost != null) {
      await auth.useAuthEmulator(emulatorHost, 9099);
      db.useDatabaseEmulator(emulatorHost, 9000);
    }
    final user = auth.currentUser ?? (await auth.signInAnonymously()).user!;
    final backend = FirebaseBackend._(db, user.uid);
    backend._offsetSub = db.ref('.info/serverTimeOffset').onValue.listen(
        (e) => backend._offset = (e.snapshot.value as num?)?.toInt() ?? 0);
    backend._connectedSub = db.ref('.info/connected').onValue.listen(
        (e) => backend.connected.value = e.snapshot.value == true);
    return backend;
  }

  DatabaseReference _game(String code) => _db.ref('$root/$code');

  @override
  int now() => DateTime.now().millisecondsSinceEpoch + _offset;

  @override
  Future<bool> createGame(String code, GameState state) async {
    try {
      // Las reglas rechazan la escritura si el código ya es de otro líder.
      await _game(code).set({
        'leader': userId,
        'createdAt': ServerValue.timestamp,
        'state': state.toJson(),
      });
      return true;
    } on FirebaseException catch (e) {
      if (_isPermissionDenied(e)) return false;
      rethrow;
    }
  }

  @override
  Future<void> saveState(String code, GameState state) =>
      _game(code).child('state').set(state.toJson());

  @override
  Future<GameRecord?> fetch(String code) async => _parse((await _game(code).get()).value);

  @override
  Stream<GameRecord?> watch(String code) =>
      _game(code).onValue.map((e) => _parse(e.snapshot.value));

  @override
  Future<void> requestJoin(String code, String name) =>
      _game(code).child('joins/$userId').set({'name': name});

  @override
  Future<void> withdrawJoin(String code) => _game(code).child('joins/$userId').remove();

  @override
  Future<void> rejectJoin(String code, String userId, String reason) =>
      _game(code).child('joins/$userId/error').set(reason);

  @override
  Future<bool> buzz(String code, int round) async {
    try {
      // Las reglas solo aceptan el primer buzz de cada ronda.
      await _game(code).child('buzz').set({'uid': userId, 'round': round});
      return true;
    } on FirebaseException catch (e) {
      if (_isPermissionDenied(e)) return false;
      rethrow;
    }
  }

  @override
  Future<bool> submitAnswer(String code, int round, String text) async {
    try {
      // Las reglas aceptan una por ronda, solo mientras se escribe, y exigen
      // la hora del servidor (así el orden de llegada no se puede falsear).
      await _db.ref('answers/$code/$userId').set({
        'round': round,
        'text': text,
        'at': ServerValue.timestamp,
      });
      return true;
    } on FirebaseException catch (e) {
      if (_isPermissionDenied(e)) return false;
      rethrow;
    }
  }

  @override
  Stream<Map<String, WrittenAnswer>> watchAnswers(String code) =>
      _db.ref('answers/$code').onValue.map((e) => parseAnswers(e.snapshot.value));

  @override
  Future<void> deleteGame(String code) async {
    await _db.ref('answers/$code').remove();
    try {
      await _game(code).remove();
    } on FirebaseException catch (e) {
      // Las reglas no dejan borrar una partida que ya no existe: entonces no
      // queda nada que borrar.
      if (!_isPermissionDenied(e) || (await _game(code).get()).exists) rethrow;
    }
  }

  @override
  Future<void> sendFeedback({required String name, required String text}) =>
      _db.ref('feedback').push().set(feedbackRecord(name: name, text: text));

  @override
  Future<void> saveAnalytics(Map<String, Object?> summary) =>
      _db.ref('analytics').push().set(summary);

  Future<void> dispose() async {
    await _offsetSub?.cancel();
    await _connectedSub?.cancel();
  }

  static GameRecord? _parse(Object? value) =>
      value is Map && value['state'] is Map ? GameRecord.fromJson(value) : null;

  static bool _isPermissionDenied(FirebaseException e) =>
      e.code.contains('permission-denied') || e.code.contains('permission_denied');
}
