import { XMLParser } from 'fast-xml-parser';

// RSS bas. Ma mnefta7 safha l khabar: shorout LBCI btemna3 l scraping.
const FEEDS = [
  'https://www.lbcgroup.tv/Rss/News/en/8/lebanon-news',
  'https://www.lbcgroup.tv/Rss/latest-news/en',
];

const parser = new XMLParser({ ignoreAttributes: true, parseTagValue: false, htmlEntities: true });
const clean = (s) => String(s ?? '').replace(/<[^>]+>/g, ' ').replace(/\s+/g, ' ').trim();

export function parseFeed(xml) {
  const channel = parser.parse(xml)?.rss?.channel;
  if (!channel) throw new Error('not an RSS document');
  const posts = [];
  for (const item of [].concat(channel.item ?? [])) {
    const url = clean(item.link).split('?')[0];
    const publishedAt = new Date(clean(item.pubDate));
    // Akhbar Lebnen bas: l "bulletin reports" bte7ke 3an shi sar 2abl.
    const id = url.match(/\/news\/lebanon-news\/(\d+)\//)?.[1];
    if (!id || Number.isNaN(publishedAt.getTime())) continue;
    posts.push({ id, title: clean(item.title), text: clean(item.description), url, publishedAt });
  }
  return posts;
}

export const lbci = {
  name: 'LBCI',
  async fetchPosts() {
    const results = await Promise.allSettled(FEEDS.map(async (feed) => {
      const res = await fetch(feed, {
        headers: { 'user-agent': 'FeyyeOusal/0.1 (RSS reader)' },
        signal: AbortSignal.timeout(20000),
      });
      if (!res.ok) throw new Error(`${feed}: HTTP ${res.status}`);
      return parseFeed(await res.text());
    }));
    const ok = results.filter((r) => r.status === 'fulfilled');
    if (!ok.length) throw new Error(results.map((r) => r.reason.message).join('; '));
    return [...new Map(ok.flatMap((r) => r.value).map((p) => [p.id, p])).values()];
  },
};
