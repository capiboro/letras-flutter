import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show ValueListenable, ValueNotifier;

import 'package:letras/game/game.dart';
import 'package:letras/online/backend.dart';

import '../game/helpers.dart' show t0;

/// Servidor simulado, compartido por varios "celulares" ([client]).
/// Aplica las mismas restricciones que las reglas de Firebase y entrega los
/// cambios de forma asíncrona, como la red.
class MemoryServer {
  int Function() now = () => t0;

  /// El servidor rechaza las escrituras (como un permiso denegado).
  bool failWrites = false;

  /// Conexión de todos los celulares simulados. Como en Firebase, sin
  /// conexión las escrituras no fallan: esperan, y se aplican en orden al
  /// volver la conexión.
  final connected = ValueNotifier(true);
  Completer<void> _reconnected = Completer<void>()..complete();

  set online(bool value) {
    if (value == connected.value) return;
    connected.value = value;
    if (value) {
      _reconnected.complete();
    } else {
      _reconnected = Completer<void>();
    }
  }

  /// Sin conexión, lo que espera una escritura antes de aplicarse.
  Future<void> get _reconnection => _reconnected.future;

  final _games = <String, Map<String, dynamic>>{};
  final feedback = <Map<String, Object>>[];
  final analytics = <Map<String, dynamic>>[];
  final _watchers = <String, Set<StreamController<GameRecord?>>>{};

  /// answers/{código}: fuera de la partida, como en Firebase.
  final _answers = <String, Map<String, dynamic>>{};
  final _answerWatchers = <String, Set<StreamController<Map<String, WrittenAnswer>>>>{};

  Map<String, WrittenAnswer> answersOf(String code) =>
      parseAnswers(jsonDecode(jsonEncode(_answers[code] ?? const {})));

  void _answersChanged(String code) {
    final snapshot = answersOf(code);
    for (final c in [...?_answerWatchers[code]]) {
      scheduleMicrotask(() {
        if (!c.isClosed) c.add(snapshot);
      });
    }
  }

  MemoryBackend client(String uid) => MemoryBackend(this, uid);

  Map<String, dynamic>? raw(String code) => _games[code];

  Iterable<String> get codes => _games.keys;

  GameRecord? record(String code) {
    final g = _games[code];
    // Pasa por JSON, igual que al guardar en Firebase.
    return g == null ? null : GameRecord.fromJson(jsonDecode(jsonEncode(g)) as Map);
  }

  void _changed(String code) {
    final snapshot = record(code);
    for (final c in [...?_watchers[code]]) {
      scheduleMicrotask(() {
        if (!c.isClosed) c.add(snapshot);
      });
    }
  }

  /// Simula que la partida se borró pero sus respuestas quedaron.
  void dropGameKeepingAnswers(String code) {
    _games.remove(code);
    _changed(code);
  }

  /// Simula respuestas guardadas (sin pasar por las reglas).
  void seedAnswer(String code, String uid, Map<String, dynamic> answer) =>
      (_answers[code] ??= {})[uid] = answer;

  bool hasAnswers(String code) => _answers.containsKey(code);

  Never _denied() => throw StateError('permission_denied');

  void _checkWritable() {
    if (failWrites) throw StateError('sin conexión');
  }
}

class MemoryBackend implements GameBackend {
  MemoryBackend(this.server, this.userId);

  final MemoryServer server;

  @override
  final String userId;

  @override
  int now() => server.now();

  @override
  ValueListenable<bool> get connected => server.connected;

  Map<String, dynamic> _game(String code) => server._games[code] ?? server._denied();

  @override
  Future<bool> createGame(String code, GameState state) async {
    // Con conexión no se espera nada: la escritura se aplica de inmediato.
    if (!server.connected.value) await server._reconnection;
    server._checkWritable();
    if (server._games.containsKey(code)) return false;
    server._games[code] = {'leader': userId, 'createdAt': now(), 'state': state.toJson()};
    server._changed(code);
    return true;
  }

  @override
  Future<void> saveState(String code, GameState state) async {
    // Con conexión no se espera nada: la escritura se aplica de inmediato.
    if (!server.connected.value) await server._reconnection;
    server._checkWritable();
    final g = _game(code);
    if (g['leader'] != userId) server._denied();
    g['state'] = state.toJson();
    server._changed(code);
  }

  @override
  Future<GameRecord?> fetch(String code) async => server.record(code);

  @override
  Stream<GameRecord?> watch(String code) {
    late final StreamController<GameRecord?> c;
    c = StreamController<GameRecord?>(
      onListen: () {
        server._watchers.putIfAbsent(code, () => {}).add(c);
        final first = server.record(code);
        scheduleMicrotask(() {
          if (!c.isClosed) c.add(first);
        });
      },
      onCancel: () {
        server._watchers[code]?.remove(c);
        c.close();
      },
    );
    return c.stream;
  }

  @override
  Future<void> requestJoin(String code, String name) async {
    // Con conexión no se espera nada: la escritura se aplica de inmediato.
    if (!server.connected.value) await server._reconnection;
    server._checkWritable();
    final g = _game(code);
    if ((g['state'] as Map)['phase'] == 'ended') server._denied();
    (g['joins'] ??= <String, dynamic>{})[userId] = {'name': name};
    server._changed(code);
  }

  @override
  Future<void> withdrawJoin(String code) async {
    if (!server.connected.value) await server._reconnection;
    server._checkWritable();
    final g = server._games[code];
    if (g == null) return; // borrar algo que no existe no hace nada
    if ((g['state'] as Map)['phase'] == 'ended') server._denied();
    if ((g['joins'] as Map?)?.remove(userId) != null) server._changed(code);
  }

  @override
  Future<void> rejectJoin(String code, String uid, String reason) async {
    // Con conexión no se espera nada: la escritura se aplica de inmediato.
    if (!server.connected.value) await server._reconnection;
    server._checkWritable();
    final g = _game(code);
    if (g['leader'] != userId) server._denied();
    ((g['joins'] as Map)[uid] as Map)['error'] = reason;
    server._changed(code);
  }

  @override
  Future<bool> buzz(String code, int round) async {
    // Con conexión no se espera nada: la escritura se aplica de inmediato.
    if (!server.connected.value) await server._reconnection;
    server._checkWritable();
    final g = _game(code);
    final state = g['state'] as Map;
    final current = g['buzz'] as Map?;
    final ok = state['phase'] == 'buzzerOpen' &&
        state['round'] == round &&
        (state['scores'] as Map).containsKey(userId) &&
        (current == null || current['round'] != round);
    if (!ok) return false;
    g['buzz'] = {'uid': userId, 'round': round};
    server._changed(code);
    return true;
  }

  @override
  Stream<Map<String, WrittenAnswer>> watchAnswers(String code) {
    if (server._games[code]?['leader'] != userId) server._denied();
    late final StreamController<Map<String, WrittenAnswer>> c;
    c = StreamController(
      onListen: () {
        server._answerWatchers.putIfAbsent(code, () => {}).add(c);
        scheduleMicrotask(() {
          if (!c.isClosed) c.add(server.answersOf(code));
        });
      },
      onCancel: () => server._answerWatchers[code]?.remove(c),
    );
    return c.stream;
  }

  @override
  Future<bool> submitAnswer(String code, int round, String text) async {
    // Con conexión no se espera nada: la escritura se aplica de inmediato.
    if (!server.connected.value) await server._reconnection;
    server._checkWritable();
    final g = _game(code);
    final state = g['state'] as Map;
    final answers = server._answers.putIfAbsent(code, () => <String, dynamic>{});
    final current = answers[userId] as Map?;
    final ok = state['phase'] == 'writing' &&
        state['round'] == round &&
        (state['scores'] as Map).containsKey(userId) &&
        text.isNotEmpty &&
        text.length <= GameBackend.maxAnswerLength &&
        (current == null || current['round'] != round);
    if (!ok) return false;
    answers[userId] = {'round': round, 'text': text, 'at': now()};
    server._answersChanged(code);
    return true;
  }

  @override
  Future<void> sendFeedback({required String name, required String text}) async {
    // Con conexión no se espera nada: la escritura se aplica de inmediato.
    if (!server.connected.value) await server._reconnection;
    server._checkWritable();
    server.feedback.add(feedbackRecord(name: name, text: text));
  }

  @override
  Future<void> saveAnalytics(Map<String, Object?> summary) async {
    // Con conexión no se espera nada: la escritura se aplica de inmediato.
    if (!server.connected.value) await server._reconnection;
    server._checkWritable();
    server.analytics.add(jsonDecode(jsonEncode(summary)) as Map<String, dynamic>);
  }

  @override
  Future<void> deleteGame(String code) async {
    // Con conexión no se espera nada: la escritura se aplica de inmediato.
    if (!server.connected.value) await server._reconnection;
    server._checkWritable();
    if (!server._games.containsKey(code)) {
      // Como en Firebase: si la partida ya no existe, cualquiera borra sus respuestas.
      server._answers.remove(code);
      return;
    }
    if (_game(code)['leader'] != userId) server._denied();
    server._games.remove(code);
    server._answers.remove(code);
    server._changed(code);
  }
}
