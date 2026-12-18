import 'dart:math';

import 'package:flutter/foundation.dart' show ValueListenable;

import '../game/game.dart';

/// Códigos de partida: 4 caracteres sin los que se confunden (0/O, 1/I/L).
abstract final class GameCodes {
  static const alphabet = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
  static final _valid = RegExp('^[$alphabet]{4}\$');

  static String generate(Random random) =>
      List.generate(4, (_) => alphabet[random.nextInt(alphabet.length)]).join();

  /// Normaliza lo que escribe el jugador (minúsculas, espacios).
  static String normalize(String input) => input.trim().toUpperCase();

  static bool isValid(String code) => _valid.hasMatch(code);
}

/// Pedido de un jugador para entrar a la partida. Lo escribe el jugador y lo
/// acepta o rechaza el líder, que es el único que modifica la partida.
class JoinRequest {
  const JoinRequest({required this.name, this.error});

  final String name;

  /// [RuleViolation.name] si el líder lo rechazó (nombre repetido, sala llena…).
  final String? error;
}

class BuzzRecord {
  const BuzzRecord({required this.playerId, required this.round});

  final String playerId;
  final int round;
}

/// Lo que hay guardado de una partida en el servidor.
class GameRecord {
  const GameRecord({
    required this.leaderId,
    required this.state,
    this.joins = const {},
    this.buzz,
  });

  final String leaderId;
  final GameState state;

  /// Por id de usuario.
  final Map<String, JoinRequest> joins;
  final BuzzRecord? buzz;

  factory GameRecord.fromJson(Map<dynamic, dynamic> json) {
    final joins = (json['joins'] as Map?) ?? const {};
    final buzz = json['buzz'] as Map?;
    return GameRecord(
      leaderId: json['leader'] as String,
      state: GameState.fromJson(json['state'] as Map),
      joins: {
        for (final MapEntry(:key, :value) in joins.entries)
          if (value is Map && value['name'] is String)
            key as String: JoinRequest(name: value['name'] as String, error: value['error'] as String?),
      },
      buzz: buzz == null
          ? null
          : BuzzRecord(playerId: buzz['uid'] as String, round: (buzz['round'] as num).toInt()),
    );
  }
}

/// Lo que se guarda en `feedback/` (las reglas de Firebase aceptan solo
/// estos campos).
Map<String, Object> feedbackRecord({required String name, required String text}) => {
      'name': name,
      'text': text,
      'date': DateTime.now().toUtc().toIso8601String(),
      'app': 'flutter',
    };

/// Lee `answers/{código}` (modo Escrito): la última respuesta de cada jugador.
Map<String, WrittenAnswer> parseAnswers(Object? raw) => {
      if (raw is Map)
        for (final MapEntry(:key, :value) in raw.entries)
          if (value is Map && value['text'] is String && value['round'] is num && value['at'] is num)
            key as String: WrittenAnswer(
              round: (value['round'] as num).toInt(),
              text: value['text'] as String,
              at: (value['at'] as num).toInt(),
            ),
    };

/// Lo que el juego necesita de un servidor. La implementación real es
/// [FirebaseBackend]; en las pruebas se usa una en memoria.
///
/// Cada dispositivo tiene un [userId] propio (en Firebase, un usuario anónimo
/// que se mantiene aunque se cierre la app). Ese id es el del jugador en la
/// partida, y es lo que las reglas de seguridad usan para saber quién es el
/// líder.
abstract interface class GameBackend {
  String get userId;

  /// Hora del servidor en ms, para que el reloj se vea igual en todos los
  /// celulares aunque tengan la hora mal.
  int now();

  /// ¿Hay conexión con el servidor?
  ///
  /// Sin conexión, Firebase no da error al escribir: deja los cambios en
  /// espera, los envía en orden cuando vuelve la conexión, y recién entonces
  /// termina el `Future`. Por eso la falta de conexión se ve aquí y no como un
  /// error al guardar. (Firebase cierra la conexión si nadie escucha nada; con
  /// una partida abierta siempre hay alguien escuchando.)
  ValueListenable<bool> get connected;

  /// Crea la partida. Devuelve `false` si el código ya está ocupado.
  Future<bool> createGame(String code, GameState state);

  /// Solo el líder.
  Future<void> saveState(String code, GameState state);

  Future<GameRecord?> fetch(String code);

  /// Emite `null` si la partida no existe o se borró.
  Stream<GameRecord?> watch(String code);

  Future<void> requestJoin(String code, String name);

  /// Retira el pedido para unirse (el jugador se fue). Antes de empezar, el
  /// líder saca de la lista a quien ya no tiene pedido.
  Future<void> withdrawJoin(String code);

  /// Solo el líder.
  Future<void> rejectJoin(String code, String userId, String reason);

  /// Presiona el buzzer en esta ronda. `true` si fue el primero.
  Future<bool> buzz(String code, int round);

  /// Modo Escrito: envía la respuesta de esta ronda, con la hora del servidor.
  /// `false` si se rechazó (ya respondió, o la ronda está cerrada).
  ///
  /// Las respuestas van fuera de la partida (`answers/{código}`) para que los
  /// demás jugadores no puedan leerlas mientras se escribe.
  Future<bool> submitAnswer(String code, int round, String text);

  /// Modo Escrito, solo el líder: las respuestas de todos.
  Stream<Map<String, WrittenAnswer>> watchAnswers(String code);

  /// Largo máximo de una respuesta (dos palabras con Doble).
  static const maxAnswerLength = 60;

  /// Borra la partida y sus respuestas. Solo el líder (las reglas también
  /// dejan a cualquiera si tiene más de 2 horas, pero la app no lo usa).
  /// Si la partida ya no existe, borra las respuestas que hayan quedado.
  Future<void> deleteGame(String code);

  /// Comentario desde la pantalla "Comentarios". Nadie puede leerlos desde
  /// el juego: se revisan en la consola de Firebase.
  Future<void> sendFeedback({required String name, required String text});

  /// Resumen de una partida terminada (para estadísticas).
  Future<void> saveAnalytics(Map<String, Object?> summary);
}
