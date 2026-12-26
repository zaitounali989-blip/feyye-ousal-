import { places } from './places.js';

export const normalize = (s) => s
  .normalize('NFD').replace(/[\u0300-\u036f\u064b-\u0655]/g, '')
  .replace(/[أإآ]/g, 'ا').toLowerCase()
  .replace(/['’`]/g, '').replace(/[-–—_/]/g, ' ').replace(/\s+/g, ' ').trim();

const ROAD = /\b(roads?|highways?|streets?|bridges?|intersections?|traffic|tunnels?|routes?)\b|طريق|طرق|اوتو?ستراد|جسر|السير|نفق|شارع/;
const CLOSED = /\b(block(s|ed|ing)?|clos(e|es|ed|ing|ures?)|cut off|shut|impassable|roadblocks?|blockades?)\b|(قطع|اقفال|اغلاق|اغلق|اقفل|قطعوا|يقطعون|تقطع|تسكير) .*(طريق|طرق|السير|اوتو?ستراد|جسر|نفق|مدخل|شارع)|(طريق|طرق|السير|اوتو?ستراد|جسر|نفق|مدخل|شارع).* (?:ال)?(مقطوع|مقفل|مغلق|مسكر|قطعت|اقفلت|اغلقت)/;
const OPEN = /\b(reopen(s|ed)?|re opened|cleared|(remain(s|ed)?|is|are|now) (fully )?open|unblocked|passable)\b|(اعاد[هة]|اعيد|يعيد|تم|اعاد الجيش) فتح|فتح (?:ال)?(?:طريق|طرق|سير|اوتو?ستراد|جسر)|فتحت|سالك/;
// 7ake 3an niye, amr, su2al aw l mosta2bal: mesh khabar enno sar.
const NOT_FACT = /\b(calls?|called|calling|urges?|urged|orders?|ordered|instruct\w*|plans?|planned|threat\w*|warns?|warned|will|would|could|may|might|tomorrow|suspend\w*|postpone\w*|cancel\w*|condemn\w*|denounc\w*|den(y|ies|ied)|attempt\w*|tr(y|ies|ied)|prevent\w*|if|against|not|no longer|yet to|deploy\w*)\b|\?|؟|دعوات|سيارات? الاسعاف|(?<!\p{L})(دعا|دعت|يدعو|ندعو|غدا|نفى|نفت|ينفي|تنفي|سيتم|سوف|لن|يحاول|يحاولون|محاوله|محاولة|تحضيرات|لقطع|لاقفال|لاعاده|لاعادة|كانت|(?<!من )قبل|تهديد|هدد|يهدد|تعليق|رفض|يرفض|مرفوض|ندين|يدين|دان|استنكر|يستنكر|نستنكر|ينتقد|انتقد|منع|لمنع|كاذب|مضلل|مفبرك|شائعه|شائعة|اشاعه|اشاعة|قديمه|قديمة|ارشيف)(?!\p{L})|خط احمر|لا صح|غير صحيح|ليس صحيح/u;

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
  let rest = normalize(text).replace(/الحمرا بلازا/g, ' # ').replace(/(?:في |ب)?اتجاه \p{L}+|(?<!\p{L})(?:نحو|toward|towards) \p{L}+/gu, ' # ');
  const found = new Map();
  for (const { place, re } of matchers) {
    rest = rest.replace(re, () => { found.set(place.id, place); return ' # '; });
  }
  // "Otostrad Riyaq - Baalbek": l mawke3 Riyaq, mesh madinet Baalbek kella.
  const all = [...found.values()];
  return all.some((x) => !x.area) ? all.filter((x) => !x.area) : all;
}

const clauses = (text) => text.split(/\n+/).map(normalize).join(' . ')
  .split(/[.!;…]+\s*|,? (?:while|but|however|whereas|although)\b,?|(?<=[?؟])| (?:فيما|بينما|لكن) | و(?=(?:استمرار|اعاد[هة]|اعيد|فتح|قطع|اقفال|اغلاق) )/)
  .map((s) => s?.trim()).filter(Boolean);

/** Post -> { hits: [{place, status}], general }. general: fi 2ate3 toro2 bas bala mawke3 wade7. */
export function extract(post) {
  const hits = new Map();
  let general = false;
  let inherited = null;
  let list = null; // "L toro2 l ma2tou3a:" w ba3da no2at
  for (const c of [post.title, post.text].flatMap(clauses)) {
    const open = OPEN.test(c);
    const closed = CLOSED.test(c);
    let status = null;
    if (!NOT_FACT.test(c)) {
      // "reopened ... blocked earlier" = fat7et. Ghayr hek, l tnen sawa mesh wade7.
      if (open && closed) status = /\b(reopened|cleared)\b|(اعاد[هة]|اعيد|يعيد|تم|اعاد الجيش) فتح|فتح (?:ال)?(?:طريق|طرق|سير|اوتو?ستراد|جسر)|فتحت/.test(c) ? 'open' : null;
      else if (open) status = 'open';
      else if (closed) status = 'closed';
    }
    const found = findPlaces(c);
    if (c.startsWith('•') && !status && !open && !closed) {
      if (list && !NOT_FACT.test(c)) for (const place of found) hits.set(place.id, { place, status: list });
      continue;
    }
    if (!c.startsWith('•')) list = /:$/.test(c) ? status : null;
    if (status && (ROAD.test(c) || /\bblock/.test(c))) {
      if (status === 'closed' && ROAD.test(c)) general = true;
      for (const place of found) hits.set(place.id, { place, status });
      inherited = status;
    } else if (inherited && !open && !closed && found.length && /\b(include|including|namely|these are)\b/.test(c) && !NOT_FACT.test(c)) {
      for (const place of found) hits.set(place.id, { place, status: inherited });
    }
  }
  const result = [...hits.values()];
  return { hits: result, general: general && !result.length };
}
