import { readFile, writeFile } from 'node:fs/promises';
import { refresh } from './pipeline.js';

const out = process.env.OUT ?? 'closures.json';
let previous = null;
try { previous = JSON.parse(await readFile(out, 'utf8')); } catch { /* awwal marra */ }

const data = await refresh(previous);
await writeFile(out, JSON.stringify(data, null, 1));
console.log(`points: ${data.points.length}, alerts: ${data.alerts.length}`);
