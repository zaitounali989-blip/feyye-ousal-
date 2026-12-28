// Kel khabar byezkor 2ate3 aw fate7 bel masader hala2: shu bi 2oul l filter 3anno. Lal mraje3a bas.
import { extract, normalize } from './extract.js';
import { sources } from './sources/index.js';
const seen = new Set();
for (const s of sources) {
  let posts = [];
  try { posts = await s.fetchPosts({}); } catch (e) { console.log(`A> ${s.name}: ${e.message}`); }
  for (const p of posts) {
    const t = normalize(p.title);
    if (seen.has(t) || !/قطع|اقفال|اغلاق|مقفل|فتح|يقطع|سالك/.test(t) || !/طريق|طرق|جسر|اوتو?ستراد|السير|نفق|شارع/.test(t)) continue;
    seen.add(t);
    const r = extract(p);
    console.log(`A> [${r.hits.map((h) => `${h.place.id}:${h.status}`).join(',') || (r.still.length ? `still ${r.still.map((x) => x.id)}` : r.general ? 'general' : '-')}] ${p.title.slice(0, 170)}`);
  }
}
