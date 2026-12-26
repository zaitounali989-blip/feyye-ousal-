// Supabase Edge Function "fetch-news". pg_cron bi sha88ela kel 10 d2aye2.
import { refresh } from './pipeline.js';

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
  const data = await refresh(await rpc('get_news', {}));
  await rpc('save_news', { p_data: data });
  return Response.json({ checkedAt: data.checkedAt, sources: data.sources, points: data.points.length, alerts: data.alerts.length });
});
