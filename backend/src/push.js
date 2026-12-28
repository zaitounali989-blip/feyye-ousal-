// Eshara lal telephonet bas yotla3 2ate3 jdid (Firebase Cloud Messaging). Ma fiya wala mawke3 wala esem 7ada:
// kel telephone bi shuf la7alo iza l 2ate3 3a tari2o. L meftah b secret FIREBASE_KEY, ma byen7at bel code.

/** Toro2 n2ata3o ba3d ekher marra: ya jdide, ya kenet mafto7a. Tajdid khabar 3an nafs l 2ate3 mesh jdid. */
export const newlyClosed = (before, after) => {
  const shut = new Set((before?.points ?? []).filter((p) => p.status === 'closed').map((p) => p.id));
  return after.points.filter((p) => p.status === 'closed' && !p.area && !shut.has(p.id)).map((p) => p.id);
};

const b64 = (x) => btoa(typeof x === 'string' ? x : String.fromCharCode(...new Uint8Array(x)))
  .replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');

export async function signed(account, now = Math.floor(Date.now() / 1000)) {
  const body = `${b64(JSON.stringify({ alg: 'RS256', typ: 'JWT' }))}.${b64(JSON.stringify({
    iss: account.client_email, scope: 'https://www.googleapis.com/auth/firebase.messaging',
    aud: 'https://oauth2.googleapis.com/token', iat: now, exp: now + 3600,
  }))}`;
  const der = Uint8Array.from(atob(account.private_key.replace(/-----[^-]+-----|\s/g, '')), (c) => c.charCodeAt(0));
  const key = await crypto.subtle.importKey('pkcs8', der, { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' }, false, ['sign']);
  return `${body}.${b64(await crypto.subtle.sign('RSASSA-PKCS1-v1_5', key, new TextEncoder().encode(body)))}`;
}

const ask = async (what, url, init) => {
  const res = await fetch(url, { ...init, method: 'POST', signal: AbortSignal.timeout(15000) });
  if (!res.ok) throw new Error(`${what}: HTTP ${res.status} ${(await res.text()).slice(0, 200)}`);
  return res.json();
};

export async function push(json, topic, ids) {
  // Ma mnkhalle resalet l khata2 l asliye totla3: momken yekoun fiya 2et3a men l meftah.
  let account;
  try { account = JSON.parse(json); } catch { throw new Error(json ? 'FIREBASE_KEY is not valid JSON' : 'FIREBASE_KEY is missing'); }
  if (!account?.private_key || !account.client_email || !account.project_id) throw new Error('FIREBASE_KEY is not a service account key');
  const { access_token } = await ask('token', 'https://oauth2.googleapis.com/token', {
    body: new URLSearchParams({ grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer', assertion: await signed(account) }),
  });
  await ask('send', `https://fcm.googleapis.com/v1/projects/${account.project_id}/messages:send`, {
    headers: { authorization: `Bearer ${access_token}`, 'content-type': 'application/json' },
    body: JSON.stringify({ message: { topic, data: { closed: ids.join(',').slice(0, 1000) }, android: { priority: 'high', ttl: '1800s' } } }),
  });
}
