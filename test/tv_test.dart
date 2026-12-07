// Vista para TV (espectador), con capturas de referencia en test/goldens/.
// Para regenerarlas: flutter test test/tv_test.dart --update-goldens
import 'dart:async';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:letras/app.dart';
import 'package:letras/game/game.dart';
import 'package:letras/online/guest_session.dart';
import 'package:letras/online/host_session.dart';
import 'package:letras/ui/screens/game_screen.dart' show TurnBanner;
import 'package:letras/ui/screens/tv_screen.dart';
import 'package:letras/ui/sfx.dart';
import 'package:material_ui/material_ui.dart';

import 'game/helpers.dart' show t0;
import 'online/memory_backend.dart';
import 'widget_test.dart' show anyWord, correctAnswer, loadFonts, services, settle, snap, tapText;

/// TV Full HD.
const tv = Size(1920, 1080);

void useTv(WidgetTester tester) {
  tester.view.physicalSize = tv;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Future<void> run(WidgetTester tester, List<void Function()> steps) async {
  for (final step in steps) {
    step();
    await settle(tester);
  }
}

void main() {
  setUpAll(() async {
    Sfx.enabled = false;
    await loadFonts();
  });

  testWidgets('el espectador ve la vista TV en el modo Normal', (tester) async {
    useTv(tester);
    final server = MemoryServer();
    final host = await HostSession.create(
      backend: server.client('lider'),
      mode: GameMode.normal,
      leaderName: 'Boris',
      config: GameConfig(difficulty: Difficulty.hard),
      random: Random(5),
    );
    for (final n in ['Ana', 'Beto', 'Caro', 'Dani']) {
      host.addLocalPlayer(n);
    }

    await tester.pumpWidget(LetrasApp(services: await services(server, 'tele')));
    await settle(tester);
    await tapText(tester, 'Espectador');
    await tester.enterText(find.byType(TextField).first, host.code);
    await settle(tester);
    await tapText(tester, 'ENTRAR');
    expect(find.byType(TvScreen), findsOneWidget);
    expect(find.text(host.code), findsOneWidget);
    expect(find.text('El líder agrega a los jugadores'), findsOneWidget);

    await run(tester, [host.start, host.draw, host.reveal]);
    expect(find.byType(TurnBanner), findsOneWidget, reason: 'anuncia el turno en grande');
    await tester.pump(const Duration(seconds: 2));
    host.judge(correct: true);
    await settle(tester);
    expect(find.text('TURNO DE BETO'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    await snap('21_tv_normal_turno');

    await tester.pumpWidget(const SizedBox());
    unawaited(host.dispose());
    await settle(tester);
  });

  testWidgets('vista TV en el modo Escrito: sala con QR, ronda y resultados', (tester) async {
    useTv(tester);
    final server = MemoryServer();
    final host = await HostSession.create(
      backend: server.client('lider'),
      mode: GameMode.writing,
      leaderName: 'Boris',
      config: GameConfig(difficulty: Difficulty.hard, scoring: WritingScoring.speed),
      random: Random(3),
      dictionary: anyWord,
    );
    final watcher = await GuestSession.join(backend: server.client('tele'), code: host.code);
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      home: TvScreen(session: watcher, joinLink: 'https://capiboro.github.io/letras-flutter/?code=${host.code}'),
    ));
    for (final (uid, n) in [('ana', 'Ana'), ('beto', 'Beto'), ('caro', 'Caro'), ('dani', 'Dani')]) {
      await server.client(uid).requestJoin(host.code, n);
    }
    await settle(tester);
    expect(find.text('JUGADORES · 4'), findsOneWidget);
    await snap('22_tv_sala');

    await run(tester, [host.start, host.draw, host.reveal]);
    final s = host.state.value;
    server.now = () => t0 + 3000;
    await server.client('beto').submitAnswer(host.code, s.round, correctAnswer(s.hand));
    server.now = () => t0 + 5000;
    await server.client('caro').submitAnswer(host.code, s.round, 'xxxx');
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('2/4 RESPONDIERON'), findsOneWidget);
    await snap('23_tv_escrito_escribiendo');

    server.now = () => t0 + 8000;
    await server.client('ana').submitAnswer(host.code, s.round, correctAnswer(s.hand));
    await server.client('dani').submitAnswer(host.code, s.round, 'gato perro');
    await settle(tester);
    expect(find.text('RESULTADOS · RONDA 1'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4)); // las filas aparecen una a una
    await snap('24_tv_escrito_resultados');

    // También sirve en pantallas chicas (tablet, celular horizontal) sin desbordarse.
    for (final size in const [Size(1280, 800), Size(844, 390), Size(390, 844)]) {
      tester.view.physicalSize = size;
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull, reason: 'pantalla $size');
    }

    await tester.pumpWidget(const SizedBox());
    unawaited(watcher.leave());
    unawaited(host.dispose());
    await settle(tester);
  });
}
