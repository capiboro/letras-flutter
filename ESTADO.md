# LETRAS en Flutter: dónde quedamos

Última actualización: 2026-12-18.

## Plan

| Paso | Estado |
|---|---|
| 1. Herramientas (Flutter, Android SDK, Java) | Hecho |
| 2. Modelo del juego con pruebas (`lib/game/`) | Hecho |
| 3. Firebase y reglas de seguridad (`lib/online/`, `firebase/`) | Hecho; reglas de transición publicadas |
| 4. Pantallas (`lib/ui/`, `lib/app.dart`) | Hecho y probado: Normal en celular Android contra Firebase real; Normal y Competencia (3 ventanas) en web contra emuladores |
| 5. GitHub Actions: generar la APK y publicar la web | Hecho: flujo `.github/workflows/publicar.yml`; versión 6 publicada el 2026-12-18 |
| 6. Modo Escrito, vista para TV y aviso de versión | Hecho y publicado, con pruebas; falta probarlo en dispositivos reales |

## Arreglos del 2026-12-18, segunda parte (pendientes #1 y #11), sin publicar

- **#1 Copia vieja del líder:** el inicio ya no abre una `HostSession` para ofrecer "Retomar"
  (`HostSession.isResumable` solo lee). La sesión se abre al tocar el botón, con los datos del
  momento. Antes, dos revisiones seguidas dejaban una sesión vieja escuchando que podía guardar
  su estado encima de la partida. Si al tocar ya no existe: "Esa partida ya no existe."
- **#11 Menores:**
  - Pantalla encendida para líder, jugadores y TV mientras la partida está abierta
    (`ScreenAwake`, con cuenta para que una pantalla no apague la de otra).
  - El líder parte con las reglas de su última partida (se anotan al tocar JUGAR,
    `AppServices.lastConfig`).
  - Tildes "combinadas" (tilde escrita como signo aparte): N + tilde es Ñ; las demás se quitan.
  - Fuera `cupertino_icons`; README con el juego, los enlaces y los comandos.
- Verificado: `flutter analyze` sin observaciones, `flutter test` 166 OK (la prueba del inicio
  falla con el código anterior: agregaba al jugador sin que el líder retomara).

## Arreglos del 2026-12-18 (pendientes #2, #4, #5, #6 y #10), publicados en la versión 6

- **#4 Turnos en Normal:** cada ronda la empieza el siguiente jugador (ronda 1 el primero de
  la lista, ronda 2 el segundo…). `GameState.nextPlayer` dice quién sigue. No cambia lo que se
  guarda en Firebase: quién parte se calcula con el número de ronda.
- **#5 Doble toque:** después de ✓, ☠ o elegir ganador del Duelo, la pantalla ignora los
  toques por 0,7 s (`_GameScreenState.judgeCooldown`).
- **#6 Mensajes:** los de `GameRuleException` ya no muestran fases ni ids ("Eso no se puede
  hacer en este momento", "Ese jugador ya no está en la partida"). El detalle técnico va en
  `detail` y en los registros (`debugPrint`).
- **#2 Salir al unirse:** al salir (durante "Buscando…" o desde la sala de espera), el jugador
  borra su pedido en `joins/` (`GameBackend.withdrawJoin`; las reglas ya lo permitían). Antes
  de empezar, el líder saca de la lista a quien entró desde su celular y ya no tiene pedido.
  Después de empezar se queda (eso es el pendiente #3).
- **#10 Publicación:** `paths-ignore` en el flujo: un push que solo cambia `*.md`, `docs/` o
  `.vscode/` no publica una APK. Con eso ya no hace falta guardar los commits de documentación.
- Verificado: `flutter analyze` sin observaciones, `flutter test` 162 OK (las pruebas del doble
  toque y de la rotación fallan sin el arreglo), reglas de Firebase 92 OK.
- **Falta probar en el celular:** que el líder vea partir a otro jugador en la ronda 2; que un
  jugador que entra y sale de la sala de espera desaparezca de la lista del líder.

## Revisión completa del 2026-12-17: dos arreglos, publicados en la versión 5

- **Girar a vertical hacía perder la partida en pantalla:** `LandscapeGuard` reemplazaba toda
  la app por el aviso "Gira tu celular" y, al volver a horizontal, quedaba en el inicio. Pasaba
  en la web en celulares y al jugador del modo Escrito al terminar (no veía el resumen final).
  Ahora el aviso tapa la app sin sacarla. Pruebas: `test/landscape_guard_test.dart`.
- **Sin conexión:** Firebase no da error al guardar; deja el cambio en espera hasta que vuelve
  la conexión. Por eso el aviso rojo del líder nunca aparecía por falta de conexión, "Cerrar
  partida" se quedaba pegado y Comentarios quedaba "enviando". Ahora la app escucha
  `.info/connected` (`GameBackend.connected`): el líder ve "Sin conexión: los cambios se
  guardarán al volver", cerrar vuelve al inicio sin esperar (con conexión, máximo 5 s) y
  Comentarios avisa a los 10 s. El servidor simulado de las pruebas ahora deja las escrituras
  en espera sin conexión, como Firebase.
- Verificado: `flutter analyze` sin observaciones, `flutter test` 156 OK (las nuevas fallan
  sin el arreglo), reglas de Firebase OK.
- **Falta probar en el celular:** partida abierta → modo avión → ver el aviso → agregar un
  jugador → quitar el modo avión → el jugador aparece en los demás celulares. Y en el modo
  Escrito, que el jugador vea el resumen final.

### Pendientes de esa revisión (para decidir)

Hechos el 2026-12-18: #1, #2, #4, #5, #6, #10 y #11 (ver arriba). Quedan #3, #7, #8 y #9.

Propuesta para la próxima sesión (Boris aún no la confirma):
- **#8:** quitar de las reglas el borrado de partidas de más de 2 horas (la app no lo usa;
  solo serviría para borrar una partida ajena). Hay que publicar las reglas.
- **#3:** marcar al jugador como "se fue" (conserva sus puntos, se salta en los turnos y el
  modo Escrito no lo espera), desde el marcador del líder.
- **#7:** dejarlo como riesgo conocido por ahora.

1. Puede quedar una segunda copia de la partida del líder con datos viejos si se vuelve al
   inicio mientras se revisa si hay una partida para retomar (red lenta); al llegar un pedido
   para unirse, guarda su estado viejo encima.
2. Unirse: si el jugador sale mientras dice "Buscando…", igual queda agregado.
3. No se puede sacar a un jugador después de empezar; en Escrito, si alguien se va, cada
   ronda espera el reloj completo.
4. En Normal, cada ronda la empieza el mismo jugador.
5. Doble toque en ✓ o ☠ califica también al siguiente jugador.
6. Mensajes técnicos en pantalla ("No se puede en faceDown…").
7. Cualquiera con el código puede leer el mazo y las cartas boca abajo en Firebase.
8. Una partida de más de 2 horas la puede borrar cualquiera con el código (la regla mira
   `createdAt` y la revancha lo conserva).
9. Confirmar en Google Cloud la clave web (`capiboro.github.io`) y la restricción de la clave
   de Android.
10. `paths-ignore` en el flujo de publicación para que los cambios solo de documentación no
    publiquen una APK.
11. Menores: pantalla encendida para los jugadores, recordar la configuración del líder,
    tildes "combinadas" de algunos teclados, `cupertino_icons` sin uso, README de plantilla.

## Avances del 2026-12-07 (tarde), publicados

- **Mazo con R** (6 cartas por color) y **selector de dificultad** de vuelta: decide cuántos
  efectos trae cada mano (2 a 5). El paso 2 de configuración se llama ahora "Reglas".
- **Anuncio del turno** en grande y pantalla de efectos más cómoda.
- **Modo Escrito** (diseño en `docs/modo-escrito.md`): revisión automática con diccionario
  RLA-ES (`tool/build_dictionary.py` + `tool/palabras_extra.txt`), tres formas de puntaje,
  respuestas privadas en `answers/{código}` hasta cerrar la ronda, pantallas del jugador
  (vertical), del líder y configuración.
- **Vista para TV**: sala con QR, juego y resultados en grande; la pantalla no se apaga.
- **Bots** para probar con los emuladores: `firebase/scripts/bots.js`.
- **Aviso de versión nueva**: la publicación deja `apk.json` junto a `letras.apk`; la app
  avisa si hay una versión mayor y ACTUALIZAR abre la descarga.
- Verificado al cierre: `flutter analyze` sin observaciones, `flutter test` 137 OK,
  reglas de Firebase 76 OK.
- Publicado: push a `main` (la ejecución de GitHub Actions terminó bien; APK número 2) y
  `database.rules.transicion.json` publicada en Firebase con `answers/`. Antes se respaldaron
  las reglas anteriores, que eran idénticas a la versión de transición de `c5c7667`.
- Versión 3 (2026-12-07): las acciones del flujo pasaron a Node 24 (checkout v7, setup-java v6,
  upload-artifact v7, upload-pages-artifact v5, deploy-pages v5), porque GitHub dejó Node 20
  en desuso. La ejecución terminó bien y sin ese aviso; `apk.json` indica `"build": 3`.

## Correcciones del 2026-12-07 (noche), publicadas en la versión 4

- **Partidas abandonadas:** la "limpieza de 2 horas" no existía (nadie puede listar las
  partidas para borrarlas). Ahora cada celular anota las partidas que crea (`hostedCodes`) y,
  al volver al inicio, borra las que ya no puede retomar, con sus respuestas. Quedan sin
  borrar solo las de líderes que no vuelven a abrir la app, y las anteriores a este cambio.
- **`analytics/` y `feedback/`:** solo aceptan los campos conocidos (formato del juego nuevo y
  del HTML), con tipo y largo acotados. `test/online/rules_fields_test.dart` avisa si la app
  envía un campo que las reglas rechazarían. No se puede limitar la cantidad de registros.
- Verificado: `flutter test` 150 OK, reglas 90 OK (incluye el hueco que encontró la revisión
  de seguridad: `scores` y `activeEffects` no aceptan un valor suelto).
- 2026-12-08: reglas de transición publicadas en Firebase, APK número 4 publicada, y borradas
  a mano las 4 partidas abandonadas que había (DCJN, MPBQ, QTET, W76T). Respaldos de las reglas
  anteriores y de esas partidas en `C:\Users\khowl\letras-respaldos\2026-12-08\`.

## Paso 5 (2026-12-07)

- Repositorio **nuevo** (Boris lo decidió); `letras-juego` sigue con el HTML.
- Clave de firma en `C:\Users\khowl\letras-firma\` (ver su `LEEME.txt`), fuera del proyecto.
  `android/key.properties` apunta a ella; Gradle firma con ella si el archivo existe.
  Huella SHA-256: `2A:00:FD:B7:…:41:8C`.
- El flujo corre las pruebas en Windows (las capturas se generaron en Windows), arma la APK
  firmada (número de compilación = número de ejecución) y publica la web en GitHub Pages con
  `letras.apk` al lado. `WEB_URL` y `--base-href` salen del nombre del repositorio.
- Licencia de Tinos agregada; corregido el año de Arimo (2020, según la fuente).
- Repositorio: https://github.com/capiboro/letras-flutter (público). Secretos de firma
  cargados y Pages activado con "GitHub Actions" (hecho con `gh`, sesión de capiboro).
- Web: https://capiboro.github.io/letras-flutter/ · APK: https://capiboro.github.io/letras-flutter/letras.apk
- Falta: permitir `capiboro.github.io` en la clave web de Firebase (Google Cloud > Credenciales).
- Revisión de seguridad pendiente: validar formato y tamaño en `analytics/` y `feedback/`
  (hoy aceptan cualquier dato); `sessions/` queda abierta hasta retirar el HTML.
- La APK firmada con la clave nueva no se instala encima de la de prueba: desinstalar una vez.

## Lo próximo

1. 2026-12-07: Boris probó en su Android como líder, con 2 jugadores, varias partidas
   Normal: sin errores visibles.
   - Pero el líder no veía los errores de guardado: `HostSession.saveError` no se mostraba
     en pantalla, así que esa prueba confirma la creación de la partida en Firebase,
     no cada guardado. Se agregó `SaveErrorBanner` (aviso rojo arriba) y su prueba.
     APK nueva compilada.
2. Prueba en este PC con la web contra los emuladores (`flutter build web --dart-define=EMULATOR=127.0.0.1`,
   emuladores con `npx firebase emulators:start --only database,auth --project demo-letras` usando JDK 21,
   y `python -m http.server 8080` en `build/web`). Cada jugador necesita un navegador distinto
   (o una ventana incógnito), porque la sesión anónima se comparte por navegador.
   - Unirse desde otro navegador: funcionó.
   - **Error encontrado y arreglado:** en la web, el líder no podía agregar jugadores a mano.
     El id usaba `nextInt(1 << 32)`, y en JavaScript `1 << 32` da 0. Ahora el id se arma
     letra por letra. Los errores inesperados ya no pasan en silencio: se muestran en pantalla.
     Boris lo confirmó en el navegador: ya agrega jugadores.
   - Las pruebas en Chrome (`flutter test --platform chrome`) se cuelgan: falta una forma de
     probar en la web lo que difiere de Android.
   - La clave web real no acepta `localhost` ("No se pudo conectar"). Agregar en Google Cloud
     las páginas permitidas (localhost y donde se publique la web) en el paso 5.
3. Instalar la APK nueva y probar Competencia con dos dispositivos: el segundo se une
   con el código y buzzea. Es la primera prueba real de `GuestSession` contra Firebase,
   y de paso confirma que los guardados del líder llegan.

## Pendientes y decisiones

- Probar el modo Escrito y la vista para TV en dispositivos reales.
- Cuando se retire el juego HTML: publicar `firebase/database.rules.json` (las reglas finales).

## Datos útiles

- Flutter en `C:\src\flutter`. Flutter compila Android con el JDK 21 de `C:\src\jdk-21`
  (`flutter config --jdk-dir`), porque la revisión de Android lo exige.
- Comandos:
  - Pruebas: `flutter test`
  - Revisar el código: `flutter analyze`
  - Reglas de Firebase: `cd firebase && npm test`
- Si cambia el diseño, regenerar las capturas de referencia:
  `flutter test test/widget_test.dart --update-goldens`. Se guardan en `test/goldens/`.
- Para usar los emuladores de Firebase: `--dart-define=EMULATOR=127.0.0.1`.
