// Supabase: bala Telegram, la2an l bot mesh mfa33al.
import { lebanon24 } from './sources/lebanon24.js';
import { janoubia, safir } from './sources/janoubia.js';
import { mtv } from './sources/mtv.js';
import { rssSources } from './sources/rss.js';

export const sources = [lebanon24, mtv, janoubia, safir, ...rssSources];
