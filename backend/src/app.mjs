// The HTTP surface, independent of the host: handle(deps, request) → {status, headers, body}.
// netlify/functions/api.mjs adapts Netlify's Request to it; a Cloud Functions onRequest wrapper would do
// the same after a Blaze upgrade.

import { createAccount, resetPassword, sendWelcome } from './account.mjs';
import { decide, papersNotice, signedIn } from './admin.mjs';
import { cronAllowed, daily } from './cron.mjs';
import { sendOtp, verifyOtp } from './otp.mjs';
import { ApiError, log } from './util.mjs';

// cors: which browser sites may call it (the phone apps send no Origin and need none).
const ROUTES = {
  'POST /otp/send': { cors: 'app', run: (d, r) => sendOtp(d, r.json, r.ip) },
  'POST /otp/verify': { cors: 'app', run: (d, r) => verifyOtp(d, r.json) },
  'POST /account/create': { cors: 'app', run: (d, r) => createAccount(d, r.json) },
  'POST /account/reset-password': { cors: 'app', run: (d, r) => resetPassword(d, r.json) },
  'POST /account/welcome': { cors: 'app', run: async (d, r) => sendWelcome(d, (await signedIn(d, r.headers.authorization)).uid) },
  'POST /admin/activate': { cors: 'admin', run: (d, r) => decide(d, r.headers.authorization, 'activate', r.json) },
  'POST /admin/renew': { cors: 'admin', run: (d, r) => decide(d, r.headers.authorization, 'renew', r.json) },
  'POST /admin/reject': { cors: 'admin', run: (d, r) => decide(d, r.headers.authorization, 'reject', r.json) },
  'POST /admin/papers-notice': { cors: 'admin', run: (d, r) => papersNotice(d, r.headers.authorization, r.json) },
  'GET /cron/daily': {
    cors: null,
    run: (d, r) => {
      cronAllowed(d, r.headers['x-cron-secret']);
      return daily(d, { force: r.query?.force === '1' });
    },
  },
};

function corsHeaders(d, route, origin) {
  if (!route?.cors || !origin || !d.origins[route.cors].includes(origin)) return {};
  return {
    'Access-Control-Allow-Origin': origin,
    'Access-Control-Allow-Methods': 'POST, OPTIONS',
    'Access-Control-Allow-Headers': 'Content-Type, Authorization',
    'Access-Control-Max-Age': '3600',
    Vary: 'Origin',
  };
}

const reply = (status, data, headers = {}) => ({
  status,
  headers: { 'Content-Type': 'application/json; charset=utf-8', 'Cache-Control': 'no-store', ...headers },
  body: JSON.stringify(data),
});

/** [req]: {method, path, headers (lower-case names), body (text), ip, query}. */
export async function handle(d, req) {
  const path = req.path.replace(/\/+$/, '');
  const route = ROUTES[`${req.method} ${path}`];
  const origin = req.headers.origin;
  if (req.method === 'OPTIONS') {
    const any = Object.entries(ROUTES).find(([k]) => k.endsWith(` ${path}`))?.[1];
    return { status: 204, headers: corsHeaders(d, any, origin), body: '' };
  }
  if (!route) return reply(404, { error: 'not-found' });
  const cors = corsHeaders(d, route, origin);
  try {
    let json = {};
    if (req.method === 'POST') {
      if ((req.body ?? '').length > 4096) throw new ApiError(413, 'too-large');
      try {
        json = req.body ? JSON.parse(req.body) : {};
      } catch {
        throw new ApiError(400, 'bad-json');
      }
      if (!json || typeof json !== 'object' || Array.isArray(json)) throw new ApiError(400, 'bad-json');
    }
    return reply(200, await route.run(d, { ...req, json }), cors);
  } catch (e) {
    if (e instanceof ApiError) return reply(e.status, { error: e.code, ...e.extra }, cors);
    log('error', 'server.error', { path, message: String(e?.message ?? e).slice(0, 300) });
    return reply(500, { error: 'server' }, cors);
  }
}
