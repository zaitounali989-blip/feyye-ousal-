// Bijib shakl l tari2 l 7a2i2e men OpenStreetMap (OpenFreeMap vector tiles) la kel mawke3, marra we7de.
import { writeFile } from 'node:fs/promises';
import { places } from './places.js';

// L tari2 l ma2souda la kel mawke3 (esem aw ref 3a OpenStreetMap). Li mesh hon: 3aleme bala khat.
const ROADS = {
  ring: /فؤاد شهاب/, 'burj-murr': /فؤاد شهاب/, 'bechara-khoury': /بشارة الخوري/, tayouneh: /سامي الصلح/,
  'galerie-semaan': /^A3$/, hazmieh: /^M30$/, 'jisr-wati': /^M30$/, hadath: /^A3$/, kfarshima: /^A3$/, choueifat: /^A3$/,
  'old-airport-road': /الإمام الخميني/, cocodi: /الإمام الخميني/, 'ziad-rahbani': /^M51$/, 'airport-road': /^M51$/,
  hamra: /شارع الحمرا/, 'ain-mreisseh': /^A1 RING$/, 'salim-salam': /سليم سل/, 'riad-solh': /رياض الصلح/, cola: /^M51$/,
  'corniche-mazraa': /صائب سلام/, qasqas: /حميد فرنجية/, dora: /^M51$/, 'nahr-el-mot': /^M51$/, 'jal-el-dib': /^M51$/,
  antelias: /^M51$/, 'nahr-el-kalb': /^M51$/, zouk: /^M51$/, khalde: /^(M51|A510)$|بيروت-صيدا|البحر/, naccache: /^M51$/, dbayeh: /^M51$/, 'nahr-ibrahim': /^M51$/, halat: /^M51$/, madfoun: /^M51$/, naameh: /^M51$/, damour: /^M51$/, jiyeh: /^M51$/,
  ouzai: /^A510$/, 'dahr-baidar': /^A30$/, chtaura: /^A30$/, taalabaya: /^A4$/, jalala: /^A4$/, masnaa: /^A30$/,
};
// L tari2 l kbire l a2rab mesh hiye l ma2souda (metel Gemmayzeh w Charles Helou): 3aleme bala khat.
const NO_LINE = new Set(['aisha-bakkar', 'achrafieh-bridge', 'karm-zeitoun', 'verdun', 'gemmayzeh', 'saifi', 'basta', 'noueiri', 'ras-nabaa', 'zokak-blat', 'jnah', 'haret-hreik', 'laylaki', 'sodeco', 'unesco', 'furn-chebbak']);
const REACH = 1300;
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

/** Bi sheel l no2at li ma bi ghayro shakl l khat (aktar men 4 metr). */
export function simplify(pts, tol = 4) {
  if (pts.length < 3) return pts;
  const [a, b] = [pts[0], pts.at(-1)];
  const kx = Math.cos(rad(a[0])) * 111195, ky = 111195;
  const vx = (b[1] - a[1]) * kx, vy = (b[0] - a[0]) * ky, len = Math.hypot(vx, vy);
  let far = 0, at = 0;
  for (let i = 1; i < pts.length - 1; i++) {
    const wx = (pts[i][1] - a[1]) * kx, wy = (pts[i][0] - a[0]) * ky;
    const d = len ? Math.abs(vx * wy - vy * wx) / len : Math.hypot(wx, wy);
    if (d > far) { far = d; at = i; }
  }
  return far <= tol ? [a, b] : [...simplify(pts.slice(0, at + 1), tol).slice(0, -1), ...simplify(pts.slice(at), tol)];
}

/** Bala esem tari2 m7addad: l tari2 l ra2isiye l a2rab (primary w fo2 abel l secondary). */
const label = (t) => t.ref || t['name:ar'] || t.name;
function mainRoad(place, ways) {
  const c = [place.lat, place.lng];
  const near = ways.filter((w) => !w.tags.highway.endsWith('_link') && RANK[w.tags.highway] >= 3 && label(w.tags))
    .map((w) => ({ w, d: Math.min(...densify(w.geometry.map((g) => [g.lat, g.lon])).map((p) => meters(c, p))) }))
    .sort((x, y) => x.d - y.d);
  const best = near.find((x) => RANK[x.w.tags.highway] >= 4 && x.d < 700) ?? near.find((x) => x.d < 500);
  if (!best) return null;
  const name = label(best.w.tags);
  return { test: (v) => v === name };
}

export function pickRoad(place, ways) {
  if (NO_LINE.has(place.id)) return null;
  const want = ROADS[place.id] ?? mainRoad(place, ways);
  if (!want) return null;
  const c = [place.lat, place.lng];
  const same = ways
    .filter((w) => !w.tags.highway.endsWith('_link') && [w.tags.name, w.tags['name:ar'], w.tags.ref].some((v) => v && want.test(v)))
    .map((w) => ({ w, pts: densify(w.geometry.map((g) => [g.lat, g.lon])) }))
    .map((x) => ({ ...x, d: Math.min(...x.pts.map((p) => meters(c, p))) }));
  const best = same.filter((x) => x.d < (ROADS[place.id] ? REACH : 700)).sort((x, y) => x.d - y.d)[0];
  if (!best) return null;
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
  return { road: best.w.tags.name ?? best.w.tags.ref, moved: Math.round(meters(c, center)), center: center.map((v) => +v.toFixed(5)), lines: lines.map((l) => simplify(l)) };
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
  for (const p of list) for (const dx of [-0.6, 0.6]) for (const dy of [-0.6, 0.6]) {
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
  if (process.env.NEAR) for (const p of list.filter((x) => process.env.NEAR.split(',').includes(x.id))) {
    const seen = new Map();
    for (const w of ways) { const d = Math.min(...densify(w.geometry.map((g) => [g.lat, g.lon])).map((q) => meters([p.lat, p.lng], q))); const k = `${w.tags.highway}/${w.tags.ref ?? ''}/${w.tags.name ?? ''}`; if (d < 1000 && RANK[w.tags.highway.replace('_link', '')] >= 3 && d < (seen.get(k) ?? 1e9)) seen.set(k, d); }
    console.log(`NEAR ${p.id}: ${[...seen].sort((a, b) => a[1] - b[1]).slice(0, 9).map(([k, d]) => `${k} ${Math.round(d)}m`).join(' ; ')}`);
  }
  for (const p of list) {
    const r = pickRoad(p, ways);
    console.log(`ROAD ${p.id} | ${r ? `${r.road} | moved ${r.moved}m | ${r.lines.length} lines` : 'NONE'}`);
    if (r) out[p.id] = { center: r.center, lines: r.lines };
  }
  await writeFile('src/roads.js', `// Generated by build-roads.js\nexport default ${JSON.stringify(out)};\n`);
}
