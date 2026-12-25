import { readFile, writeFile } from 'node:fs/promises';
import { sources } from './sources/index.js';
import { build } from './build.js';

const out = process.env.OUT ?? 'closures.json';
let previous = null;
try { previous = JSON.parse(await readFile(out, 'utf8')); } catch { /* awwal marra */ }

const batches = await Promise.all(sources.map(async (s) => {
  try {
    return { source: s.name, posts: await s.fetchPosts() };
  } catch (e) {
    console.error(`::warning::${s.name}: ${e.message}`);
    return { source: s.name, error: true };
  }
}));
const data = build(batches, previous);
await writeFile(out, JSON.stringify(data, null, 1));
for (const b of batches) console.log(`${b.source}: ${b.error ? 'FAILED' : `${b.posts.length} posts`}`);
console.log(`points: ${data.points.length}, alerts: ${data.alerts.length}`);
