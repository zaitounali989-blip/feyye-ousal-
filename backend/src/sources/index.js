import { nna } from './nna.js';
import { telegram } from './telegram.js';

// La tzid masdar (TMC masalan): ektob tmc.js bi nafs l shakl w zido hon.
// Kel masdar: { name, fetchPosts(state): Promise<Post[]> }
// Post: { id, title, text, url, publishedAt: Date }
//
// LBCI (./lbci.js) jehez bas mwa22af: mawke3on rafad l server. Zido hon bas ya3to ezen.
export const sources = [nna, ...telegram];
