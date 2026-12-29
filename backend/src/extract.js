import { places } from './places.js';

export const normalize = (s) => s
  .normalize('NFD').replace(/[\u0300-\u036f\u064b-\u0655]/g, '')
  .replace(/[أإآ]/g, 'ا').toLowerCase()
  .replace(/['’`]/g, '').replace(/[-–—_/]/g, ' ').replace(/\s+/g, ' ').trim();

const ROAD = /\b(roads?|highways?|streets?|bridges?|intersections?|traffic|tunnels?|routes?)\b|طريق|طرق|اوتو?ستراد|جسر|السير|نفق|شارع/;
const CLOSED = /\b(block(s|ed|ing)?|clos(e|es|ed|ing|ures?)|cut off|shut|impassable|roadblocks?|blockades?)\b|(قطع|اقفال|اغلاق|اغلق|اقفل|قطعوا|يقطعون|تقطع|تسكير) .*(طريق|طرق|السير|اوتو?ستراد|جسر|نفق|مدخل|شارع)|(?:يعطل|عطل|يشل|يشلون|يقفل|يقفلون|يغلق|يغلقون) (?:ال)?(?:طريق|طرق|السير|اوتو?ستراد|جسر|نفق)|(طريق|طرق|السير|اوتو?ستراد|جسر|نفق|مدخل|شارع).* (?:ال)?(مقطوع|مقفل|مغلق|مسكر|قطعت|اقفلت|اغلقت)/;
const OPEN = /\b(reopen(s|ed)?|re opened|cleared|(remain(s|ed)?|is|are|now) (fully )?open|unblocked|passable)\b|(?<!\p{L})(?:(اعاد[هة]|اعيد|يعيد|تم|اعاد الجيش) فتح|فتح (?:ال)?(?:طريق|طرق|سير|اوتو?ستراد|جسر))|(?:الجيش|القوى الامني[هة]|قوى الامن).*(?<!\p{L})و?(?:يفتح|تفتح) (?:ال)?(?:طريق|طرق|طرقات|جسر)|فتحت|سالك/u;
// 7ake 3an niye, amr, su2al aw l mosta2bal: mesh khabar enno sar.
const NOT_FACT = /\b(calls?|called|calling|urges?|urged|orders?|ordered|instruct\w*|plans?|planned|threat\w*|warns?|warned|will|would|could|may|might|tomorrow|suspend\w*|postpone\w*|cancel\w*|condemn\w*|denounc\w*|den(y|ies|ied)|attempt\w*|tr(y|ies|ied)|prevent\w*|if|against|not|no longer|yet to|deploy\w*)\b|\?|؟|دعوات|سيارات? الاسعاف|(?<!\p{L})(دعا|دعت|يدعو|ندعو|غدا|نفى|نفت|ينفي|تنفي|سيتم|سوف|لن|يحاول|يحاولون|محاوله|محاولة|لم|ولم|تحضيرات|لقطع|لاقفال|لاعاده|لاعادة|كانت|(?<!من )قبل|تهديد|هدد|يهدد|تعليق|رفض|يرفض|مرفوض|ندين|يدين|دان|استنكر|يستنكر|نستنكر|ينتقد|انتقد|منع|لمنع|كاذب|مضلل|مفبرك|شائعه|شائعة|اشاعه|اشاعة|قديمه|قديمة|ارشيف)(?!\p{L})|خط احمر|لا صح|غير صحيح|ليس صحيح/u;

// "3ala l dawle fat7 l tari2", "Bassil: ...": talab aw ra2y, mesh khabar enno l tari2 fat7et.
const DEMAND = /(?<!\p{L})(افتحوا|يجب|ضرور[هة]|مطلوب|المطلوب|المطالب[هة]|مطالب(?:ا|ين)?|يطالب|طالب|طالبت|نطالب|ينتظر|تنتظر|بانتظار|يعمل على|تعمل على|يعملون على|العمل على|على (?:الدول[هة]|الجيش|الحكوم[هة]|القوى|الاجهز[هة]|الوزير|السلط[هة]))(?!\p{L})/u;
const AUTHORITY = /التحكم|الجديد|القنا[هة]|lbci|mtv|الجيش|قوى الامن|قوي الامن|الامن الداخلي|لبنان ?24|مراسل|الوكال[هة]|الدفاع المدني|بلدي[هة]|وزار[هة]|الاشغال|بالفيديو|بالصور|عاجل|army|traffic|isf|nna|tmc|breaking/;
const quoted = (title) => { const m = normalize(title).match(/^([^:]{2,70}):/); return Boolean(m) && !AUTHORITY.test(m[1]) && !ROAD.test(m[1]) && !/محتج|اهالي|متظاهر|مصادر|معلومات/.test(m[1]) && !(m[1].split(' ').length < 5 && findPlaces(m[1]).length); };
// "Ba3d 2ate3 tari2 l matar...": l khabar 3an shi tene. Bi2akked enno ba3da ma2tou3a, bas ma byefta7 2ate3 jdid.
const ASIDE = /(?<!\p{L})(?:بعد|اثر|عقب|جراء|بسبب|نتيج[هة]|وسط|رغم|في ظل|تحت وطا[هة]|عن|(?:ردا|تعليقا|احتجاجا) على|حول|ضد|خلال|اثناء|يهاجم|هاجم|يبرر|يدافع عن) (?:ال)?(?:قطع|اقفال|اغلاق)(?!\p{L})[^،,]*|(?:ال)?(?:قطع|اقفال|اغلاق) المتكرر[^،,]*/gu;

// "La ettifa2 3ala fat7 l tari2", "fashal ... fat7": khabar enna ba3da ma2tou3a.
const VERB = '(?:اعاد[هة] )?(?:فتح|تفتح|يفتح|فتحت)(?!\\p{L})';
const STAY = new RegExp(`(?<!\\p{L})[وف]?(?:(?:لا|دون|بدون|عدم|من غير|بلا|من دون) (?:اي )?(?:اتفاق|توافق|التوصل|قرار|نيه|نية|بوادر|حل)?|لم|لن|فشل|فشلت|تعثر|تعذر|رفض|يرفض|يرفضون|رفضوا) ?(?:[^.،,]{0,30}?(?:على|ل|في|ب|الى) ?)?(?:ال)?${VERB}`, 'u');
// Ettifa2, mofawadat, masa3e: 7ake 3an l fate7, l tari2 ba3da ma fat7et.
const TALKS = new RegExp(`(?<!\\p{L})(?:و|ال|وال)?(?:اتفاق|توافق|اتفقوا|مفاوضات|تفاوض|اتصالات|مساع|مساعي|مساعٍ|جهود|محاولات|وساط[هة]|قرار|اجتماع|خط[هة]|وعد|وعود|تعهد|شروط|شرط|مقابل|مهل[هة]|حتى|الى حين|لحين|ريثما)(?!\\p{L})[^.،,]{0,40}?(?<!\\p{L})(?:ال|ل|ب)?${VERB}`, 'u');

// Khabar 2ate3 7a2i2e: ya fi fe3l ("yo2ta3oun", "ma2tou3a"), ya bi ballesh fi ("2at3 tari2 X"). "Azmet i2fal tari2 l matar"
// b nos l jemle, aw "i2fal l tari2 yorbek...", aw ra2y 7ada: 7ake 3an 2ate3, mesh 2ate3 jdid.
const NOUN = /(?<!\p{L})[وب]?(?:قطع|اقفال|اغلاق|تسكير)(?!\p{L})/u;
const LEAD = /^(?:(?:عاجل|بالفيديو|بالصور|فيديو|صور[هة]?|الان|هلا|تم|يتم|جرى|يجري|اعاد[هة]|معاود[هة]|تجدد|يتجدد|تواصل|يتواصل|استمرار|يستمر|استمر|مستمر|لا يزال|افيد|افادت?|سجل|رصد|عن|ب|حالي[اه]|ايضا|اليوم|صباحا|مساء|كما|ثم|[•"«]+) ?)*$|(?:اقدم|يقدم|اقدام|عمد|يعمد|عاد|قام|يقوم)\p{L}* .{0,50}(?:على|الى|ب) ?$/u;
const REMARK = /(?<!\p{L})(?:ي(?!سوع|وم|عرقل|قطع|شمل|متد)\p{L}{3,}|الحق|ادى|ادت|اضر|يضر|تضر|اساء|تسبب|انعكس|اربك|حرم|كبد|جريم[هة]|اعتداء|مرفوض|قرار|عمل|امر|ليس|لا|هو|هي)(?!\p{L})/u;
// "Kel toro2 Beirut salke", "fat7 kel l tor2at l ma2tou3a dimen l 3asme".
const ALL = '(?:كل|جميع|مختلف|كاف[هة]|سائر) (?:ال)?(?:طرقات|طرق|شوارع)';
const ALL_OPEN = new RegExp(`(?:فتح|سلوك|فتحت) ${ALL}|${ALL}.*(?:سالك|مفتوح|فتحت)|سالك[هة]? .*${ALL}`, 'u');
const BEIRUT = /(?<!\p{L})(?:[بول]?بيروت|العاصم[هة])(?!\p{L})/u;
const EXCEPT = /باستثناء|ما عدا|عدا|سوى|الا |معظم|مودي[هة]|بين بيروت|ضاحي[هة]/;

function event(c, opinion) {
  if (!NOUN.test(c) || /قطع (?:ال)?(?:عدد|محتج|متظاهر|شبان|شباب|اهالي|مواطن|مناصر|جيش)/.test(c)) return true;
  if (CLOSED.test(c.replace(new RegExp(NOUN, 'gu'), ' # '))) return true;
  if (opinion) return false;
  const t = c.replace(/^[^:]{2,70}: ?/, (m) => (NOUN.test(m) ? m : ''));
  return t.split(/[،,:] ?/).some((part) => {
    const at = part.search(NOUN);
    if (at < 0) return false;
    const before = part.slice(0, at).trim();
    const starts = LEAD.test(before) || (before.split(' ').length < 5 && !REMARK.test(before) && findPlaces(before).length > 0);
    return starts && !REMARK.test(part.slice(at).split(/ و(?=\p{L}{3})/u)[0]);
  });
}

const esc = (s) => s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
const L = '(?<![\\p{L}\\p{N}])', R = '(?![\\p{L}\\p{N}])';
const matchers = places
  .flatMap((place) => place.aliases.map((a) => {
    const alias = normalize(a);
    // Asma2 l modon: bas iza "in Tripoli", mesh "Tripoli residents...".
    const lead = place.area && /[a-z]/.test(alias) ? '(?:in|at|near|around|through) (?:the )?' : /[ء-ي]/.test(alias) ? '[وبلف]?' : '';
    return { place, len: alias.length, re: new RegExp(`${L}${lead}${esc(alias)}${R}`, 'gu') };
  }))
  .sort((a, b) => b.len - a.len);

export function findPlaces(text) {
  // "fi ettijeh Zahle": Zahle hiye l wejha, mesh mawke3 l 2ate3.
  let rest = normalize(text).replace(/الحمرا بلازا/g, ' # ').replace(/الطريق المودي[هة]? الى المطار/g, 'طريق المطار').replace(/(?:في |ب)?اتجاه \p{L}+|(?<!\p{L})(?:نحو|toward|towards) \p{L}+/gu, ' # ');
  const found = new Map();
  for (const { place, re } of matchers) {
    rest = rest.replace(re, () => { found.set(place.id, place); return ' # '; });
  }
  // "Otostrad Riyaq - Baalbek": l mawke3 Riyaq, mesh madinet Baalbek kella.
  const all = [...found.values()];
  return all.some((x) => !x.area) ? all.filter((x) => !x.area) : all;
}

const clauses = (text) => text.split(/\n+/).map(normalize).join(' . ')
  // "I3adet fate7 X w 2at3a 3end Y"
  .replace(/ و(?:قطعها|اقفالها|اغلاقها)(?!\p{L})/gu, ' وقطع الطريق')
  .split(/[.!;…]+\s*|,? (?:while|but|however|whereas|although)\b,?|(?<=[?؟])| (?:فيما|بينما|لكن) | و(?=(?:استمرار|اعاد[هة]|اعيد|فتح|قطع|اقفال|اغلاق) )/)
  .map((s) => s?.trim()).filter(Boolean);

/** Post -> { hits: [{place, status}], general, still }. still: amken nzakaro bel jemle enna ba3da ma2tou3a. general: fi 2ate3 toro2 bas bala mawke3 wade7. */
export function extract(post) {
  const hits = new Map();
  const still = new Map();
  const opinion = quoted(post.title);
  let general = false, allOpen = false;
  let working = false, current = -1, prior = '';
  let inherited = null;
  let list = null; // "L toro2 l ma2tou3a:" w ba3da no2at
  for (const [sentence, whole] of [post.title, post.text].flatMap((t) => (t ?? '').split(/[\n.!;…]+/)).flatMap((t, i) => clauses(t).map((w) => [i, w]))) {
    if (sentence !== current) { current = sentence; working = false; prior = ''; }
    const c = OPEN.test(whole) ? whole : whole.replace(ASIDE, ' ').trim();
    if (c !== whole && CLOSED.test(whole) && !CLOSED.test(c)) {
      if (!NOT_FACT.test(whole)) for (const place of findPlaces(whole)) still.set(place.id, place);
      continue;
    }
    const open = OPEN.test(c) || ALL_OPEN.test(c);
    const context = prior;
    prior = c;
    const closed = CLOSED.test(c);
    let status = null;
    // Lezem yenshaf abel "open": "la ettifa2 3ala fat7 l tari2" fiya "fat7 l tari2".
    const stay = STAY.test(c) && !/نفى|نفت|ينفي|تنفي|[?؟]/.test(c);
    if (stay) status = opinion ? null : 'closed';
    else if (!NOT_FACT.test(c)) {
      // "reopened ... blocked earlier" = fat7et. Ghayr hek, l tnen sawa mesh wade7.
      if (open && closed) status = /\b(reopened|cleared)\b|(اعاد[هة]|اعيد|يعيد|تم|اعاد الجيش) فتح|فتح (?:ال)?(?:طريق|طرق|سير|اوتو?ستراد|جسر)|فتحت/.test(c) ? 'open' : null;
      else if (open) status = 'open';
      else if (closed) status = 'closed';
    }
    if (status === 'closed' && !stay && !event(c, opinion || /(?<!\p{L})(?:التي|الذي|الذين)(?!\p{L})/u.test(context))) {
      for (const place of findPlaces(c)) still.set(place.id, place);
      continue;
    }
    // "Ta3mal 3ala izalet l radm w fat7 l tari2": l shoghol ba3do meshe. L jemle bten2asam 3and "w fat7".
    if (/(?<!\p{L})(?:يعمل|تعمل|يعملون|العمل|بدا|بدات|يبدا|تبدا|تباشر|يباشر|باشر|باشرت|المباشر[هة]) (?:على|ب)?/u.test(c)) working = true;
    if (status === 'open' && (opinion || working || DEMAND.test(c) || TALKS.test(c))) status = null;
    // "L ettisalet bayn Baabda w Haret Hreik lam tanja7 bi fat7...": hawde ahl l 7ake, mesh mawke3 l 2ate3.
    // "Kel shi salek bestesna2 l Ring": l Ring ba3da ma2tou3a, ma mn2oul fat7et.
    const found = findPlaces(status === 'open' ? c.replace(/(?:باستثناء|ما عدا|ماعدا).*/, ' ') : stay ? c.replace(/(?<!\p{L})بين \p{L}+(?: \p{L}+)? و\p{L}+(?: \p{L}+)?/gu, ' ') : c);
    if (status === 'open' && ALL_OPEN.test(c) && BEIRUT.test(c) && !EXCEPT.test(c)) allOpen = true;
    if (c.startsWith('•') && !status && !open && !closed) {
      if (list && !NOT_FACT.test(c)) for (const place of found) hits.set(place.id, { place, status: list });
      continue;
    }
    if (!c.startsWith('•')) list = /:$/.test(c) ? status : null;
    if (status && (ROAD.test(c) || /\bblock/.test(c))) {
      if (status === 'closed' && ROAD.test(c) && !opinion) general = true;
      for (const place of found) hits.set(place.id, { place, status, ...(stay && { stay }) });
      inherited = status;
    } else if (inherited && !open && !closed && found.length && /\b(include|including|namely|these are)\b/.test(c) && !NOT_FACT.test(c)) {
      for (const place of found) hits.set(place.id, { place, status: inherited });
    }
  }
  const result = [...hits.values()];
  return { hits: result, general: general && !result.length, allOpen, still: [...still.values()].filter((x) => !hits.has(x.id)) };
}
