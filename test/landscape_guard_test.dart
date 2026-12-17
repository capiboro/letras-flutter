// El aviso "Gira tu celular" tapa el juego, pero no lo saca de la pantalla:
// antes lo reemplazaba y, al girar de vuelta, la app quedaba en el inicio.
import 'package:flutter_test/flutter_test.dart';
import 'package:letras/ui/common.dart';
import 'package:material_ui/material_ui.dart';

const horizontal = Size(844, 390);
const vertical = Size(390, 844);

void main() {
  tearDown(() => AppOrientation.portraitAllowed.value = false);

  /// Abre la app con una pantalla de "partida" encima del inicio.
  Future<void> openGame(WidgetTester tester, Size size) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      builder: (context, child) => LandscapeGuard(child: child!),
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () => Navigator.push(
              context, MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Text('PARTIDA')))),
          child: const Text('INICIO'),
        ),
      ),
    ));
    await tester.tap(find.text('INICIO'));
    await tester.pumpAndSettle();
    expect(find.text('PARTIDA'), findsOneWidget);
  }

  Future<void> rotate(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    await tester.pumpAndSettle();
  }

  testWidgets('girar a vertical y de vuelta conserva la partida (web)', (tester) async {
    await openGame(tester, horizontal);

    await rotate(tester, vertical);
    expect(find.text('Gira tu celular'), findsOneWidget);
    expect(find.text('PARTIDA').hitTestable(), findsNothing, reason: 'el aviso la tapa');

    await rotate(tester, horizontal);
    expect(find.text('Gira tu celular'), findsNothing);
    expect(find.text('PARTIDA').hitTestable(), findsOneWidget);
  });

  testWidgets('al terminar el modo Escrito, volver a horizontal conserva la pantalla', (tester) async {
    // El jugador del modo Escrito juega vertical.
    AppOrientation.portraitAllowed.value = true;
    await openGame(tester, vertical);
    expect(find.text('Gira tu celular'), findsNothing);

    // Termina la partida: se vuelve a pedir horizontal, pero el celular tarda
    // un momento en girar y entretanto se ve el aviso.
    AppOrientation.portraitAllowed.value = false;
    await tester.pumpAndSettle();
    expect(find.text('Gira tu celular'), findsOneWidget);

    await rotate(tester, horizontal);
    expect(find.text('PARTIDA').hitTestable(), findsOneWidget);
  });

  testWidgets('mientras está tapado, el juego no recibe toques', (tester) async {
    var taps = 0;
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = vertical;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      builder: (context, child) => LandscapeGuard(child: child!),
      home: Scaffold(body: SizedBox.expand(child: GestureDetector(onTap: () => taps++))),
    ));
    await tester.tapAt(const Offset(195, 600));
    expect(taps, 0);
  });
}
