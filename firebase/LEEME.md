# Reglas de seguridad de Firebase

Hay dos versiones de las reglas de la base de datos (Realtime Database):

| Archivo | Cuándo usarlo |
|---|---|
| `database.rules.transicion.json` | **Mientras se siga usando el juego HTML.** `sessions/` queda abierto como hoy, para que el juego HTML siga funcionando, y el juego nuevo (`games/`) ya queda protegido. |
| `database.rules.json` | **Cuando todos usen la app nueva.** Cierra `sessions/`. |

## Qué protegen

- Para leer o escribir hay que haber iniciado sesión (el juego lo hace solo, con un usuario anónimo por dispositivo).
- Nadie puede listar las partidas: solo se lee una si se conoce el código.
- Solo el líder modifica su partida. Los jugadores únicamente pueden pedir unirse y presionar el buzzer.
- El buzzer acepta solo al primero de cada ronda, y solo a jugadores de esa partida.
- Las partidas con más de 2 horas las puede borrar cualquiera. La app no lo usa (nadie puede listar las partidas): cada celular anota las partidas que creó y, al volver al inicio, borra las que ya no puede retomar, con sus respuestas (`AppServices.cleanUpHostedGames`).
- Los comentarios (`feedback`) y las estadísticas (`analytics`) se pueden enviar, pero nadie puede leerlos, cambiarlos ni borrarlos desde el juego. Se revisan desde la consola de Firebase.
- Comentarios y estadísticas solo aceptan los campos conocidos, con tipo y largo acotados (el formato del juego nuevo y el del HTML). Si la app agrega un campo, hay que agregarlo también en las dos versiones de las reglas: `test/online/rules_fields_test.dart` falla si se olvida. Las reglas no pueden limitar cuántos registros se envían.

## Publicarlas

1. Abrir https://console.firebase.google.com/ → proyecto **letras-juego** → **Realtime Database** → pestaña **Reglas**.
2. Reemplazar todo el contenido por el del archivo que corresponda y presionar **Publicar**.

Antes de publicar, guarda una copia de las reglas que había, por si hay que volver atrás.

## Probarlas

Requiere Node y Java 21 (si existe `C:\src\jdk-21` se usa ese, sin tocar el Java del sistema).

```
cd firebase
npm install
npm test
```

Levanta el emulador de Firebase en este PC (no toca la base real) y prueba ambas versiones de las reglas.
