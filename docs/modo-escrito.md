# Modo Escrito: diseño

Estado: **construido** (2026-12-07), con pruebas. Falta probarlo en dispositivos reales.
Las cuatro propuestas de abajo quedaron implementadas tal como se describen.

## Idea

Todos los jugadores escriben su palabra en el celular al mismo tiempo. La app revisa
las respuestas sola y reparte los puntos. El líder no escribe: reparte las cartas y
avanza las rondas.

## Decisiones de Boris

| Tema | Decisión |
|---|---|
| Puntaje | Las tres formas, como opción que elige el líder (ver "Puntaje") |
| Revisión | Totalmente automática: letras + diccionario. Sin confirmación del líder |
| Respuestas | Una sola por jugador y ronda; no se corrige |
| Líder | Solo arbitra, no escribe |
| Reversa | Se intercambian los colores: hay que usar la roja y evitar la azul |
| Comodín | La letra obligatoria deja de serlo: basta con evitar la prohibida |
| Doble | Dos palabras distintas, y cada una cumple todas las reglas |
| Tildes | No importan: CANCION = CANCIÓN; Á cuenta como A. La Ñ es distinta de la N |

## Cómo se juega una ronda

1. El líder toca **ROBAR** y luego **REVELAR**, igual que hoy.
2. Cada jugador ve las cartas en su celular, **en vertical**, con un campo de texto y
   el reloj.
3. Cada uno escribe y toca **ENVIAR**. Ya no puede cambiarla. Ve "Enviada ✓" y
   cuántos faltan.
4. La ronda se cierra cuando responden todos o cuando se acaba el tiempo.
5. La app del líder revisa cada respuesta, asigna puntos y muestra a todos el
   resultado de la ronda. Para cada jugador se ve su palabra, el orden de llegada,
   ✓ o ✗, el motivo si es ✗ ("no contiene la T", "no está en el diccionario") y los
   puntos ganados.
6. El líder toca **ROBAR** para la siguiente.

Quien no responde a tiempo no suma ni resta.

## Revisión automática

Primero se normaliza la palabra: mayúsculas y sin tildes. La Ñ se mantiene y la Ü
pasa a U. Después se aplican estas reglas:

| Regla | Normal | Con Reversa |
|---|---|---|
| Letra obligatoria | contiene la azul | contiene la roja |
| Letra prohibida | no contiene la roja | no contiene la azul |
| Inicia con | empieza con la azul | empieza con la roja |
| Termina en | termina en la azul | termina en la roja |
| Comodín | la obligatoria pasa a ser opcional | igual |
| Doble | dos palabras distintas; ambas cumplen todo | igual |
| Diccionario | la palabra existe en español | igual |

**Efectos que no se usan en este modo:**
- **Tema**, porque no se puede revisar de forma automática.
- **Duelo**, porque todos responden siempre.

La **Bomba** acorta el tiempo, igual que hoy.

### Propuestas para revisar (combinaciones no definidas)

1. **Reversa invierte también Inicia con y Termina en.** Con Reversa, la palabra
   empieza o termina con la roja. Así una sola idea, "los colores se intercambian",
   explica todo.
2. **Comodín junto con Inicia con o Termina en.** Esos dos efectos exigen la letra en
   una posición, y el Comodín dice que no es obligatoria: se contradicen. Propuesta:
   que el Comodín no pueda salir en la misma mano que Inicia con o Termina en, en
   todos los modos, igual que hoy Inicia con y Termina en no salen juntos.
3. **Dos jugadores escriben la misma palabra:** si cumple, vale para los dos.
4. **Espacios, guiones o números:** se rechazan con el motivo "solo letras". En
   Doble, las dos palabras van separadas por un espacio.

## Puntaje

El líder elige una de estas formas en la configuración del modo:

| Forma | Cómo suma |
|---|---|
| **Todos los correctos** | Cada respuesta correcta suma los puntos de la mano; la primera correcta suma 1 extra |
| **Solo el primero** | Solo la primera respuesta correcta suma, como en Competencia |
| **Por rapidez** | Las correctas suman los puntos de la mano + un bono por orden: 1.º +2, 2.º +1, resto +0 |

Las respuestas incorrectas restan 1 punto, como hoy, con un mínimo de 0.

Implementado así: el error resta 1 también en este modo; quien no responde a tiempo
no suma ni resta.

## Orden de llegada

El orden lo decide el **servidor**, no el reloj de cada celular. Cada respuesta se
guarda con la hora de Firebase, y las reglas de seguridad obligan a que esa hora sea
la del servidor. Así nadie gana adelantando la hora de su teléfono.

## Diccionario

- Fuente: el diccionario español de LibreOffice (proyecto RLA-ES), con licencia
  MPL 1.1, que permite incluirlo en la app. Se expande a todas las formas (plurales,
  conjugaciones) y se guarda sin tildes, comprimido. Se estiman 2 a 4 MB.
- Solo lo carga el celular del líder, y solo en este modo: los jugadores no lo
  descargan.
- **Limitación:** el diccionario no tiene nombres propios ni algunas palabras
  chilenas o muy nuevas. Una palabra válida que no esté se marca como ✗. Se puede ir
  completando con una lista propia.

## Pantallas

- **Jugadores, en vertical:** cartas arriba, reloj, campo de texto grande y botón
  ENVIAR. Después: "Enviada ✓" y, al cerrar la ronda, la tabla de resultados.
- **Líder, horizontal como hoy:** cartas, reloj, quiénes ya respondieron (sin ver
  las palabras hasta el cierre) y la tabla de resultados.
- Configuración: el nuevo modo aparece junto a Normal y Competencia, con el selector
  de puntaje.

## Seguridad (Firebase)

- Las respuestas van **fuera de la partida**, en `answers/$code/$uid`. Solo el
  líder las lee todas, y cada jugador solo la suya. Así nadie puede espiar ni copiar
  la palabra de otro mientras se escribe, ni siquiera leyendo Firebase directamente.
- El líder publica en el estado solo **quiénes** respondieron (`answered`), para el
  contador "respondieron 2 de 4". Las palabras se publican al cerrar la ronda,
  junto con los resultados.
- Cada jugador escribe solo su respuesta, una vez por ronda y solo mientras la
  ronda está abierta. La hora tiene que ser la del servidor.
- Solo el líder escribe el estado y los puntos, como hoy. El líder no puede
  inventar respuestas: solo puede borrarlas, y lo hace al cerrar la partida.

## Orden de trabajo propuesto

1. Revisión automática: normalizar y validar, con pruebas para cada efecto y
   combinación.
2. Diccionario: generar la lista, comprimirla y probarla.
3. Modelo y sesión: fase "escribiendo", respuestas, cierre de ronda y puntaje.
   Reglas de Firebase con sus pruebas.
4. Pantallas: jugador en vertical, líder y resultados de la ronda.
5. Prueba completa con emuladores y varias ventanas, como Competencia.
