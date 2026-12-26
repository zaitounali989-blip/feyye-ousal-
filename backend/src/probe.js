// Mo2arane 3al akhbar l 7a2i2iye: l masderen l 2adime la7alon, w kello sawa. Ma bi yenshor shi.
import { build } from './build.js';
import { sources } from './sources/index.js';

const batches = [];
for (const s of sources.filter((x) => x.name !== 'بنت جبيل')) {
  const t = Date.now();
  try { const posts = await s.fetchPosts({}); batches.push({ source: s.name, posts }); console.log(`P> + ${s.name}: ${posts.length} posts, newest ${((Date.now() - Math.max(...posts.map((p) => +p.publishedAt))) / 60e3).toFixed(0)} min, ${Date.now() - t} ms`); }
  catch (e) { batches.push({ source: s.name, error: true }); console.log(`P> - ${s.name}: ${e.message}`); }
}
const show = (label, r) => { console.log(`P> == ${label}`); for (const p of r.points) console.log(`P> ${p.id}:${p.status} until ${p.expiresAt.slice(5, 16)} | ${p.publishedAt.slice(11, 16)} | ${p.source} | ${p.title.slice(0, 120)}`); for (const a of r.alerts) console.log(`P> alert ${a.publishedAt.slice(11, 16)} | ${a.source} | ${a.title.slice(0, 120)}`); };
show('NOW old sources', build(batches.slice(0, 2), null));
show('NOW all', build(batches, null));
// Kel 3 se3at bel 24 se3a li ra7o.
for (let h = 3; h <= 24; h += 3) {
  const now = new Date(Date.now() - h * 3600e3);
  const past = batches.map((b) => ({ ...b, posts: b.posts?.filter((p) => p.publishedAt <= now) }));
  const ids = (r) => r.points.map((p) => `${p.id}:${p.status}`).join(', ') || '-';
  if (process.env.DETAIL?.split(',').includes(String(h))) show(`-${h}h all`, build(past, null, now));
  console.log(`P> -${h}h old [${ids(build(past.slice(0, 2), null, now))}] all [${ids(build(past, null, now))}]`);
}
