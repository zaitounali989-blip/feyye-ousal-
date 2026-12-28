// Supabase Edge Function "fetch-news". pg_cron bi sha88ela kel 3 d2aye2.
import { refresh } from './pipeline.js';
import { newlyClosed, push } from './push.js';

const base = `${Deno.env.get('SUPABASE_URL')}/rest/v1/rpc`;
const key = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
const rpc = async (name, args) => {
  const res = await fetch(`${base}/${name}`, {
    method: 'POST',
    headers: { apikey: key, authorization: `Bearer ${key}`, 'content-type': 'application/json' },
    body: JSON.stringify(args),
  });
  if (!res.ok) throw new Error(`${name}: HTTP ${res.status} ${await res.text()}`);
  return res.status === 204 ? null : res.json();
};

Deno.serve(async (req) => {
  // Bas l cron bya3ref l secret (private.cron_secret).
  const secret = req.headers.get('x-cron-secret') ?? '';
  if (!secret || !(await rpc('check_cron_secret', { p_secret: secret }))) return new Response('forbidden', { status: 403 });
  const firebase = Deno.env.get('FIREBASE_KEY');
  // Tajrobe: {"test": true} byeb3at bas la telephonet l tajrobe.
  if ((await req.json().catch(() => null))?.test === true) {
    try {
      await push(firebase ?? '', 'closures-test', ['test']);
      return Response.json({ test: 'sent' });
    } catch (e) {
      return Response.json({ test: String(e.message) }, { status: 500 });
    }
  }
  const before = await rpc('get_news', {});
  const data = await refresh(before);
  await rpc('save_news', { p_data: data });
  // Ba3d l 7efez, la yle2e l telephone l jdid. Iza l eshara fashalet, l akhbar ma btet2assar.
  const closed = before ? newlyClosed(before, data) : [];
  let pushed = closed.length ? 'no key' : null;
  if (closed.length && firebase) pushed = await push(firebase, 'closures', closed).then(() => 'sent', (e) => String(e.message));
  if (pushed && pushed !== 'sent') console.error('push', pushed);
  return Response.json({ closed, pushed, checkedAt: data.checkedAt, sources: data.sources, points: data.points.length, alerts: data.alerts.length });
});
