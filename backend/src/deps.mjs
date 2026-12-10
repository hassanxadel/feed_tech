// What the handlers need, built once per server instance from the environment (see .env.example).

import { cert, getApps, initializeApp } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';
import { getFirestore } from 'firebase-admin/firestore';
import { logSender, messagesFor, whatsAppSender } from './messages.mjs';

const list = (v, fallback) => (v ? v.split(',').map((s) => s.trim()).filter(Boolean) : fallback);
let cached;

export function liveDeps(env = process.env) {
  if (cached) return cached;
  if (!env.OTP_SECRET || env.OTP_SECRET.length < 32) throw new Error('OTP_SECRET (at least 32 characters) is missing');
  const app =
    getApps()[0] ??
    initializeApp(
      env.FIREBASE_PRIVATE_KEY
        ? {
            credential: cert({
              projectId: env.FIREBASE_PROJECT_ID,
              clientEmail: env.FIREBASE_CLIENT_EMAIL,
              privateKey: env.FIREBASE_PRIVATE_KEY.replace(/\\n/g, '\n'),
            }),
          }
        : { projectId: env.FIREBASE_PROJECT_ID || 'feedtech-prod' }, // the emulators need no key
    );
  const db = getFirestore(app);
  db.settings({ preferRest: true }); // faster cold starts than gRPC on serverless hosts
  const sender =
    env.MESSAGE_SENDER === 'whatsapp'
      ? whatsAppSender({
          token: env.WHATSAPP_TOKEN,
          phoneNumberId: env.WHATSAPP_PHONE_NUMBER_ID,
          apiVersion: env.WHATSAPP_API_VERSION || undefined,
          allowedTo: list(env.WHATSAPP_ALLOWED_TO, []),
        })
      : logSender();
  cached = {
    db,
    auth: getAuth(app),
    secret: env.OTP_SECRET,
    cronSecret: env.CRON_SECRET,
    messages: messagesFor(sender),
    now: () => Date.now(),
    origins: {
      app: list(env.APP_ORIGINS, ['https://feedtech-prod.web.app', 'https://feedtech-prod.firebaseapp.com']),
      admin: list(env.ADMIN_ORIGINS, ['https://feedtech-prod-admin.web.app', 'https://feedtech-prod-admin.firebaseapp.com']),
    },
  };
  return cached;
}
