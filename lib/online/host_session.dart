import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../game/game.dart';
import 'backend.dart';

/// Carga el diccionario del modo Escrito: devuelve la función que dice si una
/// palabra (normalizada) existe.
typedef DictionaryLoader = Future<bool Function(String word)> Function();

/// La partida vista desde el celular del líder.
///
/// El líder es el único que modifica el estado: aplica sus propias acciones y
/// también los pedidos de los demás (unirse, buzzer), y guarda el resultado
/// completo en el servidor. Los jugadores nunca escriben el estado.
class HostSession {
  HostSession._(this.backend, this.code, GameState initial, this._random, this._loadDictionary)
      : state = ValueNotifier(initial) {
    // En el modo Escrito el diccionario se empieza a cargar de inmediato,
    // para que esté listo al cerrar la primera ronda.
    if (initial.mode == GameMode.writing && _loadDictionary != null) {
      _dictionary.then((_) {}, onError: (Object _) {}); // el error se informa al usarlo
    }
  }

  final GameBackend backend;
  final String code;
  final Random _random;

  /// Estado actual. Las pantallas lo escuchan para redibujarse.
  final ValueNotifier<GameState> state;

  /// Último error al guardar (sin conexión, permiso denegado…), o `null`.
  final ValueNotifier<Object?> saveError = ValueNotifier(null);

  /// Pasa a `true` si alguien borró la partida (por ejemplo, el mismo líder
  /// desde otra pantalla, o la limpieza de [deleteAbandoned]).
  final ValueNotifier<bool> closed = ValueNotifier(false);

  /// Modo Escrito: respuestas recibidas (la pantalla muestra quiénes ya
  /// respondieron, no qué escribieron, hasta cerrar la ronda).
  final ValueNotifier<Map<String, WrittenAnswer>> answers = ValueNotifier(const {});

  final DictionaryLoader? _loadDictionary;
  Future<bool Function(String)>? _dictionaryFuture;
  Future<bool Function(String)> get _dictionary => _dictionaryFuture ??= _loadDictionary == null
      ? Future.error(StateError('Falta el diccionario del modo Escrito'))
      : _loadDictionary();
  bool _closing = false;

  StreamSubscription<GameRecord?>? _sub;
  StreamSubscription<Map<String, WrittenAnswer>>? _answersSub;
  Timer? _expiry;
  Future<void> _saving = Future.value();

  /// Crea una partida nueva con un código libre.
  static Future<HostSession> create({
    required GameBackend backend,
    required GameMode mode,
    required String leaderName,
    GameConfig? config,
    Random? random,
    DictionaryLoader? dictionary,
  }) async {
    final rnd = random ?? Random.secure();
    final initial = GameState.newSession(mode: mode, leaderName: leaderName, config: config);
    for (var attempt = 0; attempt < 20; attempt++) {
      final code = GameCodes.generate(rnd);
      if (await backend.createGame(code, initial)) {
        return HostSession._(backend, code, initial, rnd, dictionary).._listen();
      }
    }
    throw StateError('No se encontró un código libre');
  }

  /// ¿La partida existe y es de este celular? Solo lee: no deja nada
  /// escuchando (para ofrecer "Retomar" sin tener una sesión abierta).
  static Future<bool> isResumable(GameBackend backend, String code) async =>
      (await backend.fetch(code))?.leaderId == backend.userId;

  /// Retoma una partida propia (por ejemplo, si el líder recargó la página).
  /// Devuelve `null` si no existe o si el líder es otro.
  static Future<HostSession?> resume({
    required GameBackend backend,
    required String code,
    Random? random,
    DictionaryLoader? dictionary,
  }) async {
    final record = await backend.fetch(code);
    if (record == null || record.leaderId != backend.userId) return null;
    return HostSession._(backend, code, record.state, random ?? Random.secure(), dictionary)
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

  /// Modo Escrito: cerrar la ronda ya, sin esperar el reloj (por ejemplo, si
  /// alguien se fue y no va a responder).
  Future<void> closeWritingNow() => _closeWriting(force: true);

  /// Cierra la ronda del modo Escrito si respondieron todos o si [force].
  /// La revisión necesita el diccionario, que puede estar cargándose.
  Future<void> _closeWriting({bool force = false}) async {
    final s = state.value;
    if (s.phase != Phase.writing || _closing) return;
    if (!force && !s.everyoneAnswered(answers.value)) return;
    _closing = true;
    try {
      final bool Function(String) inDictionary;
      try {
        inDictionary = await _dictionary;
      } catch (e) {
        _dictionaryFuture = null; // se reintenta en el próximo cierre
        saveError.value = e;
        return;
      }
      final now = state.value;
      // Mientras cargaba, la ronda pudo cerrarse por otro lado.
      if (now.phase != Phase.writing || now.round != s.round) return;
      _apply((st) => st.closeWriting(answers: answers.value, inDictionary: inDictionary));
    } finally {
      _closing = false;
    }
  }

  /// Cierra la partida y la borra del servidor (los jugadores vuelven al inicio).
  ///
  /// No espera los guardados pendientes: el servidor recibe los cambios en
  /// orden, así que el borrado llega después de ellos igual. Sin conexión, el
  /// borrado queda en espera hasta que vuelva (ver [GameBackend.connected]).
  Future<void> close() async {
    await _stopListening();
    await backend.deleteGame(code);
  }

  /// Borra del servidor las partidas de [codes] que este celular creó y ya no
  /// va a retomar: el líder salió sin cerrarlas, se cortó la conexión al
  /// cerrar, o creó otra encima. Sin esto quedarían para siempre en Firebase,
  /// porque nadie más puede listarlas para borrarlas.
  ///
  /// Devuelve los códigos que ya no hay que revisar. Los que fallaron (por
  /// ejemplo, sin conexión) no van, y se reintentan la próxima vez.
  static Future<Set<String>> deleteAbandoned(GameBackend backend, Iterable<String> codes) async {
    final done = <String>{};
    for (final code in codes) {
      try {
        final record = await backend.fetch(code);
        // Si ahora es de otro líder, el código se reutilizó: no se toca.
        if (record == null || record.leaderId == backend.userId) {
          await backend.deleteGame(code);
        }
        done.add(code);
      } catch (_) {
        // Se reintenta la próxima vez.
      }
    }
    return done;
  }

  /// Deja de escuchar sin borrar la partida (se puede retomar con [resume]).
  Future<void> dispose() async {
    await _stopListening();
    await _saving;
  }

  Future<void> _stopListening() async {
    _expiry?.cancel();
    await _sub?.cancel();
    _sub = null;
    await _answersSub?.cancel();
    _answersSub = null;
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
      'difficulty': s.config.difficulty.name,
      if (s.mode == GameMode.writing) ...{
        'writeTime': s.config.writeTime,
        'scoring': s.config.scoring.name,
      } else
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
    if (state.value.mode == GameMode.writing) {
      _answersSub = backend.watchAnswers(code).listen((a) {
        answers.value = a;
        // Publica quiénes respondieron (sin las palabras) y cierra si están todos.
        _apply((s) => s.withAnswers(a));
        _closeWriting();
      });
    }
  }

  void _handleJoins(GameRecord record) {
    // Antes de empezar, quien entró desde su celular y retiró su pedido se fue
    // (ver [GuestSession.leave]). Después de empezar se queda, para no
    // descuadrar los turnos.
    if (state.value.phase == Phase.setup) {
      for (final p in state.value.players) {
        if (!p.id.startsWith(_localPrefix) && !record.joins.containsKey(p.id)) {
          _apply((s) => s.removePlayer(p.id));
        }
      }
    }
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

  /// Cuando el reloj llega a 0:
  /// - Competencia sin buzz: la ronda se anula.
  /// - Escrito: se cierra la ronda, con un margen para las respuestas que
  ///   vienen en camino.
  void _scheduleExpiry() {
    _expiry?.cancel();
    final s = state.value;
    final left = switch (s.phase) {
      Phase.buzzerOpen || Phase.writing => s.secondsLeft(backend.now()),
      _ => null,
    };
    if (left == null) return;
    if (s.phase == Phase.writing) {
      _expiry = Timer(Duration(milliseconds: (left * 1000).ceil() + GameState.answerGraceMs),
          () => _closeWriting(force: true));
      return;
    }
    _expiry = Timer(Duration(milliseconds: (left * 1000).ceil()),
        () => _apply((s) => s.expireTimer(backend.now())));
  }
}
