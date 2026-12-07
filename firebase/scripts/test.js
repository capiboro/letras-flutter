// Corre las pruebas de reglas en el emulador de Firebase.
// El emulador necesita Java 21+: si existe C:\src\jdk-21 (o JAVA21_HOME), se
// usa ese solo para este proceso, sin tocar el Java del sistema.
import { spawnSync } from 'node:child_process';
import { existsSync } from 'node:fs';
import { delimiter, join } from 'node:path';

const jdk = process.env.JAVA21_HOME ?? 'C:\\src\\jdk-21';
const env = { ...process.env };
if (existsSync(join(jdk, 'bin'))) {
  env.JAVA_HOME = jdk;
  env.PATH = join(jdk, 'bin') + delimiter + (env.PATH ?? env.Path ?? '');
  delete env.Path;
}

const suites = {
  rules: { only: 'database', cmd: 'node --test test/' },
};
const suite = suites[process.argv[2] ?? 'rules'];
if (!suite) {
  console.error(`Uso: node scripts/test.js [${Object.keys(suites).join('|')}]`);
  process.exit(2);
}

const result = spawnSync(
  `npx firebase emulators:exec --only ${suite.only} --project demo-letras "${suite.cmd}"`,
  { stdio: 'inherit', env, shell: true },
);
process.exit(result.status ?? 1);
