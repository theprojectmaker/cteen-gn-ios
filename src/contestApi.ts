// Tiny client for the CTeen portal's "Share the Light" contest API.
//
// READ FROM THE PORTAL'S PUBLIC JS BUNDLE (sites.dist.js, SDK `missionContests`): the base is the portal's own
// origin + /apiv4/shop/me, requests are JSON, authenticated by the portal's session cookie (the SDK is built with
// credentials:'include'), and a signed-out call comes back as HTTP 401. The response SHAPES are NOT known (the contest
// page's own source is not in the public bundle), so every reader below accepts several shapes.
//
// Calls run through a Transport. On the phone that is the hidden WebView in portalBridge.tsx, which does the fetch
// inside a page on myportal.cteen.com (so it always has the cookies the sign-in WebView just set).
import { PORTAL_ORIGIN, SHARE_LIGHT_CHAPTER } from './config';

export const ME = '/apiv4/shop/me';

export type RawResult = { status: number; text: string; ms: number };
export type Transport = (method: 'GET' | 'POST' | 'PUT', path: string, body?: unknown) => Promise<RawResult>;

export class ContestError extends Error {
  kind: 'signed-out' | 'http' | 'network' | 'shape';
  status: number;
  constructor(kind: ContestError['kind'], message: string, status = 0) { super(message); this.kind = kind; this.status = status; }
}

// ───────── diagnostics (long-press the title in the screen) ─────────
export type DiagEntry = { at: number; method: string; url: string; status: number; ms: number; keys: string; note?: string };
const diag: DiagEntry[] = [];
const diagSubs = new Set<() => void>();
export const diagLog = () => diag;
export const diagSubscribe = (f: () => void) => { diagSubs.add(f); return () => { diagSubs.delete(f); }; };
const diagPush = (e: DiagEntry) => { diag.unshift(e); if (diag.length > 40) diag.length = 40; diagSubs.forEach((f) => f()); };

function keysOf(j: unknown): string {
  if (Array.isArray(j)) return `[array x${j.length}]` + (j[0] && typeof j[0] === 'object' ? ' item keys: ' + Object.keys(j[0]).slice(0, 14).join(',') : '');
  if (j && typeof j === 'object') {
    const o = j as Record<string, unknown>;
    const ks = Object.keys(o).slice(0, 16);
    let s = ks.join(',');
    for (const k of ks) { const v = o[k]; if (Array.isArray(v) && v[0] && typeof v[0] === 'object') { s += `  | ${k}[0] keys: ` + Object.keys(v[0]).slice(0, 14).join(','); break; } }
    return s;
  }
  return typeof j;
}

// ───────── transport ─────────
let transport: Transport | null = null;
export const setTransport = (t: Transport | null) => { transport = t; };
// Plain fetch with cookies: only used where there is no bridge (the web preview / tests).
export const directTransport: Transport = async (method, path, body) => {
  const t0 = Date.now();
  const r = await fetch(PORTAL_ORIGIN + path, { method, credentials: 'include', headers: { 'content-type': 'application/json' }, body: body === undefined ? undefined : JSON.stringify(body) });
  return { status: r.status, text: await r.text(), ms: Date.now() - t0 };
};

function qs(q?: Record<string, string | number | undefined | null>) {
  if (!q) return '';
  const parts = Object.entries(q).filter(([, v]) => v !== undefined && v !== null && v !== '').map(([k, v]) => `${encodeURIComponent(k)}=${encodeURIComponent(String(v))}`);
  return parts.length ? '?' + parts.join('&') : '';
}

export async function request(method: 'GET' | 'POST' | 'PUT', path: string, opts: { query?: Record<string, string | number | undefined | null>; body?: unknown } = {}): Promise<unknown> {
  const url = path + qs(opts.query);
  const t = transport ?? directTransport;
  let raw: RawResult;
  try { raw = await t(method, url, opts.body); }
  catch (e: any) {
    diagPush({ at: Date.now(), method, url, status: 0, ms: 0, keys: '-', note: String(e?.message || e) });
    throw new ContestError('network', String(e?.message || e));
  }
  let json: unknown = null;
  try { json = raw.text ? JSON.parse(raw.text) : null; } catch { json = null; }
  const snippet = json === null ? raw.text.slice(0, 160) : undefined;
  const errText = json && typeof json === 'object' && !Array.isArray(json) ? ((json as any).err ?? (json as any).message ?? (json as any).error) : undefined;
  diagPush({ at: Date.now(), method, url, status: raw.status, ms: raw.ms, keys: json === null ? '(not JSON)' : keysOf(json), note: errText ? String(errText).slice(0, 200) : snippet });
  if (raw.status === 401) throw new ContestError('signed-out', 'Signed out', 401);
  if (raw.status < 200 || raw.status >= 300) throw new ContestError('http', errText ? String(errText) : `HTTP ${raw.status}`, raw.status);
  // the SDK also treats {err: "..."} inside a 200 as a failure
  if (errText && json && typeof json === 'object' && 'err' in (json as object) && (json as any).err) throw new ContestError('http', String((json as any).err), raw.status);
  return json;
}

// ───────── defensive readers ─────────
type Obj = Record<string, any>;
const isObj = (v: unknown): v is Obj => !!v && typeof v === 'object' && !Array.isArray(v);
export function pick(o: unknown, keys: string[]): any {
  if (!isObj(o)) return undefined;
  for (const k of keys) { const v = o[k]; if (v !== undefined && v !== null && v !== '') return v; }
  return undefined;
}
const str = (v: unknown): string | undefined => (typeof v === 'string' && v.trim() ? v.trim() : typeof v === 'number' ? String(v) : undefined);
const num = (v: unknown): number | undefined => { const n = typeof v === 'number' ? v : typeof v === 'string' && v.trim() !== '' ? Number(v) : NaN; return Number.isFinite(n) ? n : undefined; };

const LIST_KEYS = ['items', 'data', 'results', 'entries', 'rows', 'list', 'contests', 'leaderboard', 'individuals', 'chapters', 'feed', 'submissions', 'winners'];
export function asList(j: unknown): Obj[] {
  if (Array.isArray(j)) return j.filter(isObj);
  if (isObj(j)) {
    for (const k of LIST_KEYS) { const v = j[k]; if (Array.isArray(v)) return v.filter(isObj); }
    for (const k of LIST_KEYS) { const v = j[k]; if (isObj(v)) { const inner = asList(v); if (inner.length) return inner; } }
  }
  return [];
}

export type Contest = { itemId: string; title: string; endsAt?: string; raw: Obj };
export function readContest(j: unknown): Contest | null {
  const list = asList(j);
  const o = list[0] ?? (isObj(j) ? (isObj(j.contest) ? j.contest : isObj(j.item) ? j.item : j) : null);
  if (!o) return null;
  const id = str(pick(o, ['itemId', 'item_id', 'uuid', 'id'])) ?? str(pick(o.item, ['uuid', 'id', 'itemId']));
  if (!id) return null;
  return { itemId: id, title: str(pick(o, ['title', 'name', 'contestName'])) ?? str(pick(o.item, ['name', 'title'])) ?? 'Share the Light', endsAt: str(pick(o, ['endsAt', 'endDate', 'end', 'endAt', 'closesAt'])), raw: o };
}

export type Entry = { id: string; photo?: string; name?: string; caption?: string; points?: number; at?: string; shared?: boolean; raw: Obj };
function photoOf(o: Obj): string | undefined {
  const direct = str(pick(o, ['photoUrl', 'photo', 'imageUrl', 'image', 'mediaUrl', 'media', 'url', 'thumbnail', 'thumbnailUrl', 'picture', 'src']));
  if (direct && /^(https?:)?\/\//.test(direct)) return direct;
  for (const k of ['photos', 'images', 'media', 'files', 'attachments']) {
    const a = o[k];
    if (Array.isArray(a) && a[0]) { const f = typeof a[0] === 'string' ? a[0] : str(pick(a[0], ['url', 'publicUrl', 'src', 'photoUrl'])); if (f) return f; }
  }
  for (const k of ['photo', 'image', 'media']) { if (isObj(o[k])) { const f = str(pick(o[k], ['url', 'publicUrl', 'src'])); if (f) return f; } }
  return undefined;
}
export function nameOf(o: Obj): string | undefined {
  const direct = str(pick(o, ['displayName', 'name', 'userName', 'username', 'fullName', 'chapterName', 'networkName', 'orgName', 'title']));
  if (direct) return direct;
  const fn = str(pick(o, ['firstName', 'first_name'])), ln = str(pick(o, ['lastName', 'last_name']));
  if (fn || ln) return [fn, ln].filter(Boolean).join(' ');
  for (const k of ['user', 'member', 'profile', 'chapter', 'network', 'org']) { if (isObj(o[k])) { const n = nameOf(o[k]); if (n) return n; } }
  return undefined;
}
export function readEntries(j: unknown): Entry[] {
  return asList(j).map((o, i) => ({
    id: str(pick(o, ['id', 'uuid', 'entryId'])) ?? `row${i}`,
    photo: photoOf(o), name: nameOf(o), caption: str(pick(o, ['caption', 'text', 'description', 'message', 'note'])),
    points: num(pick(o, ['points', 'score', 'total'])), at: str(pick(o, ['createdAt', 'created_at', 'date', 'submittedAt'])),
    shared: typeof o.shared === 'boolean' ? o.shared : undefined, raw: o,
  }));
}

export type Row = { key: string; rank: number; name: string; points?: number; mine: boolean; chapter: boolean; raw: Obj };
export function readRows(j: unknown): Row[] {
  return asList(j).map((o, i) => {
    const ids = [pick(o, ['chapterId', 'networkId', 'orgId', 'id', 'uuid', 'userId'])].concat(isObj(o.chapter) ? [pick(o.chapter, ['id', 'uuid'])] : [], isObj(o.network) ? [pick(o.network, ['id', 'uuid'])] : []).map(str);
    return {
      key: String(str(pick(o, ['id', 'uuid', 'userId', 'chapterId'])) ?? `r${i}`) + ':' + i,
      rank: num(pick(o, ['rank', 'position', 'place', 'standing'])) ?? i + 1,
      name: nameOf(o) ?? 'Unknown',
      points: num(pick(o, ['points', 'score', 'total', 'count', 'entries', 'shares', 'entryCount'])),
      mine: !!(o.isMe ?? o.me ?? o.self ?? o.isCurrentUser ?? o.mine),
      chapter: ids.includes(SHARE_LIGHT_CHAPTER),
      raw: o,
    };
  });
}

export type Standing = { rank?: number; points?: number; name?: string; chapterRank?: number; lines: [string, string][] };
export function readStanding(j: unknown): Standing {
  const o: Obj = isObj(j) ? j : {};
  const lines: [string, string][] = [];
  for (const [k, v] of Object.entries(o)) { if (typeof v === 'number' || (typeof v === 'string' && v.length < 40)) lines.push([k, String(v)]); if (lines.length >= 8) break; }
  return { rank: num(pick(o, ['rank', 'position', 'place'])) ?? num(pick(o.individual, ['rank', 'position'])), points: num(pick(o, ['points', 'score', 'total', 'entries', 'entryCount'])) ?? num(pick(o.individual, ['points', 'score'])), name: nameOf(o), chapterRank: num(pick(o.chapter, ['rank', 'position'])) ?? num(pick(o, ['chapterRank'])), lines };
}

// ───────── endpoints (paths read from the bundle) ─────────
const item = (id: string) => `${ME}/items/${encodeURIComponent(id)}/contest`;
export const api = {
  // GET /apiv4/shop/me/contests/active?networkId=...
  active: (networkId?: string) => request('GET', `${ME}/contests/active`, { query: { networkId } }),
  get: (id: string) => request('GET', item(id)),
  entries: (id: string) => request('GET', `${item(id)}/entries`),
  feed: (id: string) => request('GET', `${item(id)}/feed`),
  standing: (id: string, orgId?: string) => request('GET', `${item(id)}/standing`, { query: { orgId } }),
  individuals: (id: string, query?: Record<string, string | number>) => request('GET', `${item(id)}/leaderboard/individuals`, { query }),
  chapters: (id: string) => request('GET', `${item(id)}/leaderboard/chapters`),
  setShared: (entryId: string, shared: boolean) => request('PUT', `${ME}/contest-entries/${encodeURIComponent(entryId)}/shared`, { body: { shared } }),
  // POST /apiv4/files/me/upload-urls {filename,size,contentType,purpose} -> {url, headers, publicUrl, key}   (read from the bundle)
  uploadUrl: (f: { filename: string; size: number; contentType: string }) => request('POST', '/apiv4/files/me/upload-urls', { body: { ...f, purpose: 'media' } }),
  // POST /apiv4/shop/me/items/{id}/contest/entries  -- the JSON body's fields are NOT in the bundle: see createEntry()
  createEntryRaw: (id: string, body: Record<string, unknown>) => request('POST', `${item(id)}/entries`, { body }),
};

// Find the active contest: with the chapter as networkId first, then with no filter.
export async function findContest(): Promise<Contest | null> {
  let c: Contest | null = null;
  try { c = readContest(await api.active(SHARE_LIGHT_CHAPTER)); }
  catch (e) { if (e instanceof ContestError && e.kind === 'signed-out') throw e; }
  if (c) return c;
  return readContest(await api.active());
}

// Upload a JPEG (file uri) with the portal's presigned-upload flow, then create the entry. The create body is a GUESS:
// we try a few shapes and move on only when the server answers 400/422; the server's error text lands in Diagnostics.
export async function submitPhoto(contestId: string, uri: string, caption: string): Promise<{ publicUrl: string; variant: string }> {
  const blob = await (await fetch(uri)).blob();
  const sign: any = await api.uploadUrl({ filename: `share-the-light-${Date.now()}.jpg`, size: blob.size, contentType: 'image/jpeg' });
  const putUrl = str(pick(sign, ['url', 'uploadUrl', 'signedUrl']));
  const publicUrl = str(pick(sign, ['publicUrl', 'fileUrl'])) ?? putUrl?.split('?')[0];
  if (!putUrl || !publicUrl) throw new ContestError('shape', 'The upload address came back in a shape we did not expect');
  const headers: Record<string, string> = isObj(sign.headers) ? { ...sign.headers } : {};
  if (!Object.keys(headers).some((h) => h.toLowerCase() === 'content-type')) headers['Content-Type'] = 'image/jpeg';
  const t0 = Date.now();
  const put = await fetch(putUrl, { method: 'PUT', headers, body: blob });
  diagPush({ at: Date.now(), method: 'PUT', url: '(presigned upload) ' + (putUrl.split('?')[0].replace(/^https?:\/\//, '')), status: put.status, ms: Date.now() - t0, keys: `${blob.size} bytes` });
  if (!put.ok) throw new ContestError('http', `Upload failed (${put.status})`, put.status);
  const key = str(pick(sign, ['key']));
  const cap = caption.trim() || undefined;
  const variants: [string, Record<string, unknown>][] = [
    ['photoUrl', { photoUrl: publicUrl, caption: cap }],
    ['imageUrl', { imageUrl: publicUrl, caption: cap }],
    ['url+key', { url: publicUrl, key, caption: cap }],
    ['photos[]', { photos: [publicUrl], caption: cap }],
  ];
  let last: unknown;
  for (const [name, body] of variants) {
    try { await api.createEntryRaw(contestId, JSON.parse(JSON.stringify(body))); return { publicUrl, variant: name }; }
    catch (e) { last = e; if (!(e instanceof ContestError && e.kind === 'http' && (e.status === 400 || e.status === 422))) throw e; }
  }
  throw last;
}

// ───────── sign-in through the system browser ─────────
// READ FROM THE BUNDLE (the portal's own native-app sign-in): open `${sso}/apiv4/users/sso/xp` with redirectUrl=`<appId>://auth`,
// apiBase=`<sso origin>/apiv4`, prompt=select_account. The app watches for a return URL whose scheme+host match the redirectUrl
// and takes `?token=` (or `?code=`) from it. It then POSTs {token} to /apiv4/users/sso/remote/status on the portal origin
// with credentials, which answers {status:'success', user, uat} and sets the session cookie.
// GUESSED: that the SSO host accepts our redirectUrl (cteengn://auth) the same way it accepts the portal app's own scheme.
export const SSO_BASE = 'https://id.merkos302.com';
export const APP_REDIRECT = 'cteengn://auth'; // scheme "cteengn" is already in app.json (so already in the installed build)
export function ssoSignInUrl(redirectUrl: string = APP_REDIRECT): string {
  const u = new URL(`${SSO_BASE}/apiv4/users/sso/xp`);
  u.searchParams.set('redirectUrl', redirectUrl);
  u.searchParams.set('apiBase', `${SSO_BASE}/apiv4`);
  u.searchParams.set('prompt', 'select_account');
  u.searchParams.set('google_priority', '1');
  return u.toString();
}
export function tokenFromReturnUrl(url: string, redirectUrl: string = APP_REDIRECT): string | null {
  try {
    const a = new URL(url), b = new URL(redirectUrl);
    if (a.protocol !== b.protocol || a.host !== b.host) return null;
    return a.searchParams.get('token') || a.searchParams.get('code') || null;
  } catch { return null; }
}
// Runs inside the hidden portal WebView (via the bridge), so the session cookie lands in that WebView's cookie store.
export async function applySsoToken(token: string): Promise<void> {
  const j: any = await request('POST', '/apiv4/users/sso/remote/status', { body: { token } });
  if (!j || j.status !== 'success') throw new ContestError('http', `Sign-in was not accepted${j?.message ? ': ' + j.message : ''}`);
}
