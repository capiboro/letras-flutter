// Pruebas de las pantallas, con el servidor simulado en vez de Firebase.
//
// Además de revisar el flujo, comparan capturas de referencia guardadas en
// test/goldens/. Para regenerarlas después de cambiar el diseño:
//   flutter test test/widget_test.dart --update-goldens
import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:letras/app.dart';
import 'package:letras/game/game.dart';
import 'package:letras/online/host_session.dart';
import 'package:letras/ui/common.dart';
import 'package:letras/ui/screens/leader_screens.dart';
import 'package:letras/ui/services.dart';
import 'package:letras/ui/sfx.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'game/helpers.dart' show t0;
import 'online/memory_backend.dart';

/// Celular horizontal (como un iPhone 14 girado).
const phone = Size(844, 390);

/// El mismo celular en vertical (modo Escrito).
const portraitPhone = Size(390, 844);

/// Diccionario de prueba: acepta todo.
Future<bool Function(String)> anyWord() async => (String _) => true;

/// Una respuesta correcta para la mano (con un diccionario que acepta todo).
String correctAnswer(List<GameCard> hand) {
  const words = ['CASA', 'PERRO', 'TOMATE', 'LIMON', 'QUESO', 'BUZON', 'JIRAFA', 'KIWI', 'HIELO', 'VIDA',
      'GATO', 'FOCA', 'YATE', 'ZORRO', 'NUBE', 'DEDO', 'SAL', 'MAR', 'UVA', 'OSO', 'XILOFONO', 'WAFLE'];
  bool ok(String t) => checkAnswer(t, hand, inDictionary: (_) => true).ok;
  for (final w in words) {
    if (ok(w)) return w;
  }
  for (final a in words) {
    for (final b in words) {
      if (ok('$a $b')) return '$a $b';
    }
  }
  final letters = hand.whereType<LetterCard>();
  final blue = letters.firstWhere((c) => c.color == LetterColor.blue).letter;
  return '$blue$blue$blue';
}

Future<void> loadFonts() async {
  for (final family in ['Gelasio', 'Arimo', 'Cousine', 'Tinos']) {
    final loader = FontLoader(family);
    for (final weight in ['Regular', 'Bold']) {
      final bytes = File('assets/fonts/$family-$weight.ttf').readAsBytesSync();
      loader.addFont(Future.value(ByteData.view(bytes.buffer)));
    }
    await loader.load();
  }
}

Future<AppServices> services(MemoryServer server, String uid) async {
  SharedPreferences.setMockInitialValues({});
  return AppServices(
      backend: server.client(uid),
      prefs: await SharedPreferences.getInstance(),
      random: Random(7),
      dictionary: anyWord);
}

void usePhone(WidgetTester tester, [Size size = phone]) {
  tester.view.physicalSize = size * 2;
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
}

/// Deja pasar la red simulada y las animaciones cortas (hay animaciones que
/// se repiten, así que no se usa pumpAndSettle).
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> tapText(WidgetTester tester, String text) async {
  final finder = find.text(text).hitTestable();
  expect(finder, findsWidgets, reason: 'No se ve "$text"');
  await tester.tap(finder.first);
  await settle(tester);
}

Future<void> snap(String name) =>
    expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/$name.png'));

void main() {
  setUpAll(() async {
    Sfx.enabled = false;
    await loadFonts();
  });

  testWidgets('el líder crea una partida Normal, juega una ronda y termina', (tester) async {
    usePhone(tester);
    final server = MemoryServer();
    final app = await services(server, 'lider');
    await tester.pumpWidget(LetrasApp(services: app));
    await settle(tester);
    expect(find.text('EL JUEGO DE CARTAS'), findsOneWidget);
    await snap('01_inicio');

    await tapText(tester, 'Líder');
    await tester.enterText(find.byType(TextField), 'Boris');
    await settle(tester);
    await tapText(tester, 'CONTINUAR →');
    await snap('02_modo');
    await tapText(tester, 'Normal');

    // Paso 1: jugadores.
    expect(find.text('CÓDIGO DE SESIÓN'), findsOneWidget);
    expect(app.hostedCodes, [server.codes.single], reason: 'queda anotada para borrarla después');
    for (final name in ['Ana', 'Beto', 'Caro']) {
      await tester.enterText(find.byType(TextField), name);
      await tapText(tester, '+');
    }
    expect(find.text('3 jugadores listos'), findsOneWidget);
    await snap('03_config_jugadores');
    await tapText(tester, 'SIGUIENTE →');
    await snap('04_config_tiempos');
    await tapText(tester, 'SIGUIENTE →');
    await snap('05_config_efectos');
    await tapText(tester, 'JUGAR →');

    // Juego.
    expect(find.text('INICIAR'), findsOneWidget);
    await snap('06_juego_inicio');
    await tapText(tester, 'INICIAR');
    expect(find.text('REVELAR'), findsOneWidget);
    await snap('07_juego_boca_abajo');
    await tapText(tester, 'REVELAR');
    // El nombre de quien empieza aparece en grande y luego se va.
    final banner = find.byWidgetPredicate((w) => w.runtimeType.toString() == 'TurnBanner');
    expect(banner, findsOneWidget);
    await tester.pump(const Duration(milliseconds: 500));
    expect(banner, findsNothing);
    await snap('08_juego_turno');
    await tapText(tester, '✓');
    await tester.pump(const Duration(seconds: 1));

    final saved = GameState.fromJson(server.raw(server.codes.single)!['state'] as Map);
    expect(saved.round, 1);
    expect(saved.history, hasLength(1));

    // Terminar desde el menú.
    await tester.tap(find.byType(PopupMenuButton<String>));
    await settle(tester);
    await tapText(tester, 'Terminar juego');
    expect(find.text('REVANCHA'), findsOneWidget);
    await snap('09_resultados');
  });

  testWidgets('el líder parte con las reglas de su última partida', (tester) async {
    usePhone(tester);
    final server = MemoryServer();
    final app = await services(server, 'lider');
    final custom = GameConfig(timeMax: 12, roundLimit: 7, difficulty: Difficulty.hard);
    app.lastConfig = custom;
    await tester.pumpWidget(LetrasApp(services: app));
    await settle(tester);
    await tapText(tester, 'Líder');
    await tester.enterText(find.byType(TextField), 'Boris');
    await settle(tester);
    await tapText(tester, 'CONTINUAR →');
    await tapText(tester, 'Normal');
    GameState saved() => GameState.fromJson(server.raw(server.codes.single)!['state'] as Map);
    expect(saved().config.toJson(), custom.toJson());

    // Al empezar se anotan las reglas de esta partida.
    app.lastConfig = null;
    for (final name in ['Ana', 'Beto']) {
      await tester.enterText(find.byType(TextField), name);
      await tapText(tester, '+');
    }
    await tapText(tester, 'SIGUIENTE →');
    await tapText(tester, 'SIGUIENTE →');
    await tapText(tester, 'JUGAR →');
    expect(saved().phase, Phase.waitingToDraw);
    expect(app.lastConfig?.toJson(), custom.toJson());
  });

  testWidgets('un doble toque en ✓ califica solo al jugador del turno', (tester) async {
    usePhone(tester);
    final server = MemoryServer();
    await tester.pumpWidget(LetrasApp(services: await services(server, 'lider')));
    await settle(tester);
    await tapText(tester, 'Líder');
    await tester.enterText(find.byType(TextField), 'Boris');
    await settle(tester);
    await tapText(tester, 'CONTINUAR →');
    await tapText(tester, 'Normal');
    for (final name in ['Ana', 'Beto', 'Caro']) {
      await tester.enterText(find.byType(TextField), name);
      await tapText(tester, '+');
    }
    await tapText(tester, 'SIGUIENTE →');
    await tapText(tester, 'SIGUIENTE →');
    await tapText(tester, 'JUGAR →');
    await tapText(tester, 'INICIAR');
    await tapText(tester, 'REVELAR');
    await tester.pump(const Duration(seconds: 2)); // se va el anuncio del turno
    GameState saved() => GameState.fromJson(server.raw(server.codes.single)!['state'] as Map);
    expect(saved().currentPlayer?.name, 'Ana');

    final ok = find.text('✓').hitTestable();
    await tester.tap(ok);
    await tester.pump(const Duration(milliseconds: 150));
    await tester.tap(ok);
    await settle(tester);
    expect(saved().currentPlayer?.name, 'Beto', reason: 'el segundo toque no cuenta');
    expect(saved().history, hasLength(1));

    // Pasado el momento, el toque vuelve a funcionar.
    await tapText(tester, '✓');
    expect(saved().currentPlayer?.name, 'Caro');
  });

  testWidgets('un jugador se une desde su celular y buzzea en Competencia', (tester) async {
    usePhone(tester);
    final server = MemoryServer();
    final host = await HostSession.create(
        backend: server.client('lider'), mode: GameMode.competition, leaderName: 'Boris', random: Random(1));

    await tester.pumpWidget(LetrasApp(services: await services(server, 'ana')));
    await settle(tester);
    await tapText(tester, 'Jugador');
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'Ana');
    await tester.enterText(fields.at(1), host.code.toLowerCase());
    await settle(tester);
    await snap('10_unirse');
    await tapText(tester, 'ENTRAR');

    expect(host.state.value.players.map((p) => p.name), ['Ana']);
    await snap('11_sala_espera');

    // Entra un segundo jugador y el líder parte.
    await server.client('beto').requestJoin(host.code, 'Beto');
    await settle(tester);
    for (final step in [host.start, host.draw, host.reveal]) {
      step();
      await settle(tester);
    }
    expect(host.state.value.phase, Phase.buzzerOpen);
    await snap('12_buzzer');

    await tapText(tester, '⚡');
    expect(host.state.value.phase, Phase.buzzed);
    expect(host.state.value.currentPlayer?.name, 'Ana');
    await snap('13_buzzeo');

    // Se cierra todo dentro de la prueba (el reloj simulado no corre después).
    await tester.pumpWidget(const SizedBox());
    unawaited(host.dispose());
    await settle(tester);
  });

  testWidgets('el líder ve un aviso si sus cambios no se guardan', (tester) async {
    usePhone(tester);
    final server = MemoryServer();
    await tester.pumpWidget(LetrasApp(services: await services(server, 'lider')));
    await settle(tester);
    await tapText(tester, 'Líder');
    await tester.enterText(find.byType(TextField), 'Boris');
    await settle(tester);
    await tapText(tester, 'CONTINUAR →');
    await tapText(tester, 'Normal');

    const aviso = SaveErrorBanner.errorText;
    expect(find.text(aviso), findsNothing);

    server.failWrites = true;
    await tester.enterText(find.byType(TextField), 'Ana');
    await tapText(tester, '+');
    expect(find.text(aviso), findsOneWidget);

    // Al volver la conexión, el siguiente guardado borra el aviso y sube el
    // estado completo (incluida Ana).
    server.failWrites = false;
    await tester.enterText(find.byType(TextField), 'Beto');
    await tapText(tester, '+');
    expect(find.text(aviso), findsNothing);
    final saved = GameState.fromJson(server.raw(server.codes.single)!['state'] as Map);
    expect(saved.players.map((p) => p.name), ['Ana', 'Beto']);
  });

  testWidgets('sin conexión, el líder ve el aviso y los cambios llegan al volver', (tester) async {
    usePhone(tester);
    final server = MemoryServer();
    await tester.pumpWidget(LetrasApp(services: await services(server, 'lider')));
    await settle(tester);
    await tapText(tester, 'Líder');
    await tester.enterText(find.byType(TextField), 'Boris');
    await settle(tester);
    await tapText(tester, 'CONTINUAR →');
    await tapText(tester, 'Normal');

    const aviso = SaveErrorBanner.offlineText;
    expect(find.text(aviso), findsNothing);

    // Sin conexión, Firebase no da error al guardar: el cambio queda en
    // espera. Igual hay que avisar.
    server.online = false;
    await settle(tester);
    expect(find.text(aviso), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Ana');
    await tapText(tester, '+');
    expect(find.text('Ana'), findsOneWidget, reason: 'el líder sigue jugando');
    GameState saved() => GameState.fromJson(server.raw(server.codes.single)!['state'] as Map);
    expect(saved().players, isEmpty);

    server.online = true;
    await settle(tester);
    expect(find.text(aviso), findsNothing);
    expect(saved().players.map((p) => p.name), ['Ana']);
  });

  testWidgets('sin conexión, cerrar la partida vuelve al inicio y la borra al volver', (tester) async {
    usePhone(tester);
    final server = MemoryServer();
    final app = await services(server, 'lider');
    await tester.pumpWidget(LetrasApp(services: app));
    await settle(tester);
    await tapText(tester, 'Líder');
    await tester.enterText(find.byType(TextField), 'Boris');
    await settle(tester);
    await tapText(tester, 'CONTINUAR →');
    await tapText(tester, 'Normal');
    final code = server.codes.single;

    // Un cambio queda en espera y, encima, se pide cerrar.
    server.online = false;
    await tester.enterText(find.byType(TextField), 'Ana');
    await tapText(tester, '+');
    await tester.binding.handlePopRoute();
    await settle(tester);
    await tapText(tester, 'Cerrar partida');

    expect(find.text('EL JUEGO DE CARTAS'), findsOneWidget, reason: 'no se queda esperando la conexión');
    expect(find.text('Sin conexión: la partida se borrará cuando vuelva.'), findsOneWidget);
    expect(app.leaderCode, isNull);
    expect(find.textContaining('Retomar'), findsNothing);
    expect(server.codes, [code]);

    server.online = true;
    await settle(tester);
    expect(server.codes, isEmpty);
  });

  testWidgets('sin conexión, los comentarios no quedan "enviando" para siempre', (tester) async {
    usePhone(tester);
    final server = MemoryServer();
    await tester.pumpWidget(LetrasApp(services: await services(server, 'ana')));
    await settle(tester);
    await tapText(tester, '💬 Comentarios');
    await tester.enterText(find.byType(TextField).last, 'Me gusta');
    await settle(tester);

    server.online = false;
    await tapText(tester, 'ENVIAR');
    await tester.pump(const Duration(seconds: 11));
    expect(find.text('Sin conexión: se enviará cuando vuelva.'), findsOneWidget);
    expect(find.text('Me gusta'), findsOneWidget, reason: 'el texto no se borra');

    // Queda en espera y se envía al volver la conexión.
    server.online = true;
    await settle(tester);
    expect(server.feedback.map((f) => f['text']), ['Me gusta']);
  });

  testWidgets('modo Escrito: el jugador escribe en vertical y ve el resultado', (tester) async {
    usePhone(tester);
    final server = MemoryServer();
    final host = await HostSession.create(
      backend: server.client('lider'),
      mode: GameMode.writing,
      leaderName: 'Boris',
      config: GameConfig(difficulty: Difficulty.hard),
      random: Random(3),
      dictionary: anyWord,
    );

    await tester.pumpWidget(LetrasApp(services: await services(server, 'ana')));
    await settle(tester);
    await tapText(tester, 'Jugador');
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'Ana');
    await tester.enterText(fields.at(1), host.code);
    await settle(tester);
    await tapText(tester, 'ENTRAR');
    expect(AppOrientation.portraitAllowed.value, isTrue, reason: 'el jugador del modo Escrito va en vertical');

    // El celular gira.
    usePhone(tester, portraitPhone);
    await settle(tester);
    expect(find.text('Gira tu celular'), findsNothing);
    await server.client('beto').requestJoin(host.code, 'Beto');
    await server.client('caro').requestJoin(host.code, 'Caro');
    await settle(tester);
    await snap('14_escrito_sala');

    for (final step in [host.start, host.draw, host.reveal]) {
      step();
      await settle(tester);
    }
    final s = host.state.value;
    expect(s.phase, Phase.writing);
    expect(find.text('ENVIAR'), findsOneWidget);
    // Caro responde primero (mal).
    server.now = () => t0 + 3000;
    await server.client('caro').submitAnswer(host.code, s.round, 'XXXX');
    await settle(tester);
    expect(find.text('Respondieron 1 de 3'), findsOneWidget);
    await snap('15_escrito_escribir');

    final answer = correctAnswer(s.hand);
    server.now = () => t0 + 6000;
    await tester.enterText(find.byType(TextField), answer.toLowerCase());
    await tapText(tester, 'ENVIAR');
    expect(find.text('ENVIADA ✓'), findsOneWidget);
    expect(find.text(answer), findsOneWidget);
    await snap('16_escrito_enviada');

    // Beto responde y se cierra la ronda.
    server.now = () => t0 + 8000;
    await server.client('beto').submitAnswer(host.code, s.round, answer);
    await settle(tester);
    final end = host.state.value;
    expect(end.phase, Phase.waitingToDraw);
    expect(end.roundResults.map((r) => (r.playerId, r.verdict.ok)), [('caro', false), ('ana', true), ('beto', true)]);
    expect(find.text('RESULTADOS · RONDA 1'), findsOneWidget);
    await snap('17_escrito_resultado_jugador');

    await tester.pumpWidget(const SizedBox());
    unawaited(host.dispose());
    await settle(tester);
    expect(AppOrientation.portraitAllowed.value, isFalse, reason: 'al salir vuelve a horizontal');
  });

  testWidgets('modo Escrito: el líder configura, ve quién respondió y los resultados', (tester) async {
    usePhone(tester);
    final server = MemoryServer();
    await tester.pumpWidget(LetrasApp(services: await services(server, 'lider')));
    await settle(tester);
    await tapText(tester, 'Líder');
    await tester.enterText(find.byType(TextField), 'Boris');
    await settle(tester);
    await tapText(tester, 'CONTINUAR →');
    await tapText(tester, 'Escrito');

    final code = server.codes.single;
    for (final (uid, name) in [('ana', 'Ana'), ('beto', 'Beto'), ('caro', 'Caro')]) {
      await server.client(uid).requestJoin(code, name);
    }
    await settle(tester);
    expect(find.text('3 conectados · se unen con su dispositivo'), findsOneWidget);
    await tapText(tester, 'SIGUIENTE →');
    expect(find.text('TIEMPO PARA ESCRIBIR'), findsOneWidget);
    await tapText(tester, 'RAPIDEZ');
    await snap('18_escrito_config');
    await tapText(tester, 'SIGUIENTE →');
    await tapText(tester, 'JUGAR →');
    await tapText(tester, 'INICIAR');
    await tapText(tester, 'REVELAR');

    final round = GameState.fromJson(server.raw(code)!['state'] as Map);
    expect(round.phase, Phase.writing);
    expect(round.config.scoring, WritingScoring.speed);
    server.now = () => t0 + 4000;
    await server.client('beto').submitAnswer(code, round.round, correctAnswer(round.hand));
    await tester.pump(const Duration(seconds: 2)); // se va el anuncio "¡A ESCRIBIR!"
    expect(find.text('CERRAR RONDA'), findsOneWidget);
    expect(find.text('✍✓'), findsOneWidget);
    await snap('19_escrito_lider_escribiendo');

    server.now = () => t0 + 9000;
    await server.client('ana').submitAnswer(code, round.round, 'gato perro');
    await settle(tester);
    await tapText(tester, 'CERRAR RONDA'); // Caro no respondió
    expect(find.text('RESULTADOS · RONDA 1'), findsOneWidget);
    expect(find.text('ROBAR'), findsOneWidget);
    await snap('20_escrito_lider_resultados');

    await tester.pumpWidget(const SizedBox());
    await settle(tester);
  });
}
