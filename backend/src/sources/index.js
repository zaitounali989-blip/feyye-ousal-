import { lebanon24 } from './lebanon24.js';
import { janoubia, safir } from './janoubia.js';
import { mtv } from './mtv.js';
import { rssSources } from './rss.js';
import { telegram } from './telegram.js';

// La tzid masdar (TMC masalan): ektob tmc.js bi nafs l shakl w zido hon.
// Kel masdar: { name, fetchPosts(state): Promise<Post[]> }
// Post: { id, title, text, url, publishedAt: Date }
//
// LBCI (./lbci.js) w NNA (./nna.js) jehzin bas mwa22afin: mawe2e3on rafado l server (403). Zido hon bas ya3to ezen.
export const sources = [lebanon24, mtv, janoubia, safir, ...rssSources, ...telegram];
