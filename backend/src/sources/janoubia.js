import { XMLParser } from 'fast-xml-parser';

// RSS l 3alane taba3 janoubia.com. Mnestakhrej l mawke3 bas, w mna3red l 3enwen ma3 link.
const parser = new XMLParser({ ignoreAttributes: true, parseTagValue: false, htmlEntities: true });
const oneLine = (s) => String(s ?? '').replace(/<[^>]+>/g, ' ').replace(/\s+/g, ' ').trim();

export const htmlToLines = (html) => String(html ?? '')
  .replace(/<(script|style|figure)[\s\S]*?<\/\1>/gi, ' ')
  .replace(/\s+/g, ' ')
  .replace(/<li[^>]*>/gi, '\n• ')
  .replace(/<\/?(p|div|h[1-6]|ul|ol|li|br|blockquote)[^>]*>/gi, '\n')
  .replace(/<[^>]+>/g, '').replace(/&nbsp;|&#160;/g, ' ')
  .split('\n').map((s) => s.trim()).filter(Boolean).join('\n');

// Nass l kemel byen2ara bas iza l 3enwen nafso 3an toro2: gheir hek fi ktir zeker la shi 2adim.
const ABOUT_ROADS = /طريق|طرق|أوتو?ستراد|اوتو?ستراد|السير|جسر/;
const DIGEST = /أسرار|عناوين|مانشيت|مقدمات|افتتاحي/;

export function parseJanoubia(xml) {
  const channel = parser.parse(xml)?.rss?.channel;
  if (!channel) throw new Error('not an RSS document');
  return [].concat(channel.item ?? []).map((i) => {
    const title = oneLine(i.title);
    return {
      id: oneLine(i.guid) || oneLine(i.link),
      title,
      text: ABOUT_ROADS.test(title) && !DIGEST.test(title) ? htmlToLines(i['content:encoded'] || i.description) : '',
      url: oneLine(i.link),
      publishedAt: new Date(oneLine(i.pubDate)),
    };
  }).filter((p) => p.title && !DIGEST.test(p.title) && /^https:\/\//.test(p.url) && !Number.isNaN(p.publishedAt.getTime()));
}

const withBody = (name, feed) => ({
  name,
  async fetchPosts() {
    const res = await fetch(feed, {
      headers: { 'user-agent': 'FeyyeOusal/0.2 (RSS reader)' },
      signal: AbortSignal.timeout(20000),
    });
    if (!res.ok) throw new Error(`HTTP ${res.status}`);
    const posts = parseJanoubia(await res.text());
    return posts;
  },
});

export const janoubia = withBody('جنوبية', 'https://janoubia.com/feed/');
export const safir = withBody('سفير الشمال', 'https://safiralchamal.com/feed/');
