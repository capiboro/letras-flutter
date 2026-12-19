# LETRAS

Juego de cartas de letras para grupos, en Flutter (Android y web), con partidas en línea
sobre Firebase Realtime Database.

- **Jugar en la web:** https://capiboro.github.io/letras-flutter/
- **Descargar la APK (Android):** https://capiboro.github.io/letras-flutter/letras.apk

## Cómo se juega

El líder crea una partida desde su celular y los demás se unen con el código de 4 letras
(o el QR). Hay tres modos:

- **Normal:** turnos por jugador; el líder marca ✓ o ☠.
- **Competencia:** el primero que presiona el buzzer responde.
- **Escrito:** todos escriben su palabra y la app la revisa con un diccionario.

También hay una vista para TV (espectador) con el juego en grande.

## Desarrollo

Requiere Flutter (y el JDK 21 para compilar Android).

| Tarea | Comando |
|---|---|
| Pruebas | `flutter test` |
| Revisar el código | `flutter analyze` |
| Reglas de Firebase | `cd firebase && npm test` |
| Regenerar capturas de referencia | `flutter test test/widget_test.dart --update-goldens` |
| Usar los emuladores de Firebase | `--dart-define=EMULATOR=127.0.0.1` |

Carpetas:

- `lib/game/`: modelo del juego (sin Flutter ni Firebase), con pruebas en `test/game/`.
- `lib/online/`: sesiones del líder y de los jugadores, y el acceso a Firebase.
- `lib/ui/`: pantallas.
- `firebase/`: reglas de seguridad y sus pruebas.
- `tool/`: armado del diccionario del modo Escrito.

Cada push a `main` que cambia código corre las pruebas y publica la APK y la web con
GitHub Actions (`.github/workflows/publicar.yml`). El estado del proyecto y lo pendiente
están en [ESTADO.md](ESTADO.md).
