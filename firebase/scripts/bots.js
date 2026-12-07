// Jugadores automáticos para probar LETRAS contra los emuladores locales.
//
// Se unen a una partida (Competencia o Escrito) como si fueran celulares
// reales y, en el modo Escrito, responden cada ronda: unos bien, otros mal y a
// veces nadie, para ver todos los casos.
//
// Uso (con los emuladores corriendo):
//   node scripts/bots.js CODIGO [cantidad]
// Se detiene solo cuando el líder cierra la partida (o con Ctrl+C).

import { initializeApp } from 'firebase/app';
import { connectAuthEmulator, getAuth, signInAnonymously } from 'firebase/auth';
import { connectDatabaseEmulator, getDatabase, onValue, ref, serverTimestamp, set } from 'firebase/database';

const code = (process.argv[2] ?? '').toUpperCase();
const count = Number(process.argv[3] ?? 3);
if (!/^[A-Z0-9]{4}$/.test(code)) {
  console.error('Uso: node scripts/bots.js CODIGO [cantidad]');
  process.exit(1);
}

const NAMES = ['Robotina', 'Bip', 'Chispa', 'Tuerca', 'Byte', 'Pixel'];
// Cuánto acierta cada bot (el último a veces no responde).
const SKILL = [0.9, 0.6, 0.35, 0.7, 0.5, 0.8];

const WORDS = `CASA PERRO GATO MESA SILLA LIBRO ARBOL FLOR LUNA SOL MAR RIO NUBE LLUVIA FUEGO TIERRA AGUA AIRE
CAMINO PUERTA VENTANA COCINA COMIDA PAN QUESO LECHE HUEVO FRUTA MANZANA PERA UVA NARANJA LIMON TOMATE PAPA
CEBOLLA AJO SAL AZUCAR CAFE VINO JUGO ZAPATO CAMISA FALDA GORRO GUANTE RELOJ RADIO MUSICA BAILE FIESTA JUEGO
PELOTA CARTA LETRA PALABRA NOMBRE AMIGO FAMILIA MADRE PADRE HERMANO ABUELO PRIMO PUEBLO CIUDAD CAMPO PLAYA
MONTE SELVA ISLA PUENTE CALLE PLAZA PARQUE ESCUELA TIENDA MERCADO BANCO TRABAJO DINERO TIEMPO HORA SEMANA
NOCHE TARDE VERANO ROJO AZUL VERDE NEGRO BLANCO GRANDE ALTO BAJO FELIZ TRISTE RAPIDO LENTO CABALLO VACA
OVEJA CERDO POLLO PATO CONEJO RATON LEON TIGRE OSO LOBO ZORRO JIRAFA MONO BALLENA PEZ PULPO ABEJA HORMIGA
MOSCA KILO TAXI EXAMEN YOYO AYER MAYO LUZ NARIZ QUINCE JARDIN OJO HIELO VIDA FOCA YATE DEDO NIÑO AÑO
MONTAÑA PIÑA SUEÑO UÑA KIWI WAFLE BUZON GUITARRA DIENTE CUCHARA BOTELLA NAVE CIELO HUMO VIENTO`.split(/\s+/);

/// Lo que pide la mano (misma lógica que la app, sin diccionario).
function rulesOf(hand) {
  const letter = (t) => hand.find((c) => c.t === t)?.l;
  const has = (e) => hand.some((c) => c.t === 'eff' && c.e === e);
  const reverse = has('reverse');
  return {
    required: letter(reverse ? 'red' : 'blue'),
    forbidden: letter(reverse ? 'blue' : 'red'),
    optional: has('wild'),
    start: has('start'),
    end: has('end'),
    double: has('double'),
  };
}

function fits(word, r) {
  if (word.includes(r.forbidden)) return false;
  if (!r.optional && !word.includes(r.required)) return false;
  if (r.start && !word.startsWith(r.required)) return false;
  if (r.end && !word.endsWith(r.required)) return false;
  return true;
}

const pick = (list) => list[Math.floor(Math.random() * list.length)];

function answerFor(hand, correct) {
  const r = rulesOf(hand);
  const good = WORDS.filter((w) => fits(w, r));
  const bad = WORDS.filter((w) => !fits(w, r));
  if (correct && good.length >= (r.double ? 2 : 1)) {
    if (!r.double) return pick(good);
    const a = pick(good);
    return `${a} ${pick(good.filter((w) => w !== a))}`;
  }
  // Errores variados: letra prohibida, falta una palabra o una que no existe.
  return pick([
    pick(bad),
    r.double ? pick(WORDS) : `${pick(WORDS)} ${pick(WORDS)}`,
    `${r.required ?? 'X'}ZQ${r.required ?? 'X'}`,
  ]);
}

async function startBot(i) {
  const name = NAMES[i % NAMES.length];
  const app = initializeApp(
    { apiKey: 'demo-key', projectId: 'demo-letras', databaseURL: 'https://demo-letras-default-rtdb.firebaseio.com' },
    `bot-${i}`,
  );
  const auth = getAuth(app);
  connectAuthEmulator(auth, 'http://127.0.0.1:9099', { disableWarnings: true });
  const db = getDatabase(app);
  connectDatabaseEmulator(db, '127.0.0.1', 9000);
  const { user } = await signInAnonymously(auth);
  const uid = user.uid;

  try {
    await set(ref(db, `games/${code}/joins/${uid}`), { name });
  } catch (e) {
    console.log(`🤖 ${name}: no pudo pedir entrar (${e.code ?? e.message}). ¿Existe la partida ${code}?`);
    return;
  }
  console.log(`🤖 ${name} pidió entrar`);

  let answeredRound = 0;
  return new Promise((resolve) => {
    const stop = onValue(ref(db, `games/${code}/state`), (snap) => {
      const s = snap.val();
      if (!s || s.phase === 'ended') {
        console.log(`🤖 ${name}: la partida terminó`);
        stop();
        resolve();
        return;
      }
      if (s.mode !== 'escrito' || s.phase !== 'writing' || answeredRound === s.round) return;
      answeredRound = s.round;
      const skill = SKILL[i % SKILL.length];
      // El último bot a veces no responde, para probar el cierre por tiempo.
      if (i === count - 1 && Math.random() < 0.25) {
        console.log(`🤖 ${name} (ronda ${s.round}): no responde`);
        return;
      }
      const seconds = s.timerSeconds || 20;
      const delay = (0.15 + Math.random() * 0.6) * seconds * 1000;
      const text = answerFor(s.hand ?? [], Math.random() < skill);
      setTimeout(async () => {
        try {
          await set(ref(db, `answers/${code}/${uid}`), { round: s.round, text, at: serverTimestamp() });
          console.log(`🤖 ${name} (ronda ${s.round}): "${text}"`);
        } catch (e) {
          console.log(`🤖 ${name} (ronda ${s.round}): no pudo enviar (${e.code ?? e.message})`);
        }
      }, delay);
    });
  });
}

console.log(`Conectando ${count} bots a la partida ${code}...`);
await Promise.all(Array.from({ length: count }, (_, i) => startBot(i)));
process.exit(0);
