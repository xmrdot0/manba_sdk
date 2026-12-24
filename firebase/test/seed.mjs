// Fills the local emulators with an admin, a project and a week of made-up
// data, to look at the dashboard: `npm run seed` while they run. It only ever
// talks to this machine.
import { randomBytes } from 'node:crypto';

const db = 'http://127.0.0.1:8089/v1/projects/demo-manba/databases/(default)/documents';
const auth = 'http://127.0.0.1:9099/identitytoolkit.googleapis.com/v1/accounts';
const email = 'admin@manba.test';
const password = 'manba-demo';
const HOUR = 60 * 60 * 1000;
const hex = () => randomBytes(16).toString('hex');

function value(x) {
  if (x instanceof Date) return { timestampValue: x.toISOString() };
  if (typeof x === 'boolean') return { booleanValue: x };
  if (typeof x === 'number') {
    return Number.isInteger(x) ? { integerValue: `${x}` } : { doubleValue: x };
  }
  if (typeof x === 'object') return { mapValue: { fields: fields(x) } };
  return { stringValue: x };
}
const fields = (o) => Object.fromEntries(
  Object.entries(o).map(([k, v]) => [k, value(v)]));

async function post(url, body, headers = {}) {
  const response = await fetch(url, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', ...headers },
    body: JSON.stringify(body),
  });
  const result = await response.json();
  if (!response.ok) throw new Error(JSON.stringify(result.error));
  return result;
}

const account = { email, password, returnSecureToken: true };
const { localId } = await post(`${auth}:signUp?key=demo`, account)
  .catch(() => post(`${auth}:signInWithPassword?key=demo`, account));

const writes = [];
const put = (path, data) => writes.push({
  update: { name: `projects/demo-manba/databases/(default)/documents/${path}`,
    fields: fields(data) } });

const accountId = 'ACC-DEMO';
const now = Date.now();
put(`admins/${localId}`, { owner: true });
put(`projects/${accountId}`, { name: 'Demo shop' });

const links = [
  ['tiktokvid', 'TikTok', 'ramadan_video', 60, 14],
  ['snapstory', 'Snapchat', 'ramadan_story', 40, 5],
  ['sarastory', 'Influencer Sara', 'coffee_week', 18, 7],
];
for (const [token, network, campaign, clicks, installs] of links) {
  put(`links/${token}`, { accountId, name: `${network}: ${campaign}`, network,
    campaign, deepPath: '/offer/12', androidPackage: 'io.manba.shop',
    appStoreUrl: 'https://apps.apple.com/app/id1', status: 'active',
    createdAt: new Date(now - 200 * HOUR), updatedAt: new Date(now) });
  for (let i = 0; i < clicks; i++) {
    const id = hex();
    const at = now - (i / clicks) * 160 * HOUR;
    put(`clicks/${id}`, { accountId, linkId: token, network, campaign,
      os: 'android', recent: 1, ts: new Date(at) });
    if (i < installs) {
      install({ status: network === 'Snapchat' && i === 0 ? 'rejected' : 'attributed',
        matchType: 'play_referrer', network, campaign, linkId: token,
        clickId: id, clickedAt: new Date(at) }, at + 90000, i);
    }
  }
}
for (let i = 0; i < 9; i++) {
  install({ status: 'organic', reason: 'no_click' }, now - i * 15 * HOUR, i);
}

function install(source, at, i) {
  if (source.status === 'rejected') source.reason = 'click_after_download';
  const [id, anonId] = [`d-${hex()}`, `a-${hex()}`];
  const device = { id, os: 'android', osv: '15', brand: 'samsung', model: 'SM-A546E' };
  const sdk = { name: 'flutter', v: '0.1.0' };
  const installedAt = new Date(Math.min(at, now));
  put(`installs/${id}`, { accountId, anonId, installedAt, updatedAt: installedAt,
    device, sdk, app: { v: '1.0.0' }, rulesVersion: 1, ...source });
  if (i % 3) return;
  const { status, network, campaign, linkId } = source;
  put(`events/${hex()}`, { accountId, type: 'event', name: 'Charged',
    ts: installedAt, receivedAt: installedAt, expireAt: new Date(now + 2000 * HOUR),
    anonId, profileId: anonId, device, sdk,
    props: { Amount: 45.5 + i * 20, Currency: 'SAR' },
    attr: Object.fromEntries(Object.entries({ status, network, campaign, linkId })
      .filter(([, v]) => v)) });
}

await post(`${db}:commit`, { writes }, { Authorization: 'Bearer owner' });
console.log(`Dashboard: http://localhost:5005  ${email} / ${password}`);
console.log(`A link: http://localhost:5005/l/${links[0][0]}`);
