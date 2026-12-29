// MTV ma 3anda RSS, bas btenshor la2i7a rasmiyye lal makinet (robots.txt > Sitemap): 3enwen + wa2et, yawmen.
const FEED = 'https://sitemaps.mtv.com.lb/fresh/sitemap-news.xml.gz';
const DAY = 864e5;
let last = null; // Iza ma tghayyar shi, ma mnerja3 mnazzlo.

export function parseMtv(xml, now = Date.now()) {
  if (!xml.includes('<urlset')) throw new Error('not a sitemap');
  const get = (x, tag) => (x.match(new RegExp(`<${tag}>([^]*?)</${tag}>`))?.[1] ?? '').replace(/&quot;/g, '"').replace(/&apos;|&#39;/g, "'").replace(/&amp;/g, '&').trim();
  return xml.split('<url>').slice(1).filter((x) => get(x, 'news:language') === 'ar').map((x) => ({
    id: get(x, 'loc'), title: get(x, 'news:title'), text: '', url: get(x, 'loc'), publishedAt: new Date(get(x, 'news:publication_date')),
  })).filter((p) => p.title && p.url.startsWith('https://') && now - p.publishedAt < DAY);
}

export const mtv = {
  name: 'MTV',
  async fetchPosts() {
    const res = await fetch(FEED, {
      headers: { 'user-agent': 'FeyyeOusal/0.13 (+https://github.com/zaitounali989-blip/feyye-ousal-)', ...(last?.tag && { 'if-none-match': last.tag }) },
      signal: AbortSignal.timeout(20000),
    });
    if (res.status === 304) return last.posts;
    if (!res.ok) throw new Error(`HTTP ${res.status}`);
    const bytes = new Uint8Array(await res.arrayBuffer());
    // L server marra byefta7 l gzip la7alo w marra la.
    const xml = await (bytes[0] === 0x1f ? new Response(new Blob([bytes]).stream().pipeThrough(new DecompressionStream('gzip'))) : new Response(bytes)).text();
    last = { tag: res.headers.get('etag'), posts: parseMtv(xml) };
    return last.posts;
  },
};
