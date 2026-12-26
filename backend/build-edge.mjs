// Bi jammi3 pipeline.js la Supabase Edge Function "fetch-news".
import { build } from 'esbuild';
import { readFileSync, writeFileSync } from 'node:fs';
const v = JSON.parse(readFileSync('node_modules/fast-xml-parser/package.json')).version;
const out = process.argv[2] ?? 'dist/pipeline.js';
await build({
  entryPoints: ['src/pipeline.js'], bundle: true, format: 'esm', platform: 'neutral', charset: 'utf8', minifyWhitespace: true,
  external: ['fast-xml-parser'], outfile: out,
  plugins: [{ name: 'sources', setup: (b) => b.onResolve({ filter: /sources\/index\.js$/ }, () => ({ path: new URL('./src/pipeline-edge-sources.js', import.meta.url).pathname })) }],
});
writeFileSync(out, readFileSync(out, 'utf8').replaceAll('"fast-xml-parser"', `"npm:fast-xml-parser@${v}"`));
