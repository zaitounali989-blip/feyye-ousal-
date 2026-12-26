// Fa7es masader: meen bi redd men server cloud, w meen bi jib 2ate3 toro2 3an jadd. Ma bi khazzen shi.
import { XMLParser } from 'fast-xml-parser';
import { extract } from './extract.js';

const UA = 'FeyyeOusal/0.13 (RSS reader; +https://github.com/zaitounali989-blip/feyye-ousal-)';
const g = (q) => `https://news.google.com/rss/search?q=${encodeURIComponent(q)}&hl=ar&gl=LB&ceid=LB:ar`;
const urls = process.env.FULL !== "1" ? [] : [
  'https://www.aljadeed.tv/Rss/News/55/محليات/ar', 'https://www.aljadeed.tv/Rss/latest-news/ar', 'https://www.aljadeed.tv/Rss/NewsHighlights/ar',
  'https://www.naharnet.com/tags/lebanon/en/feed.atom', 'https://beirutnewscenter.com/feed/', 'https://beirutnewscenter.com/category/local-news/feed/',
  g('"قطع طريق" OR "قطع السير" OR "الطرقات المقطوعة" OR "التحكم المروري" when:1d'),
  'https://www.lbcgroup.tv/Rss/News/en/8/lebanon-news', 'https://www.lbcgroup.tv/Rss/latest-news/ar', 'https://www.nna-leb.gov.lb/ar/rss',
  'https://www.elnashra.com/rss', 'https://www.elnashra.com/feed', 'https://www.almanar.com.lb/rss', 'https://www.almanar.com.lb/feed',
  'https://www.imlebanon.org/feed/', 'https://www.lebanonfiles.com/feed/', 'https://www.lebanondebate.com/rss', 'https://www.almodon.com/rss', 'https://www.nidaalwatan.com/rss', 'https://www.nidaalwatan.com/feed',
  'https://www.vdlnews.com/feed/', 'https://www.vdl.me/feed/', 'https://www.kataeb.org/rss', 'https://www.kataeb.org/feed', 'https://www.lebanese-forces.com/feed/', 'https://thisisbeirut.com.lb/rss', 'https://icibeyrouth.com/rss', 'https://icibeyrouth.com/feed',
  'https://www.annahar.com/rss', 'https://www.al-akhbar.com/rss', 'https://www.aljoumhouria.com/rss', 'https://www.aliwaa.com.lb/rss', 'https://www.lebanonon.com/rss', 'https://www.sawtbeirut.com/feed/', 'https://www.akhbaralyawm.com/rss', 'https://www.otv.com.lb/feed', 'https://www.nbn.com.lb/feed/',
  'https://www.bintjbeil.org/rss', 'https://www.bintjbeil.org/feed', 'https://www.yasour.org/feed', 'https://www.saidaonline.com/rss', 'https://saidanet.com/feed/', 'https://www.saidatv.tv/rss', 'https://www.addiyar.com/rss', 'https://www.al-sharq.com/feed', 'https://www.greenarea.me/feed', 'https://www.lebanon24.com/Rss/News/23/x',
  'https://today.lorientlejour.com/rss', 'https://www.almarkazia.com/ar/rss', 'https://www.almarkazia.net/ar/rss', 'https://www.mtv.com.lb/rss', 'https://alkalimaonline.com/feed/', 'https://www.tayyar.org/rss', 'https://www.lebtalks.com/feed', 'https://www.beirutnews.net/feed', 'https://www.ch23.com/rss', 'https://www.transparency.news/feed', 'https://www.spotshot.tv/rss', 'https://www.lebanonmirror.com/feed', 'https://eljournaliya.com/feed', 'https://www.jnoubiyeh.com/feed', 'https://www.radiosawtlebnan.com/feed',
];
const parser = new XMLParser({ ignoreAttributes: false, parseTagValue: false, htmlEntities: true, processEntities: true });
const txt = (v) => String(typeof v === 'object' && v ? v['#text'] ?? '' : v ?? '').replace(/<[^>]+>/g, ' ').replace(/&nbsp;/g, ' ').replace(/\s+/g, ' ').trim();
async function get(url) {
  const res = await fetch(url, { headers: { 'user-agent': UA, accept: 'application/rss+xml, application/atom+xml, application/xml, text/xml' }, signal: AbortSignal.timeout(20000) });
  return { res, body: await res.text() };
}
export async function probe(url) {
  try {
    const { res, body } = await get(url);
    if (!res.ok) return { url, out: `HTTP ${res.status}` };
    const j = parser.parse(body);
    const items = [].concat(j?.rss?.channel?.item ?? j?.feed?.entry ?? []);
    if (!items.length) return { url, out: `no feed (${body.trim().slice(0, 40).replace(/\s+/g, ' ')})` };
    const posts = items.map((i) => ({
      title: txt(i.title), text: txt(i.description ?? i.summary ?? i['content:encoded'] ?? i.content),
      at: new Date(txt(i.pubDate ?? i.published ?? i.updated ?? i['dc:date'])),
    }));
    const ages = posts.map((p) => (Date.now() - p.at) / 3600e3).filter((x) => !Number.isNaN(x));
    const hits = posts.map((p) => ({ p, e: extract(p) })).filter(({ e }) => e.hits.length || e.general);
    let robots = '';
    try { const r = await get(new URL('/robots.txt', url).href); robots = r.res.ok ? r.body.replace(/\s*\n\s*/g, ' | ').slice(0, 220) : `robots HTTP ${r.res.status}`; } catch { robots = 'robots ?'; }
    return { url, ok: true, out: `OK ${posts.length} items, newest ${Math.min(...ages).toFixed(1)}h, oldest ${Math.max(...ages).toFixed(1)}h, road hits ${hits.length}`, robots, sample: posts[0].title,
      hits: hits.slice(0, 8).map(({ p, e }) => `${((Date.now() - p.at) / 3600e3).toFixed(1)}h ${p.title.slice(0, 110)} => ${e.hits.map((h) => `${h.place.id}:${h.status}`).join(',') || 'general'}`) };
  } catch (e) { return { url, out: `ERR ${e.cause?.code ?? e.name} ${e.message.slice(0, 80)}` }; }
}
export const candidates = urls;
if (globalThis.process?.argv?.[1]?.endsWith('probe.js')) {
  for (let i = 0; i < urls.length; i += 8) {
    for (const r of await Promise.all(urls.slice(i, i + 8).map(probe))) {
      console.log(`P> ${r.ok ? '+' : '-'} ${decodeURIComponent(r.url).slice(0, 90)} :: ${r.out}`);
      if (r.ok) { console.log(`P>     robots: ${r.robots}`); console.log(`P>     first: ${r.sample.slice(0, 110)}`); for (const h of r.hits) console.log(`P>     * ${h}`); }
    }
  }
}
if (globalThis.process?.argv?.[1]?.endsWith('probe.js')) {
  const ROADISH = /طريق|طرق|أوتو?ستراد|اوتو?ستراد|السير|جسر|نفق|road|highway/i;
  for (const url of ['https://beirutnewscenter.com/feed/', 'https://www.aljadeed.tv/Rss/latest-news/ar', 'https://www.aljadeed.tv/Rss/News/55/x/ar', 'https://www.annahar.com/rss', 'https://www.almodon.com/rss', 'https://www.lebanonfiles.com/feed/', 'https://www.naharnet.com/tags/lebanon/en/feed.atom', 'https://www.lebanon24.com/Rss/News/23/x']) {
    const { body } = await get(url); const j = parser.parse(body);
    const items = [].concat(j?.rss?.channel?.item ?? j?.feed?.entry ?? []);
    console.log(`P> ## ${url} keys=${Object.keys(items[0]).join(',')} link=${JSON.stringify(items[0].link)} guid=${JSON.stringify(items[0].guid)}`);
    for (const i of items) { const t = txt(i.title), d = txt(i.description ?? i.summary); if (ROADISH.test(t) || (/center/.test(url) && ROADISH.test(d))) {
      const only = extract({ title: t, text: '' }); console.log(`P> ${txt(i.pubDate ?? i.updated)} | ${t.slice(0, 170)} | ${only.hits.map((h) => `${h.place.id}:${h.status}`).join(',') || (only.general ? 'general' : '-')}${/center/.test(url) ? ` || ${d.slice(0, 160)}` : ''}`); } }
  }
  for (const u of ['https://news.google.com/robots.txt', 'https://www.annahar.com/robots.txt', 'https://www.almodon.com/robots.txt', 'https://www.lebanonfiles.com/robots.txt', 'https://www.naharnet.com/robots.txt']) { const { body } = await get(u); const all = body.split(/\n(?=user-agent)/i).find((b) => /user-agent:\s*\*/i.test(b)) ?? ''; console.log(`P> R ${u} ${all.replace(/\s*\n\s*/g, ' | ').slice(0, 900)}`); }
}
