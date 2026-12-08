// Las reglas de Firebase rechazan cualquier campo que no conozcan en
// `analytics/` y `feedback/`, y la app ignora ese error a propósito (las
// estadísticas no deben molestar al jugar). Esta prueba evita que un campo
// nuevo en la app haga que esos registros se pierdan sin que nadie lo note.
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:letras/game/game.dart';
import 'package:letras/online/backend.dart';
import 'package:letras/online/host_session.dart';

import 'memory_backend.dart';

/// Campos que acepta `rules/{path}/$id` y los que exige su `.validate`.
({Set<String> allowed, Set<String> required, Map<String, dynamic> node}) _schema(
    Map<String, dynamic> rules, String path) {
  final node = (rules['rules'] as Map)[path]['\$id'] as Map<String, dynamic>;
  final allowed = {
    for (final k in node.keys)
      if (!k.startsWith('.') && !k.startsWith('\$')) k,
  };
  final validate = node['.validate'] as String;
  final list = RegExp(r'hasChildren\(\[(.*?)\]\)').firstMatch(validate)!.group(1)!;
  final required = {for (final m in RegExp(r"'(\w+)'").allMatches(list)) m.group(1)!};
  return (allowed: allowed, required: required, node: node);
}

/// Una partida corta de [mode], terminada: deja su resumen en el servidor.
Future<Map<String, dynamic>> _analyticsFor(GameMode mode) async {
  final server = MemoryServer();
  final h = await HostSession.create(
    backend: server.client('leader'),
    mode: mode,
    leaderName: 'Boris',
    random: Random(1),
  );
  h
    ..addLocalPlayer('Ana')
    ..addLocalPlayer('Beto')
    ..start()
    ..finish();
  await h.flush();
  await Future<void>.delayed(Duration.zero);
  return server.analytics.single;
}

void main() {
  for (final file in ['firebase/database.rules.json', 'firebase/database.rules.transicion.json']) {
    group(file, () {
      final rules = jsonDecode(File(file).readAsStringSync()) as Map<String, dynamic>;

      for (final mode in GameMode.values) {
        test('las reglas aceptan los campos de las estadísticas (${mode.key})', () async {
          final schema = _schema(rules, 'analytics');
          final sent = await _analyticsFor(mode);
          // Firebase no guarda los null.
          final keys = {for (final MapEntry(:key, :value) in sent.entries) if (value != null) key};
          expect(keys.difference(schema.allowed), isEmpty,
              reason: 'campos que la app envía y las reglas rechazarían');
          expect(schema.required.difference(keys), isEmpty);

          final scoreFields = {
            for (final k in (schema.node['scores']['\$k'] as Map).keys)
              if (!k.startsWith('.') && !k.startsWith('\$')) k,
          };
          for (final s in sent['scores'] as List) {
            expect((s as Map).keys.toSet().difference(scoreFields), isEmpty);
          }
        });
      }

      test('las reglas aceptan los campos de los comentarios', () {
        final schema = _schema(rules, 'feedback');
        final keys = feedbackRecord(name: 'Boris', text: 'Buen juego').keys.toSet();
        expect(keys.difference(schema.allowed), isEmpty);
        expect(schema.required.difference(keys), isEmpty);
      });
    });
  }
}
