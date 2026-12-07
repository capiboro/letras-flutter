/// Un jugador. Se identifica por [id], no por nombre: así dos personas pueden
/// tener nombres parecidos, el nombre puede llevar cualquier carácter (en
/// Firebase los puntos se guardan con el id como clave, y una clave no puede
/// contener `.`, `#`, `$`, `/`, `[` ni `]`) y un jugador que se reconecta
/// conserva sus puntos.
class Player {
  const Player({required this.id, required this.name});

  final String id;
  final String name;

  static final validId = RegExp(r'^[A-Za-z0-9_-]{1,40}$');

  Map<String, Object?> toJson() => {'id': id, 'name': name};

  factory Player.fromJson(Map<dynamic, dynamic> json) =>
      Player(id: json['id'] as String, name: json['name'] as String);

  @override
  bool operator ==(Object other) =>
      other is Player && other.id == id && other.name == name;

  @override
  int get hashCode => Object.hash(id, name);

  @override
  String toString() => 'Player($id, $name)';
}
