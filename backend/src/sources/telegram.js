// Telegram bot rasmi (Bot API). L bot byousalo posts bas men channel zedo l admin taba3a.
// TELEGRAM_BOT_TOKEN: b GitHub Secrets, abadan mesh bel code.
const token = process.env.TELEGRAM_BOT_TOKEN;

/** username l channel (bala @) -> l esem li byotla3 bel app */
const CHANNELS = { bintjbeilnews: 'بنت جبيل' };
// La t jarreb 3a channel taba3ak: GitHub variable TEST_CHANNEL (username bala @).
const testChannel = process.env.TEST_CHANNEL?.replace(/^@/, '').toLowerCase();

export function parseUpdates(updates, channel) {
  const posts = [];
  for (const u of updates) {
    const m = u.channel_post ?? u.edited_channel_post;
    if (m?.chat?.username?.toLowerCase() !== channel) continue;
    const full = (m.text ?? m.caption ?? '').trim();
    if (!full) continue;
    const [first, ...rest] = full.split('\n').map((s) => s.trim()).filter(Boolean);
    posts.push({
      id: `${channel}/${m.message_id}`,
      title: first.length > 140 ? `${first.slice(0, 137)}...` : first,
      // Nass l kemel lal fa7es bas, ma byenhafaz.
      text: first.length > 140 ? full : rest.join('\n'),
      url: `https://t.me/${m.chat.username}/${m.message_id}`,
      publishedAt: new Date(m.date * 1000),
    });
  }
  return posts;
}

let shared;
async function getUpdates(cursor) {
  const all = [];
  let offset = cursor ?? 0;
  for (let i = 0; i < 10; i++) {
    const q = new URLSearchParams({ offset, limit: 100, allowed_updates: '["channel_post","edited_channel_post"]' });
    let body;
    try {
      const res = await fetch(`https://api.telegram.org/bot${token}/getUpdates?${q}`, { signal: AbortSignal.timeout(20000) });
      body = await res.json();
    } catch (e) {
      // L URL fi l token: ma mntba3o bel log.
      throw new Error(`Telegram request failed (${e.name})`);
    }
    if (!body.ok) throw new Error(`Telegram: ${body.error_code} ${body.description}`);
    all.push(...body.result);
    if (body.result.length) offset = body.result.at(-1).update_id + 1;
    if (body.result.length < 100) break;
  }
  return { updates: all, cursor: offset };
}

const channelSource = (channel, name) => ({
  name,
  async fetchPosts(state) {
    shared ??= getUpdates(state.telegramCursor);
    const { updates, cursor } = await shared;
    state.telegramCursor = cursor;
    return parseUpdates(updates, channel);
  },
});

export const telegram = !token ? [] : [
  ...Object.entries(CHANNELS).map(([c, n]) => channelSource(c, n)),
  ...(testChannel ? [channelSource(testChannel, 'تجربة')] : []),
];
