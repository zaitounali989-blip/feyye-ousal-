// Bi dawwer 3a RSS rasmi bel safha l ra2isiye (link rel=alternate), w bi farje shu bi jib.
import { XMLParser } from 'fast-xml-parser';
import { extract } from './extract.js';
const UA = 'FeyyeOusal/0.13 (RSS reader; +https://github.com/zaitounali989-blip/feyye-ousal-)';
const sites = `www.almodon.com www.almanar.com.lb www.lebanese-forces.com www.sawtbeirut.com www.imlebanon.org thisisbeirut.com.lb www.lebanondebate.com www.mtv.com.lb www.otv.com.lb www.kataeb.org www.ch23.com www.saidaonline.com www.al-sharq.com saidanet.com www.bintjbeil.org www.tayyar.org www.transparency.news www.the961.com www.beirut-today.com www.beirutobserver.com www.lebanonews.net www.lebeconomy.com www.akkarnews.net www.tripoliscope.com www.lebanonfiles.com www.almustaqbal.com mustaqbalweb.com www.beirutpress.net www.elsiyasa.com www.zahle1.com www.baalbeck.com www.ibl.tv www.janoubiyat.com www.jabalna.net www.jbeildaily.com www.kesrwan.com www.nabad.news www.tyremcity.com www.sadawilaya.com www.alahednews.com.lb www.islamtimes.com www.lbcgroup.tv www.annidaa.net www.rlebanon.com www.arabi21.com www.leb-news.com www.lebanonnews24.com www.lebanontimes.com beirut24.com www.beirut24.org www.alkhabar.news www.moustaqela.com www.freelebanon.news www.lebtalks.com www.waradana.com www.almadenahnews.com www.lebwindow.com www.aljaras.com psp.org.lb anbaaonline.com www.anbaaonline.com hunalebanon.com www.houna-loubnan.com www.sawtalfarah.com www.vdl.me www.vdlnews.com www.nna-leb.gov.lb www.isf.gov.lb www.civildefense.gov.lb www.redcross.org.lb`.split(/\s+/);
const parser = new XMLParser({ ignoreAttributes: false, parseTagValue: false, htmlEntities: true });
const txt = (v) => String(typeof v === 'object' && v ? v['#text'] ?? '' : v ?? '').replace(/<[^>]+>/g, ' ').replace(/&quot;/g, '"').replace(/\s+/g, ' ').trim();
const get = async (u) => { const res = await fetch(u, { headers: { 'user-agent': UA }, signal: AbortSignal.timeout(15000) }); return { res, body: await res.text() }; };
const feed = (body) => { try { const j = parser.parse(body); return [].concat(j?.rss?.channel?.item ?? j?.feed?.entry ?? []); } catch { return []; } };
async function one(s) {
  let home;
  try { home = await get(`https://${s}/`); } catch (e) { return `P> - ${s}: ${e.cause?.code ?? e.name}`; }
  if (!home.res.ok) return `P> - ${s}: HTTP ${home.res.status}`;
  const base = home.res.url;
  const links = [...home.body.matchAll(/<link[^>]+type=["']application\/(?:rss|atom)\+xml["'][^>]*>/gi)].map((m) => m[0].match(/href=["']([^"']+)/)?.[1]).filter((x) => x && !/comments/.test(x)).map((x) => new URL(x.replace(/&amp;/g, '&'), base).href);
  const tryUrls = [...new Set([...links.slice(0, 3), new URL('/rss', base).href, new URL('/feed/', base).href])];
  for (const u of tryUrls) {
    try {
      const { res, body } = await get(u); if (!res.ok) continue;
      const items = feed(body); if (!items.length) continue;
      const posts = items.map((i) => ({ title: txt(i.title), text: '', at: new Date(txt(i.pubDate ?? i.published ?? i.updated ?? i['dc:date'])) }));
      const age = (Date.now() - Math.max(...posts.map((p) => +p.at).filter((x) => x))) / 3600e3;
      const r = await get(new URL('/robots.txt', base).href).catch(() => null);
      const rb = r?.res.ok ? r.body : '';
      const star = rb.split(/\n(?=user-agent)/i).filter((b) => /user-agent:\s*\*/i.test(b)).join(' ').split('\n').filter((l) => /^\s*(disallow|content-signal)/i.test(l) && !/wp-|admin|search|\?s=/i.test(l)).map((l) => l.trim()).join(' | ');
      const hits = posts.map((p) => [p, extract(p)]).filter(([, e]) => e.hits.length || e.general || e.still.length);
      return [`P> + ${s}: ${decodeURIComponent(u)} ${posts.length} items, newest ${age.toFixed(1)}h || robots: ${star.slice(0, 260) || 'open'}`, `P>     first: ${posts[0].title.slice(0, 90)}`, ...hits.slice(0, 6).map(([p, e]) => `P>     * ${p.title.slice(0, 120)} => ${e.hits.map((h) => `${h.place.id}:${h.status}`).join(',') || (e.general ? 'general' : `still ${e.still.map((x) => x.id)}`)}`)].join('\n');
    } catch { /* li ba3do */ }
  }
  return `P> - ${s}: no feed`;
}
for (let i = 0; i < sites.length; i += 10) for (const r of await Promise.all(sites.slice(i, i + 10).map(one))) console.log(r);
