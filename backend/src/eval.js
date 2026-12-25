import { parseGdelt } from './sources/gdelt.js';
import { extract } from './extract.js';
const wait = (s) => new Promise((r) => setTimeout(r, s * 1000));
for (const [q, t] of [
  ['road sourcecountry:lebanon', '1week'],
  ['sourcecountry:lebanon', '1d'],
  ['"قطع طريق"', '1month'],
  ['(blocked OR closed OR reopened) road lebanon', '1month'],
]) {
  let done = false;
  for (let i = 0; i < 4 && !done; i++) {
    await wait(12);
    try {
      const res = await fetch('https://api.gdeltproject.org/api/v2/doc/doc?' + new URLSearchParams({ query: q, mode: 'artlist', format: 'json', sort: 'datedesc', timespan: t, maxrecords: 250 }), { signal: AbortSignal.timeout(30000) });
      const text = await res.text();
      if (res.status === 429) { console.log('EV 429', q); continue; }
      done = true;
      if (!text.trim().startsWith('{')) { console.log('EV', q, res.status, text.slice(0, 200)); break; }
      const raw = JSON.parse(text); const posts = parseGdelt(raw); const c = {};
      for (const a of raw.articles ?? []) { const k = `${a.domain}/${a.sourcecountry}`; c[k] = (c[k] ?? 0) + 1; }
      console.log(`EV == [${q}] ${t}: ${posts.length}`, JSON.stringify(Object.fromEntries(Object.entries(c).sort((a, b) => b[1] - a[1]).slice(0, 15))));
      if (posts.length) console.log('EV range', posts.at(-1).publishedAt.toISOString(), posts[0].publishedAt.toISOString());
      let n = 0;
      for (const p of posts) { const r = extract(p); const k = r.hits.map((x) => `${x.place.id}:${x.status}`).join(',') || (r.general ? 'GENERAL' : ''); if (k && n++ < 14) console.log('EV', p.publishedAt.toISOString().slice(0, 16), k, '|', p.title.slice(0, 120)); }
      console.log('EV hits', n);
    } catch (e) { console.log('EV fail', e.message); }
  }
}
