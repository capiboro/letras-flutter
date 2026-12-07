import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:letras/app.dart';
import 'package:letras/ui/app_update.dart';
import 'package:letras/ui/services.dart';
import 'package:letras/ui/sfx.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'online/memory_backend.dart';
import 'widget_test.dart' show anyWord, settle, usePhone;

const web = 'https://capiboro.github.io/letras-flutter/';

MockClient serving(String body, {int status = 200}) => MockClient((req) async {
      expect(req.url.path, '/letras-flutter/apk.json');
      return http.Response(body, status);
    });

Future<AppUpdate?> check(MockClient client, {int current = 10, bool android = true, String url = web}) =>
    checkApkUpdate(webUrl: url, currentBuild: current, isAndroid: android, client: client);

void main() {
  group('revisión de versión nueva', () {
    test('avisa si la publicada es mayor', () async {
      final u = await check(serving('{"build": 12, "apk": "letras.apk"}'));
      expect(u?.build, 12);
      expect(u?.url.toString(), '${web}letras.apk');
    });

    test('no avisa si es la misma o anterior', () async {
      expect(await check(serving('{"build": 10}')), isNull);
      expect(await check(serving('{"build": 9}')), isNull);
    });

    test('ignora errores: sin archivo, JSON raro o sin conexión', () async {
      expect(await check(serving('no existe', status: 404)), isNull);
      expect(await check(serving('[1,2]')), isNull);
      expect(await check(serving('{"build": "x"}')), isNull);
      expect(await check(MockClient((_) async => throw http.ClientException('sin red'))), isNull);
    });

    test('no revisa en la web ni en compilaciones locales', () async {
      final never = MockClient((_) async => fail('no debía consultar'));
      expect(await check(never, android: false), isNull);
      expect(await check(never, current: 0), isNull);
      expect(await check(never, url: ''), isNull);
    });
  });

  testWidgets('el inicio muestra el aviso de versión nueva', (tester) async {
    Sfx.enabled = false;
    usePhone(tester);
    SharedPreferences.setMockInitialValues({});
    final services = AppServices(
      backend: MemoryServer().client('yo'),
      prefs: await SharedPreferences.getInstance(),
      random: Random(1),
      dictionary: anyWord,
      updateCheck: () async => AppUpdate(build: 12, url: Uri.parse('${web}letras.apk')),
    );
    await tester.pumpWidget(LetrasApp(services: services));
    await settle(tester);
    expect(find.text('⬆ Hay una versión nueva de LETRAS'), findsOneWidget);
    expect(find.text('ACTUALIZAR'), findsOneWidget);
  });
}
