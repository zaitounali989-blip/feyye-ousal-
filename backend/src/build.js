import { extract, normalize } from './extract.js';
import roads from './roads.js';

const HOUR = 3600e3;
export const CLOSED_TTL = 3 * HOUR;
export const OPEN_TTL = 1 * HOUR;
/** Khabar bi zakker bel 2ate3 bi medd 3omro, bas mesh aktar men hek ba3d ekher khabar akid. */
export const MAX_CLOSED = 6 * HOUR;
/** Site tene bi enshor 2ate3 deghre ba3d ma fat7et: ghaliban khabar met2akhir, mesh 2ate3 jdid. */
export const LATE = HOUR / 3;
/** Madinet Beirut l idariyye ta2riban: "kel toro2 Beirut salke" ma btehki 3an l da7ye wala tari2 l matar. */
export const inBeirut = (p) => p.lat > 33.8685 && p.lat < 33.906 && p.lng > 35.465 && p.lng < (p.lat < 33.876 ? 35.518 : 35.532);
const AGAIN = /اعاد[هة] (?:قطع|اقفال|اغلاق)|مجددا|من جديد|again|re-?clos/;

/** Byejma3 l akhbar l jdide ma3 l 2adime. L ajdad byerba7 la kel mawke3. */
export function build(batches, previous, now = new Date()) {
  const points = new Map((previous?.points ?? []).map((x) => [x.id, x]));
  const alerts = new Map((previous?.alerts ?? []).map((x) => [x.url, x]));
  const health = {};

  for (const { source, posts, error } of batches) {
    health[source] = error
      ? { ok: false, lastSuccessAt: previous?.sources?.[source]?.lastSuccessAt ?? null }
      : { ok: true, lastSuccessAt: now.toISOString() };
  }
  {
    // Kel l masader sawa 7asab l wa2et. Site byen2ol 3enwen gheiro ba3d se3a mesh khabar jdid:
    // iza l tari2 fat7et bel nos, ma lezem terja3 "ma2tou3a".
    const first = new Map();
    const key = (t) => normalize(t).replace(/^"?لبنان ?24"?\s*:/, '').replace(/[^\p{L}\p{N}]+/gu, '');
    const all = batches.flatMap(({ source, posts }) => (posts ?? []).map((post) => ({ source, post })))
      .sort((a, b) => a.post.publishedAt - b.post.publishedAt);
    for (const { source, post } of all) {
      const k = key(post.title), seen = first.get(k);
      if (!seen) first.set(k, source);
      else if (seen !== source) continue;
      if (now - post.publishedAt > 12 * HOUR) continue;
      const at = new Date(Math.min(post.publishedAt, now));
      const { hits, general, still, allOpen } = extract(post);
      const base = { source, title: post.title, url: post.url, publishedAt: at.toISOString() };
      for (const { place, status, stay } of hits) {
        const old = points.get(place.id);
        if (old && old.publishedAt > base.publishedAt) continue;
        if (status === 'closed' && old?.status === 'open' && old.source !== source
          && at - new Date(old.publishedAt) < LATE && !stay && !AGAIN.test(normalize(post.title))) continue;
        points.set(place.id, {
          id: place.id, name: place.ar, lat: roads[place.id]?.center[0] ?? place.lat, lng: roads[place.id]?.center[1] ?? place.lng,
          ...(status === 'closed' && roads[place.id] ? { road: roads[place.id].lines } : {}), area: place.area, status, ...base,
          expiresAt: new Date(+at + (status === 'closed' ? CLOSED_TTL : OPEN_TTL)).toISOString(),
        });
      }
      if (allOpen) for (const old of points.values()) {
        if (old.status !== 'closed' || old.publishedAt >= base.publishedAt || !inBeirut(old) || hits.some((h) => h.place.id === old.id)) continue;
        const { road, ...rest } = old;
        points.set(old.id, { ...rest, status: 'open', ...base, expiresAt: new Date(+at + OPEN_TTL).toISOString() });
      }
      for (const place of still) {
        const old = points.get(place.id);
        if (old?.status !== 'closed' || old.publishedAt > base.publishedAt || new Date(old.expiresAt) < at) continue;
        const until = Math.min(+at + CLOSED_TTL, +new Date(old.publishedAt) + MAX_CLOSED);
        if (until > +new Date(old.expiresAt)) points.set(place.id, { ...old, expiresAt: new Date(until).toISOString() });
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
