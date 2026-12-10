// Netlify Functions entry: turns Netlify's Request into handle()'s plain request.

import { handle } from '../../src/app.mjs';
import { liveDeps } from '../../src/deps.mjs';
import { log } from '../../src/util.mjs';

export default async (req, context) => {
  let deps;
  try {
    deps = liveDeps();
  } catch (e) {
    log('error', 'server.misconfigured', { message: e.message });
    return new Response(JSON.stringify({ error: 'not-configured' }), { status: 503, headers: { 'Content-Type': 'application/json' } });
  }
  const url = new URL(req.url);
  const r = await handle(deps, {
    method: req.method,
    path: url.pathname,
    headers: Object.fromEntries(req.headers),
    body: req.method === 'POST' ? await req.text() : '',
    ip: context.ip ?? 'unknown',
    query: Object.fromEntries(url.searchParams),
  });
  return new Response(r.body || null, { status: r.status, headers: r.headers });
};

export const config = { path: ['/otp/*', '/account/*', '/admin/*', '/cron/*'] };
