// Marra we7de: mawke3 kel esem 3a OSM, w l toro2 l ra2isiye 7awalay.
import { places } from './places.js';
import roads from './roads.js';
import { meters } from './build-roads.js';
const names = `Kfarchellane|كفرشلان الضنية|سير الضنية|Abdeh Akkar|العبدة عكار|Qammouaa|المدفون البترون|Madfoun|العاقورا|Aaqoura|Elia Saida|ايليا|الأولي صيدا|Awali|الجناح غبيري|Jnah|Unesco Beirut|قصر الأونيسكو|شارع مار الياس|Mar Elias Street|دوحة عرمون|Doha Aramoun|Kuwait Embassy Beirut|Costa Brava|راس النبع|زقاق البلاط|البسطة|النويري|بربور|بئر حسن|الغبيري|حارة حريك|المريجة|الليلكي|بئر العبد|المنشية|عوكر|السوديكو|Sodeco|الأشرفية ساسين|ساحة ساسين|الرملة البيضاء|كاراكاس|وادي ابو جميل|حوش الأمراء|كسارة|المعلقة`.split('|');
const get = async (u) => { const r = await fetch(u, { headers: { 'user-agent': 'FeyyeOusal/0.13 place check (github.com/zaitounali989-blip/feyye-ousal-)' } }); return r.ok ? r.json() : null; };
const spots = [];
for (const n of names) {
  const q = new URLSearchParams({ q: n, format: 'json', limit: '3', countrycodes: 'lb', 'accept-language': 'ar' });
  const r = await get(`https://nominatim.openstreetmap.org/search?${q}`);
  console.log(`M> ${n} => ${(r ?? []).map((x) => `${(+x.lat).toFixed(4)},${(+x.lon).toFixed(4)} ${x.type} «${x.display_name.split('،').slice(0, 4).join('،').slice(0, 70)}»`).join(' ## ') || 'NONE'}`);
  await new Promise((s) => setTimeout(s, 1100));
}
