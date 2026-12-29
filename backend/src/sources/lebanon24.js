import { XMLParser } from 'fast-xml-parser';
import { findPlaces } from '../extract.js';

// RSS l rasmi: https://www.lebanon24.com/rss . "Akhbar 3ajle" fiya kamen posts l Ta7akkom l Mrouri.
const FEEDS = [
  { url: 'https://www.lebanon24.com/Rss/News/23/أخبار-عاجلة', worldwide: true },
  { url: 'https://www.lebanon24.com/Rss/News/1/لبنان', worldwide: false },
];
const parser = new XMLParser({ ignoreAttributes: true, parseTagValue: false, htmlEntities: true });
const clean = (s) => String(s ?? '').replace(/<[^>]+>/g, ' ')
  .replace(/&quot;/g, '"').replace(/&#0?39;|&apos;/g, "'").replace(/&nbsp;/g, ' ').replace(/&amp;/g, '&')
  .replace(/^"?لبنان ?24"?\s*:\s*/, '').replace(/\s+/g, ' ').trim();
const LEBANON = /لبنان|بيروت|التحكم المروري|الضاحية|البقاع|الجنوب|الشمال|الدفاع المدني/;

export function parseLebanon24(xml, worldwide) {
  const channel = parser.parse(xml)?.rss?.channel;
  if (!channel) throw new Error('not an RSS document');
  return [].concat(channel.item ?? []).map((i) => {
    const url = clean(i.link).split('?')[0];
    return {
      id: url.match(/\/(\d{5,})(?:\/|$)/)?.[1] ?? url,
      title: clean(i.title),
      text: clean(i.description),
      url: url.startsWith('http') ? url : `https://${url}`,
      publishedAt: new Date(clean(i.pubDate)),
    };
  }).filter((p) => p.title && !Number.isNaN(p.publishedAt.getTime()))
    // L 3ajel fi akhbar 3alamiye: mnekhod bas li wade7 enno Lebnen.
    .filter((p) => !worldwide || LEBANON.test(p.title) || findPlaces(p.title).some((x) => !x.area));
}

/**
 * L RSS taba3on bi7seb Lebnen +3 kel l sene, fa bel sheteh kel khabar mektoub se3a abel wa2to:
 * "fat7et" kenet tbayyen a2dam men l 2ate3 li abla. Iza salla7ouwa, l akhbar btsir bel mosta2bal w mnwa22ef l tas7i7.
 */
export function fixClock(posts, now = Date.now()) {
  const hour = (d) => +new Intl.DateTimeFormat('en', { timeZone: 'Asia/Beirut', hour: 'numeric', hourCycle: 'h23' }).format(d);
  const late = (d) => (3 - (hour(d) - d.getUTCHours() + 24) % 24) * 3600e3;
  const fixed = posts.map((p) => ({ ...p, publishedAt: new Date(+p.publishedAt + late(p.publishedAt)) }));
  return fixed.some((p) => p.publishedAt - now > 120e3) ? posts : fixed;
}

export const lebanon24 = {
  name: 'لبنان24',
  async fetchPosts() {
    const results = await Promise.allSettled(FEEDS.map(async ({ url, worldwide }) => {
      const res = await fetch(url, {
        headers: { 'user-agent': 'FeyyeOusal/0.2 (RSS reader)' },
        signal: AbortSignal.timeout(20000),
      });
      if (!res.ok) throw new Error(`HTTP ${res.status}`);
      return parseLebanon24(await res.text(), worldwide);
    }));
    const ok = results.filter((r) => r.status === 'fulfilled');
    if (!ok.length) throw new Error(results.map((r) => r.reason.message).join('; '));
    const posts = [...new Map(ok.flatMap((r) => r.value).map((p) => [p.id, p])).values()];
    return fixClock(posts);
  },
};
