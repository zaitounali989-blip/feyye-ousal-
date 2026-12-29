import { test } from 'node:test';
import assert from 'node:assert/strict';
import { extract } from '../src/extract.js';
import { build } from '../src/build.js';
import { parseUpdates } from '../src/sources/telegram.js';
import { parseMtv } from '../src/sources/mtv.js';
import { htmlToLines, parseJanoubia } from '../src/sources/janoubia.js';
import { fixClock, parseLebanon24 } from '../src/sources/lebanon24.js';
import { parseFeed } from '../src/sources/lbci.js';

const run = (title, text = '') => {
  const r = extract({ title, text });
  return { general: r.general, ...Object.fromEntries(r.hits.map((h) => [h.place.id, h.status])) };
};

test('several places in one list', () => {
  const r = run('Supporters block several roads across Lebanon',
    'The blocked roads include Kfarshima Bridge, Galerie Semaan, Tayouneh intersection, Ring Bridge, Sainte Thérèse road in Hadath, Hazmieh Bridge, Ziad Rahbani Highway, Old Airport Road near Cocodi, Burj al-Murr, Beshara Khoury intersection, Cocodi uphill road, Hamra Street, and Ain al-Mreisseh.');
  assert.equal(Object.keys(r).length - 1, 13);
  assert.equal(r.hadath, undefined);
  assert.ok(Object.entries(r).every(([k, v]) => k === 'general' ? v === false : v === 'closed'));
});
test('truncated RSS text gives a general alert, not a guess', () =>
  assert.deepEqual(run('Supporters block several roads across Lebanon', 'Supporters blocked several roads across Lebanon, disrupting traffic in...'), { general: true }));
test('one closed, one open', () => {
  const r = run('Airport roads', 'The old airport road was blocked, while the Ziad Rahbani Highway remained open.');
  assert.equal(r['old-airport-road'], 'closed');
  assert.equal(r['ziad-rahbani'], 'open');
});
test('reopened', () => assert.equal(run('Army reopens Khalde highway', 'The Khalde highway blocked earlier has been reopened.').khalde, 'open'));
for (const t of [
  'PM orders security forces to reopen roads, prevent further blockades',
  'Hezbollah suspends road closures at Tayouneh',
  'Activists call for closing Ring Bridge road tomorrow',
  'Army denies reports that Khalde highway is closed',
  'Protesters attempt to block road at Ring Bridge',
  'Hezbollah clears one airport road, blocks another: What prompted the switch?',
  'Khalde road not blocked',
]) test(`ignored: ${t}`, () => {
  const r = run(t);
  assert.deepEqual(r, { general: false });
});
test('a city needs a road word', () => assert.deepEqual(run('Banks closed in Tripoli'), { general: false }));
test('a closed shop is not a closed road', () => assert.deepEqual(run('Shops closed in Hamra'), { general: false }));
test('a city as an adjective is not a location', () => assert.deepEqual(run('Tripoli residents block road at Khalde'), { general: false, khalde: 'closed' }));
test('arabic', () => {
  assert.equal(run('قطع السير على جسر الرينغ').ring, 'closed');
  assert.equal(run('إعادة فتح طريق ضهر البيدر')['dahr-baidar'], 'open');
});

const now = new Date('2026-12-25T12:00:00Z');
const post = (title, mins, id = '1') => ({ id, title, text: '', url: `u${id}`, publishedAt: new Date(+now - mins * 60e3) });
const b = (posts, prev = null, at = now) => build([{ source: 'LBCI', posts }], prev, at);

test('latest news wins, whatever the order', () => {
  const posts = [post('Khalde road reopened', 10, '2'), post('Protesters block Khalde road', 60)];
  assert.equal(b(posts).points[0].status, 'open');
  assert.equal(b([...posts].reverse()).points[0].status, 'open');
});
test('expires after 3 hours, and old news does not come back', () => {
  assert.equal(b([post('Protesters block Khalde road', 179)]).points.length, 1);
  assert.equal(b([post('Protesters block Khalde road', 181)]).points.length, 0);
});
test('feed failure keeps points and says so', () => {
  const first = b([post('Protesters block Khalde road', 5)]);
  const next = build([{ source: 'LBCI', error: true }], first, new Date(+now + 600e3));
  assert.equal(next.points.length, 1);
  assert.equal(next.sources.LBCI.ok, false);
  assert.equal(next.sources.LBCI.lastSuccessAt, now.toISOString());
});
test('parses the LBCI RSS layout and drops non-Lebanon news', () => {
  const item = (path, title) => `<item><title>${title}</title><description>Text &amp; more...</description><link>https://www.lbcgroup.tv/news/${path}/title/en?src=rss&amp;utm_source=x</link><guid isPermaLink="false">g</guid><pubDate>Thu, 24 Dec 2026 08:06:44 GMT</pubDate><media:content url='https://x/y.jpg' medium="image"/></item>`;
  const posts = parseFeed(`<?xml version="1.0"?><rss version="2.0"><channel>${item('lebanon-news/974168', 'A')}${item('world-news/5', 'B')}</channel></rss>`);
  assert.equal(posts.length, 1);
  assert.equal(posts[0].id, '974168');
  assert.equal(posts[0].text, 'Text & more...');
  assert.equal(posts[0].url, 'https://www.lbcgroup.tv/news/lebanon-news/974168/title/en');
  assert.equal(posts[0].publishedAt.toISOString(), '2026-12-24T08:06:44.000Z');
});

for (const [text, want] of [
  ['قطع طريق عام بلدة كفرشلان - الضنية بعد إشكال', { general: false, dinnieh: 'closed' }],
  ['محتجون يقطعون الطريق عند خلدة بالإطارات', { general: false, khalde: 'closed' }],
  ['وقد قطع محتجون أوتوستراد الناعمة', { general: false, naameh: 'closed' }],
  ['طريق ضهر البيدر مقطوعة بسبب الثلوج', { general: false, 'dahr-baidar': 'closed' }],
  ['الجيش يعيد فتح الطريق عند الطيونة', { general: false, tayouneh: 'open' }],
  ['إعادة فتح طريق المطار القديمة بعد قطعها', { general: false, 'old-airport-road': 'open' }],
  ['إقفال اوتستراد رياق في اتجاه زحلة وإعادة فتح طريق التويتي - حزرتا', { general: false, riyaq: 'closed', twaite: 'open' }],
  ['إعادة قطع طريق تعلبايا – جلالا', { general: false, taalabaya: 'closed', jalala: 'closed' }],
  ['قطع اوتستراد رياق في اتجاه بعلبك وإعادة قطع طريق التويتي - حزرتا', { general: false, riyaq: 'closed', twaite: 'closed' }],
  // Akhbar ma ela 3ale2a
  ['قطع التيار الكهربائي عن مناطق في صيدا', { general: false }],
  ['وزير الاقتصاد: قطاع السياحة يتحسن', { general: false }],
  ['غارة على سيارة على طريق الجية', { general: false }],
  ['حادث سير مروّع على طريق خلدة', { general: false }],
  ['أشكّ بلبنانيّة اللي بيحرق الدواليب والشجر وسكر الطرقات', { general: false }],
  ['خبر قطع طريق الناعمة غير صحيح والصورة قديمة', { general: false }],
  ['دعوات إلى قطع الطرقات غداً', { general: false }],
  ['المفتي: قطع الطرقات مرفوض', { general: false }],
]) test(`telegram: ${text}`, () => assert.deepEqual(run(text), want));

test('telegram: only the allowed channel, caption included', () => {
  const m = (username, extra) => ({ update_id: 1, channel_post: { message_id: 7, date: 1798200000, chat: { username }, ...extra } });
  const posts = parseUpdates([m('bintjbeilnews', { caption: 'سطر أول\nسطر ثان' }), m('other', { text: 'x' }), m('bintjbeilnews', {})], 'bintjbeilnews');
  assert.equal(posts.length, 1);
  assert.equal(posts[0].title, 'سطر أول');
  assert.equal(posts[0].url, 'https://t.me/bintjbeilnews/7');
});

test('janoubia: list of closed roads in the article body', () => {
  const text = htmlToLines('<h2>إليكم الطرقات المقطوعة صباح اليوم:</h2><ul><li>أوتوستراد رياق – بعلبك.</li><li>جسر الصفير – الحازمية.</li><li>غاليري سمعان.</li></ul><p>وتحدث الوزير عن طرابلس.</p>');
  const r = run('مناصرون يواصلون قطع الطرقات في عدد من المناطق اللبنانية', text);
  assert.deepEqual(r, { general: false, riyaq: 'closed', 'safir-bridge': 'closed', hazmieh: 'closed', 'galerie-semaan': 'closed' });
});
test('janoubia: prose, past closures and plans', () => {
  const r = run('ما الطرق التي أُقفلت مساءً؟', 'أقدم محتجون على قطع طريق جسر الرينغ في بيروت.\nوكانت قد قطعت الطريق في الناعمة قبل إعادة فتحها.\nتحضيرات لقطع طريق خلدة.');
  assert.deepEqual(r, { general: false, ring: 'closed' });
});
test('janoubia: feed layout, digests dropped, body only for road titles', () => {
  const item = (t) => `<item><title>${t}</title><link>https://janoubia.com/x/</link><pubDate>Fri, 25 Dec 2026 15:31:44 +0000</pubDate><guid isPermaLink="false">g</guid><description><![CDATA[d]]></description><content:encoded><![CDATA[<p>قطع طريق خلدة</p>]]></content:encoded></item>`;
  const posts = parseJanoubia(`<rss version="2.0"><channel>${item('قطع طرقات في بيروت')}${item('أسرار الصحف')}${item('خبر سياسي')}</channel></rss>`);
  assert.equal(posts.length, 2);
  assert.equal(posts[0].text, 'قطع طريق خلدة');
  assert.equal(posts[1].text, '');
});

test('lebanon24: world news dropped, traffic centre kept, tracking removed', () => {
  const item = (t, id) => `<item><title>${t}</title><description></description><link>https://www.lebanon24.com/news/lebanon-news/${id}/lebanon24?utm_source=x&amp;y=1</link><pubDate>Fri, 25 Dec 2026 16:49:28 GMT</pubDate></item>`;
  const xml = `<rss version="2.0"><channel>${item('أوكرانيا: إغلاق جسر رئيسي', 1000001)}${item('التحكم المروري: قطع السير على جسر الرينغ', 1000002)}${item('قطع طريق خلدة', 1000003)}</channel></rss>`;
  const posts = parseLebanon24(xml, true);
  assert.deepEqual(posts.map((p) => p.id), ['1000002', '1000003']);
  assert.equal(posts[0].url, 'https://www.lebanon24.com/news/lebanon-news/1000002/lebanon24');
  assert.equal(run(posts[0].title).ring, 'closed');
  assert.equal(parseLebanon24(xml, false).length, 3);
});

// Akhbar 7a2i2iye men Lebanon24, 23 Dec 2026.
for (const [text, want] of [
  ['إعادة فتح طريقي قصقص والناعمة بعد إقفالهما', { general: false, qasqas: 'open', naameh: 'open' }],
  ['فتح طريق عائشة بكار وكورنيش المزرعة واستمرار قطع طريق قصقص', { general: false, 'aisha-bakkar': 'open', 'corniche-mazraa': 'open', qasqas: 'closed' }],
  ['محتجون يقطعون طريق قصقص للمطالبة بالإفراج عن الموقوفين', { general: false, qasqas: 'closed' }],
  ['طريق شتورة مقطوعة بالسواتر الترابية والمستوعبات بالاتجاهين', { general: false, chtaura: 'closed' }],
  ['إعادة فتح الطريق في شتورة', { general: false, chtaura: 'open' }],
  ['اقفال الطريق عند جسر الواطي بالقرب من سوق الأحد', { general: false, 'jisr-wati': 'closed' }],
  ['بالفيديو: محتجون في غاليري سمعان يفتحون الطريق لاحدى سيارات الاسعاف التابعة للجيش', { general: false }],
  ['الجيش يعيد فتح طريق المتن السريع', { general: false, 'metn-express': 'open' }],
  ['الجيش يحاول فتح طريق ميرنا الشالوحي', { general: false }],
  ['إقفال طريق المطار بالحواجز الإسمنتية وطريق القنطاري - بيروت بالاطارات المشتعلة', { general: false, 'airport-road': 'closed', kantari: 'closed' }],
  ['التحكم المروري: قطع السير على اوتوستراد المتن السريع من قبل بعض المحتجين', { general: false, 'metn-express': 'closed' }],
  ['التحكم المروري: قطع السير على بولفار سن الفيل بالاطارات المشتعلة قرب ميرنا الشالوحي', { general: false, 'sin-el-fil': 'closed', 'mirna-chalouhi': 'closed' }],
  ['التحكم المروري: حركة المرور كثيفة على طريق المطار القديمة باتجاه بيروت', { general: false }],
  ['الرئيس سلام عبر منصة X: إغلاق طرق بيروت وحرق زيتونها ونخيلها لن يعيد شبرا محتلا', { general: false }],
  ['البطريرك الراعي: أشكّ بلبنانيّة من يقفل الطرقات ويحرق الأشجار', { general: false }],
]) test(`lebanon24: ${text}`, () => assert.deepEqual(run(text), want));

test('opinions and look-alike names from the archive', () => {
  assert.deepEqual(run('إقفال طريق المطار "خط أحمر" و"القليعات" ليس بديلاً له'), { general: false });
  assert.deepEqual(run('إعادة فتح اوتوستراد زحلة- الكرك عند نقطة الحمرا بلازا باتجاه الفرزل- رياق'), { general: false, 'karak-zahle': 'open', riyaq: 'open' });
  assert.equal(run('طريق المطار قُطعت.. تحركات مستمرّة')['airport-road'], 'closed');
  assert.equal(run('مُحتجون يقطعون الطريق عند مثلث خلدة').khalde, 'closed');
});

// 3anewin 7a2i2iye men 26/12/2026.
for (const [t, want] of [
  ['باسيل: كفى إذلالاً للناس.. على الدولة فتح طريق المطار', { general: false }],
  ['ضو لقيادة الجيش: أو دولة أو ميليشيا.. افتحوا الطرقات فوراً', { general: false }],
  ['مصادر عسكرية لـ\'الجديد\': اتصالات سياسية تجري لوقف التصعيد والجيش ينتظر القرار السياسي لإعادة فتح طريق المطار', { general: false }],
  ['حزب الله يعطّل طريق المطار.. والبحث يتّجه نحو القليعات', { general: false, 'airport-road': 'closed' }],
  ['تواصل اقفال الطرق المؤدية الى مطار بيروت احتجاجا على قرارات السلطة ضد المقاومة وجمهورها', { general: false, 'airport-road': 'closed' }],
  ['إعادة فتح الطريق تحت جسر شتورة', { general: false, chtaura: 'open' }],
  ['قطع السير على جسر جلالا بالإطارات المشتعلة بالاتجاهين', { general: false, jalala: 'closed' }],
  ['بلدية الشويفات: ما حصل ظهر اليوم اقتصر على إقفال أحد المنافذ الفرعيّة المخصّصة للدخول إلى المطار ولم يشمل مثلّث خلدة أو الطريق العام', { general: false }],
  ['بعد قطع طريق المطار... طيران الشرق الأوسط تلغي رحلة الدوحة الليلة', { general: false }],
  ['"لبنان 24": إعادة فتح طريقي قصقص والناعمة بعد إقفالهما', { general: false, naameh: 'open', qasqas: 'open' }],
  ['التحكم المروري: إعادة فتح السير على اوتوستراد خلدة', { general: false, khalde: 'open' }],
  ['5 عند الخامسة: مطار بيروت تحت وطأة قطع الطرق ولا تهدئة في العراق', { general: false }],
  ['إعادة فتح الطريق تحت جسر شتورا وقطعها عند تقاطع تعلبايا – شتورا (جسر جلالا)', { general: false, chtaura: 'closed', taalabaya: 'closed', jalala: 'closed' }],
  ['باسيل يهاجم إقفال طريق المطار... اللبنانيون خسروا ودائعهم وكرامتهم', { general: false }],
  ['باسيل يطالب بفتح طريق المطار والحوار', { general: false }],
  ['بالصّورة: طريق المطار لا يزال مقطوعًا!', { general: false, 'airport-road': 'closed' }],
  ['قطع الطريق بالاتجاهين عند جسر جلالا بالإطارات المشتعلة', { general: false, jalala: 'closed' }],
  ['التحكم المروري: قطع السير على اوتوستراد المتن السريع من قبل بعض المحتجين', { general: false, 'metn-express': 'closed' }],
  ['قطع طريق الكرك - المعلقة عند تقاطع محطة سلهب', { general: false, 'karak-zahle': 'closed' }],
  ['قطع الطريق من قبل العرب على مفرق عرمون بالاطارات المشتعلة', { general: false, aramoun: 'closed' }],
  ['محتجون يقطعون طريق زحلة - الكرك أمام محطة سلهب بالاطارات المشتعلة', { general: false, 'karak-zahle': 'closed' }],
  ['الوكالة الوطنية: محتجون يقطعون طريق الفنار بالقرب من مدرسة الكرمليت', { general: false, fanar: 'closed' }],
  ['قطع طريق الاشرفية- كرم الزيتون', { general: false, 'karm-zeitoun': 'closed' }],
  ['مناصرو حزب الله يعاودون حرق الإطارات في الطيونة بعد استقدام الجيش اللبناني آلية لفتح الطرقات', { general: false }],
  ['الجيش اللبناني يعمل على اعادة فتح طريق الكرك زحلة بعد مغادرة المحتجين', { general: false }],
  ['طريق عيناتا - الأرز مقطوعة بسبب تراكم الثلوج', { general: false, 'ainata-arz': 'closed' }],
  ['إقفال طريق الكرك - الطفيلة في الأردن بسبب الثلوج', { general: true }],
]) test(`today: ${t}`, () => assert.deepEqual(run(t), want));

test('a passing mention keeps a closure alive, but never starts one or beats a reopening', () => {
  const t0 = new Date('2026-12-26T12:00:00Z');
  const p = (title, h) => ({ title, text: '', url: `https://x/${h}`, publishedAt: new Date(+t0 + h * 3600e3) });
  const aside = 'بعد قطع طريق المطار... الميدل إيست تلغي رحلة';
  const at = (posts, h) => build([{ source: 'a', posts }], null, new Date(+t0 + h * 3600e3)).points.map((x) => x.status);
  assert.deepEqual(at([p('قطع طريق المطار', 0)], 4), []);
  assert.deepEqual(at([p('قطع طريق المطار', 0), p(aside, 2)], 4), ['closed']);
  assert.deepEqual(at([p('قطع طريق المطار', 0), p(aside, 2), p(aside, 4.5)], 6.5), []);
  assert.deepEqual(at([p(aside, 0)], 1), []);
  assert.deepEqual(at([p('قطع طريق المطار', 0), p('إعادة فتح طريق المطار', 1), p(aside, 1.2)], 1.5), ['open']);
});
test('a late copy on another site does not close a reopened road', () => {
  const t0 = new Date('2026-12-26T12:00:00Z');
  const p = (title, m) => ({ title, text: '', url: `https://x/${m}`, publishedAt: new Date(+t0 + m * 60e3) });
  const r = build([
    { source: 'لبنان24', posts: [p('"لبنان24": قطع السير تحت جسر شتورة باتجاه زحلة', 0), p('إعادة فتح الطريق تحت جسر شتورة', 30)] },
    { source: 'b', posts: [p('🚨*قطع السير تحت جسر شتورة بإتجاه زحلة*', 52)] },
  ], null, new Date(+t0 + 60 * 60e3));
  assert.deepEqual(r.points.map((x) => x.status), ['open']);
});
test('right after a reopening, another site has to say "again" to close it', () => {
  const t0 = new Date('2026-12-26T12:00:00Z');
  const p = (title, m) => ({ title, text: '', url: `https://x/${m}`, publishedAt: new Date(+t0 + m * 60e3) });
  const after = (title, m) => build([
    { source: 'a', posts: [p('إعادة فتح الطريق عند خلدة', 0)] }, { source: 'b', posts: [p(title, m)] },
  ], null, new Date(+t0 + 55 * 60e3)).points.map((x) => x.status);
  assert.deepEqual(after('محتجون يقطعون الطريق عند مثلث خلدة', 10), ['open']);
  assert.deepEqual(after('إعادة قطع الطريق عند مثلث خلدة', 10), ['closed']);
  assert.deepEqual(after('محتجون يقطعون الطريق عند مثلث خلدة', 40), ['closed']);
});

for (const [t, want] of [
  ['لا اتفاق على فتح طريق المطار', 'closed'],
  ['الجديد: لا اتفاق على فتح طريق المطار', 'closed'],
  ['لا اتفاق حتى الآن على إعادة فتح طريق المطار', 'closed'],
  ['فشل المفاوضات لفتح طريق المطار', 'closed'],
  ['لم يفتح طريق المطار بعد', 'closed'],
  ['عدم التوصل إلى اتفاق على فتح طريق المطار', 'closed'],
  ['المحتجون يرفضون فتح طريق المطار', 'closed'],
  ['اتفاق على فتح طريق المطار', null],
  ['مفاوضات لفتح طريق المطار', null],
  ['اتصالات لإعادة فتح طريق المطار', null],
  ['هل فشل فتح طريق المطار؟', null],
  ['إعادة فتح طريق المطار', 'open'],
  ['الجيش أعاد فتح طريق المطار بعد اتفاق مع المحتجين', 'open'],
  ['فتح طريق المطار بالاتجاهين', 'open'],
  ['تم فتح طريق المطار بعد مفاوضات', 'open'],
]) test(`talks about opening: ${t}`, () => assert.equal(run(t)['airport-road'] ?? null, want));

test('"no agreement to open" beats a reopening from a moment ago', () => {
  const t0 = new Date('2026-12-26T22:00:00Z');
  const p = (title, m) => ({ title, text: '', url: `https://x/${m}`, publishedAt: new Date(+t0 + m * 60e3) });
  const r = build([{ source: 'a', posts: [p('فتح طريق المطار', 0)] }, { source: 'b', posts: [p('لا اتفاق على فتح طريق المطار', 5)] }], null, new Date(+t0 + 6 * 60e3));
  assert.deepEqual(r.points.map((x) => x.status), ['closed']);
});

test('the two sides of the talks are not closed roads', () => {
  const want = { general: false, 'airport-road': 'closed' };
  assert.deepEqual(run('الجديد: الاتصالات بين بعبدا وحارة حريك لم تنجح حتى الساعة في فتح الطريق المؤدية الى المطار'), want);
  assert.deepEqual(run('لا اتفاق بين الجيش والمحتجين على فتح طريق المطار'), want);
});

for (const [t, want] of [
  ['الرئيسان عون وسلام: قطع طريق المطار ألحق أضراراً كبيرة بالمسافرين والمغتربين وانعكس سلباً على صورة لبنان', { general: false }],
  ['قطع طريق المطار يضر بالسياحة', { general: false }],
  ['محتجون: قطع طريق المطار بالاتجاهين', { general: false, 'airport-road': 'closed' }],
  ['التحكم المروري: قطع السير على طريق المطار', { general: false, 'airport-road': 'closed' }],
  ['قطع طريق المطار بالاتجاهين وتحويل السير', { general: false, 'airport-road': 'closed' }],
  ['الطرقات الجبلية المقطوعة بسبب تراكم الثلوج: عيناتا الارز كفرذبيان حدث بعلبك الهرمل سير الضنية', { general: false, 'ainata-arz': 'closed', 'oyoun-siman': 'closed' }],
]) test(`statements about a closure: ${t}`, () => assert.deepEqual(run(t), want));

for (const [t, want] of [
  ['بالفيديو: آليات للجيش اللبناني تعمل على إزالة الردميات وفتح طريق المطار أمام حركة السير', null],
  ['الجيش باشر بإزالة العوائق وفتح طريق المطار', null],
  ['الجيش أزال العوائق وفتح طريق المطار', 'open'],
  ['الجيش يعمل على إزالة الردم. إعادة فتح طريق المطار', 'open'],
]) test(`work still going on: ${t}`, () => assert.equal(run(t)['airport-road'] ?? null, want));

for (const [t, want] of [
  ['عون وسلام يدينان قطع طريق المطار ويحذّران من التصعيد', null],
  ['نواب بيروت ينددون بقطع طريق المطار', null],
  ['نقابات السياحة تستنكر إقفال طريق المطار', null],
  ['محتجون يقطعون طريق المطار والجيش يحذر', 'closed'],
  ['قطع طريق المطار بالإطارات المشتعلة', 'closed'],
]) test(`condemning a closure: ${t}`, () => assert.equal(run(t)['airport-road'] ?? null, want));

for (const [t, want] of [
  ['إقفال طريق مطار بيروت يربك المسافرين... من يتحمل مسؤولية الرحلات الفائتة؟', null],
  ['قطع طريق المطار يكبّد السياحة خسائر', null],
  ['إقفال طريق المطار بالإطارات المشتعلة', 'closed'],
  ['قطع طريق المطار يعرقل السير', 'closed'],
]) test(`commentary on a closure: ${t}`, () => assert.equal(run(t)['airport-road'] ?? null, want));

import { generateKeyPairSync, createVerify } from 'node:crypto';
import { newlyClosed, signed } from '../src/push.js';

test('push only for roads that just closed', () => {
  const p = (id, status, area = false) => ({ id, status, area });
  const before = { points: [p('a', 'closed'), p('b', 'open')] };
  assert.deepEqual(newlyClosed(before, { points: [p('a', 'closed'), p('b', 'closed'), p('c', 'closed'), p('d', 'open'), p('e', 'closed', true)] }), ['b', 'c']);
  assert.deepEqual(newlyClosed(before, { points: [p('a', 'closed')] }), []);
});

test('the Google sign-in token is signed correctly', async () => {
  const { privateKey, publicKey } = generateKeyPairSync('rsa', { modulusLength: 2048, privateKeyEncoding: { type: 'pkcs8', format: 'pem' }, publicKeyEncoding: { type: 'spki', format: 'pem' } });
  const [h, b, s] = (await signed({ client_email: 'x@y', private_key: privateKey }, 1000)).split('.');
  assert.ok(createVerify('RSA-SHA256').update(`${h}.${b}`).verify(publicKey, s, 'base64url'));
  assert.equal(JSON.parse(Buffer.from(b, 'base64url')).exp, 4600);
});

// Kel 3enwen sajjal 2ate3 b l archive men 22 la 28 Dec: l sa77 byeb2a, l ghalat ma byerja3.
const REAL = ['قطع أوتوستراد زياد الرحباني قبالة ملعب العهد وإعادة قطع طريق الصيفي عند شارع كنيسة الأرمن', 'قوات مكافحة الشغب تقطع شارع الحمرا قرب بلس إثر مناوشات مع المتظاهرين', 'قطع الطريق المطار باتجاه المدينة الرياضية والكولا', 'قطع طريق قصقص من قبل أهالي منطقة الطريق الجديدة', 'مراسل الجديد: قطع نفق المدينة الرياضية المؤدي إلى المطار بالاتجاهين', 'قطع اوتستراد زياد الرحباني من جهة المستشفى الحكومي', 'قطع طريق رأس النبع بالاتجاهين', 'قطع الطريق عند جسر الرينغ', 'مراسل الجديد: قطع شارع الحمرا قرب بلس', 'قطع طريق الشويفات قرب محطة الريشاني', 'قطع طريق بشارة الخوري وشتورا جلالا', 'مراسل الجديد: مناصرو حزب الله يقطعون طريق سليم سلام', 'إعادة فتح الطريق تحت جسر شتورا وقطعها عند تقاطع تعلبايا – شتورا (جسر جلالا)', 'قطع السير على جسر جلالا بالإطارات المشتعلة بالاتجاهين', 'قطع السير تحت جسر شتورة باتجاه زحلة', 'مُحتجون يقطعون الطريق عند مثلث خلدة', 'طريق المطار قُطعت.. تحركات "الحزب" مستمرّة بعد "ليلة حافلة"', 'قطع طريق سليم سلام الآن', 'محتجون يقطعون طريق برجا احتجاجاً على توقيف عدد من الشبان على خلفية حادثة إطلاق النار خلال تظاهرة الأحد', 'قطع طريقي عائشة بكار وكورنيش المزرعة', 'طريق شتورة مقطوعة بالسواتر الترابية والمستوعبات بالاتجاهين', 'اقفال الطريق عند جسر الواطي بالقرب من سوق الأحد', 'إقفال طريق المطار بالحواجز الإسمنتية وطريق القنطاري - بيروت بالاطارات المشتعلة (الوكالة الوطنية)', 'التحكم المروري: قطع السير على اوتوستراد المتن السريع من قبل بعض المحتجين', 'التحكم المروري: قطع السير على بولفار سن الفيل بالاطارات المشتعلة قرب ميرنا الشالوحي', 'التوتّر مستمرّ في مُحيط السرايا... وقطع طريق سليم سلام بمستوعبات النفايات (فيديو)', 'التحكم المروري: الطرقات الجبلية المقطوعة بسبب تراكم الثلوج هي عيناتا الأرز وكفردبيان حدث بعلبك والهرمل سير الضنية',
  'خلدة: قطع الطريق بالاتجاهين', 'تم قطع طريق المطار', 'محتجون أقدموا على قطع طريق المطار', 'خلدة - قطع السير بالاتجاهين', 'تجدد قطع طريق المطار'];
const TALK = ['LBCI: الهيئة العامة للطيران المدني والنقل الجوي في سوريا طرحت خلال اليومين الماضيين مبادرة تقضي بوضع مطار دمشق الدولي في خدمة حركة النقل الجوي اللبنانية كبديل عن مطار بيروت في حال اقتضت الحاجة على خلفية أزمة إقفال طريق المطار', 'اقفال طريق مطار بيروت يفتح باب البدائل: "القليعات ومطار دمشق" على طاولة البحث!', "فارس سعيد لـ'وهلق شو': اقفال طريق المطار قرار ايراني وعلى رئيسي الجمهورية والحكومة مصارحة الناس بأن ما يحصل هو انقلاب على الشرعية اللبنانية", 'إقفال طريق مطار بيروت يربك المسافرين... من يتحمل مسؤولية الرحلات الفائتة؟', 'بلدية الشويفات: ما حصل ظهر اليوم اقتصر على إقفال أحد المنافذ الفرعيّة المخصّصة للدخول إلى المطار ولم يشمل مثلّث خلدة أو الطريق العام', 'اجتماع في بعبدا لبحث أزمة قطع طريق المطار', 'خسائر السياحة من إقفال طريق المطار'];
for (const t of REAL) test(`real: ${t.slice(0, 70)}`, () => assert.ok(Object.values(run(t)).includes('closed')));
for (const t of TALK) test(`only talk: ${t.slice(0, 70)}`, () => assert.ok(!Object.values(run(t)).includes('closed')));

for (const [t, want] of [
  ['قطع طريق المطار القديم قرب الجسر', { general: false, 'old-airport-road': 'closed' }],
  ['إعادة فتح طريق المطار القديم', { general: false, 'old-airport-road': 'open' }],
  ['معلومات صحافية: أُعيدت جدولة جميع الرحلات التي تأثرت بالتحركات الأخيرة وإقفال طريق المطار', { general: false }],
  ['إجتماع بين الرئسين عون وسلام في بعبدا: قطع الطرق المؤدية إلى المطار اعتداء على حقّ المواطنين في التنقل بحرية', { general: false }],
  ['إقفال جميع الطرقات المؤدية إلى مطار رفيق الحريري الدولي في بيروت احتجاجًا على قرارات السلطة', { general: false, 'airport-road': 'closed' }],
]) test(`live headlines: ${t.slice(0, 60)}`, () => assert.deepEqual(run(t), want));

test('all Beirut roads open: closes every older Beirut closure, nothing else', () => {
  const now = new Date('2026-12-28T21:40:00Z');
  const post = (title, at) => ({ id: title, title, text: '', url: `https://x/${encodeURIComponent(title)}`, publishedAt: new Date(at) });
  const run = (title, more = []) => {
    const posts = [post('قطع طريق سليم سلام', '2026-12-28T19:00:00Z'), post('قطع طريق الصيفي', '2026-12-28T19:10:00Z'), post('قطع طريق شتورا', '2026-12-28T19:20:00Z'), post(title, '2026-12-28T21:00:00Z'), ...more];
    return Object.fromEntries(build([{ source: 'a', posts }], null, now).points.map((p) => [p.id, p.status]));
  };
  for (const t of ['مراسل MTV: كل الطرقات في بيروت أصبحت سالكة', '"التحكم المروري": مختلف الطرقات سالكة حالياً ضمن مدينة بيروت', 'التحكم المروري: اعادة فتح كل الطرقات المقطوعة ضمن العاصمة بيروت', 'إعادة فتح طريق المطار وسلوك جميع الطرقات في بيروت']) {
    const r = run(t);
    assert.deepEqual([r['salim-salam'], r.saifi, r.chtaura], ['open', 'open', 'closed'], t);
  }
  for (const t of ['جميع الطرقات المؤدية إلى بيروت سالكة', 'سلام: يجب فتح جميع الطرقات في بيروت', 'متى تصبح كل الطرقات في بيروت سالكة؟', 'محتجون: لن نسمح بفتح كل الطرقات في بيروت', 'التحكم المروري: جميع الطرقات في بيروت سالكة باستثناء طريق سليم سلام']) {
    assert.equal(run(t)['salim-salam'], 'closed', t);
  }
  assert.equal(run('كل الطرقات في بيروت سالكة', [post('إعادة قطع طريق الصيفي', '2026-12-28T21:20:00Z')]).saifi, 'closed');
});

test('MTV: Arabic headlines of the last day from the official news sitemap', () => {
  const item = (lang, at, title) => `<url><loc>https://www.mtv.com.lb/news/1</loc><news:news><news:publication><news:name>MTV</news:name><news:language>${lang}</news:language></news:publication><news:publication_date>${at}</news:publication_date><news:title>${title}</news:title></news:news></url>`;
  const posts = parseMtv(`<urlset>${item('ar', '2026-12-28T20:20:29+02:00', '&quot;التحكم&quot;: إعادة فتح طريق شتورا')}${item('en', '2026-12-28T20:20:29+02:00', 'x')}${item('ar', '2026-12-26T20:20:29+02:00', 'قديم')}</urlset>`, new Date('2026-12-28T20:00:00Z'));
  assert.deepEqual(posts.map((p) => [p.title, p.publishedAt.toISOString()]), [['"التحكم": إعادة فتح طريق شتورا', '2026-12-28T18:20:29.000Z']]);
  assert.throws(() => parseMtv('<html>'));
});

test('lebanon24: the feed is an hour early in winter only', () => {
  const at = (iso) => [{ publishedAt: new Date(iso) }], out = (iso, now) => fixClock(at(iso), new Date(now))[0].publishedAt.toISOString();
  assert.equal(out('2026-12-29T16:30:06Z', '2026-12-29T17:57:00Z'), '2026-12-29T17:30:06.000Z');
  assert.equal(out('2026-12-29T23:30:00Z', '2026-12-30T01:00:00Z'), '2026-12-30T00:30:00.000Z');
  assert.equal(out('2026-07-10T16:30:00Z', '2026-07-10T18:00:00Z'), '2026-07-10T16:30:00.000Z');
  // Iza salla7ou l sa3a.
  assert.equal(out('2026-12-29T17:50:00Z', '2026-12-29T17:57:00Z'), '2026-12-29T17:50:00.000Z');
});

test('reopened by the army after a scuffle', () => {
  const s = (title) => extract({ title, text: '' }).hits.map((h) => `${h.place.id}:${h.status}`);
  assert.deepEqual(s('إشكال في سليم سلام بين عناصر "الحزب" والجيش يتدخل ويفتح الطريق'), ['salim-salam:open']);
  assert.deepEqual(s('على الجيش أن يفتح طريق المطار'), []);
  assert.deepEqual(s('الجيش يستعد لفتح طريق المطار'), []);
  assert.deepEqual(s('التحكم المروري: جميع الطرقات في بيروت سالكة باستثناء جسر الرينغ'), []);
});
