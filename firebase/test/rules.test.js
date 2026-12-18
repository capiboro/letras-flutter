// Pruebas de las reglas de seguridad contra el emulador de Firebase.
// Uso: npm test   (levanta el emulador, corre esto y lo apaga)
import { describe, test, before, after, beforeEach } from 'node:test';
import { readFileSync } from 'node:fs';
import {
  initializeTestEnvironment,
  assertFails,
  assertSucceeds,
} from '@firebase/rules-unit-testing';

const SERVER_TIME = { '.sv': 'timestamp' };
const HOURS = 3600 * 1000;

const rules = (file) => readFileSync(new URL(`../${file}`, import.meta.url), 'utf8');

const state = (extra = {}) => ({
  mode: 'competencia',
  leaderName: 'Boris',
  phase: 'setup',
  round: 0,
  scores: { alice: 0, bob: 0 },
  ...extra,
});

const ruleSets = [
  { name: 'final', file: 'database.rules.json', legacyOpen: false },
  { name: 'transición', file: 'database.rules.transicion.json', legacyOpen: true },
];

for (const [i, { name, file, legacyOpen }] of ruleSets.entries()) {
  describe(`reglas ${name}`, () => {
    let env;
    before(async () => {
      env = await initializeTestEnvironment({
        projectId: `demo-letras-${i}`,
        database: { rules: rules(file) },
      });
    });
    after(() => env.cleanup());
    beforeEach(() => env.clearDatabase());

    const db = (uid) =>
      (uid ? env.authenticatedContext(uid) : env.unauthenticatedContext()).database();
    const seed = (path, value) =>
      env.withSecurityRulesDisabled((ctx) => ctx.database().ref(path).set(value));
    const seedGame = (st = state(), extra = {}) =>
      seed('games/ABCD', { leader: 'leader', createdAt: Date.now(), state: st, ...extra });

    describe('crear partida', () => {
      const newGame = (leader = 'leader', extra = {}) => ({
        leader,
        createdAt: SERVER_TIME,
        state: state(),
        ...extra,
      });

      test('el líder crea una partida con su propio id', async () => {
        await assertSucceeds(db('leader').ref('games/ABCD').set(newGame()));
      });

      test('sin iniciar sesión no se puede', async () => {
        await assertFails(db(null).ref('games/ABCD').set(newGame()));
      });

      test('no se puede crear a nombre de otro', async () => {
        await assertFails(db('mallory').ref('games/ABCD').set(newGame('leader')));
      });

      test('no se puede pisar una partida ajena con el mismo código', async () => {
        await seedGame();
        await assertFails(db('mallory').ref('games/ABCD').set(newGame('mallory')));
      });

      test('el código debe ser de 4 caracteres válidos', async () => {
        for (const code of ['AB0O', 'abcd', 'ABC', 'ABCDE', 'AB1L']) {
          await assertFails(db('leader').ref(`games/${code}`).set(newGame()));
        }
        await assertSucceeds(db('leader').ref('games/Z9K2').set(newGame()));
      });

      test('createdAt debe ser la hora del servidor', async () => {
        await assertFails(
          db('leader').ref('games/ABCD').set(newGame('leader', { createdAt: Date.now() - 5 * HOURS })),
        );
      });

      test('faltan datos o sobran campos', async () => {
        const { state: _, ...noState } = newGame();
        await assertFails(db('leader').ref('games/ABCD').set(noState));
        await assertFails(db('leader').ref('games/ABCD').set(newGame('leader', { extra: 1 })));
        await assertFails(
          db('leader').ref('games/ABCD').set(newGame('leader', { state: { phase: 'setup' } })),
        );
      });
    });

    describe('leer', () => {
      test('con sesión se lee una partida si se conoce el código', async () => {
        await seedGame();
        await assertSucceeds(db('alice').ref('games/ABCD').get());
        await assertFails(db(null).ref('games/ABCD').get());
      });

      test('nadie puede listar todas las partidas', async () => {
        await seedGame();
        await assertFails(db('alice').ref('games').get());
      });
    });

    describe('estado de la partida', () => {
      test('solo el líder lo modifica', async () => {
        await seedGame();
        await assertSucceeds(db('leader').ref('games/ABCD/state').set(state({ phase: 'waitingToDraw' })));
        await assertFails(db('alice').ref('games/ABCD/state').set(state({ phase: 'ended' })));
        await assertFails(db('alice').ref('games/ABCD/state/scores/alice').set(99));
      });

      test('ni el líder cambia quién es el líder ni la fecha de creación', async () => {
        await seedGame();
        await assertFails(db('leader').ref('games/ABCD/leader').set('alice'));
        await assertFails(db('leader').ref('games/ABCD/createdAt').set(5));
      });
    });

    describe('unirse', () => {
      test('un jugador pide entrar con su propio id', async () => {
        await seedGame();
        await assertSucceeds(db('carol').ref('games/ABCD/joins/carol').set({ name: 'Carol' }));
        await assertFails(db('carol').ref('games/ABCD/joins/dave').set({ name: 'Dave' }));
        await assertFails(db(null).ref('games/ABCD/joins/carol').set({ name: 'Carol' }));
      });

      test('nombre obligatorio y sin campos extra', async () => {
        await seedGame();
        const ref = db('carol').ref('games/ABCD/joins/carol');
        await assertFails(ref.set({ name: '' }));
        await assertFails(ref.set({ name: 'x'.repeat(41) }));
        await assertFails(ref.set({ name: 'Carol', admin: true }));
      });

      test('un jugador puede retirar su pedido, no el de otro', async () => {
        await seedGame(state(), { joins: { carol: { name: 'Carol' }, dave: { name: 'Dave' } } });
        await assertFails(db('carol').ref('games/ABCD/joins/dave').remove());
        await assertSucceeds(db('carol').ref('games/ABCD/joins/carol').remove());
      });

      test('el líder puede rechazar el pedido', async () => {
        await seedGame(state(), { joins: { carol: { name: 'Carol' } } });
        await assertSucceeds(db('leader').ref('games/ABCD/joins/carol/error').set('nameTaken'));
      });

      test('no se puede pedir entrar a una partida terminada', async () => {
        await seedGame(state({ phase: 'ended' }));
        await assertFails(db('carol').ref('games/ABCD/joins/carol').set({ name: 'Carol' }));
      });

      test('no se puede pedir entrar a una partida inexistente', async () => {
        await assertFails(db('carol').ref('games/ZZZZ/joins/carol').set({ name: 'Carol' }));
      });
    });

    describe('buzzer', () => {
      const open = state({ phase: 'buzzerOpen', round: 3 });

      test('gana el primero; el segundo es rechazado', async () => {
        await seedGame(open);
        await assertSucceeds(db('alice').ref('games/ABCD/buzz').set({ uid: 'alice', round: 3 }));
        await assertFails(db('bob').ref('games/ABCD/buzz').set({ uid: 'bob', round: 3 }));
      });

      test('nadie presiona a nombre de otro', async () => {
        await seedGame(open);
        await assertFails(db('alice').ref('games/ABCD/buzz').set({ uid: 'bob', round: 3 }));
      });

      test('solo en la ronda actual y con el buzzer abierto', async () => {
        await seedGame(open);
        await assertFails(db('alice').ref('games/ABCD/buzz').set({ uid: 'alice', round: 2 }));
        await seedGame(state({ phase: 'faceDown', round: 3 }));
        await assertFails(db('alice').ref('games/ABCD/buzz').set({ uid: 'alice', round: 3 }));
      });

      test('solo los jugadores de la partida', async () => {
        await seedGame(open);
        await assertFails(db('carol').ref('games/ABCD/buzz').set({ uid: 'carol', round: 3 }));
      });

      test('en la ronda siguiente se puede volver a presionar', async () => {
        await seedGame(state({ phase: 'buzzerOpen', round: 4 }), { buzz: { uid: 'alice', round: 3 } });
        await assertSucceeds(db('bob').ref('games/ABCD/buzz').set({ uid: 'bob', round: 4 }));
      });

      test('un jugador no puede borrar el buzz de otro', async () => {
        await seedGame(open, { buzz: { uid: 'alice', round: 3 } });
        await assertFails(db('bob').ref('games/ABCD/buzz').remove());
      });
    });

    describe('respuestas del modo Escrito', () => {
      const writing = state({ mode: 'escrito', phase: 'writing', round: 3 });
      const answer = (extra = {}) => ({ round: 3, text: 'PATO', at: SERVER_TIME, ...extra });
      const saved = (text = 'GATO') => ({ round: 3, text, at: Date.now() });
      const ref = (uid, who = uid) => db(uid).ref(`answers/ABCD/${who}`);

      test('cada jugador envía la suya mientras se escribe', async () => {
        await seedGame(writing);
        await assertSucceeds(ref('alice').set(answer()));
        await assertSucceeds(ref('bob').set(answer({ text: 'GATO ROJO' })));
      });

      test('nadie lee las de los demás; el líder lee todas', async () => {
        await seedGame(writing);
        await seed('answers/ABCD', { alice: saved('PATO'), bob: saved('GATO') });
        await assertFails(db('alice').ref('answers/ABCD').get());
        await assertFails(db('alice').ref('answers/ABCD/bob').get());
        await assertSucceeds(db('alice').ref('answers/ABCD/alice').get());
        await assertSucceeds(db('leader').ref('answers/ABCD').get());
        await assertFails(db('carol').ref('answers/ABCD').get());
      });

      test('una sola por ronda; en la siguiente, otra', async () => {
        await seedGame(writing);
        await assertSucceeds(ref('alice').set(answer()));
        await assertFails(ref('alice').set(answer({ text: 'OTRA' })));
        await seedGame(state({ mode: 'escrito', phase: 'writing', round: 4 }));
        await assertSucceeds(ref('alice').set(answer({ round: 4 })));
      });

      test('nadie responde a nombre de otro ni borra la de otro', async () => {
        await seedGame(writing);
        await seed('answers/ABCD/bob', saved());
        await assertFails(ref('alice', 'bob').set(answer()));
        await assertFails(ref('alice', 'bob').remove());
        await assertFails(db('alice').ref('answers/ABCD').remove());
      });

      test('solo en la ronda actual, mientras se escribe y siendo jugador', async () => {
        await seedGame(writing);
        await assertFails(ref('alice').set(answer({ round: 2 })));
        await assertFails(ref('carol').set(answer()));
        await seedGame(state({ mode: 'escrito', phase: 'waitingToDraw', round: 3 }));
        await assertFails(ref('alice').set(answer()));
        await assertFails(db('alice').ref('answers/ZZZZ/alice').set(answer()));
      });

      test('la hora tiene que ser la del servidor', async () => {
        await seedGame(writing);
        await assertFails(ref('alice').set(answer({ at: Date.now() - 5000 })));
      });

      test('texto entre 1 y 60 caracteres y sin datos de más', async () => {
        await seedGame(writing);
        await assertFails(ref('alice').set(answer({ text: '' })));
        await assertFails(ref('alice').set(answer({ text: 'A'.repeat(61) })));
        await assertFails(ref('alice').set(answer({ extra: 1 })));
        await assertSucceeds(ref('alice').set(answer({ text: 'A'.repeat(60) })));
      });

      test('las borra el líder, o cualquiera si la partida ya no existe', async () => {
        await seedGame(writing);
        await seed('answers/ABCD/bob', saved());
        await assertSucceeds(db('leader').ref('answers/ABCD').remove());
        await seed('answers/ABCD/bob', saved());
        await seed('games/ABCD', null);
        await assertSucceeds(db('carol').ref('answers/ABCD').remove());
      });

      test('el líder no inventa respuestas', async () => {
        await seedGame(writing);
        await assertFails(db('leader').ref('answers/ABCD/alice').set(answer()));
      });
    });

    describe('borrar partidas', () => {
      test('el líder borra la suya', async () => {
        await seedGame();
        await assertSucceeds(db('leader').ref('games/ABCD').remove());
      });

      test('otro no puede borrar una partida reciente', async () => {
        await seedGame();
        await assertFails(db('mallory').ref('games/ABCD').remove());
      });

      // FirebaseBackend.deleteGame cuenta con esto: si la partida ya no está,
      // borra las respuestas que quedaron y tolera este rechazo.
      test('borrar una partida que ya no existe se rechaza; sus respuestas sí se borran', async () => {
        await seed('answers/ABCD/alice', { round: 1, text: 'PATO', at: Date.now() });
        await assertSucceeds(db('leader').ref('answers/ABCD').remove());
        await assertFails(db('leader').ref('games/ABCD').remove());
      });

      test('cualquiera borra una de más de 2 horas, pero no la modifica', async () => {
        await seedGame(state(), { createdAt: Date.now() - 3 * HOURS });
        await assertFails(db('mallory').ref('games/ABCD/state').set(state({ phase: 'ended' })));
        await assertSucceeds(db('mallory').ref('games/ABCD').remove());
      });
    });

    describe('comentarios y estadísticas', () => {
      // Lo que envía cada juego, tal cual (HostSession._saveAnalytics,
      // FirebaseBackend.sendFeedback y el index.html del juego HTML).
      const flutterFeedback = { name: 'Boris', text: 'Buen juego', date: '2026-12-07T23:00:00.000Z', app: 'flutter' };
      const htmlFeedback = { name: 'Anónimo', text: 'hola', date: '2026-12-07T23:00:00.000Z', device: 'mobile' };
      const flutterAnalytics = (extra = {}) => ({
        date: '2026-12-07T23:00:00.000Z',
        mode: 'normal',
        leader: 'Boris',
        players: 2,
        rounds: 7,
        durationMin: 12,
        winner: 'Ana',
        scores: [{ name: 'Ana', score: 9 }, { name: 'Beto', score: 4 }],
        activeEffects: ['bomb', 'reverse', 'double'],
        difficulty: 'normal',
        timeMax: 30,
        device: 'android',
        app: 'flutter',
        ...extra,
      });
      const writingAnalytics = () => {
        const { timeMax, ...rest } = flutterAnalytics({ mode: 'escrito', writeTime: 45, scoring: 'speed' });
        return rest;
      };
      const htmlAnalytics = {
        date: '2026-12-07T23:00:00.000Z',
        mode: 'competencia',
        leader: '—',
        players: 3,
        rounds: 10,
        durationMin: 20,
        winner: 'Ana',
        scores: { Ana: 8, Beto: 3, Caro: 0 },
        activeEffects: ['bomba', 'tema'],
        timeMax: 30,
        device: 'desktop',
      };

      test('se pueden agregar con el formato de la app, pero no leer ni modificar', async () => {
        await assertSucceeds(db('alice').ref('feedback').push(flutterFeedback));
        await assertSucceeds(db('alice').ref('analytics').push(flutterAnalytics()));
        await assertSucceeds(db('alice').ref('analytics').push(writingAnalytics()));
        await seed('feedback/x1', flutterFeedback);
        await assertFails(db('alice').ref('feedback/x1').set({ text: 'cambiado' }));
        await assertFails(db('alice').ref('feedback/x1').remove());
        await assertFails(db('alice').ref('feedback').get());
        await assertFails(db('alice').ref('analytics').get());
      });

      test(legacyOpen ? 'el formato del juego HTML también se acepta' : 'los puntajes solo como lista', async () => {
        const assertLegacy = legacyOpen ? assertSucceeds : assertFails;
        await assertSucceeds(db('alice').ref('feedback').push(htmlFeedback));
        await assertLegacy(db('alice').ref('analytics').push(htmlAnalytics));
      });

      test('los comentarios tienen forma y tamaño acotados', async () => {
        const fb = (extra) => db('alice').ref('feedback').push({ ...flutterFeedback, ...extra });
        await assertFails(fb({ text: 'x'.repeat(2001) }));
        await assertFails(fb({ text: '' }));
        await assertFails(db('alice').ref('feedback').push({ name: 'Boris' }));
        await assertFails(fb({ name: 'x'.repeat(41) }));
        await assertFails(fb({ date: 'x'.repeat(31) }));
        await assertFails(fb({ extra: 'algo' }));
        await assertFails(fb({ text: { anidado: 'no' } }));
      });

      test('las estadísticas tienen forma y tamaño acotados', async () => {
        const an = (extra) => db('alice').ref('analytics').push(flutterAnalytics(extra));
        await assertFails(an({ extra: 'algo' }));
        await assertFails(an({ leader: 'x'.repeat(41) }));
        await assertFails(an({ players: 'dos' }));
        await assertFails(an({ scores: [{ name: 'Ana', score: 9, extra: 1 }] }));
        await assertFails(an({ scores: { Ana: 'nueve' } }));
        await assertFails(an({ scores: { ['x'.repeat(41)]: 1 } }));
        await assertFails(an({ activeEffects: Array.from({ length: 101 }, () => 'bomb') }));
        await assertFails(an({ activeEffects: ['x'.repeat(31)] }));
        await assertFails(an({ activeEffects: { clave: 'bomb' } }));
        await assertFails(db('alice').ref('analytics').push({ rounds: 3 }));
      });

      test('las listas no se pueden reemplazar por un valor suelto', async () => {
        const an = (extra) => db('alice').ref('analytics').push(flutterAnalytics(extra));
        await assertFails(an({ scores: 'x'.repeat(5000) }));
        await assertFails(an({ scores: 12345 }));
        await assertFails(an({ activeEffects: 'x'.repeat(5000) }));
        await assertFails(an({ activeEffects: true }));
      });

      test(legacyOpen ? 'puntajes por nombre (HTML): se aceptan' : 'puntajes: como mucho 100', async () => {
        const many = Array.from({ length: 101 }, (_, i) => ({ name: `J${i}`, score: 1 }));
        const an = (scores) => db('alice').ref('analytics').push(flutterAnalytics({ scores }));
        if (legacyOpen) {
          await assertSucceeds(an({ Ana: 3 }));
        } else {
          await assertFails(an(many));
          await assertFails(an({ Ana: 3 }));
          await assertSucceeds(an(many.slice(0, 100)));
        }
      });

      test(legacyOpen ? 'el juego HTML puede enviarlos sin sesión' : 'sin sesión no se puede', async () => {
        const assertLegacy = legacyOpen ? assertSucceeds : assertFails;
        await assertLegacy(db(null).ref('feedback').push(htmlFeedback));
        await assertLegacy(db(null).ref('analytics').push(htmlAnalytics));
      });

      test('sin sesión tampoco se aceptan datos fuera de formato', async () => {
        await assertFails(db(null).ref('feedback').push({ text: 'x'.repeat(2001) }));
        await assertFails(db(null).ref('analytics').push({ basura: 'x'.repeat(5000) }));
      });
    });

    describe('juego HTML (sessions)', () => {
      test(legacyOpen ? 'sigue abierto mientras dure la transición' : 'queda cerrado', async () => {
        const assertLegacy = legacyOpen ? assertSucceeds : assertFails;
        await assertLegacy(db(null).ref('sessions/ABCD').set({ status: 'setup' }));
        await assertLegacy(db(null).ref('sessions').get());
        await assertLegacy(db(null).ref('sessions/ABCD').remove());
      });
    });

    test('nada fuera de las rutas conocidas', async () => {
      await assertFails(db('alice').ref('otra/cosa').set(1));
      await assertFails(db('alice').ref('/').get());
    });
  });
}
