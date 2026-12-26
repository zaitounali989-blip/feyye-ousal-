// Bitalle3 kel akhbar l 2ate3/fate7 li ba3da bel RSS, la n3abbe l archive marra we7de.
import { sources } from './sources/index.js';
import { extract } from './extract.js';

const out = [];
for (const s of sources) {
  try {
    for (const p of await s.fetchPosts({})) {
      for (const { place, status } of extract(p).hits) {
        out.push([p.publishedAt.toISOString(), place.id, status, s.name, p.url, p.title]);
      }
    }
  } catch (e) { console.log(`skip ${s.name}: ${e.message}`); }
}
out.sort((a, b) => a[0].localeCompare(b[0]));
for (const row of out) console.log(`BF ${JSON.stringify(row)}`);
