// Bi2aren places.js ma3 OpenStreetMap (Nominatim: talab wa7ad bel sene).
import { places } from './places.js';
const rad = (d) => (d * Math.PI) / 180;
const km = (a, b) => 12742 * Math.asin(Math.sqrt(
  Math.sin(rad(b.lat - a.lat) / 2) ** 2 +
  Math.cos(rad(a.lat)) * Math.cos(rad(b.lat)) * Math.sin(rad(b.lng - a.lng) / 2) ** 2));
for (const p of places) {
  const q = new URLSearchParams({ q: p.ar, format: 'json', limit: '5', countrycodes: 'lb' });
  const res = await fetch(`https://nominatim.openstreetmap.org/search?${q}`, { headers: { 'user-agent': 'FeyyeOusal/0.1 place check' } });
  if (!res.ok) { console.log(`HTTP ${res.status}`); break; }
  const best = (await res.json()).map((r) => ({ lat: +r.lat, lng: +r.lon })).sort((a, b) => km(p, a) - km(p, b))[0];
  const d = best && km(p, best);
  console.log(!best ? `?  ${p.id}: ma la2ayna` : `${d > 0.5 ? '!!' : 'ok'} ${p.id}: ${d.toFixed(2)} km -> ${best.lat}, ${best.lng}`);
  await new Promise((r) => setTimeout(r, 1200));
}
