import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // El juego es horizontal y a pantalla completa (como el HTML).
  await SystemChrome.setPreferredOrientations(
      [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);

  // Licencias de las fuentes (aparecen en la pantalla de licencias).
  LicenseRegistry.addLicense(() async* {
    for (final (font, file) in [('Gelasio', 'gelasio'), ('Arimo', 'arimo'), ('Cousine', 'cousine'), ('Tinos', 'tinos')]) {
      yield LicenseEntryWithLineBreaks([font], await rootBundle.loadString('assets/fonts/OFL-$file.txt'));
    }
    yield LicenseEntryWithLineBreaks(
        ['Diccionario RLA-ES'], await rootBundle.loadString('assets/dictionary/LICENCIA.txt'));
  });

  runApp(const LetrasApp());
}
