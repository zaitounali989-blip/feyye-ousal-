import { readFileSync } from 'node:fs';
import { extract } from './extract.js';

let roads = {};
try { roads = JSON.parse(readFileSync(new URL('./roads.json', import.meta.url), 'utf8')); } catch { /* bala khtout */ }

const HOUR = 3600e3;
export const CLOSED_TTL = 3 * HOUR;
export const OPEN_TTL = 1 * HOUR;

/** Byejma3 l akhbar l jdide ma3 l 2adime. L ajdad byerba7 la kel mawke3. */
export function build(batches, previous, now = new Date()) {
  const points = new Map((previous?.points ?? []).map((x) => [x.id, x]));
  const alerts = new Map((previous?.alerts ?? []).map((x) => [x.url, x]));
  const health = {};

  for (const { source, posts, error } of batches) {
    health[source] = error
      ? { ok: false, lastSuccessAt: previous?.sources?.[source]?.lastSuccessAt ?? null }
      : { ok: true, lastSuccessAt: now.toISOString() };
    for (const post of [...(posts ?? [])].sort((a, b) => a.publishedAt - b.publishedAt)) {
      const at = new Date(Math.min(post.publishedAt, now));
      const { hits, general } = extract(post);
      const base = { source, title: post.title, url: post.url, publishedAt: at.toISOString() };
      for (const { place, status } of hits) {
        const old = points.get(place.id);
        if (old && old.publishedAt > base.publishedAt) continue;
        points.set(place.id, {
          id: place.id, name: place.ar, lat: roads[place.id]?.center[0] ?? place.lat, lng: roads[place.id]?.center[1] ?? place.lng,
          ...(status === 'closed' && roads[place.id] ? { road: roads[place.id].lines } : {}), area: place.area, status, ...base,
          expiresAt: new Date(+at + (status === 'closed' ? CLOSED_TTL : OPEN_TTL)).toISOString(),
        });
      }
      if (general) alerts.set(post.url, { ...base, expiresAt: new Date(+at + CLOSED_TTL).toISOString() });
    }
  }
  const live = (x) => new Date(x.expiresAt) > now;
  return {
    checkedAt: now.toISOString(),
    sources: health,
    points: [...points.values()].filter(live),
    alerts: [...alerts.values()].filter(live).sort((a, b) => b.publishedAt.localeCompare(a.publishedAt)),
  };
}
