// What the link page does, without the page: tested by
// firebase/test/link.test.mjs.

const HOUR = 60 * 60 * 1000;
const MAX = { campaign: 255, adgroup: 255, creative: 255, label: 255 };
const PARAMS = { c: 'campaign', g: 'adgroup', cr: 'creative', label: 'label' };

export function tokenFrom(pathname) {
  const match = /^\/l\/([a-z0-9_-]{4,40})\/?$/.exec(pathname);
  return match ? match[1] : null;
}

/** [touchPoints]: an iPad calls itself a Mac, and a Mac has no touch screen. */
export function osFrom(userAgent, touchPoints = 0) {
  if (/android/i.test(userAgent)) return 'android';
  if (/iphone|ipad|ipod/i.test(userAgent)) return 'ios';
  if (/macintosh/i.test(userAgent) && touchPoints > 1) return 'ios';
  return 'other';
}

export function newId(random = crypto) {
  const bytes = random.getRandomValues(new Uint8Array(16));
  return Array.from(bytes, (b) => b.toString(16).padStart(2, '0')).join('');
}

/** A Firestore REST document as a plain object. Links hold only text. */
export function plain(document) {
  const result = {};
  for (const [key, value] of Object.entries(document.fields ?? {})) {
    if (typeof value.stringValue === 'string') result[key] = value.stringValue;
  }
  return result;
}

/** The link's own levels, or the ones in the address (an ad network's macros). */
export function clickFields({ token, link, search, os, recent }) {
  const click = {
    accountId: link.accountId, linkId: token, network: link.network, os, recent,
  };
  for (const key of [...Object.keys(MAX), 'deepPath']) {
    if (link[key]) click[key] = link[key];
  }
  const params = new URLSearchParams(search);
  for (const [param, key] of Object.entries(PARAMS)) {
    const value = (params.get(param) ?? '').trim();
    // An email address has no business in a campaign name.
    if (!value || /\S+@\S+\.\S+/.test(value)) continue;
    click[key] = Array.from(value).slice(0, MAX[key]).join('');
  }
  return click;
}

/** This browser's clicks for one network in the last hour, with this one. */
export function countRecent(storage, network, now) {
  const key = `manba.clicks.${network}`;
  try {
    const saved = JSON.parse(storage.getItem(key) ?? '[]');
    const times = (Array.isArray(saved) ? saved : [])
      .filter((t) => typeof t === 'number' && t <= now && now - t < HOUR);
    times.push(now);
    storage.setItem(key, JSON.stringify(times.slice(-100)));
    return times.length;
  } catch {
    return 1; // Storage is off in this browser.
  }
}

/** Null when the link has nowhere to send this phone. */
export function destination({ link, os, clickId, click }) {
  const { androidPackage, appStoreUrl, webUrl } = link;
  if (os === 'android' && androidPackage) {
    const referrer = new URLSearchParams();
    if (clickId) referrer.set('manba_click', clickId);
    referrer.set('utm_source', click.network);
    referrer.set('utm_medium', 'manba');
    if (click.campaign) referrer.set('utm_campaign', click.campaign);
    return 'https://play.google.com/store/apps/details?'
      + new URLSearchParams({ id: androidPackage, referrer: referrer.toString() });
  }
  if (os === 'ios' && appStoreUrl) return appStoreUrl;
  if (webUrl) return webUrl;
  if (androidPackage) {
    return 'https://play.google.com/store/apps/details?'
      + new URLSearchParams({ id: androidPackage });
  }
  return appStoreUrl ?? null;
}

const documents = ({ origin, projectId }) =>
  `${origin}/v1/projects/${projectId}/databases/(default)/documents`;

/** The link, or null when there is none. Throws when it cannot be asked. */
export async function readLink(config, token, request = fetch) {
  const response = await request(
    `${documents(config)}/links/${token}?key=${config.apiKey}`,
    { signal: AbortSignal.timeout(10000) },
  );
  if (response.status === 404) return null;
  if (!response.ok) throw new Error(`Link: ${response.status}`);
  return plain(await response.json());
}

export function clickWrite(config, id, click) {
  const name = `projects/${config.projectId}/databases/(default)/documents/clicks/${id}`;
  const fields = Object.fromEntries(Object.entries(click).map(([key, value]) =>
    [key, typeof value === 'number'
      ? { integerValue: String(value) } : { stringValue: value }]));
  return { writes: [{
    update: { name, fields },
    currentDocument: { exists: false },
    // The server's clock, never the phone's.
    updateTransforms: [{ fieldPath: 'ts', setToServerValue: 'REQUEST_TIME' }],
  }] };
}

/** False when the server refused it. Throws when it did not answer in time. */
export async function saveClick(config, id, click, request = fetch) {
  const response = await request(
    `${documents(config)}:commit?key=${config.apiKey}`,
    {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(clickWrite(config, id, click)),
      keepalive: true, // It may finish after the page is left.
      signal: AbortSignal.timeout(10000),
    },
  );
  return response.ok;
}

/** Records the click, and says where to go. Null: no such link. */
export async function follow({
  config, pathname, search, userAgent, touchPoints, storage,
  now = Date.now(), request = fetch, patienceMs = 2000,
}) {
  const token = tokenFrom(pathname);
  const link = token && await readLink(config, token, request);
  if (!link) return null;
  const os = osFrom(userAgent, touchPoints);
  const recent = Math.min(countRecent(storage, link.network, now), 1000);
  const click = clickFields({ token, link, search, os, recent });
  const id = newId();
  // The user comes first: a slow or failed write never keeps them waiting.
  // One that is only slow may still arrive, so its ID goes along.
  let timer;
  const saved = await Promise.race([
    saveClick(config, id, click, request).catch(() => false),
    new Promise((done) => { timer = setTimeout(() => done(true), patienceMs); }),
  ]);
  clearTimeout(timer);
  return destination({ link, os, clickId: saved ? id : null, click });
}
