// Datos fijos del juego: letras, temas y efectos.
// Copiados del juego HTML (letras-v6) para que el mazo se comporte igual.

/// Cuántas cartas de cada letra hay por color (azul y rojo).
/// Total: 120 por color, 240 cartas de letra.
///
/// La R no estaba en el juego HTML; se agregó con la misma cantidad que I, D,
/// L y C.
const Map<String, int> letterFrequencies = {
  'E': 15, 'A': 11, 'O': 9, 'S': 8, 'N': 7, //
  'I': 6, 'R': 6, 'D': 6, 'L': 6, 'C': 6, 'T': 5, 'U': 4, //
  'M': 3, 'P': 3, 'B': 3, 'G': 3, 'V': 3, //
  'F': 2, 'H': 2, 'J': 2, 'Q': 2, 'Y': 2, 'Z': 2, //
  'Ñ': 1, 'X': 1, 'K': 1, 'W': 1,
};

/// Tema que puede salir en la carta de efecto "Tema".
class GameTheme {
  const GameTheme(this.id, this.word, this.icon);

  /// Identificador estable para guardar en Firebase (sin tildes ni espacios).
  final String id;
  final String word;
  final String icon;

  static GameTheme fromId(String id) => themes.firstWhere(
        (t) => t.id == id,
        orElse: () => throw FormatException('Tema desconocido: $id'),
      );

  @override
  String toString() => 'GameTheme($id)';
}

const List<GameTheme> themes = [
  GameTheme('paises', 'Países', '🌍'),
  GameTheme('profesiones', 'Profesiones', '💼'),
  GameTheme('marcas', 'Marcas', '🏷️'),
  GameTheme('comida', 'Comida', '🍕'),
  GameTheme('naturaleza', 'Naturaleza', '🌿'),
  GameTheme('nombres', 'Nombres', '👤'),
  GameTheme('acciones', 'Acciones', '⚡'),
  GameTheme('animales', 'Animales', '🐾'),
  GameTheme('deportes', 'Deportes', '⚽'),
  GameTheme('colores', 'Colores', '🎨'),
  GameTheme('ropa', 'Ropa', '👕'),
  GameTheme('ciudades', 'Ciudades', '🏙️'),
  GameTheme('frutas', 'Frutas', '🍎'),
  GameTheme('vehiculos', 'Vehículos', '🚗'),
  GameTheme('musica', 'Música', '🎵'),
];

/// Cartas de efecto. [weight] es la probabilidad relativa de que aparezca en
/// el mazo. Los colores de cada efecto van en la capa de pantallas, no aquí.
enum Effect {
  reverse('reverse', 'Reversa', '⇄', 'Reglas invertidas', 1, 20),
  bomb('bomb', 'Bomba', '💣', 'Tiempo reducido al mínimo', 2, 15),
  start('start', 'Inicia con', '▶', 'Palabra debe comenzar con letra azul', 1, 12),
  end('end', 'Termina en', '◀', 'Palabra debe terminar con letra azul', 1, 12),
  doubleWord('double', 'Doble', '✕2', 'Debe decir 2 palabras válidas', 2, 10),
  wild('wild', 'Comodín', '★', 'Letra azul puede usarse libremente', 1, 8),
  duel('duel', 'Duelo', '⚔', 'Todos compiten, el primero gana', 3, 8),
  theme('theme', 'Tema', '🏷', 'Palabra debe pertenecer al tema', 1, 10);

  const Effect(this.key, this.label, this.icon, this.description,
      this.defaultPoints, this.weight);

  /// Nombre usado en Firebase (igual que en el juego HTML).
  final String key;
  final String label;
  final String icon;
  final String description;
  final int defaultPoints;
  final int weight;

  /// - Duelo: solo en Normal (en los otros modos ya compiten todos).
  /// - Tema: no en Escrito, porque no se puede revisar automáticamente.
  bool allowedIn(GameMode mode) => switch (this) {
        duel => mode == GameMode.normal,
        theme => mode != GameMode.writing,
        _ => true,
      };

  /// Pares que no pueden salir en la misma mano:
  /// - "Inicia con" y "Termina en".
  /// - "Comodín" con cualquiera de esos dos: el Comodín hace opcional la letra
  ///   que ellos exigen en una posición.
  bool conflictsWith(Effect other) {
    bool pair(Effect a, Effect b) => (this == a && other == b) || (this == b && other == a);
    return pair(start, end) || pair(wild, start) || pair(wild, end);
  }

  static Effect fromKey(String key) => values.firstWhere(
        (e) => e.key == key,
        orElse: () => throw FormatException('Efecto desconocido: $key'),
      );
}

enum GameMode {
  /// Turnos por jugador en orden, en el celular del líder.
  normal('normal'),

  /// Todos compiten con su celular; gana el primero que presiona el buzzer.
  competition('competencia'),

  /// Todos escriben su palabra en el celular; la app la revisa sola.
  writing('escrito');

  /// Los jugadores usan su propio celular (no los escribe el líder).
  bool get playersJoinRemotely => this != normal;

  const GameMode(this.key);
  final String key;

  static GameMode fromKey(String key) => values.firstWhere(
        (m) => m.key == key,
        orElse: () => throw FormatException('Modo desconocido: $key'),
      );
}
