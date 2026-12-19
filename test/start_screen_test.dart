import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:letras/app.dart';
import 'package:letras/game/game.dart';
import 'package:letras/online/host_session.dart';
import 'package:letras/ui/services.dart';
import 'package:letras/ui/sfx.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'online/memory_backend.dart';
import 'widget_test.dart' show anyWord, settle, tapText, usePhone;

void main() {
  testWidgets('al abrir el inicio borra las partidas abandonadas y conserva la que se retoma',
      (tester) async {
    Sfx.enabled = false;
    usePhone(tester);
    final server = MemoryServer();
    final me = server.client('yo');
    Future<String> newGame() async {
      final h = await HostSession.create(
          backend: me, mode: GameMode.normal, leaderName: 'Boris', random: Random(server.codes.length));
      await h.dispose(); // salió sin cerrar
      return h.code;
    }

    // Fuera del reloj simulado: cerrar la escucha de una sesión necesita el real.
    final (old1, old2, current, gone) = (await tester.runAsync(
        () async => (await newGame(), await newGame(), await newGame(), await newGame())))!;
    server.dropGameKeepingAnswers(gone);
    SharedPreferences.setMockInitialValues({
      'leaderCode': current,
      'hostedCodes': [old1, old2, current, gone],
    });
    final services = AppServices(
      backend: me,
      prefs: await SharedPreferences.getInstance(),
      random: Random(1),
      dictionary: anyWord,
      updateCheck: () async => null,
    );
    await tester.pumpWidget(LetrasApp(services: services));
    await settle(tester);

    expect(server.codes, [current]);
    expect(services.hostedCodes, [current]);
  });

  testWidgets('el inicio ofrece retomar sin abrir la partida; se abre al tocar', (tester) async {
    Sfx.enabled = false;
    usePhone(tester);
    final server = MemoryServer();
    final me = server.client('yo');
    final code = (await tester.runAsync(() async {
      final h = await HostSession.create(
          backend: me, mode: GameMode.normal, leaderName: 'Boris', random: Random(1));
      h.addLocalPlayer('Uno');
      await h.dispose(); // salió sin cerrar
      return h.code;
    }))!;
    SharedPreferences.setMockInitialValues({'leaderCode': code, 'hostedCodes': [code]});
    final services = AppServices(
      backend: me,
      prefs: await SharedPreferences.getInstance(),
      random: Random(1),
      dictionary: anyWord,
      updateCheck: () async => null,
    );
    await tester.pumpWidget(LetrasApp(services: services));
    await settle(tester);
    expect(find.text('▶ Retomar partida $code'), findsOneWidget);

    // Antes, el inicio dejaba una sesión del líder escuchando: con datos
    // viejos, podía guardarlos encima de la partida al llegar este pedido.
    await server.client('ana').requestJoin(code, 'Ana');
    await settle(tester);
    expect(server.record(code)!.state.players.map((p) => p.name), ['Uno'],
        reason: 'desde el inicio nadie guarda la partida');

    await tapText(tester, '▶ Retomar partida $code');
    expect(find.text('CÓDIGO DE SESIÓN'), findsOneWidget);
    expect(server.record(code)!.state.players.map((p) => p.name), ['Uno', 'Ana']);
  });

  testWidgets('si la partida ya no existe al tocar Retomar, avisa y no la ofrece más', (tester) async {
    Sfx.enabled = false;
    usePhone(tester);
    final server = MemoryServer();
    final me = server.client('yo');
    final code = (await tester.runAsync(() async {
      final h = await HostSession.create(
          backend: me, mode: GameMode.normal, leaderName: 'Boris', random: Random(1));
      await h.dispose();
      return h.code;
    }))!;
    SharedPreferences.setMockInitialValues({'leaderCode': code, 'hostedCodes': [code]});
    final services = AppServices(
      backend: me,
      prefs: await SharedPreferences.getInstance(),
      random: Random(1),
      dictionary: anyWord,
      updateCheck: () async => null,
    );
    await tester.pumpWidget(LetrasApp(services: services));
    await settle(tester);
    await me.deleteGame(code); // por ejemplo, desde otro celular con la misma cuenta
    await tapText(tester, '▶ Retomar partida $code');
    expect(find.text('Esa partida ya no existe.'), findsOneWidget);
    expect(find.textContaining('Retomar'), findsNothing);
    expect(services.leaderCode, isNull);
  });
}
