// Bi jammi3 pipeline.js la Supabase Edge Function "fetch-news".
import { build } from 'esbuild';
import { readFileSync, writeFileSync } from 'node:fs';
import { places } from './src/places.js';
import { normalize } from './src/extract.js';
// Masader Supabase kella bel 3arabe: l asma2 l latiniyye btekhod matra7 bala fayde (7ad l tanzil 64 KB).
const arabic = places.map((p) => [p.id, p.ar, p.lat, p.lng, p.aliases.filter((a) => /[ء-ي]/.test(a)).map((a) => (normalize(a) === normalize(p.ar) ? '' : a)).join('|'), +p.area]);
const v = JSON.parse(readFileSync('node_modules/fast-xml-parser/package.json')).version;
const out = process.argv[2] ?? 'dist/pipeline.js';
await build({
  entryPoints: ['src/pipeline.js'], bundle: true, format: 'esm', platform: 'neutral', charset: 'utf8', minify: true,
  external: ['fast-xml-parser'], outfile: out,
  plugins: [{ name: 'sources', setup: (b) => { b.onLoad({ filter: /src\/places\.js$/ }, () => ({ contents: `export const places = ${JSON.stringify(arabic)}.map(([id, ar, lat, lng, a, area]) => ({ id, ar, lat, lng, aliases: a.split('|').map((x) => x || ar), area: !!area }))` })); b.onResolve({ filter: /sources\/index\.js$/ }, () => ({ path: new URL('./src/pipeline-edge-sources.js', import.meta.url).pathname })); } }],
});
writeFileSync(out, readFileSync(out, 'utf8').replaceAll('"fast-xml-parser"', `"npm:fast-xml-parser@${v}"`));
