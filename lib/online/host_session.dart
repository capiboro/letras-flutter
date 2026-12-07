import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../game/game.dart';
import 'backend.dart';

/// La partida vista desde el celular del líder.
///
/// El líder es el único que modifica el estado: aplica sus propias acciones y
/// también los pedidos de los demás (unirse, buzzer), y guarda el resultado
/// completo en el servidor. Los jugadores nunca escriben el estado.
class HostSession {
  HostSession._(this.backend, this.code, GameState initial, this._random)
      : state = ValueNotifier(initial);

  final GameBackend backend;
  final String code;
  final Random _random;

  /// Estado actual. Las pantallas lo escuchan para redibujarse.
  final ValueNotifier<GameState> state;

  /// Último error al guardar (sin conexión, permiso denegado…), o `null`.
  final ValueNotifier<Object?> saveError = ValueNotifier(null);

  /// Pasa a `true` si alguien borró la partida (por ejemplo, la limpieza de
  /// partidas de más de 2 horas).
  final ValueNotifier<bool> closed = ValueNotifier(false);

  StreamSubscription<GameRecord?>? _sub;
  Timer? _expiry;
  Future<void> _saving = Future.value();

  /// Crea una partida nueva con un código libre.
  static Future<HostSession> create({
    required GameBackend backend,
    required GameMode mode,
    required String leaderName,
    GameConfig? config,
    Random? random,
  }) async {
    final rnd = random ?? Random.secure();
    final initial = GameState.newSession(mode: mode, leaderName: leaderName, config: config);
    for (var attempt = 0; attempt < 20; attempt++) {
      final code = GameCodes.generate(rnd);
      if (await backend.createGame(code, initial)) {
        return HostSession._(backend, code, initial, rnd).._listen();
      }
    }
    throw StateError('No se encontró un código libre');
  }

  /// Retoma una partida propia (por ejemplo, si el líder recargó la página).
  /// Devuelve `null` si no existe o si el líder es otro.
  static Future<HostSession?> resume({
    required GameBackend backend,
    required String code,
    Random? random,
  }) async {
    final record = await backend.fetch(code);
    if (record == null || record.leaderId != backend.userId) return null;
    return HostSession._(backend, code, record.state, random ?? Random.secure())
      .._listen()
      .._scheduleExpiry();
  }

  // ── Acciones del líder ──
  // Todas lanzan GameRuleException si las reglas no lo permiten.

  /// Modo Normal: el líder escribe los nombres en su celular.
  void addLocalPlayer(String name) => _apply((s) => s.addPlayer(id: _newLocalId(), name: name));

  /// Id al azar de 10 caracteres. Se arma caracter por caracter porque en la
  /// web los números enteros grandes no se comportan igual (`1 << 32` da 0).
  String _newLocalId() {
    const chars = 'abcdefghijklmnopqrstuvwxyz0123456789';
    return _localPrefix + List.generate(10, (_) => chars[_random.nextInt(chars.length)]).join();
  }

  void removePlayer(String id) {
    _apply((s) => s.removePlayer(id));
    // Si entró desde su celular, se marca su pedido para que no vuelva a entrar
    // solo con el siguiente cambio.
    if (!id.startsWith(_localPrefix)) backend.rejectJoin(code, id, 'removed');
  }

  static const _localPrefix = 'local-';
  void updateConfig(GameConfig config) => _apply((s) => s.withConfig(config));
  void start() {
    _apply((s) => s.start(_random));
    _startedAt = DateTime.now();
  }
  void draw() => _apply((s) => s.draw(_random));
  void reveal() => _apply((s) => s.reveal(backend.now()));
  void judge({required bool correct}) =>
      _apply((s) => s.judge(correct: correct, now: backend.now()));
  void pickDuelWinner(String playerId) => _apply((s) => s.pickDuelWinner(playerId));
  void skipDuel() => _apply((s) => s.skipDuel());
  void adjustScore(String playerId, int delta) => _apply((s) => s.adjustScore(playerId, delta));
  void finish() {
    final wasPlaying = state.value.isPlaying;
    _apply((s) => s.finish());
    if (wasPlaying) _saveAnalytics();
  }

  void rematch() {
    _apply((s) => s.rematch(_random));
    _startedAt = DateTime.now();
  }
  void backToSetup() => _apply((s) => s.backToSetup());

  /// Cierra la partida y la borra del servidor (los jugadores vuelven al inicio).
  Future<void> close() async {
    await dispose();
    await backend.deleteGame(code);
  }

  /// Deja de escuchar sin borrar la partida (se puede retomar con [resume]).
  Future<void> dispose() async {
    _expiry?.cancel();
    await _sub?.cancel();
    _sub = null;
    await _saving;
  }

  /// Espera a que terminen de guardarse los cambios pendientes.
  Future<void> flush() => _saving;

  // ── Internos ──

  DateTime? _startedAt;

  /// Mismo resumen que guardaba el juego HTML. Los puntajes van como lista y
  /// no como mapa por nombre, porque un nombre puede tener caracteres que
  /// Firebase no acepta como clave.
  void _saveAnalytics() {
    final s = state.value;
    final ranking = s.ranking;
    final started = _startedAt;
    backend.saveAnalytics({
      'date': DateTime.now().toUtc().toIso8601String(),
      'mode': s.mode.key,
      'leader': s.leaderName,
      'players': s.players.length,
      'rounds': s.round,
      'durationMin': started == null ? null : DateTime.now().difference(started).inMinutes,
      'winner': ranking.isEmpty ? null : ranking.first.name,
      'scores': [for (final p in ranking) {'name': p.name, 'score': s.scoreOf(p.id)}],
      'activeEffects': [for (final e in s.config.activeEffects(s.mode)) e.key],
      'timeMax': s.config.timeMax,
      'device': kIsWeb ? 'web' : defaultTargetPlatform.name,
      'app': 'flutter',
    }).catchError((Object _) {}); // las estadísticas no deben molestar al jugar
  }

  void _apply(GameState Function(GameState) action) {
    final next = action(state.value);
    if (identical(next, state.value)) return;
    state.value = next;
    _scheduleExpiry();
    // Se guardan en orden: si llegan dos acciones seguidas, la segunda no
    // puede quedar pisada por la primera.
    _saving = _saving.then((_) async {
      try {
        await backend.saveState(code, next);
        saveError.value = null;
      } catch (e) {
        saveError.value = e;
      }
    });
  }

  void _listen() {
    _sub = backend.watch(code).listen((record) {
      if (record == null) {
        closed.value = true;
        return;
      }
      _handleJoins(record);
      _handleBuzz(record);
    });
  }

  void _handleJoins(GameRecord record) {
    for (final MapEntry(key: uid, value: join) in record.joins.entries) {
      if (join.error != null || state.value.playerById(uid) != null) continue;
      try {
        _apply((s) => s.addPlayer(id: uid, name: join.name));
      } on GameRuleException catch (e) {
        backend.rejectJoin(code, uid, e.violation.name);
      }
    }
  }

  void _handleBuzz(GameRecord record) {
    final buzz = record.buzz;
    if (buzz != null && buzz.round == state.value.round) {
      _apply((s) => s.buzz(buzz.playerId));
    }
  }

  /// En Competencia, cuando el reloj llega a 0 sin buzz, la ronda se anula.
  void _scheduleExpiry() {
    _expiry?.cancel();
    final left = state.value.phase == Phase.buzzerOpen
        ? state.value.secondsLeft(backend.now())
        : null;
    if (left == null) return;
    _expiry = Timer(Duration(milliseconds: (left * 1000).ceil()),
        () => _apply((s) => s.expireTimer(backend.now())));
  }
}
