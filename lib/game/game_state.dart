import 'dart:math';

import 'card.dart';
import 'catalog.dart';
import 'config.dart';
import 'deck.dart';
import 'player.dart';
import 'writing.dart';

/// En qué momento de la partida estamos. Reemplaza las variables sueltas y el
/// texto del botón ("ROBAR", "REVELAR") que el juego HTML usaba para decidir.
enum Phase {
  /// El líder arma la lista de jugadores y la configuración.
  setup,

  /// Entre rondas: el líder puede robar (o ver el resultado si ya no quedan).
  waitingToDraw,

  /// Cartas en la mesa boca abajo; el líder puede revelar.
  faceDown,

  /// Modo Normal: le toca a [GameState.currentPlayer] y el líder marca ✓ o ☠.
  playerTurn,

  /// Modo Normal con carta Duelo: el líder elige quién ganó.
  duel,

  /// Modo Competencia: cartas reveladas, esperando que alguien presione.
  buzzerOpen,

  /// Modo Competencia: alguien presionó y el líder marca ✓ o ☠.
  buzzed,

  /// Modo Escrito: cartas reveladas, los jugadores envían su palabra.
  writing,

  ended,
}

/// Cómo terminó la última ronda (para el mensaje en pantalla).
enum RoundOutcome { completed, duelWon, noWinner, timedOut }

class RoundRecord {
  const RoundRecord({required this.round, required this.winnerId});

  final int round;
  final String winnerId;

  @override
  bool operator ==(Object other) =>
      other is RoundRecord && other.round == round && other.winnerId == winnerId;

  @override
  int get hashCode => Object.hash(round, winnerId);
}

enum RuleViolation {
  wrongPhase,
  nameEmpty,
  nameTooLong,
  nameTaken,
  invalidId,
  tooManyPlayers,
  notEnoughPlayers,
  unknownPlayer,
  noMoreRounds,
}

/// Se lanza cuando se pide una acción que las reglas no permiten en ese momento.
class GameRuleException implements Exception {
  GameRuleException(this.violation, this.message, [this.detail]);

  final RuleViolation violation;

  /// Texto para mostrar en pantalla, sin términos técnicos.
  final String message;

  /// Datos técnicos (fase, id…) para los registros; no se muestran.
  final String? detail;

  @override
  String toString() => 'GameRuleException(${violation.name}): $message${detail == null ? '' : ' [$detail]'}';
}

/// Estado completo e inmutable de una partida.
///
/// Cada acción devuelve un estado nuevo. Las pantallas solo leen el estado y
/// llaman acciones; nunca lo modifican directamente. El estado completo se
/// guarda en Firebase, así que si el líder recarga la página no se pierde nada.
///
/// El modelo no lee el reloj ni genera azar por su cuenta: recibe `now` (ms del
/// servidor) y un [Random], para que las pruebas sean repetibles.
class GameState {
  static const maxPlayers = 10;
  static const minPlayers = 2;
  static const maxNameLength = 16;

  GameState._({
    required this.mode,
    required this.leaderName,
    required this.config,
    required this.phase,
    required List<Player> players,
    required Map<String, int> scores,
    required List<GameCard> deck,
    required List<GameCard> hand,
    required this.round,
    required this.currentPlayerIndex,
    required this.buzzedPlayerId,
    required this.timerSeconds,
    required this.timerStartedAt,
    required this.lastOutcome,
    required List<RoundRecord> history,
    required List<AnswerResult> roundResults,
    required List<String> answered,
  })  : roundResults = List.unmodifiable(roundResults),
        answered = List.unmodifiable(answered),
        players = List.unmodifiable(players),
        scores = Map.unmodifiable(scores),
        deck = List.unmodifiable(deck),
        hand = List.unmodifiable(hand),
        history = List.unmodifiable(history);

  /// Sesión recién creada por el líder.
  factory GameState.newSession({
    required GameMode mode,
    required String leaderName,
    GameConfig? config,
  }) =>
      GameState._(
        mode: mode,
        leaderName: _validName(leaderName),
        config: config ?? GameConfig(),
        phase: Phase.setup,
        players: const [],
        scores: const {},
        deck: const [],
        hand: const [],
        round: 0,
        currentPlayerIndex: null,
        buzzedPlayerId: null,
        timerSeconds: 0,
        timerStartedAt: null,
        lastOutcome: null,
        history: const [],
        roundResults: const [],
        answered: const [],
      );

  final GameMode mode;
  final String leaderName;
  final GameConfig config;
  final Phase phase;

  /// En modo Normal, también es el orden de los turnos.
  final List<Player> players;

  /// Puntos por id de jugador.
  final Map<String, int> scores;
  final List<GameCard> deck;

  /// Cartas de la ronda actual (vacío antes de la primera).
  final List<GameCard> hand;

  /// Número de la ronda actual, desde 1. Es 0 antes de robar la primera.
  final int round;
  final int? currentPlayerIndex;
  final String? buzzedPlayerId;

  /// Duración del turno en esta ronda (más corta si salió la Bomba).
  final int timerSeconds;

  /// Cuándo partió el reloj (ms del servidor). `null` = reloj detenido.
  final int? timerStartedAt;
  final RoundOutcome? lastOutcome;

  /// Rondas ganadas, en orden.
  final List<RoundRecord> history;

  /// Modo Escrito: resultado de la última ronda cerrada (vacío al robar).
  final List<AnswerResult> roundResults;

  /// Modo Escrito: ids de quienes ya respondieron en esta ronda, en orden de
  /// llegada. Las palabras no se publican hasta cerrar la ronda: las lee solo
  /// el líder.
  final List<String> answered;

  /// Margen para las respuestas que vienen en camino cuando vence el reloj.
  static const answerGraceMs = 1500;

  // ── Consultas ──

  /// Cartas por mano, según la dificultad (antes era una por jugador).
  int get cardCount => config.difficulty.cardCount;

  bool get roundLimitReached =>
      config.roundLimit > 0 && round >= config.roundLimit;

  /// Si es falso, en vez de ROBAR el líder ve RESULTADO.
  bool get hasMoreRounds => !roundLimitReached && canDrawHand(deck);

  bool get isPlaying => phase != Phase.setup && phase != Phase.ended;

  Player? playerById(String id) {
    for (final p in players) {
      if (p.id == id) return p;
    }
    return null;
  }

  int scoreOf(String playerId) => scores[playerId] ?? 0;

  /// Quién está respondiendo ahora: el del turno (Normal) o el que buzzeó.
  Player? get currentPlayer => switch (phase) {
        Phase.playerTurn => players[currentPlayerIndex!],
        Phase.buzzed => playerById(buzzedPlayerId!),
        _ => null,
      };

  /// Modo Normal: quién parte en esta ronda. Rota: la ronda 1 la empieza el
  /// primero de la lista, la 2 el segundo, y así.
  int get _firstTurnIndex => (round - 1) % players.length;

  /// Modo Normal: a quién le toca después del jugador actual, o `null` si es
  /// el último de la ronda.
  Player? get nextPlayer {
    if (phase != Phase.playerTurn) return null;
    final next = (currentPlayerIndex! + 1) % players.length;
    return next == _firstTurnIndex ? null : players[next];
  }

  /// Puntos que gana quien acierte con las cartas en la mesa.
  int get pointsAtStake => pointsForHand(hand, config);

  /// Segundos que le quedan al reloj, o `null` si está detenido.
  double? secondsLeft(int now) {
    final started = timerStartedAt;
    if (started == null) return null;
    final left = timerSeconds - (now - started) / 1000;
    return left < 0 ? 0 : left;
  }

  /// Jugadores de mayor a menor puntaje; en empate, en orden de llegada.
  List<Player> get ranking {
    final indexed = players.indexed.toList()
      ..sort((a, b) {
        final byScore = scoreOf(b.$2.id).compareTo(scoreOf(a.$2.id));
        return byScore != 0 ? byScore : a.$1.compareTo(b.$1);
      });
    return [for (final (_, p) in indexed) p];
  }

  // ── Preparación ──

  /// Agrega un jugador. Si el id ya está, no hace nada: es alguien que se
  /// reconecta y conserva sus puntos.
  GameState addPlayer({required String id, required String name}) {
    if (phase == Phase.ended) _fail(RuleViolation.wrongPhase, 'La partida terminó');
    if (!Player.validId.hasMatch(id)) _fail(RuleViolation.invalidId, 'No se pudo agregar al jugador', 'id inválido: $id');
    if (playerById(id) != null) return this;
    final clean = _validName(name);
    if (players.any((p) => p.name.toLowerCase() == clean.toLowerCase())) {
      _fail(RuleViolation.nameTaken, 'Ya hay un jugador llamado $clean');
    }
    if (players.length >= maxPlayers) {
      _fail(RuleViolation.tooManyPlayers, 'Máximo $maxPlayers jugadores');
    }
    return _copy(
      players: [...players, Player(id: id, name: clean)],
      scores: {...scores, id: 0},
    );
  }

  /// Solo antes de empezar, para no descuadrar los turnos.
  GameState removePlayer(String id) {
    _requirePhase({Phase.setup});
    _requirePlayer(id);
    return _copy(
      players: players.where((p) => p.id != id).toList(),
      scores: {...scores}..remove(id),
    );
  }

  GameState withConfig(GameConfig newConfig) {
    _requirePhase({Phase.setup});
    return _copy(config: newConfig);
  }

  GameState start(Random random) {
    _requirePhase({Phase.setup});
    if (players.length < minPlayers) {
      _fail(RuleViolation.notEnoughPlayers, 'Se necesitan al menos $minPlayers jugadores');
    }
    return _fresh(random);
  }

  // ── Ronda ──

  GameState draw(Random random) {
    _requirePhase({Phase.waitingToDraw});
    if (!hasMoreRounds) _fail(RuleViolation.noMoreRounds, 'No quedan rondas');
    final drawn = drawHand(deck, cardCount: cardCount, random: random)!;
    final bomb = drawn.hand.any((c) => c is EffectCard && c.effect == Effect.bomb);
    final seconds = mode == GameMode.writing
        ? (bomb ? config.writeTimeBomb : config.writeTime)
        : (bomb ? config.timeBomb : config.timeMax);
    return _copy(
      phase: Phase.faceDown,
      deck: drawn.rest,
      hand: drawn.hand,
      round: round + 1,
      timerSeconds: seconds,
      roundResults: const [],
      answered: const [],
      currentPlayerIndex: null,
      buzzedPlayerId: null,
      timerStartedAt: null,
      lastOutcome: null,
    );
  }

  GameState reveal(int now) {
    _requirePhase({Phase.faceDown});
    if (mode == GameMode.competition) {
      return _copy(phase: Phase.buzzerOpen, timerStartedAt: now);
    }
    if (mode == GameMode.writing) {
      return _copy(phase: Phase.writing, timerStartedAt: now);
    }
    final duel = hand.any((c) => c is EffectCard && c.effect == Effect.duel);
    // El Duelo no usa reloj: gana quien responda primero, según el líder.
    return duel
        ? _copy(phase: Phase.duel)
        : _copy(phase: Phase.playerTurn, currentPlayerIndex: _firstTurnIndex, timerStartedAt: now);
  }

  /// El líder marca si la respuesta fue correcta (✓) o no (☠).
  /// Acierto: suma [pointsAtStake]. Error: resta 1, sin bajar de 0.
  GameState judge({required bool correct, required int now}) {
    _requirePhase({Phase.playerTurn, Phase.buzzed});
    final player = currentPlayer!;
    final scored = correct
        ? _award(player.id, pointsAtStake)
        : _copy(scores: {...scores, player.id: max(0, scoreOf(player.id) - 1)});

    if (phase == Phase.playerTurn) {
      final next = (currentPlayerIndex! + 1) % players.length;
      if (next != _firstTurnIndex) {
        return scored._copy(currentPlayerIndex: next, timerStartedAt: now);
      }
    }
    return scored._endRound(RoundOutcome.completed);
  }

  GameState pickDuelWinner(String playerId) {
    _requirePhase({Phase.duel});
    _requirePlayer(playerId);
    return _award(playerId, pointsAtStake)._endRound(RoundOutcome.duelWon);
  }

  GameState skipDuel() {
    _requirePhase({Phase.duel});
    return _endRound(RoundOutcome.noWinner);
  }

  /// Un jugador presiona el buzzer. Si ya presionó otro, o la ronda no está
  /// abierta, no cambia nada: así se puede usar directo dentro de la
  /// transacción de Firebase y gana siempre el primero.
  GameState buzz(String playerId) {
    if (phase != Phase.buzzerOpen || playerById(playerId) == null) return this;
    return _copy(phase: Phase.buzzed, buzzedPlayerId: playerId, timerStartedAt: null);
  }

  /// Avisa que el reloj llegó a 0. Solo tiene efecto en Competencia sin nadie
  /// que haya presionado: la ronda se anula. En modo Normal decide el líder.
  /// Si llega tarde (alguien ya presionó) o antes de tiempo, no cambia nada.
  GameState expireTimer(int now) {
    if (phase != Phase.buzzerOpen || secondsLeft(now)! > 0) return this;
    return _endRound(RoundOutcome.timedOut);
  }

  /// Modo Escrito: ¿ya respondieron todos en esta ronda?
  bool everyoneAnswered(Map<String, WrittenAnswer> answers) =>
      players.every((p) => answers[p.id]?.round == round);

  /// Modo Escrito: publica quiénes respondieron (sin sus palabras). Solo
  /// mientras se escribe; si no cambia nada, devuelve el mismo estado.
  GameState withAnswers(Map<String, WrittenAnswer> answers) {
    if (phase != Phase.writing) return this;
    final ids = [
      for (final e in (answers.entries.where((e) => e.value.round == round && playerById(e.key) != null).toList()
        ..sort((a, b) => a.value.at.compareTo(b.value.at))))
        e.key,
    ];
    if (ids.length == answered.length && ids.every(answered.contains)) return this;
    return _copy(answered: ids);
  }

  /// Modo Escrito: cierra la ronda (se acabó el tiempo o respondieron todos),
  /// revisa las respuestas y reparte los puntos.
  ///
  /// [inDictionary] recibe palabras normalizadas. Las respuestas que llegaron
  /// más de [answerGraceMs] después del final del reloj cuentan como tarde.
  GameState closeWriting({
    required Map<String, WrittenAnswer> answers,
    required bool Function(String word) inDictionary,
  }) {
    _requirePhase({Phase.writing});
    final results = scoreWritingRound(
      players: players,
      answers: answers,
      hand: hand,
      config: config,
      round: round,
      deadline: timerStartedAt! + timerSeconds * 1000 + answerGraceMs,
      inDictionary: inDictionary,
    );
    final newScores = {...scores};
    for (final r in results) {
      newScores[r.playerId] = max(0, (newScores[r.playerId] ?? 0) + r.points);
    }
    final winner = results.where((r) => r.verdict.ok).firstOrNull;
    return _copy(
      scores: newScores,
      history: winner == null ? null : [...history, RoundRecord(round: round, winnerId: winner.playerId)],
      roundResults: results,
    )._endRound(winner == null ? RoundOutcome.noWinner : RoundOutcome.completed);
  }

  /// Ajuste manual de puntos desde el marcador del líder.
  GameState adjustScore(String playerId, int delta) {
    if (!isPlaying) _fail(RuleViolation.wrongPhase, 'Solo durante la partida');
    _requirePlayer(playerId);
    return _copy(scores: {...scores, playerId: max(0, scoreOf(playerId) + delta)});
  }

  // ── Fin y revancha ──

  /// Terminar la partida (botón RESULTADO o desde el menú, en cualquier momento).
  GameState finish() {
    if (phase == Phase.ended) return this;
    if (phase == Phase.setup) _fail(RuleViolation.wrongPhase, 'La partida no ha empezado');
    return _copy(phase: Phase.ended, timerStartedAt: null);
  }

  /// Revancha: mismos jugadores y reglas, puntos en 0 y mazo nuevo.
  GameState rematch(Random random) {
    _requirePhase({Phase.ended});
    return _fresh(random);
  }

  /// Revancha cambiando reglas: vuelve a la configuración con puntos en 0.
  GameState backToSetup() {
    _requirePhase({Phase.ended});
    return _copy(
      phase: Phase.setup,
      scores: {for (final p in players) p.id: 0},
      deck: const [],
      hand: const [],
      round: 0,
      currentPlayerIndex: null,
      buzzedPlayerId: null,
      timerStartedAt: null,
      lastOutcome: null,
      history: const [],
      roundResults: const [],
      answered: const [],
    );
  }

  // ── Internos ──

  GameState _fresh(Random random) => _copy(
        phase: Phase.waitingToDraw,
        scores: {for (final p in players) p.id: 0},
        deck: buildDeck(config: config, mode: mode, cardCount: cardCount, random: random),
        hand: const [],
        round: 0,
        currentPlayerIndex: null,
        buzzedPlayerId: null,
        timerStartedAt: null,
        lastOutcome: null,
        history: const [],
        roundResults: const [],
        answered: const [],
      );

  GameState _award(String playerId, int points) => _copy(
        scores: {...scores, playerId: scoreOf(playerId) + points},
        history: [...history, RoundRecord(round: round, winnerId: playerId)],
      );

  GameState _endRound(RoundOutcome outcome) => _copy(
        phase: Phase.waitingToDraw,
        currentPlayerIndex: null,
        timerStartedAt: null,
        lastOutcome: outcome,
      );

  void _requirePhase(Set<Phase> allowed) {
    if (!allowed.contains(phase)) {
      _fail(RuleViolation.wrongPhase, 'Eso no se puede hacer en este momento',
          'fase ${phase.name}, se espera ${allowed.map((p) => p.name).join(' o ')}');
    }
  }

  void _requirePlayer(String id) {
    if (playerById(id) == null) _fail(RuleViolation.unknownPlayer, 'Ese jugador ya no está en la partida', 'id $id');
  }

  static String _validName(String name) {
    final clean = name.trim();
    if (clean.isEmpty) _fail(RuleViolation.nameEmpty, 'El nombre está vacío');
    if (clean.runes.length > maxNameLength) {
      _fail(RuleViolation.nameTooLong, 'Máximo $maxNameLength caracteres');
    }
    return clean;
  }

  static Never _fail(RuleViolation v, String message, [String? detail]) =>
      throw GameRuleException(v, message, detail);

  static const _unset = Object();

  GameState _copy({
    GameConfig? config,
    Phase? phase,
    List<Player>? players,
    Map<String, int>? scores,
    List<GameCard>? deck,
    List<GameCard>? hand,
    int? round,
    Object? currentPlayerIndex = _unset,
    Object? buzzedPlayerId = _unset,
    int? timerSeconds,
    Object? timerStartedAt = _unset,
    Object? lastOutcome = _unset,
    List<RoundRecord>? history,
    List<AnswerResult>? roundResults,
    List<String>? answered,
  }) =>
      GameState._(
        mode: mode,
        leaderName: leaderName,
        config: config ?? this.config,
        phase: phase ?? this.phase,
        players: players ?? this.players,
        scores: scores ?? this.scores,
        deck: deck ?? this.deck,
        hand: hand ?? this.hand,
        round: round ?? this.round,
        currentPlayerIndex: identical(currentPlayerIndex, _unset)
            ? this.currentPlayerIndex
            : currentPlayerIndex as int?,
        buzzedPlayerId: identical(buzzedPlayerId, _unset)
            ? this.buzzedPlayerId
            : buzzedPlayerId as String?,
        timerSeconds: timerSeconds ?? this.timerSeconds,
        timerStartedAt: identical(timerStartedAt, _unset)
            ? this.timerStartedAt
            : timerStartedAt as int?,
        lastOutcome: identical(lastOutcome, _unset)
            ? this.lastOutcome
            : lastOutcome as RoundOutcome?,
        history: history ?? this.history,
        roundResults: roundResults ?? this.roundResults,
        answered: answered ?? this.answered,
      );

  // ── Firebase ──

  Map<String, Object?> toJson() => {
        'mode': mode.key,
        'leaderName': leaderName,
        'config': config.toJson(),
        'phase': phase.name,
        'players': [for (final p in players) p.toJson()],
        'scores': {...scores},
        'deck': [for (final c in deck) c.toJson()],
        'hand': [for (final c in hand) c.toJson()],
        'round': round,
        'currentPlayer': currentPlayerIndex,
        'buzzed': buzzedPlayerId,
        'timerSeconds': timerSeconds,
        'timerStartedAt': timerStartedAt,
        'lastOutcome': lastOutcome?.name,
        'history': [
          for (final r in history) {'round': r.round, 'winner': r.winnerId},
        ],
        'results': [for (final r in roundResults) r.toJson()],
        'answered': [...answered],
      };

  /// Lee el estado guardado. Tolera lo que hace Firebase: borra listas y mapas
  /// vacíos y los valores `null`, y puede devolver una lista como mapa.
  factory GameState.fromJson(Map<dynamic, dynamic> json) {
    List<Map<dynamic, dynamic>> maps(Object? raw) => [
          for (final e in _list(raw))
            if (e is Map) e,
        ];
    return GameState._(
      mode: GameMode.fromKey(json['mode'] as String),
      leaderName: json['leaderName'] as String,
      config: GameConfig.fromJson((json['config'] as Map?) ?? const {}),
      phase: Phase.values.byName(json['phase'] as String),
      players: [for (final m in maps(json['players'])) Player.fromJson(m)],
      scores: {
        for (final MapEntry(:key, :value) in ((json['scores'] as Map?) ?? const {}).entries)
          key as String: (value as num).toInt(),
      },
      deck: [for (final m in maps(json['deck'])) GameCard.fromJson(m)],
      hand: [for (final m in maps(json['hand'])) GameCard.fromJson(m)],
      round: (json['round'] as num?)?.toInt() ?? 0,
      currentPlayerIndex: (json['currentPlayer'] as num?)?.toInt(),
      buzzedPlayerId: json['buzzed'] as String?,
      timerSeconds: (json['timerSeconds'] as num?)?.toInt() ?? 0,
      timerStartedAt: (json['timerStartedAt'] as num?)?.toInt(),
      lastOutcome: switch (json['lastOutcome']) {
        final String name => RoundOutcome.values.byName(name),
        _ => null,
      },
      history: [
        for (final m in maps(json['history']))
          RoundRecord(round: (m['round'] as num).toInt(), winnerId: m['winner'] as String),
      ],
      roundResults: [for (final m in maps(json['results'])) AnswerResult.fromJson(m)],
      answered: [for (final id in _list(json['answered'])) id as String],
    );
  }

  static List<Object?> _list(Object? raw) => switch (raw) {
        null => const [],
        final List<Object?> l => l,
        // Firebase devuelve un mapa {"0":…, "1":…} si faltan índices.
        final Map<dynamic, dynamic> m => [
            for (final k in (m.keys.toList()
              ..sort((a, b) => int.parse('$a').compareTo(int.parse('$b')))))
              m[k],
          ],
        _ => throw FormatException('Se esperaba una lista: $raw'),
      };
}
