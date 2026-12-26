import { sources } from './sources/index.js';
import { build } from './build.js';

/** Nafs l shoghol la GitHub Actions w la Supabase. */
export async function refresh(previous) {
  const state = previous?.state ?? {};
  const batches = await Promise.all(sources.map(async (s) => {
    try {
      return { source: s.name, posts: await s.fetchPosts(state) };
    } catch (e) {
      console.error(`::warning::${s.name}: ${e.message}`);
      return { source: s.name, error: true };
    }
  }));
  for (const b of batches) console.log(`${b.source}: ${b.error ? 'FAILED' : `${b.posts.length} posts`}`);
  return { ...build(batches, previous), state };
}
