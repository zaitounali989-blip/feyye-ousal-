// Bijib shakl l tari2 l 7a2i2e men OpenStreetMap (OpenFreeMap vector tiles) la kel mawke3, marra we7de.
import { writeFile } from 'node:fs/promises';
import { places } from './places.js';
import { normalize } from './extract.js';

const RADIUS = 450; // metr men kel jehe
const RANK = { motorway: 6, trunk: 5, primary: 4, secondary: 3, tertiary: 2, minor: 1 };
const rad = (d) => (d * Math.PI) / 180;
export const meters = ([a, b], [c, d]) => 12742e3 * Math.asin(Math.sqrt(
  Math.sin(rad(c - a) / 2) ** 2 + Math.cos(rad(a)) * Math.cos(rad(c)) * Math.sin(rad(d - b) / 2) ** 2));

const densify = (pts) => pts.flatMap((p, i) => {
  if (!i) return [p];
  const q = pts[i - 1], n = Math.max(1, Math.ceil(meters(q, p) / 40));
  return Array.from({ length: n }, (_, k) => [q[0] + (p[0] - q[0]) * (k + 1) / n, q[1] + (p[1] - q[1]) * (k + 1) / n]);
});

export function pickRoad(place, ways) {
  const c = [place.lat, place.lng];
  const near = ways.map((w) => {
    const pts = densify(w.geometry.map((g) => [g.lat, g.lon]));
    return { w, pts, d: Math.min(...pts.map((p) => meters(c, p))) };
  }).filter((x) => x.d < RADIUS);
  const names = place.aliases.map(normalize).filter((a) => a.length > 3);
  const text = (t) => normalize([t.name, t['name:ar'], t['name:en'], t.alt_name, t.bridge_name, t['bridge:name']].filter(Boolean).join(' | '));
  const score = (x) => (names.some((n) => text(x.w.tags).includes(n)) ? 5 : 0)
    + (RANK[x.w.tags.highway.replace('_link', '')] ?? 0) - (x.w.tags.highway.endsWith('_link') ? 2 : 0) - x.d / 80;
  const best = near.sort((a, b) => score(b) - score(a))[0];
  if (!best) return null;
  const key = (t) => t.name ?? t.ref ?? '';
  const same = near.filter((x) => x.w.id === best.w.id
    || (key(best.w.tags) && key(x.w.tags) === key(best.w.tags) && !x.w.tags.highway.endsWith('_link')));
  // L markaz: a2rab no2ta 3al tari2 nafsa.
  const center = best.pts.reduce((m, p) => (meters(c, p) < meters(c, m) ? p : m));
  const lines = [];
  for (const { pts } of same) {
    let cur = [];
    for (const p of [...pts, null]) {
      if (p && meters(center, p) <= RADIUS) cur.push(p.map((v) => +v.toFixed(5)));
      else { if (cur.length > 1) lines.push(cur); cur = []; }
    }
  }
  return { road: key(best.w.tags) || best.w.tags.highway, moved: Math.round(meters(c, center)), center: center.map((v) => +v.toFixed(5)), lines };
}

if (process.argv[1]?.endsWith('build-roads.js')) {
  const list = places.filter((p) => !p.area);
  const { VectorTile } = await import('@mapbox/vector-tile');
  const { default: Pbf, PbfReader } = await import('pbf');
  const Reader = PbfReader ?? Pbf;
  const Z = 14, n = 2 ** Z;
  const tx = (lng) => ((lng + 180) / 360) * n;
  const ty = (lat) => ((1 - Math.asinh(Math.tan(rad(lat))) / Math.PI) / 2) * n;
  const tiles = new Set();
  for (const p of list) for (const dx of [-0.35, 0.35]) for (const dy of [-0.35, 0.35]) {
    tiles.add(`${Math.floor(tx(p.lng) + dx)}/${Math.floor(ty(p.lat) + dy)}`);
  }
  const { tiles: [template] } = await (await fetch('https://tiles.openfreemap.org/planet')).json();
  const ways = [];
  for (const t of tiles) {
    const [x, y] = t.split('/').map(Number);
    const res = await fetch(template.replace('{z}', Z).replace('{x}', x).replace('{y}', y));
    if (!res.ok) { console.log(`tile ${t}: HTTP ${res.status}`); continue; }
    const tile = new VectorTile(new Reader(new Uint8Array(await res.arrayBuffer())));
    for (const layerName of ['transportation_name', 'transportation']) {
      const layer = tile.layers[layerName];
      for (let i = 0; i < (layer?.length ?? 0); i++) {
        const f = layer.feature(i);
        const { class: cls, ramp, ...rest } = f.properties;
        if (f.type !== 2 || !RANK[cls]) continue;
        const g = f.toGeoJSON(x, y, Z).geometry;
        for (const line of g.type === 'LineString' ? [g.coordinates] : g.coordinates) {
          ways.push({ id: ways.length, tags: { ...rest, highway: cls + (ramp ? '_link' : '') }, geometry: line.map(([lon, lat]) => ({ lat, lon })) });
        }
      }
    }
  }
  console.log(`ROADS from ${tiles.size} tiles: ${ways.length} lines`);
  const out = {};
  for (const p of list) {
    const seen = {};
    for (const w of ways) {
      const nm = w.tags['name:ar'] ?? w.tags.name ?? w.tags.ref; if (!nm || (RANK[w.tags.highway.replace('_link', '')] ?? 0) < 2) continue;
      const pts = densify(w.geometry.map((g) => [g.lat, g.lon]));
      for (const q of pts) { const d = meters([p.lat, p.lng], q); const k = `${nm}${w.tags.ref ? `(${w.tags.ref})` : ''}/${w.tags.highway}`; if (d < 1200 && d < (seen[k]?.d ?? 1e9)) seen[k] = { d: Math.round(d), at: q.map((v) => v.toFixed(4)).join(',') }; }
    }
    console.log(`CAND ${p.id} | ${Object.entries(seen).sort((x, y) => x[1].d - y[1].d).slice(0, 9).map(([k, v]) => `${k}@${v.d}m[${v.at}]`).join(' ; ')}`);
  }
  for (const p of list) {
    const r = pickRoad(p, ways);
    console.log(`ROAD ${p.id} | ${r ? `${r.road} | moved ${r.moved}m | ${r.lines.length} lines` : 'NONE'}`);
    if (r) out[p.id] = { center: r.center, lines: r.lines };
  }
  await writeFile('src/roads.json', JSON.stringify(out));
}
