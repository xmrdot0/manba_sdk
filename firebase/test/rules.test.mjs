// Checks firestore.rules on the emulator, with the same documents the SDK, the
// link page and the dashboard write. Needs nothing but Node and the Firebase
// CLI: `npm test` in this folder. Nothing leaves the machine: `demo-` projects
// exist only in the emulators.
import assert from 'node:assert/strict';
import { randomBytes } from 'node:crypto';
import { before, describe, test } from 'node:test';
import { follow, readLink } from '../../dashboard/web/link/link.js';

const project = 'demo-manba';
const host = process.env.FIRESTORE_EMULATOR_HOST ?? '127.0.0.1:8089';
const docs = `projects/${project}/databases/(default)/documents`;
const firestore = `http://${host}/v1/${docs}`;

const hex = () => randomBytes(16).toString('hex');
const SERVER_TIME = Symbol('serverTime');
const union = (...values) => ({ $union: values });
const SECOND = 1000;
const DAY = 24 * 60 * 60 * SECOND;

// ---- Firestore over REST, as the SDK's set(merge: true) sends it

function value(x) {
  if (x === null) return { nullValue: null };
  if (Buffer.isBuffer(x)) return { bytesValue: x.toString('base64') };
  if (x instanceof Date) return { timestampValue: x.toISOString() };
  if (typeof x === 'string') return { stringValue: x };
  if (typeof x === 'boolean') return { booleanValue: x };
  if (Number.isInteger(x)) return { integerValue: String(x) };
  if (typeof x === 'number') return { doubleValue: x };
  if (Array.isArray(x)) return { arrayValue: { values: x.map(value) } };
  return { mapValue: { fields: Object.fromEntries(
    Object.entries(x).map(([k, v]) => [k, value(v)])) } };
}

const segment = (key) =>
  /^[A-Za-z_][A-Za-z_0-9]*$/.test(key) ? key : `\`${key}\``;

function isMap(x) {
  return x !== null && typeof x === 'object' && !(x instanceof Date)
    && !Buffer.isBuffer(x) && !Array.isArray(x) && !('$union' in x);
}

/** One merge write: each leaf in the mask, server values as transforms. */
function merge(path, data) {
  const mask = [];
  const transforms = [];
  function walk(object, prefix) {
    const fields = {};
    for (const [key, v] of Object.entries(object)) {
      const fieldPath = prefix ? `${prefix}.${segment(key)}` : segment(key);
      if (v === SERVER_TIME) {
        transforms.push({ fieldPath, setToServerValue: 'REQUEST_TIME' });
      } else if (v !== null && typeof v === 'object' && '$union' in v) {
        transforms.push({
          fieldPath,
          appendMissingElements: { values: v.$union.map(value) },
        });
      } else if (isMap(v) && Object.keys(v).length > 0) {
        fields[key] = { mapValue: { fields: walk(v, fieldPath) } };
      } else {
        fields[key] = value(v);
        mask.push(fieldPath);
      }
    }
    return fields;
  }
  const fields = walk(data, '');
  return {
    update: { name: `${docs}/${path}`, fields },
    updateMask: { fieldPaths: mask },
    updateTransforms: transforms,
  };
}

function headers(token, prefix = 'Bearer') {
  return token ? { Authorization: `${prefix} ${token}` } : {};
}

/** HTTP status: 200 allowed, 403 refused by the rules. */
async function commit(writes, token) {
  const response = await fetch(`${firestore}:commit`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', ...headers(token) },
    body: JSON.stringify({ writes: writes.map((w) => merge(w.path, w.data)) }),
  });
  if (response.status !== 200 && response.status !== 403) {
    throw new Error(`${response.status}: ${await response.text()}`);
  }
  await response.arrayBuffer();
  return response.status;
}

const write = (path, data, token) => commit([{ path, data }], token);

async function read(path, token) {
  const response = await fetch(`${firestore}/${path}`, {
    headers: headers(token),
  });
  await response.arrayBuffer();
  return response.status;
}

/** Newest first, of one app, as the dashboard asks. */
async function list(collection, accountId, token) {
  const response = await fetch(`${firestore}:runQuery`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', ...headers(token) },
    body: JSON.stringify({ structuredQuery: {
      from: [{ collectionId: collection }],
      where: { fieldFilter: { field: { fieldPath: 'accountId' }, op: 'EQUAL',
        value: { stringValue: accountId } } },
    } }),
  });
  await response.arrayBuffer();
  return response.status;
}

/** A Firebase Auth ID token the emulators accept without a signature. */
function userToken(uid) {
  const encode = (o) => Buffer.from(JSON.stringify(o)).toString('base64url');
  const now = Math.floor(Date.now() / 1000);
  return `${encode({ alg: 'none', typ: 'JWT' })}.${encode({
    iss: `https://securetoken.google.com/${project}`,
    aud: project,
    iat: now,
    exp: now + 3600,
    auth_time: now,
    sub: uid,
    user_id: uid,
    firebase: { sign_in_provider: 'password', identities: {} },
  })}.`;
}

// ---- What is written

const sdk = { name: 'flutter', v: '0.1.0' };
const phone = (os = 'android') =>
  ({ id: `d-${hex()}`, anonId: `a-${hex()}`, os });
// Everything a real phone sends. A write that takes the rules more than 1,000
// steps to check is refused, so small documents here would hide that.
const device = (p) => ({ id: p.id, os: p.os, osv: '15', model: 'CPH2127',
  brand: 'OPPO', physical: true, lang: 'en-EG', tz: 'EET', tzOffset: 120 });
const app = { v: '1.0.0', build: '1', id: 'com.shop.app' };

const linkDoc = (extra = {}) => ({
  accountId: 'acc-1', name: 'Ramadan video', network: 'TikTok',
  campaign: 'ramadan_1', deepPath: '/offer/12', androidPackage: 'com.shop.app',
  appStoreUrl: 'https://apps.apple.com/app/id1', status: 'active',
  createdAt: new Date(), updatedAt: SERVER_TIME, ...extra });

const clickDoc = (extra = {}) => ({
  accountId: 'acc-1', linkId: 'tt1x', network: 'TikTok', campaign: 'ramadan_1',
  deepPath: '/offer/12', os: 'android', recent: 1, ts: SERVER_TIME, ...extra });

/** Stores a click made [ago], which only the server itself could do. */
async function clickMade(ago, extra = {}) {
  const id = hex();
  const at = new Date(Date.now() - ago);
  assert.equal(await write(`clicks/${id}`, clickDoc({ ts: at, ...extra }),
    'owner'), 200);
  return { id, at };
}

const installDoc = (p, extra = {}) => ({
  accountId: 'acc-1', anonId: p.anonId, installedAt: new Date(),
  updatedAt: SERVER_TIME, device: device(p), app, sdk,
  downloadBeganAt: new Date(),
  referrer: `manba_click=${hex()}&utm_source=TikTok&utm_medium=manba`,
  rulesVersion: 2, status: 'pending', ...extra });

const claim = (click, extra = {}) => ({
  status: 'attributed', matchType: 'play_referrer', network: 'TikTok',
  campaign: 'ramadan_1', linkId: 'tt1x', clickId: click.id,
  clickedAt: click.at, ...extra });

const saveInstall = (p, extra, token) =>
  write(`installs/${p.id}`, installDoc(p, extra), token);

function eventWrites(p, { identity, extra = {}, id = hex() } = {}) {
  const profileId = identity
    ? `u_acc-1:${encodeURIComponent(identity)}` : p.anonId;
  const ts = new Date();
  return [
    { path: `events/${id}`, data: {
      accountId: 'acc-1', type: 'event', name: 'Charged', ts,
      receivedAt: SERVER_TIME, expireAt: new Date(ts.getTime() + 90 * DAY),
      anonId: p.anonId, ...(identity ? { identity } : {}), profileId,
      props: { Amount: 86.5, Currency: 'SAR' }, device: device(p), app,
      session: hex(), sdk, ...extra } },
    { path: `profiles/${profileId}`, data: {
      accountId: 'acc-1', ...(identity ? { identity } : {}),
      devices: { [p.id]: { ...device(p), app, lastSeen: SERVER_TIME } },
      lastSeen: SERVER_TIME } },
  ];
}

// ---- The tests

const owner = userToken(`owner-${hex()}`);
const admin = userToken(`admin-${hex()}`);
const stranger = userToken(`stranger-${hex()}`);
const uid = (token) =>
  JSON.parse(Buffer.from(token.split('.')[1], 'base64url')).sub;

before(async () => {
  assert.equal(await commit([
    { path: `admins/${uid(owner)}`, data: { owner: true } },
    { path: `admins/${uid(admin)}`, data: { accounts: ['acc-1'] } },
    { path: 'links/tt1x', data: linkDoc() },
    { path: 'links/other1', data: linkDoc({ accountId: 'acc-2' }) },
  ], 'owner'), 200);
});

describe('links', () => {
  test('admins make them for their own apps only', async () => {
    const token = () => `t${hex().slice(0, 8)}`;
    assert.equal(await write(`links/${token()}`, linkDoc(), admin), 200);
    assert.equal(await write(`links/${token()}`, linkDoc(), owner), 200);
    const other = linkDoc({ accountId: 'acc-2' });
    assert.equal(await write(`links/${token()}`, other, admin), 403);
    assert.equal(await write(`links/${token()}`, other, owner), 200);
    assert.equal(await write(`links/${token()}`, linkDoc(), stranger), 403);
    assert.equal(await write(`links/${token()}`, linkDoc()), 403);
  });

  test('a company admin cannot take over another app\'s link', async () => {
    assert.equal(await write('links/other1', { name: 'Mine',
      updatedAt: SERVER_TIME }, admin), 403);
    assert.equal(await write('links/tt1x', { accountId: 'acc-2',
      updatedAt: SERVER_TIME }, owner), 403);
  });

  test('they lead only to a store or an https page', async () => {
    const bad = [
      { androidPackage: 'com.shop&x=1' }, { androidPackage: 'shop' },
      { appStoreUrl: 'https://evil.com/apps.apple.com/' },
      { webUrl: 'javascript:alert(1)' }, { webUrl: 'http://shop.com' },
      { deepPath: '//evil.com' }, { deepPath: 'offer' },
      { deepPath: '/a b' }, { network: '' },
    ];
    for (const extra of bad) {
      assert.equal(await write(`links/t${hex().slice(0, 8)}`, linkDoc(extra),
        admin), 403, JSON.stringify(extra));
    }
    for (const extra of [{ deepPath: '/' }, { deepPath: '/a?b=c' },
      { webUrl: 'https://shop.com/eid' }]) {
      assert.equal(await write(`links/t${hex().slice(0, 8)}`, linkDoc(extra),
        admin), 200, JSON.stringify(extra));
    }
  });

  test('anyone can open one, and nobody can list them', async () => {
    assert.equal(await read('links/tt1x'), 200);
    assert.equal(await list('links', 'acc-1'), 403);
    assert.equal(await list('links', 'acc-1', admin), 200);
    assert.equal(await list('links', 'acc-2', admin), 403);
  });
});

describe('clicks', () => {
  test('must agree with their link', async () => {
    const click = (extra) => write(`clicks/${hex()}`, clickDoc(extra));
    assert.equal(await click({}), 200);
    assert.equal(await click({ campaign: 'from_a_macro' }), 200);
    assert.equal(await click({ accountId: 'acc-2' }), 403);
    assert.equal(await click({ network: 'Snap' }), 403);
    assert.equal(await click({ deepPath: '/pay' }), 403);
    assert.equal(await click({ linkId: 'nothere' }), 403);
    assert.equal(await click({ ts: new Date() }), 403);
    assert.equal(await click({ recent: 0 }), 403);
    assert.equal(await click({ ip: '1.2.3.4' }), 403);
  });

  test('cannot be changed or listed', async () => {
    const id = hex();
    assert.equal(await write(`clicks/${id}`, clickDoc()), 200);
    assert.equal(await write(`clicks/${id}`, clickDoc()), 403);
    assert.equal(await read(`clicks/${id}`), 200);
    assert.equal(await list('clicks', 'acc-1'), 403);
    assert.equal(await list('clicks', 'acc-1', admin), 200);
  });

  test('the link page itself is accepted', async () => {
    const config = { projectId: project, apiKey: 'k', origin: `http://${host}` };
    const url = await follow({ config, pathname: '/l/tt1x', search: '?c=eid',
      userAgent: 'Android', touchPoints: 5, storage: null });
    const id = new URLSearchParams(new URL(url).searchParams.get('referrer'))
      .get('manba_click');
    assert.equal(await read(`clicks/${id}`), 200);
    assert.equal(await readLink(config, 'nothere'), null);
  });
});

describe('installs', () => {
  test('with every field a real phone and link can fill in', async () => {
    const levels = { adgroup: 'riyadh', creative: 'v2', label: 'inf_44' };
    const click = await clickMade(60 * SECOND, levels);
    const p = phone();
    const installedAt = new Date();
    const downloadBeganAt = new Date(click.at.getTime() + 9 * SECOND);
    const facts = { installedAt, downloadBeganAt };
    assert.equal(await saveInstall(p, facts), 200);
    assert.equal(await saveInstall(p, { ...facts, ...claim(click, levels) }),
      200);
    // Decided at once, if the first write was lost.
    assert.equal(await saveInstall(phone(),
      { ...facts, ...claim(click, levels) }), 200);
  });

  test('a phone may change language or update while pending', async () => {
    const click = await clickMade(60 * SECOND);
    const p = phone();
    const installedAt = new Date();
    const downloadBeganAt = new Date();
    const facts = { installedAt, downloadBeganAt };
    const decide = (extra) =>
      saveInstall(p, { ...facts, ...claim(click), ...extra });
    assert.equal(await saveInstall(p, facts), 200);
    assert.equal(await decide({ installedAt: new Date(0) }), 403);
    assert.equal(await decide({ accountId: 'acc-2' }), 403);
    assert.equal(await decide({ device: { ...device(p), os: 'iOS' } }), 403);
    assert.equal(await decide({ device: { ...device(p), lang: 7 } }), 403);
    assert.equal(await decide({ app: { ...app, v: 7 } }), 403);
    assert.equal(await decide({ extra: 'field' }), 403);
    assert.equal(await decide({ device: { ...device(p), lang: 'ar' },
      app: { ...app, v: '1.0.1', build: '2' }, anonId: `a-${hex()}` }), 200);
  });

  test('the same decision can be sent again, but never changed', async () => {
    const levels = { adgroup: 'riyadh', creative: 'v2', label: 'inf_44' };
    const click = await clickMade(60 * SECOND, levels);
    const other = await clickMade(60 * SECOND, levels);
    const p = phone();
    const doc = { installedAt: new Date(), downloadBeganAt: new Date(),
      referrer: `manba_click=${click.id}`, ...claim(click, levels) };
    assert.equal(await saveInstall(p, doc), 200);
    assert.equal(await saveInstall(p, doc), 200);
    assert.equal(await saveInstall(p, { ...doc,
      app: { ...app, v: '2.0.0' }, device: { ...device(p), osv: '16' } }), 200);
    const bad = [claim(other, levels), { status: 'rejected' },
      { status: 'organic' }, { reason: 'x' }, { referrer: 'x' },
      { downloadBeganAt: new Date(0) }, { anonId: `a-${hex()}` },
      { installedAt: new Date(0) }];
    for (const change of bad) {
      assert.equal(await saveInstall(p, { ...doc, ...change }), 403,
        JSON.stringify(change));
    }
  });

  test('pending, then decided once', async () => {
    const p = phone();
    const click = await clickMade(60 * SECOND);
    const installedAt = new Date();
    assert.equal(await saveInstall(p, { installedAt }), 200);
    assert.equal(await saveInstall(p, { installedAt, ...claim(click) }), 200);
    assert.equal(await saveInstall(p, { installedAt, status: 'organic' }), 403);
    assert.equal(await saveInstall(p,
      { installedAt, ...claim(click, { status: 'rejected' }) }), 403);
  });

  test('a claim must match its click', async () => {
    const click = await clickMade(60 * SECOND);
    const tryClaim = (extra) => saveInstall(phone(), claim(click, extra));
    assert.equal(await tryClaim({}), 200);
    assert.equal(await tryClaim({ network: 'Snap' }), 403);
    assert.equal(await tryClaim({ campaign: 'other' }), 403);
    assert.equal(await tryClaim({ label: 'inf_44' }), 403);
    assert.equal(await tryClaim({ accountId: 'acc-2' }), 403);
    assert.equal(await tryClaim({ clickId: hex() }), 403);
    assert.equal(await tryClaim({ clickedAt: new Date() }), 403);
    assert.equal(await tryClaim({ matchType: 'guess' }), 403);
  });

  test('a source cannot be claimed without a click', async () => {
    const p = phone();
    const source = { status: 'attributed', network: 'TikTok' };
    assert.equal(await saveInstall(p, source), 403);
    assert.equal(await saveInstall(p,
      { ...source, matchType: 'play_referrer' }), 403);
    assert.equal(await saveInstall(p,
      { status: 'organic', network: 'TikTok' }), 403);
    assert.equal(await saveInstall(p,
      { status: 'organic', reason: 'no_click' }), 200);
  });

  test('Apple Ads is for iPhones only', async () => {
    const ads = { status: 'attributed', matchType: 'apple_ads',
      network: 'Apple Ads', campaign: '1234' };
    assert.equal(await saveInstall(phone('iOS'), ads), 200);
    assert.equal(await saveInstall(phone('android'), ads), 403);
    assert.equal(await saveInstall(phone('iOS'),
      { ...ads, network: 'TikTok' }), 403);
  });

  test('Apple\'s sample answer is not an ad', async () => {
    const sample = { status: 'attributed', matchType: 'apple_ads',
      network: 'Apple Ads', campaign: '1234567890', adgroup: '1234567890',
      creative: '1234567890' };
    assert.equal(await saveInstall(phone('iOS'), sample), 403);
    assert.equal(await saveInstall(phone('iOS'),
      { ...sample, rulesVersion: 1 }), 403);
    assert.equal(await saveInstall(phone('iOS'),
      { ...sample, campaign: '542370539' }), 200);
    assert.equal(await saveInstall(phone('iOS'),
      { status: 'organic', reason: 'apple_test_data' }), 200);
  });

  test('apps with the older SDK keep working', async () => {
    const click = await clickMade(60 * SECOND);
    assert.equal(await saveInstall(phone(),
      { ...claim(click), rulesVersion: 1 }), 200);
    assert.equal(await saveInstall(phone(),
      { ...claim(click), rulesVersion: 3 }), 403);
  });

  test('7 days', async () => {
    const inside = await clickMade(7 * DAY - 60 * SECOND);
    assert.equal(await saveInstall(phone(), claim(inside)), 200);
    const outside = await clickMade(8 * DAY);
    assert.equal(await saveInstall(phone(), claim(outside)), 403);
    assert.equal(await saveInstall(phone(), claim(outside,
      { status: 'organic', reason: 'outside_window' })), 200);
  });

  test('a click after the download began is refused', async () => {
    const click = await clickMade(40 * SECOND);
    const began = (ms) => ({ downloadBeganAt: new Date(click.at.getTime() + ms) });
    assert.equal(await saveInstall(phone(), claim(click, began(9 * SECOND))),
      200);
    assert.equal(await saveInstall(phone(), claim(click, began(-9 * SECOND))),
      403);
    assert.equal(await saveInstall(phone(), claim(click, { status: 'rejected',
      reason: 'click_after_download', ...began(-9 * SECOND) })), 200);
  });

  test('more than 20 clicks in an hour is refused', async () => {
    const at = (recent) => clickMade(60 * SECOND, { recent });
    assert.equal(await saveInstall(phone(), claim(await at(20))), 200);
    assert.equal(await saveInstall(phone(), claim(await at(21))), 403);
  });

  test('only admins of the app read them', async () => {
    const p = phone();
    assert.equal(await saveInstall(p, {}), 200);
    assert.equal(await read(`installs/${p.id}`), 403);
    assert.equal(await read(`installs/${p.id}`, stranger), 403);
    assert.equal(await read(`installs/${p.id}`, admin), 200);
    assert.equal(await list('installs', 'acc-1', admin), 200);
    assert.equal(await list('installs', 'acc-2', admin), 403);
  });
});

describe('events and profiles, as Nabd', () => {
  test('an event with its source, and its profile', async () => {
    const p = phone();
    assert.equal(await commit(eventWrites(p)), 200);
    const attr = { status: 'attributed', network: 'TikTok', linkId: 'tt1x',
      campaign: 'ramadan_1', adgroup: 'riyadh', creative: 'v2' };
    assert.equal(await commit(eventWrites(p, { extra: { attr } })), 200);
    assert.equal(await commit(eventWrites(p,
      { extra: { attr: { ...attr, status: 'mine' } } })), 403);
    assert.equal(await commit(eventWrites(p,
      { extra: { attr: { ...attr, more: 1 } } })), 403);
  });

  test('the same purchase is stored once', async () => {
    const p = phone();
    const id = hex();
    assert.equal(await commit(eventWrites(p, { id })), 200);
    for (let i = 0; i < 4; i++) {
      assert.equal(await commit(eventWrites(p, { id })), 403);
    }
  });

  test('a login links the anonymous ID to one user', async () => {
    const p = phone();
    const login = (identity) => {
      const [event, profile] = eventWrites(p, { identity });
      delete event.data.name;
      event.data.type = 'login';
      profile.data.anonIds = union(p.anonId);
      profile.data.properties = { Plan: 'gold' };
      const profileId = profile.path.slice('profiles/'.length);
      return commit([event, profile,
        { path: `identities/${profileId}`, data: { accountId: 'acc-1', identity,
          anonIds: union(p.anonId), updatedAt: SERVER_TIME } },
        { path: `anon/${p.anonId}`, data: { accountId: 'acc-1', identity,
          profileId, linkedAt: SERVER_TIME } }]);
    };
    const [first, second] = [hex(), hex()];
    assert.equal(await login(first), 200);
    assert.equal(await login(first), 200);
    assert.equal(await login(second), 403);
  });

  test('nobody without access reads them', async () => {
    const [event, profile] = eventWrites(phone());
    assert.equal(await commit([event, profile]), 200);
    for (const { path } of [event, profile]) {
      assert.equal(await read(path), 403);
      assert.equal(await read(path, stranger), 403);
      assert.equal(await read(path, admin), 200);
    }
  });

  test('nobody can make themselves an admin', async () => {
    assert.equal(await write(`admins/${uid(stranger)}`, { owner: true },
      stranger), 403);
  });
});
