// The link page's logic, without a browser or a network.
import assert from 'node:assert/strict';
import { describe, test } from 'node:test';
import {
  clickFields, countRecent, destination, follow, newId, osFrom, tokenFrom,
} from '../../dashboard/web/link/link.js';

const ANDROID = 'Mozilla/5.0 (Linux; Android 15; SM-A546E) Chrome/140 Mobile';
const IPHONE = 'Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X)';
const config = { projectId: 'demo-manba', apiKey: 'k', origin: 'https://db' };
const link = {
  accountId: 'shop', name: 'Ramadan', network: 'TikTok', campaign: 'ramadan_1',
  deepPath: '/offer/12', androidPackage: 'com.shop.app',
  appStoreUrl: 'https://apps.apple.com/app/id1',
};

function memory() {
  const map = new Map();
  return { getItem: (k) => map.get(k) ?? null, setItem: (k, v) => map.set(k, v) };
}

const asDocument = (o) => ({ fields: Object.fromEntries(
  Object.entries(o).map(([k, v]) => [k, { stringValue: v }])) });

/** Stands in for Firestore. */
function server({ found = true, commit = async () => ({ ok: true }) } = {}) {
  const writes = [];
  const request = async (url, options) => {
    if (options.method === 'POST') {
      writes.push(JSON.parse(options.body).writes[0]);
      return commit();
    }
    return found
      ? { ok: true, status: 200, json: async () => asDocument(link) }
      : { ok: false, status: 404 };
  };
  return { writes, request };
}

const visit = (more) => follow({
  config, pathname: '/l/tt1x', search: '', userAgent: ANDROID, touchPoints: 5,
  storage: memory(), ...more });

const referrerOf = (url) =>
  new URLSearchParams(new URL(url).searchParams.get('referrer'));

describe('reading the address', () => {
  test('tokens', () => {
    assert.equal(tokenFrom('/l/tt8k2x'), 'tt8k2x');
    assert.equal(tokenFrom('/l/tt8k2x/'), 'tt8k2x');
    for (const bad of ['/', '/l/', '/l/ab', '/l/a/b', '/l/../x', '/L/tt8k2x']) {
      assert.equal(tokenFrom(bad), null, bad);
    }
  });

  test('phones, and an iPad that says it is a Mac', () => {
    assert.equal(osFrom(ANDROID), 'android');
    assert.equal(osFrom(IPHONE), 'ios');
    assert.equal(osFrom('Mozilla/5.0 (Macintosh)', 5), 'ios');
    assert.equal(osFrom('Mozilla/5.0 (Macintosh)', 0), 'other');
  });

  test('the address can name the campaign, but not the network or screen', () => {
    const click = clickFields({
      token: 'tt1x', link, os: 'android', recent: 1,
      search: '?c=eid&g=riyadh&network=Fake&deepPath=/pay&label=me@mail.com',
    });
    assert.equal(click.campaign, 'eid');
    assert.equal(click.adgroup, 'riyadh');
    assert.equal(click.network, 'TikTok');
    assert.equal(click.deepPath, '/offer/12');
    assert.equal('label' in click, false); // An email address.
  });
});

describe('following a link', () => {
  test('Android: the click is stored, and its ID goes to the store', async () => {
    const { writes, request } = server();
    const url = await visit({ request });
    assert.equal(new URL(url).searchParams.get('id'), 'com.shop.app');
    const referrer = referrerOf(url);
    const id = referrer.get('manba_click');
    assert.match(id, /^[0-9a-f]{32}$/);
    assert.equal(referrer.get('utm_source'), 'TikTok');
    assert.equal(writes.length, 1);
    assert.ok(writes[0].update.name.endsWith(`/clicks/${id}`));
    assert.equal(writes[0].updateTransforms[0].setToServerValue, 'REQUEST_TIME');
  });

  test('iPhone goes to the App Store', async () => {
    assert.equal(await visit({ userAgent: IPHONE, request: server().request }),
      link.appStoreUrl);
  });

  test('a refused click still opens the store, without an ID', async () => {
    const { request } = server({ commit: async () => ({ ok: false }) });
    assert.equal(referrerOf(await visit({ request })).has('manba_click'), false);
  });

  test('a slow click does not keep the user waiting', async () => {
    const { request } = server({ commit: () => new Promise(() => {}) });
    const url = await visit({ request, patienceMs: 20 });
    assert.equal(referrerOf(url).has('manba_click'), true);
  });

  test('an unknown link leads nowhere, and stores nothing', async () => {
    const { writes, request } = server({ found: false });
    assert.equal(await visit({ request }), null);
    assert.equal(writes.length, 0);
  });

  test('no network is an error to try again, not a dead link', async () => {
    const request = async () => { throw new TypeError('offline'); };
    await assert.rejects(visit({ request }));
  });

  test('a computer goes to the web page, or else the store page', () => {
    const click = { network: 'TikTok' };
    assert.equal(destination({ link: { ...link, webUrl: 'https://shop.com/' },
      os: 'other', click }), 'https://shop.com/');
    assert.match(destination({ link, os: 'other', click }), /play\.google\.com/);
    assert.equal(destination({ link: {}, os: 'ios', click }), null);
  });
});

test('repeated clicks are counted for an hour, per network', () => {
  const storage = memory();
  assert.equal(countRecent(storage, 'TikTok', 1000), 1);
  assert.equal(countRecent(storage, 'TikTok', 2000), 2);
  assert.equal(countRecent(storage, 'Snap', 2000), 1);
  assert.equal(countRecent(storage, 'TikTok', 2000 + 60 * 60 * 1000), 1);
  assert.equal(countRecent(null, 'TikTok', 1), 1); // Blocked by the browser.
});

test('IDs are 32 hex and differ', () => {
  assert.match(newId(), /^[0-9a-f]{32}$/);
  assert.notEqual(newId(), newId());
});
