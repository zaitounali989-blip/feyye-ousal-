import { XMLParser } from 'fast-xml-parser';

// RSS 3adi: l 3enwen w l link bas. Nass l ma2al fi ktir zeker la 2ate3 2adim, fa ma mne2ra.
const parser = new XMLParser({ ignoreAttributes: true, parseTagValue: false, htmlEntities: true });
const clean = (s) => String(s ?? '').replace(/<[^>]+>/g, ' ')
  .replace(/&quot;/g, '"').replace(/&#0?39;|&apos;/g, "'").replace(/&nbsp;/g, ' ').replace(/&amp;/g, '&')
  .replace(/[*\u{1F000}-\u{1FAFF}\u2600-\u27BF\uFE0F]/gu, ' ').replace(/\s+/g, ' ').trim();

export function parseRss(xml) {
  const channel = parser.parse(xml)?.rss?.channel;
  if (!channel) throw new Error('not an RSS document');
  return [].concat(channel.item ?? []).map((i) => {
    const url = clean(i.link).split('?src=')[0];
    return { id: clean(i.guid) || url, title: clean(i.title), text: '', url, publishedAt: new Date(clean(i.pubDate)) };
  }).filter((p) => p.title && /^https:\/\//.test(p.url) && !Number.isNaN(p.publishedAt.getTime()));
}

const rss = (name, feeds) => ({
  name,
  async fetchPosts() {
    const results = await Promise.allSettled(feeds.map(async (url) => {
      const res = await fetch(url, {
        headers: { 'user-agent': 'FeyyeOusal/0.13 (RSS reader; +https://github.com/zaitounali989-blip/feyye-ousal-)' },
        signal: AbortSignal.timeout(20000),
      });
      if (!res.ok) throw new Error(`HTTP ${res.status}`);
      return parseRss(await res.text());
    }));
    const ok = results.filter((r) => r.status === 'fulfilled');
    if (!ok.length) throw new Error(results.map((r) => r.reason.message).join('; '));
    return [...new Map(ok.flatMap((r) => r.value).map((p) => [p.id, p])).values()];
  },
});

export const beirutNewsCenter = rss('مركز بيروت للأخبار', ['https://beirutnewscenter.com/feed/']);
export const aljadeed = rss('الجديد', ['https://www.aljadeed.tv/Rss/latest-news/ar', 'https://www.aljadeed.tv/Rss/News/55/x/ar']);
export const annahar = rss('النهار', ['https://www.annahar.com/rss']);
export const lebanonFiles = rss('ليبانون فايلز', ['https://www.lebanonfiles.com/feed/']);
export const channel23 = rss('القناة 23', ['https://ch23.com/feed/']);
export const beirut24 = rss('بيروت 24', ['https://www.beirut24.org/feed/']);
export const lebEconomy = rss('Leb Economy', ['https://lebeconomy.com/feed/']);
export const almodon = rss('المدن', ['https://www.almodon.com/rss']);
export const imlebanon = rss('IMLebanon', ['https://www.imlebanon.org/feed/']);

/** Kel li byen2aro men RSS bas, bel tartib. */
export const rssSources = [beirutNewsCenter, channel23, beirut24, aljadeed, annahar, lebanonFiles, lebEconomy, almodon, imlebanon];
