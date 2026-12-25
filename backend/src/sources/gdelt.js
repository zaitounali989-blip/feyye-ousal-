// GDELT Project (https://www.gdeltproject.org): API mafto7, free, w bala key.
// L ba7es bel English (GDELT bi tarjem), bas l 3enwen byerja3 b loghet l khabar.
const QUERY = '(road OR roads OR highway OR street) (blocked OR blocking OR closed OR closure OR cut OR reopened OR reopening) sourcecountry:lebanon';

const parseDate = (s) => new Date(String(s).replace(/^(\d{4})(\d\d)(\d\d)T(\d\d)(\d\d)(\d\d)Z$/, '$1-$2-$3T$4:$5:$6Z'));

export function parseGdelt(body) {
  return (body.articles ?? []).map((a) => ({
    id: a.url,
    title: String(a.title ?? '').replace(/\s+/g, ' ').replace(/ ([,.:؟?!])/g, '$1').trim(),
    text: '',
    url: a.url,
    publishedAt: parseDate(a.seendate),
  })).filter((p) => p.title && /^https?:\/\//.test(p.url) && !Number.isNaN(p.publishedAt.getTime()));
}

export async function queryGdelt(timespan, max = 100) {
  const q = new URLSearchParams({ query: QUERY, mode: 'artlist', format: 'json', sort: 'datedesc', timespan, maxrecords: max });
  let last;
  for (let i = 0; i < 4; i++) {
    // GDELT byotlob ma ykoun fi aktar men talab wa7ad kel 5 sawene.
    if (i) await new Promise((r) => setTimeout(r, 15000));
    try {
      const res = await fetch(`https://api.gdeltproject.org/api/v2/doc/doc?${q}`, { signal: AbortSignal.timeout(30000) });
      const text = await res.text();
      if (res.ok && text.trim().startsWith('{')) return parseGdelt(JSON.parse(text));
      last = `HTTP ${res.status} ${text.slice(0, 120)}`;
      if (res.status !== 429 && res.status < 500) break;
    } catch (e) { last = e.message; }
  }
  throw new Error(`GDELT: ${last}`);
}

export const gdelt = { name: 'GDELT', fetchPosts: () => queryGdelt('4h') };
