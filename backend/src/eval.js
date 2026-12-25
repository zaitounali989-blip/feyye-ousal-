import { queryGdelt } from './sources/gdelt.js';
import { extract } from './extract.js';

for (const t of ['24h', '1month']) {
  try {
    const posts = await queryGdelt(t, 250);
    const doms = {};
    let hit = 0;
    for (const p of posts) { const h = new URL(p.url).hostname; doms[h] = (doms[h] ?? 0) + 1; }
    console.log(`EV == ${t}: ${posts.length}`, JSON.stringify(doms));
    for (const p of posts) {
      const r = extract(p);
      const k = r.hits.map((x) => `${x.place.id}:${x.status}`).join(',') || (r.general ? 'GENERAL' : '');
      if (k) hit++;
      if (k || hit < 5) console.log('EV', p.publishedAt.toISOString().slice(0, 16), k || '-', '|', p.title.slice(0, 130));
    }
    console.log('EV hits', hit);
  } catch (e) { console.log('EV fail', e.message); }
  await new Promise((r) => setTimeout(r, 8000));
}
