// Shared start of the one-time scripts: options, and the Admin SDK on the live project or the local emulators.
//   --emulator  the local emulators   --project <id>  default: the project in lib/firebase_options.dart
// Live project: GOOGLE_APPLICATION_CREDENTIALS = the service-account key (see the top of tool/admins.mjs).
import { readFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { applicationDefault, initializeApp } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';
import { getFirestore } from 'firebase-admin/firestore';

const args = process.argv.slice(2);
export const opt = (k) => { const i = args.indexOf(`--${k}`); return i >= 0 ? args[i + 1] : undefined; };
export const flag = (k) => args.includes(`--${k}`);
export const fail = (msg) => { console.error(`\n✗ ${msg}\n`); process.exit(1); };

export function connect() {
  const root = join(dirname(fileURLToPath(import.meta.url)), '..');
  const EMU = flag('emulator');
  const project = opt('project')
    ?? readFileSync(join(root, 'lib/firebase_options.dart'), 'utf8').match(/projectId: '([^']+)'/)?.[1];
  if (!project) fail('No project id. Pass --project <id>.');
  if (EMU) {
    process.env.FIRESTORE_EMULATOR_HOST ??= '127.0.0.1:8085';
    process.env.FIREBASE_AUTH_EMULATOR_HOST ??= '127.0.0.1:9099';
  } else if (!process.env.GOOGLE_APPLICATION_CREDENTIALS) {
    fail('Set GOOGLE_APPLICATION_CREDENTIALS to your service-account key first (see the top of tool/admins.mjs).');
  }
  initializeApp({ projectId: project, ...(EMU ? {} : { credential: applicationDefault() }) });
  return { db: getFirestore(), auth: getAuth(), project };
}
