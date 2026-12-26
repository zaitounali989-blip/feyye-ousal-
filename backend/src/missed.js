import { extract, normalize } from './extract.js';
import { sources } from './sources/index.js';
const seen = new Set();
for (const s of sources.filter((x) => x.name !== 'بنت جبيل')) {
  let posts = []; try { posts = await s.fetchPosts({}); } catch { continue; }
  for (const p of posts) { const k = normalize(p.title).replace(/[^\p{L}]/gu, ''); if (seen.has(k)) continue; seen.add(k);
    const e = extract({ title: p.title, text: '' });
    const r = /(قطع|اقفال|إقفال|إغلاق|فتح|يقطعون|مقطوع|سالك).{0,40}(طريق|طرق|السير|وتوستراد|اوتستراد|جسر|نفق|مفرق|تقاطع|مستديرة|ساحة)|(طريق|السير|جسر|مفرق).{0,60}(مقطوع|مقفل|سالك)|التحكم المروري/.test(p.title);
    if (r) console.log(`M> ${p.publishedAt.toISOString().slice(5, 16)} | ${e.hits.map((h) => `${h.place.id}:${h.status}`).join(',') || (e.general ? 'GENERAL' : '-')} | ${p.title.slice(0, 210)}`); }
}
