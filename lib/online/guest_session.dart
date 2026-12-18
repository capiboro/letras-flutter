import 'dart:async';

import 'package:flutter/foundation.dart';

import '../game/game.dart';
import 'backend.dart';

enum JoinFailure { invalidCode, notFound, alreadyEnded }

class JoinException implements Exception {
  JoinException(this.reason);
  final JoinFailure reason;

  @override
  String toString() => 'JoinException(${reason.name})';
}

enum JoinStatus {
  /// Espectador: solo mira.
  watching,

  /// Esperando que el celular del líder lo agregue.
  pending,
  joined,
  rejected,
}

/// La partida vista desde el celular de un jugador o espectador. Solo lee el
/// estado; lo único que escribe es su pedido para unirse, el buzzer y, en el
/// modo Escrito, su respuesta.
class GuestSession {
  GuestSession._(this.backend, this.code, GameRecord first, {required bool asPlayer})
      : state = ValueNotifier(first.state),
        status = ValueNotifier(asPlayer ? JoinStatus.pending : JoinStatus.watching);

  final GameBackend backend;
  final String code;
  final ValueNotifier<GameState> state;
  final ValueNotifier<JoinStatus> status;

  /// Modo Escrito: lo que envié en esta ronda (para mostrarlo; el servidor no
  /// deja que los jugadores lean las respuestas).
  final ValueNotifier<({int round, String text})?> sent = ValueNotifier(null);

  /// Motivo del rechazo ([RuleViolation.name]), si [status] es rejected.
  final ValueNotifier<String?> rejection = ValueNotifier(null);

  /// Pasa a `true` cuando el líder cierra la partida.
  final ValueNotifier<bool> leaderLeft = ValueNotifier(false);

  StreamSubscription<GameRecord?>? _sub;

  String get myId => backend.userId;

  /// Entra a una partida. Con [name] se une como jugador; sin él, como
  /// espectador.
  static Future<GuestSession> join({
    required GameBackend backend,
    required String code,
    String? name,
  }) async {
    final clean = GameCodes.normalize(code);
    if (!GameCodes.isValid(clean)) throw JoinException(JoinFailure.invalidCode);
    final record = await backend.fetch(clean);
    if (record == null) throw JoinException(JoinFailure.notFound);
    if (record.state.phase == Phase.ended) throw JoinException(JoinFailure.alreadyEnded);

    final session = GuestSession._(backend, clean, record, asPlayer: name != null);
    if (name != null && record.state.playerById(backend.userId) == null) {
      await backend.requestJoin(clean, name);
    }
    session._update(record);
    session._sub = backend.watch(clean).listen(session._update);
    return session;
  }

  /// Volver a pedir entrar con otro nombre, después de un rechazo.
  Future<void> retryJoin(String name) async {
    rejection.value = null;
    status.value = JoinStatus.pending;
    await backend.requestJoin(code, name);
  }

  bool get canBuzz =>
      status.value == JoinStatus.joined && state.value.phase == Phase.buzzerOpen;

  /// Presiona el buzzer. `true` si fue el primero.
  Future<bool> buzz() async {
    if (!canBuzz) return false;
    return backend.buzz(code, state.value.round);
  }

  /// Modo Escrito: ¿ya respondí en esta ronda? (Según el líder, o porque la
  /// acabo de enviar.)
  bool get answeredThisRound =>
      state.value.answered.contains(myId) || sent.value?.round == state.value.round;

  bool get canAnswer =>
      status.value == JoinStatus.joined && state.value.phase == Phase.writing && !answeredThisRound;

  /// Envía la respuesta (una por ronda). `true` si el servidor la aceptó.
  Future<bool> submitAnswer(String text) async {
    final clean = text.trim();
    if (!canAnswer || clean.isEmpty) return false;
    final short = clean.length > GameBackend.maxAnswerLength
        ? clean.substring(0, GameBackend.maxAnswerLength)
        : clean;
    final round = state.value.round;
    final ok = await backend.submitAnswer(code, round, short);
    if (ok) sent.value = (round: round, text: short);
    return ok;
  }

  /// Segundos que le quedan al reloj, según la hora del servidor.
  double? secondsLeft() => state.value.secondsLeft(backend.now());

  /// Deja de escuchar la partida. Un jugador retira además su pedido para
  /// unirse: si la partida no ha empezado, el líder lo saca de la lista (y si
  /// todavía no lo había agregado, ya no lo agrega).
  Future<void> leave() async {
    await _sub?.cancel();
    _sub = null;
    if (status.value == JoinStatus.watching || leaderLeft.value || state.value.phase == Phase.ended) return;
    try {
      await backend.withdrawJoin(code);
    } catch (_) {
      // Si no se pudo, queda en la lista y el líder lo puede sacar a mano.
    }
  }

  void _update(GameRecord? record) {
    if (record == null) {
      leaderLeft.value = true;
      return;
    }
    state.value = record.state;
    if (status.value == JoinStatus.watching) return;
    if (record.state.playerById(myId) != null) {
      status.value = JoinStatus.joined;
    } else if (record.joins[myId]?.error case final error?) {
      rejection.value = error;
      status.value = JoinStatus.rejected;
    }
  }
}
