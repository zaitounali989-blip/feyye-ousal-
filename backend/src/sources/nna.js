import { XMLParser } from 'fast-xml-parser';

// RSS rasmi w free taba3 l Wikele l Wataniye. Byenshro kamen akhbar l Ta7akkom l Mrouri.
const FEED = 'https://www.nna-leb.gov.lb/ar/rss';
const parser = new XMLParser({ ignoreAttributes: true, parseTagValue: false, htmlEntities: true });
const clean = (s) => String(s ?? '').replace(/<[^>]+>/g, ' ').replace(/\s+/g, ' ').trim();

export function parseNna(xml) {
  const channel = parser.parse(xml)?.rss?.channel;
  if (!channel) throw new Error('not an RSS document');
  return [].concat(channel.item ?? []).map((i) => ({
    id: clean(i.guid) || clean(i.link),
    title: clean(i.title),
    text: clean(i.description).slice(0, 600),
    url: clean(i.link),
    publishedAt: new Date(clean(i.pubDate)),
  })).filter((p) => p.title && /^https:\/\//.test(p.url) && !Number.isNaN(p.publishedAt.getTime()));
}

export const nna = {
  name: 'الوكالة الوطنية',
  async fetchPosts() {
    const res = await fetch(FEED, {
      headers: { 'user-agent': 'FeyyeOusal/0.2 (RSS reader)' },
      signal: AbortSignal.timeout(20000),
    });
    if (!res.ok) throw new Error(`HTTP ${res.status}`);
    const posts = parseNna(await res.text());
    const newest = posts.reduce((m, p) => (p.publishedAt > m ? p.publishedAt : m), new Date(0));
    console.log(`NNA newest: ${newest.toISOString()}`);
    // Feed wa2ef = ma fina n2oul "ma fi akhbar".
    if (Date.now() - newest > 24 * 3600e3) throw new Error(`feed is stale (newest ${newest.toISOString()})`);
    return posts;
  },
};
