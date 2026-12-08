import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:letras/app.dart';
import 'package:letras/game/game.dart';
import 'package:letras/online/host_session.dart';
import 'package:letras/ui/services.dart';
import 'package:letras/ui/sfx.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'online/memory_backend.dart';
import 'widget_test.dart' show anyWord, settle, usePhone;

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
}
