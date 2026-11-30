import React, { createContext, useCallback, useContext, useEffect, useMemo, useRef, useState, useSyncExternalStore } from 'react';
import { AppState, Linking, Platform, type ImageSourcePropType } from 'react-native';
import AsyncStorage from '@react-native-async-storage/async-storage';
import { router } from 'expo-router';
import * as Haptics from 'expo-haptics';
import SEED from '../shared/seed.json';
import MANAGED from '../shared/managed.json';
import { API } from './config';
import { PREFS } from './theme';
import { isOver } from './when';
import { enablePush, onNotificationTap, pushState, setReminder, type PushState } from './push';

// ───────── content model (mirrors server/functions/api/[[path]].js) ─────────
export type ColorKey = 'blue' | 'orange' | 'purple' | 'green' | 'pink' | 'yellow';
export type Target = { type: 'event' | 'challenge' | 'post' | 'invite' | 'shabbat'; id: string } | null;
export type Invite = { id: string; on: boolean; title: string; message: string; details: string; eventId: string; image: string; audience: 'all' | 'boys' | 'girls'; until: string; remind: boolean; at: string };
export type InviteResponse = { name: string; answer: 'yes' | 'no'; at: string };
export type EventItem = {
  id: string; title: string; icon: string; color: ColorKey; image?: string; scope: 'gn' | 'intl';
  start: string; end: string; time?: string; place?: string; price?: string; who?: string; about?: string;
  signup: 'app' | 'link'; url?: string; payUrl?: string;
  gender?: 'all' | 'boys' | 'girls'; minAge?: number | null; maxAge?: number | null;
  poster?: string; cover?: string; showGoing?: boolean;
  /** extra gallery photos (up to 10), shown after the cover / poster on the event page */
  photos?: string[];
  /** shown only when present (a future server change can feed these): a cancelled or full event, and its spots */
  status?: 'cancelled' | 'soldout' | 'full';
  capacity?: number;
  repeat?: 'none' | 'weekly'; repeatUntil?: string; priority?: boolean; fullPoster?: boolean;
};
export type Challenge = { id: string; title: string; icon: string; color: ColorKey; every: 'day' | 'week'; goal: number; about: string; active: boolean; photo?: boolean; starts?: string; rules?: string[]; image?: string; rewards: { at: number; prize: string }[] };
export type Post = { id: string; kind: 'News' | 'Events' | 'Photos' | 'Rewards' | 'Food'; pinned?: boolean; title: string; body: string; eventId?: string; challengeId?: string; photos?: string[]; linkLabel?: string; linkUrl?: string; at: string };
export type Info = { id: string; icon: string; title: string; body: string };
export type Alert = { id: string; on: boolean; title: string; text: string; target: Target; until: string };
export type Popup = { on: boolean; id: string; title: string; body: string; button: string; target: { type: 'event' | 'challenge' | 'post'; id: string } | null; image?: string; more?: string };
export type AiEvent = { title: string; date: string; time: string; place: string; about: string; who: string; price: string; post: { title: string; body: string } | null };
export type MinyanRow = { label: string; time: string };
export type MinyanOverride = { date: string; title?: string; rows: MinyanRow[] };
export type Minyan = { weekday: MinyanRow[]; shabbat: MinyanRow[]; sunday?: MinyanRow[]; overrides?: MinyanOverride[]; note: string };
export type PostComment = { name: string; text: string; at: string };
export type Broadcast = { id: string; kind: 'notification' | 'banner' | 'popup' | 'post' | 'event'; title: string; text: string; target: Target; at: string };
export type Content = { alert: Alert; events: EventItem[]; challenges: Challenge[]; posts: Post[]; info: Info[]; popup?: Popup; minyan?: Minyan; invites?: Invite[] };
// Events and challenges Solomon sets in shared/managed.json (shipped by OTA) win over the server copy.
export function withManaged(c: Content): Content {
  const ev = ((MANAGED as { events?: EventItem[] }).events ?? []) as EventItem[];
  const ch = ((MANAGED as { challenges?: Challenge[] }).challenges ?? []) as Challenge[];
  if (!ev.length && !ch.length) return c;
  const evIds = new Set(ev.map((e) => e.id)), chIds = new Set(ch.map((x) => x.id));
  return { ...c, events: [...ev, ...c.events.filter((e) => !evIds.has(e.id))], challenges: [...ch, ...c.challenges.filter((x) => !chIds.has(x.id))] };
}
export type AiDraft = { title: string; body: string; kind: Post['kind']; event: { title: string; date: string; time: string; place: string } | null };

// Tefillin is for boys: girls never see that challenge as something to do.
export const challengeFits = (ch: { id: string }, gender: Gender) => !(ch.id === 'tefillin' && gender === 'girl');

// What follows you between phones when you're signed in.
type Synced = Pick<Local, 'joined' | 'checks' | 'counts' | 'reminders' | 'going' | 'saved' | 'liked' | 'invites' | 'tourSeen' | 'onboarded'>;
const pickSynced = (s: Local): Synced => ({ joined: s.joined, checks: s.checks, counts: s.counts, reminders: s.reminders, going: s.going, saved: s.saved, liked: s.liked, invites: s.invites, tourSeen: s.tourSeen, onboarded: s.onboarded });
const union = (a: string[] = [], b: string[] = []) => [...new Set([...a, ...b])];
function mergeSynced(local: Synced, remote: Partial<Synced> | null): Synced {
  if (!remote) return local;
  const checks: Record<string, string[]> = { ...(remote.checks || {}) };
  for (const [k, v] of Object.entries(local.checks || {})) checks[k] = union(checks[k], v);
  const counts: Record<string, number> = { ...(remote.counts || {}) };
  for (const [k, v] of Object.entries(local.counts || {})) counts[k] = Math.max(counts[k] ?? 0, v);
  return {
    joined: union(remote.joined, local.joined), checks, counts,
    reminders: { ...(remote.reminders || {}), ...(local.reminders || {}) },
    going: union(remote.going, local.going), saved: union(remote.saved, local.saved), liked: union(remote.liked, local.liked),
    invites: { ...(remote.invites || {}), ...(local.invites || {}) },
    tourSeen: !!(local.tourSeen || remote.tourSeen), onboarded: !!(local.onboarded || remote.onboarded),
  };
}

export const sortPosts = (posts: Post[]) => [...posts].sort((a, b) => Number(!!b.pinned) - Number(!!a.pinned) || b.at.localeCompare(a.at));
export type Tab = 'Home' | 'Events' | 'Feed' | 'Chapter';
const TAB_PATH = { Home: '/', Events: '/events', Feed: '/feed', Chapter: '/chapter' } as const;
export type BoardRow = { name: string; count: number };
export type Question = { id: string; name: string; text: string; at: string };
export type SignupRow = { name: string; grade: string; age?: number | null; gender?: string; school?: string; at: string };
export type Gender = '' | 'boy' | 'girl';
export type Profile = { name: string; grade: string; age: number | null; gender: Gender; school: string };
export type Account = { id: string; token: string; google: { email: string } | null; apple?: boolean };
export type WallComment = { name: string; text: string; at: string; leader?: boolean };
export type Person = { id: string; name: string; grade: string; age: number | null; gender: string; created: string; via: string; leader: boolean };
export type PhotoRow = { key: string; name: string; at: string; day: string; status?: string; comments?: WallComment[] };
export type Reaction = { emoji: string; count: number; mine: boolean };
export type WallPost = { key: string; name: string; at: string; status: string; mine: boolean; comments: WallComment[]; url: string; caption?: string; reactions?: Reaction[] };
export type WallWaiting = { name: string; out: boolean; mine: boolean };
export type ChallengeStats = { count: number; streak: number; strikes: number; out: boolean; goal: number; done: boolean };
export type Wall = { posts: WallPost[]; waiting: WallWaiting[]; members: number; me: ChallengeStats | null };

export const CHAPTER = {
  name: 'CTeen Great Neck',
  leaders: 'Rabbi Zevy & Shani Geisinsky',
  org: 'Chabad of Great Neck',
  address: '400 East Shore Road, Great Neck, NY 11024',
  phone: '516-654-6000',
  zip: '11024',
  portal: 'https://myportal.cteen.com/',
  join: 'https://www.chabadgn.com/article.asp?aid=6581881',
  donate: 'https://www.chabadgn.com/donate',
  instagram: 'https://www.instagram.com/_cteengn/',
  instagramHandle: '@_cteengn',
  facebook: 'https://www.facebook.com/chabadgnteens/',
};

export const IMAGES: Record<string, ImageSourcePropType> = {
  islanders: require('../assets/events/islanders.png'),
  atlanta: require('../assets/events/atlanta.jpg'),
  shabbaton: require('../assets/events/shabbaton.jpg'),
};

// ───────── device-local state ─────────
type Local = {
  device: string; name: string; grade: string; age: number | null; gender: Gender; school: string;
  account: Account | null; onboarded: boolean; inboxSeen?: string; tourSeen?: boolean; invites?: Record<string, 'yes' | 'no'>;
  seenPosts: string[]; seenInit: boolean; seenEvents: string[]; tipSeen: boolean;
  saved: string[]; liked: string[]; going: string[]; joined: string[]; dismissed: string[];
  /** RSVPs the teen answered "I'm out" (same keys as `going`): kept on this phone only */
  out: string[];
  /** turned the Shabbat reminders off */
  shabbatOff?: boolean;
  checks: Record<string, string[]>; // challenge id -> period keys checked in
  counts: Record<string, number>;
  reminders: Record<string, number>; // challenge id -> hour of day
};
const blank: Local = { device: '', name: '', grade: '', age: null, gender: '', school: '', account: null, onboarded: false, seenPosts: [], seenInit: false, seenEvents: [], tipSeen: false, saved: [], liked: [], going: [], out: [], joined: [], dismissed: [], checks: {}, counts: {}, reminders: {} };
const KEY = 'cteengn.v3';
const CACHE = 'cteengn.content.v3';

type Ctx = Local & {
  content: Content; online: boolean | null;
  go: (t: Tab) => void;
  refresh: (force?: boolean) => Promise<void>;
  toggleSaved: (id: string) => void; toggleLiked: (id: string) => void;
  setProfile: (name: string, grade: string) => void;
  saveProfile: (p: Partial<Profile>) => Promise<string | null>;
  finishOnboarding: () => void; restartOnboarding: () => void;
  googleReady: boolean; linkGoogle: () => Promise<string | null>; signOut: () => void;
  unreadFeed: number; markFeedSeen: () => void;
  newEvents: number; markEventsSeen: () => void; hideTip: () => void;
  appleReady: boolean; signInWithApple: () => Promise<string | null>;
  fits: (e: EventItem) => boolean;
  openEvent: (id: string | null) => void;
  openChallenge: (id: string | null) => void;
  openTarget: (t: Target) => void;
  /** the Friday side panel with the Shabbat times (opened by its tab, or by tapping a Shabbat notification) */
  shabbatOpen: boolean; setShabbatOpen: (v: boolean) => void;
  /** Shabbat reminder notifications on (the default) or off */
  shabbatOff?: boolean; setShabbatReminders: (on: boolean) => void;
  liveAlert: Alert | null; dismissAlert: () => void;
  /** `date`: the week a weekly event is being answered for (each week has its own list) */
  signup: (id: string, on: boolean, date?: string) => Promise<string | null>;
  setOut: (key: string, on: boolean) => void;
  goingCount: Record<string, number>;
  postMeta: Record<string, { likes: number; comments: number }>;
  likePost: (id: string) => void;
  loadComments: (id: string) => Promise<PostComment[] | null>;
  addComment: (id: string, text: string) => Promise<PostComment[] | { error: string }>;
  deletePostComment: (id: string, at: string) => Promise<boolean>;
  join: (id: string, reminderHour: number | null) => void; leave: (id: string) => void;
  joinChallenge: (id: string, name: string, reminderHour: number | null) => Promise<string | null>;
  fetchWall: (id: string, day?: string) => Promise<Wall | { error: string }>;
  comment: (id: string, key: string, text: string) => Promise<WallComment | { error: string }>;
  setPhotoStatus: (key: string, status: 'checked' | 'hidden' | '') => Promise<boolean>;
  deleteComment: (key: string, at: string) => Promise<boolean>;
  react: (id: string, key: string, emoji: string) => Promise<Reaction[] | null>;
  checkin: (id: string, photo?: string, caption?: string) => Promise<{ error?: string; already?: boolean; count?: number; board?: BoardRow[] }>;
  ask: (text: string) => Promise<string | null>;
  push: PushState; turnOnPush: () => Promise<void>;
  leader: string | null; isOwner: boolean; adminOpen: boolean; setAdminOpen: (v: boolean) => void;
  composerOpen: boolean; setComposerOpen: (v: boolean) => void;
  /** a task the leader panel should open straight into when it opens (e.g. 'event' = the new-event form) */
  adminTask: string | null; setAdminTask: (v: string | null) => void;
  loadPeople: () => Promise<Person[] | null>; setLeaderFor: (id: string, on: boolean) => Promise<string | null>;
  leaderLogin: (code: string) => Promise<string | null>; leaderLogout: () => void;
  saveContent: (next: Content) => Promise<string | null>;
  uploadPhoto: (base64: string) => Promise<string | { error: string }>;
  setPhotoAlerts: (on: boolean) => Promise<void>;
  loadBroadcasts: () => Promise<Broadcast[] | null>;
  markInboxSeen: () => void;
  markTourSeen: () => void;
  respondInvite: (id: string, answer: 'yes' | 'no') => Promise<string | null>;
  loadInviteResponses: () => Promise<Record<string, InviteResponse[]> | null>;
  inboxUnread: number;
  aiDraft: (text: string) => Promise<AiDraft | { error: string }>;
  minyanFromText: (text: string) => Promise<Minyan | { error: string }>;
  sendAlert: (a: { title: string; text: string; target: Target; hours: number; push: boolean } | null) => Promise<string>;
  sendPush: (title: string, text: string, target: Target, image?: string, audience?: string) => Promise<string>;
  aiEvent: (prompt: string, info: string, keep: boolean) => Promise<AiEvent | { error: string }>;
  goingNames: Record<string, string[]>;
  loadSignups: () => Promise<{ signups: Record<string, SignupRow[]>; phones: number } | null>;
  loadInbox: () => Promise<Question[] | null>; removeQuestion: (id: string) => Promise<void>;
  loadPhotos: (challengeId: string) => Promise<PhotoRow[] | null>; loadPhoto: (key: string) => Promise<string | null>;
};

// Who is acting: the signed-in account, or the phone's own id before there is one.
const who = (me: Local) => (me.account ? { id: me.account.id, token: me.account.token } : { device: me.device, name: me.name, grade: me.grade });

const StoreCtx = createContext<Ctx>(null as unknown as Ctx);
export const useStore = () => useContext(StoreCtx);

// A screen that only needs a few fields should not redraw when the others change (the 30-second poll, likes, counts,
// panel flags). useStoreSlice(s => ({ a: s.a, b: s.b })) redraws only when one of the picked values really changes.
// A picked function is replaced by a stable one that calls the newest version, so it never goes stale.
const StoreBus = createContext<{ get: () => Ctx; subscribe: (cb: () => void) => () => void } | null>(null);
function sameShallow(a: any, b: any): boolean {
  const ka = Object.keys(a), kb = Object.keys(b);
  if (ka.length !== kb.length) return false;
  for (const k of ka) if (!Object.is(a[k], b[k])) return false;
  return true;
}
export function useStoreSlice<T extends Record<string, unknown>>(pick: (s: Ctx) => T): T {
  const bus = useContext(StoreBus)!;
  const last = useRef<T | null>(null);
  const proxies = useRef<Record<string, (...a: unknown[]) => unknown>>({});
  const snap = (): T => {
    const next: any = { ...pick(bus.get()) };
    for (const k of Object.keys(next)) if (typeof next[k] === 'function') next[k] = proxies.current[k] ??= (...a: unknown[]) => (bus.get() as any)[k]?.(...a);
    if (last.current && sameShallow(last.current, next)) return last.current;
    last.current = next;
    return next;
  };
  return useSyncExternalStore(bus.subscribe, snap, snap);
}

export function tap(strong = false) {
  if (Platform.OS === 'web' || !PREFS.haptics) return;
  (strong ? Haptics.notificationAsync(Haptics.NotificationFeedbackType.Success) : Haptics.selectionAsync()).catch(() => {});
}
export function open(url: string) {
  tap();
  Linking.openURL(url).catch(() => {});
}

async function api<T>(path: string, init?: { method?: string; body?: unknown; leader?: string | null }): Promise<T> {
  // Nothing may wait forever: a read gives up after 8 seconds (so a spinner turns into the offline state), a write after 30.
  const ctl = typeof AbortController !== 'undefined' ? new AbortController() : null;
  const timer = setTimeout(() => ctl?.abort(), init?.method === 'POST' ? 30000 : 8000);
  let res: Response;
  try {
  res = await fetch(API + path, {
    signal: ctl?.signal,
    method: init?.method ?? 'GET',
    headers: {
      ...(init?.body ? { 'Content-Type': 'application/json' } : {}),
      // A leader is either the passcode (the rabbi) or "acct:<id>:<token>" for an account the rabbi made a leader.
      ...(init?.leader ? (init.leader.startsWith('acct:') ? { 'X-Account': init.leader.slice(5) } : { Authorization: 'Bearer ' + init.leader }) : {}),
    },
    body: init?.body ? JSON.stringify(init.body) : undefined,
  });
  } finally { clearTimeout(timer); }
  const data = await res.json().catch(() => ({}));
  if (!res.ok) throw new Error(data.error || 'Something went wrong. Try again.');
  return data as T;
}
const msg = (e: unknown) => (e instanceof Error && !/fetch|network|abort/i.test(e.message) ? e.message : "Can't reach CTeen GN right now. Check your connection.");
const pushNote = (p: { phones: number; sent: number } | null | undefined) => (!p ? '' : p.phones === 0 ? ' No phones have notifications turned on yet.' : ` Notification sent to ${p.sent} phone${p.sent === 1 ? '' : 's'}.`);


export function StoreProvider({ children }: { children: React.ReactNode }) {
  const [local, setLocal] = useState<Local>(blank);
  const [content, setContent] = useState<Content>(() => withManaged(SEED as Content));
  const [online, setOnline] = useState<boolean | null>(null);
  const [googleReady, setGoogleReady] = useState(false);
  const [appleReady, setAppleReady] = useState(false);
  const [leader, setLeader] = useState<string | null>(null);
  const [isOwner, setIsOwner] = useState(false);
  const [adminOpen, setAdminOpen] = useState(false);
  const [composerOpen, setComposerOpen] = useState(false);
  const [adminTask, setAdminTask] = useState<string | null>(null);
  const [shabbatOpen, setShabbatOpen] = useState(false);
  const [push, setPush] = useState<PushState>('unsupported');
  const [goingCount, setGoingCount] = useState<Record<string, number>>({});
  const [goingNames, setGoingNames] = useState<Record<string, string[]>>({});
  const [postMeta, setPostMeta] = useState<Record<string, { likes: number; comments: number }>>({});
  const [broadcasts, setBroadcasts] = useState<Broadcast[]>([]);
  const lastRefresh = useRef(0);
  const ref = useRef(local);
  ref.current = local;

  const patch = useCallback((fn: (s: Local) => Local) => {
    setLocal((s) => {
      const next = fn(s);
      AsyncStorage.setItem(KEY, JSON.stringify(next)).catch(() => {});
      return next;
    });
  }, []);
  const keep = useCallback((c: Content) => {
    setContent(withManaged(c));
    AsyncStorage.setItem(CACHE, JSON.stringify(c)).catch(() => {});
  }, []);

  const refresh = useCallback(async (force?: boolean) => {
    if (!force && Date.now() - lastRefresh.current < 20000) return;
    lastRefresh.current = Date.now();
    try {
      keep(await api<Content>('/content'));
      setOnline(true);
      api<{ counts: Record<string, number>; names?: Record<string, string[]> }>('/events/counts').then((r) => { setGoingCount(r.counts || {}); setGoingNames(r.names || {}); }).catch(() => {});
      api<{ meta: Record<string, { likes: number; comments: number }> }>('/posts/meta').then((r) => setPostMeta(r.meta || {})).catch(() => {});
      api<{ items: Broadcast[] }>('/broadcasts').then((r) => setBroadcasts(r.items || [])).catch(() => {});
    } catch {
      setOnline(false);
    }
  }, [keep]);

  const registerToken = useCallback((token: string) => api('/push/register', { method: 'POST', body: { token, device: ref.current.device, account: ref.current.account?.id } }).then(() => {}), []);

  useEffect(() => {
    (async () => {
      try {
        const [raw, cached] = await Promise.all([AsyncStorage.getItem(KEY), AsyncStorage.getItem(CACHE)]);
        const saved: Local = { ...blank, ...(raw ? JSON.parse(raw) : {}) };
        if (!saved.device) saved.device = 'd' + Date.now().toString(36) + Math.random().toString(36).slice(2, 12);
        ref.current = saved;
        setLocal(saved);
        AsyncStorage.setItem(KEY, JSON.stringify(saved)).catch(() => {});
        if (cached) setContent(withManaged({ ...(SEED as Content), ...JSON.parse(cached) }));
      } catch {}
      refresh();
      api<{ google: boolean }>('/auth/config').then((r) => setGoogleReady(!!r.google)).catch(() => {});
      if (Platform.OS === 'ios') import('expo-apple-authentication').then((A) => A.isAvailableAsync()).then(setAppleReady).catch(() => {});
      const state = await pushState();
      setPush(state);
      if (state === 'on') enablePush(registerToken); // keeps the server's token fresh
    })();
    // Live updates: re-check every 30 seconds while the app is open, and whenever it comes back to the front.
    const timer = setInterval(() => AppState.currentState === 'active' && refresh(), 30000);
    const sub = AppState.addEventListener('change', (s) => s === 'active' && refresh());
    return () => {
      clearInterval(timer);
      sub.remove();
    };
  }, [refresh, registerToken]);

  // Mark everything that is there on the very first launch as already seen.
  useEffect(() => {
    if (!local.device || local.seenInit || online !== true) return;
    patch((s) => ({ ...s, seenInit: true, seenPosts: content.posts.map((p) => p.id), seenEvents: content.events.map((e) => e.id) }));
  }, [local.device, local.seenInit, online, content.posts, patch]);

  // If the rabbi made this account a leader, open the leader panel without a passcode.
  useEffect(() => {
    const acc = local.account;
    if (!acc || (leader && !leader.startsWith('acct:'))) return;
    const key = `acct:${acc.id}:${acc.token}`;
    api<{ owner: boolean }>('/admin/check', { method: 'POST', body: {}, leader: key })
      .then(() => { setLeader(key); setIsOwner(false); })
      .catch(() => { if (leader === key) setLeader(null); });
  }, [local.account?.id, local.account?.token]);

  const openTarget = useCallback((t: Target) => {
    if (!t) return;
    tap();
    if (t.type === 'event') router.push(`/event/${t.id}`);
    else if (t.type === 'post') router.push(`/post/${t.id}`);
    else if (t.type === 'invite') router.push(`/invite/${t.id}`);
    else if (t.type === 'shabbat') { router.navigate(TAB_PATH.Chapter); setShabbatOpen(true); }
    else router.push(`/challenge/${t.id}`);
  }, []);
  useEffect(() => onNotificationTap((t) => openTarget(t as Target)), [openTarget]);

  useEffect(() => {
    if (!leader || !local.device) return;
    api('/admin/push-me', { method: 'POST', body: { device: local.device }, leader }).catch(() => {});
  }, [leader, local.device]);
  const girlSynced = useRef(false);
  useEffect(() => {
    if (local.gender !== 'girl' || !local.device || girlSynced.current) return;
    girlSynced.current = true;
    api('/push/prefs', { method: 'POST', body: { device: local.device, photos: false } }).catch(() => {});
  }, [local.gender, local.device]);

  // Bring back what this account saved on another phone, merged with this phone's data.
  const pullSynced = useCallback(async (account: { id: string; token: string }) => {
    try {
      const r = await api<{ state: Partial<Synced> | null }>('/account/state', { method: 'POST', body: { id: account.id, token: account.token } });
      const merged = mergeSynced(pickSynced(ref.current), r.state);
      ref.current = { ...ref.current, ...merged };
      patch((s) => ({ ...s, ...merged }));
    } catch {}
  }, [patch]);
  const syncedKey = local.account ? JSON.stringify(pickSynced(local)) : '';
  const lastSaved = useRef('');
  useEffect(() => {
    const acc = local.account;
    if (!acc || !syncedKey || syncedKey === lastSaved.current) return;
    const t = setTimeout(() => {
      lastSaved.current = syncedKey;
      api('/account/state', { method: 'POST', body: { id: acc.id, token: acc.token, state: JSON.parse(syncedKey) } }).catch(() => { lastSaved.current = ''; });
    }, 1500);
    return () => clearTimeout(t);
  }, [syncedKey]);
  // first launch on a phone that's already signed in: pull once
  const pulledOnce = useRef(false);
  useEffect(() => {
    if (pulledOnce.current || !local.account || !local.device) return;
    pulledOnce.current = true;
    pullSynced(local.account);
  }, [local.account?.id, local.device]);

  const flip = useCallback((field: 'saved' | 'liked', id: string) => {
    tap();
    patch((s) => ({ ...s, [field]: s[field].includes(id) ? s[field].filter((x) => x !== id) : [...s[field], id] }));
  }, [patch]);

  const a = content.alert;
  const liveAlert = a && a.on && a.title && !local.dismissed.includes(a.id) && (!a.until || a.until > new Date().toISOString()) ? a : null;

  // Stable: reads the profile from the ref, so screens can list it as a dependency without it changing on every redraw.
  const fitsRef = useCallback((e: EventItem) => {
    const me = ref.current;
    if (e.gender === 'boys' && me.gender === 'girl') return false;
    if (e.gender === 'girls' && me.gender === 'boy') return false;
    if (me.age != null && e.minAge != null && me.age < e.minAge) return false;
    if (me.age != null && e.maxAge != null && me.age > e.maxAge) return false;
    return true;
  }, []);
  const unreadFeed = local.seenInit ? content.posts.filter((p) => !local.seenPosts.includes(p.id)).length : 0;
  const fitsNow = (e: EventItem) => {
    if (e.gender === 'boys' && local.gender === 'girl') return false;
    if (e.gender === 'girls' && local.gender === 'boy') return false;
    if (local.age != null && e.minAge != null && local.age < e.minAge) return false;
    if (local.age != null && e.maxAge != null && local.age > e.maxAge) return false;
    return true;
  };
  const newEvents = local.seenInit ? upcoming(content.events).filter(fitsNow).filter((e) => !local.seenEvents.includes(e.id)).length : 0;
  const saveProfile = async (part: Partial<Profile>) => {
    const me = ref.current;
    const p: Profile = { name: (part.name ?? me.name).trim(), grade: part.grade ?? me.grade, age: part.age !== undefined ? part.age : me.age, gender: part.gender ?? me.gender, school: part.school ?? me.school };
    ref.current = { ...me, ...p };
    patch((s) => ({ ...s, ...p }));
    if (p.name.length < 2) return null; // nothing to save on the server until there is a name
    try {
      const r = await api<{ account: { id: string; google: { email: string } | null }; token: string | null }>('/account', { method: 'POST', body: { ...p, id: me.account?.id, token: me.account?.token } });
      const account = { id: r.account.id, token: r.token ?? me.account!.token, google: r.account.google };
      ref.current = { ...ref.current, account };
      patch((s) => ({ ...s, account }));
      return null;
    } catch (e) {
      return msg(e);
    }
  };

  const value: Ctx = useMemo<Ctx>(() => ({
    ...local, content, online, refresh, openTarget, shabbatOpen, setShabbatOpen, liveAlert, push, googleReady, unreadFeed, saveProfile, newEvents, appleReady,
    markEventsSeen: () => {
      if (!newEvents) return;
      patch((s) => ({ ...s, seenEvents: [...new Set([...s.seenEvents, ...content.events.map((e) => e.id)])].slice(-300) }));
    },
    hideTip: () => patch((s) => ({ ...s, tipSeen: true })),
    signInWithApple: async () => {
      try {
        const A = await import('expo-apple-authentication');
        const cred = await A.signInAsync({ requestedScopes: [A.AppleAuthenticationScope.FULL_NAME] });
        if (!cred.identityToken) return 'Apple sign-in did not finish. Try again.';
        // Apple shares the name only the very first time; keep it as "First L."
        const given = cred.fullName?.givenName?.trim() ?? '';
        const family = cred.fullName?.familyName?.trim() ?? '';
        const name = given ? `${given}${family ? ' ' + family[0].toUpperCase() + '.' : ''}` : '';
        const me = ref.current;
        const r = await api<{ account: { id: string; name: string; grade: string; age: number | null; gender: Gender; school?: string; google: { email: string } | null; apple?: boolean }; token: string }>('/auth/apple', { method: 'POST', body: { identityToken: cred.identityToken, name, id: me.account?.id, token: me.account?.token } });
        const account = { id: r.account.id, token: r.token, google: r.account.google, apple: true };
        const next = { account, name: r.account.name || name || me.name, grade: r.account.grade || me.grade, age: r.account.age ?? me.age, gender: r.account.gender || me.gender };
        ref.current = { ...ref.current, ...next };
        patch((s) => ({ ...s, ...next }));
        await pullSynced(account);
        tap(true);
        return null;
      } catch (e: any) {
        if (e?.code === 'ERR_REQUEST_CANCELED') return null;
        return msg(e);
      }
    },
    finishOnboarding: () => patch((s) => ({ ...s, onboarded: true })),
    restartOnboarding: () => patch((s) => ({ ...s, onboarded: false })),
    markFeedSeen: () => {
      if (!unreadFeed) return;
      patch((s) => ({ ...s, seenPosts: [...new Set([...s.seenPosts, ...content.posts.map((p) => p.id)])].slice(-400) }));
    },
    fits: fitsRef,
    linkGoogle: async () => {
      // Opens Google in a secure browser sheet; the server hands back a one-time ticket.
      try {
        const WebBrowser = await import('expo-web-browser');
        const Linking2 = await import('expo-linking');
        const back = Linking2.createURL('auth');
        const res = await WebBrowser.openAuthSessionAsync(`${API}/auth/google/start?app=${encodeURIComponent(back)}`, back);
        if (res.type !== 'success') return null;
        const q = Linking2.parse(res.url).queryParams ?? {};
        if (q.error || !q.ticket) return q.error === 'cancelled' ? null : 'Google sign-in did not finish. Try again.';
        const me = ref.current;
        const r = await api<{ account: { id: string; name: string; grade: string; age: number | null; gender: Gender; school?: string; google: { email: string } | null }; token: string }>('/auth/redeem', { method: 'POST', body: { ticket: q.ticket, id: me.account?.id, token: me.account?.token } });
        const account = { id: r.account.id, token: r.token, google: r.account.google };
        const next = { account, name: r.account.name || me.name, grade: r.account.grade || me.grade, age: r.account.age ?? me.age, gender: r.account.gender || me.gender, school: r.account.school || me.school, onboarded: true };
        ref.current = { ...ref.current, ...next };
        patch((s) => ({ ...s, ...next }));
        tap(true);
        return null;
      } catch (e) {
        return msg(e);
      }
    },
    signOut: () => {
      ref.current = { ...ref.current, account: null };
      patch((s) => ({ ...s, account: null }));
    },
    go: (t) => { tap(); router.navigate(TAB_PATH[t]); },
    toggleSaved: (id) => flip('saved', id),
    toggleLiked: (id) => flip('liked', id),
    postMeta,
    likePost: (id) => {
      const me = ref.current;
      const on = !me.liked.includes(id);
      flip('liked', id);
      setPostMeta((m) => ({ ...m, [id]: { likes: Math.max(0, (m[id]?.likes ?? 0) + (on ? 1 : -1)), comments: m[id]?.comments ?? 0 } }));
      api<{ likes: number }>(`/posts/${id}/like`, { method: 'POST', body: { ...who(me), on } })
        .then((r) => setPostMeta((m) => ({ ...m, [id]: { likes: r.likes, comments: m[id]?.comments ?? 0 } })))
        .catch(() => {});
    },
    loadComments: async (id) => {
      try { return (await api<{ comments: PostComment[] }>(`/posts/${id}/comments`)).comments; } catch { return null; }
    },
    addComment: async (id, text) => {
      try {
        const r = await api<{ comments: PostComment[] }>(`/posts/${id}/comment`, { method: 'POST', body: { ...who(ref.current), text, device: ref.current.device } });
        setPostMeta((m) => ({ ...m, [id]: { likes: m[id]?.likes ?? 0, comments: r.comments.length } }));
        return r.comments;
      } catch (e) { return { error: msg(e) }; }
    },
    deletePostComment: async (id, at) => {
      try {
        await api(`/admin/post-comment-delete`, { method: 'POST', body: { post: id, at }, leader });
        setPostMeta((m) => ({ ...m, [id]: { likes: m[id]?.likes ?? 0, comments: Math.max(0, (m[id]?.comments ?? 1) - 1) } }));
        return true;
      } catch { return false; }
    },
    setProfile: (name, grade) => {
      const me = ref.current;
      saveProfile({ name, grade }); // ref is updated first, so an action fired right after sees it
    },
    openEvent: (id) => { if (id) { tap(); router.push(`/event/${id}`); } },
    openChallenge: (id) => { if (id) { tap(); router.push(`/challenge/${id}`); } },
    dismissAlert: () => patch((s) => ({ ...s, dismissed: [...s.dismissed.slice(-20), a.id] })),
    goingCount,
    signup: async (id, on, date) => {
      const me = ref.current;
      const key = date ? `${id}@${date}` : id; // (date comes from occurrenceKey, so it is always the canonical one)
      const was = me.going.includes(key);
      // optimistic: the page answers at once; a failed call puts it back
      let before = 0;
      setGoingCount((c) => { before = c[key] ?? 0; return { ...c, [key]: Math.max(0, before + (on && !was ? 1 : !on && was ? -1 : 0)) }; });
      patch((s) => ({ ...s, going: on ? [...new Set([...s.going, key])] : s.going.filter((x) => x !== key), out: on ? (s.out ?? []).filter((x) => x !== key) : s.out }));
      try {
        const r = await api<{ count: number }>(`/events/${id}/${on ? 'signup' : 'cancel'}`, { method: 'POST', body: { ...who(me), ...(date ? { date } : {}) } });
        if (typeof r.count === 'number') setGoingCount((c) => ({ ...c, [key]: r.count }));
        if (on) tap(true);
        return null;
      } catch (e) {
        setGoingCount((c) => ({ ...c, [key]: before }));
        patch((s) => ({ ...s, going: was ? [...new Set([...s.going, key])] : s.going.filter((x) => x !== key) }));
        return msg(e);
      }
    },
    setShabbatReminders: (on) => patch((s) => ({ ...s, shabbatOff: !on })),
    setOut: (key, on) => patch((s) => ({ ...s, out: on ? [...new Set([...(s.out ?? []), key])] : (s.out ?? []).filter((x) => x !== key), going: on ? s.going.filter((x) => x !== key) : s.going })),
    join: (id, hour) => {
      const ch = content.challenges.find((c) => c.id === id);
      tap(true);
      patch((s) => {
        const reminders = { ...s.reminders };
        if (hour === null) delete reminders[id];
        else reminders[id] = hour;
        return { ...s, joined: [...new Set([...s.joined, id])], reminders };
      });
      if (ch) {
        if (hour !== null) enablePush(registerToken).then(setPush);
        setReminder(id, ch.title, ch.every, hour);
      }
    },
    joinChallenge: async (id, name, hour) => {
      // Make sure there is an account first: the photo wall is for signed-up members only.
      if (!ref.current.account || ref.current.name !== name.trim()) {
        const e = await saveProfile({ name });
        if (e) return e;
      }
      try {
        await api(`/challenges/${id}/join`, { method: 'POST', body: who(ref.current) });
      } catch (e) {
        return msg(e);
      }
      value.join(id, hour);
      return null;
    },
    fetchWall: async (id, day) => {
      const me = ref.current;
      if (!me.account) return { error: 'Join the challenge to see the photos.' };
      try {
        const q = `id=${encodeURIComponent(me.account.id)}&token=${encodeURIComponent(me.account.token)}${day ? '&day=' + day : ''}`;
        const w = await api<Wall>(`/challenges/${id}/wall?${q}`);
        return { ...w, waiting: w.waiting ?? [], me: w.me ?? null };
      } catch (e) {
        return { error: msg(e) };
      }
    },
    comment: async (id, key, text) => {
      try {
        const r = await api<{ comment: WallComment }>(`/challenges/${id}/comment`, { method: 'POST', body: { ...who(ref.current), key, text, device: ref.current.device } });
        tap();
        return r.comment;
      } catch (e) {
        return { error: msg(e) };
      }
    },
    setPhotoStatus: (key, status) => api('/admin/photo-status', { method: 'POST', body: { key, status }, leader }).then(() => true).catch(() => false),
    deleteComment: (key, at) => api('/admin/comment-delete', { method: 'POST', body: { key, at }, leader }).then(() => true).catch(() => false),
    leave: (id) => {
      patch((s) => ({ ...s, joined: s.joined.filter((x) => x !== id) }));
      setReminder(id, '', 'day', null);
    },
    react: (id, key, emoji) => api<{ reactions: Reaction[] }>(`/challenges/${id}/react`, { method: 'POST', body: { ...who(ref.current), key, emoji } }).then((r) => { tap(); return r.reactions; }).catch(() => null),
    checkin: async (id, photo, caption) => {
      const me = ref.current;
      try {
        const r = await api<{ already: boolean; count: number; period: string; board: BoardRow[] }>(`/challenges/${id}/checkin`, { method: 'POST', body: { ...who(me), photo, caption, device: me.device } });
        patch((s) => ({ ...s, counts: { ...s.counts, [id]: r.count }, checks: { ...s.checks, [id]: [...new Set([...(s.checks[id] ?? []), r.period])] } }));
        if (!r.already) tap(true);
        return { already: r.already, count: r.count, board: r.board };
      } catch (e) {
        return { error: msg(e) };
      }
    },
    ask: async (text) => {
      const me = ref.current;
      try {
        await api('/ask', { method: 'POST', body: { name: me.name, text, device: me.device } });
        tap(true);
        return null;
      } catch (e) {
        return msg(e);
      }
    },
    turnOnPush: async () => setPush(await enablePush(registerToken)),
    leader, isOwner, adminOpen, setAdminOpen,
    loadPeople: () => api<{ people: Person[]; owner: boolean }>('/admin/people', { leader }).then((r) => { setIsOwner(r.owner); return r.people; }).catch(() => null),
    setLeaderFor: async (id, on) => {
      try {
        await api('/admin/leaders', { method: 'POST', body: { id, on }, leader });
        tap(true);
        return null;
      } catch (e) {
        return msg(e);
      }
    },
    leaderLogin: async (code) => {
      try {
        const r = await api<{ owner: boolean }>('/admin/check', { method: 'POST', body: {}, leader: code });
        setLeader(code);
        setIsOwner(!!r.owner);
        return null;
      } catch (e) {
        return msg(e);
      }
    },
    leaderLogout: () => { setLeader(null); setAdminOpen(false); },
    composerOpen, setComposerOpen, adminTask, setAdminTask,
    loadBroadcasts: async () => {
      try { const r = await api<{ items: Broadcast[] }>('/broadcasts'); setBroadcasts(r.items || []); return r.items || []; } catch { return null; }
    },
    markInboxSeen: () => patch((s) => ({ ...s, inboxSeen: new Date().toISOString() })),
    markTourSeen: () => patch((s) => ({ ...s, tourSeen: true })),
    respondInvite: async (id, answer) => {
      const me = ref.current;
      patch((s) => ({ ...s, invites: { ...(s.invites || {}), [id]: answer } }));
      tap(answer === 'yes');
      try {
        await api(`/invites/${id}/respond`, { method: 'POST', body: { ...who(me), answer } });
        const inv = (content.invites || []).find((v) => v.id === id);
        const ev = inv?.eventId ? content.events.find((e) => e.id === inv.eventId) : undefined;
        if (ev && ev.signup === 'app') {
          const occ = withNextDate(ev);
          const key = goingKey(occ);
          await api(`/events/${ev.id}/${answer === 'yes' ? 'signup' : 'cancel'}`, { method: 'POST', body: { ...who(me), ...(ev.repeat === 'weekly' ? { date: occ.start } : {}) } }).catch(() => {});
          patch((s) => ({ ...s, going: answer === 'yes' ? [...new Set([...s.going, key])] : s.going.filter((x) => x !== key) }));
        }
        return null;
      } catch (e) { return msg(e); }
    },
    loadInviteResponses: () => api<{ responses: Record<string, InviteResponse[]> }>('/admin/invite-responses', { leader }).then((r) => r.responses).catch(() => null),
    inboxUnread: broadcasts.filter((b) => !local.inboxSeen || b.at > local.inboxSeen).length,
    setPhotoAlerts: async (on) => {
      try { await api('/push/prefs', { method: 'POST', body: { device: ref.current.device, photos: on } }); } catch {}
    },
    uploadPhoto: async (base64) => {
      try { return (await api<{ url: string }>('/admin/media', { method: 'POST', body: { photo: base64 }, leader })).url; } catch (e) { return { error: msg(e) }; }
    },
    aiDraft: async (text) => {
      try { return await api<AiDraft>('/admin/ai-draft', { method: 'POST', body: { text }, leader }); } catch (e) { return { error: msg(e) }; }
    },
    minyanFromText: async (text) => {
      try { return (await api<{ minyan: Minyan }>('/admin/minyan-from-text', { method: 'POST', body: { text }, leader })).minyan; } catch (e) { return { error: msg(e) }; }
    },
    saveContent: async (next) => {
      try {
        keep(await api<Content>('/admin/content', { method: 'PUT', body: next, leader }));
        tap(true);
        return null;
      } catch (e) {
        return msg(e);
      }
    },
    sendAlert: async (alert) => {
      try {
        const r = await api<{ content: Content; push: { phones: number; sent: number } | null }>('/admin/alert', { method: 'POST', body: alert ?? { clear: true }, leader });
        keep(r.content);
        tap(true);
        return alert ? 'Banner is live for everyone.' + pushNote(r.push) : 'Banner turned off.';
      } catch (e) {
        return msg(e);
      }
    },
    aiEvent: async (prompt, info, keep) => {
      try { return await api<AiEvent>('/admin/ai-event', { method: 'POST', body: { prompt, info, keep }, leader }); } catch (e) { return { error: msg(e) }; }
    },
    goingNames,
    sendPush: async (title, text, target, image, audience) => {
      try {
        const r = await api<{ push: { phones: number; sent: number }; members?: number }>('/admin/push', { method: 'POST', body: { title, text, target, image, audience }, leader });
        if (audience) {
          // challenge-only: say how many of the people in the challenge it reached
          if (!r.push.phones) return 'Nobody in the challenge could be reached yet. Phones show up here after they open the updated app once. Turn off "Only people in the challenge" to send it to everyone.';
          return `Reminder sent to ${r.push.sent} phone${r.push.sent === 1 ? '' : 's'} in the challenge${r.members && r.members > r.push.sent ? ` (${r.members} people joined; the rest get it after they open the updated app once)` : ''}.`;
        }
        return pushNote(r.push).trim();
      } catch (e) {
        return msg(e);
      }
    },
    loadSignups: () => api<{ signups: Record<string, SignupRow[]>; phones: number }>('/admin/signups', { leader }).catch(() => null),
    loadInbox: () => api<{ inbox: Question[] }>('/admin/inbox', { leader }).then((r) => r.inbox).catch(() => null),
    removeQuestion: (id) => api('/admin/inbox/remove', { method: 'POST', body: { id }, leader }).then(() => {}).catch(() => {}),
    loadPhotos: (cid) => api<{ photos: PhotoRow[] }>(`/admin/photos?challenge=${cid}`, { leader }).then((r) => r.photos).catch(() => null),
    loadPhoto: (key) => api<{ photo: string }>(`/admin/photo?key=${encodeURIComponent(key)}`, { leader }).then((r) => r.photo).catch(() => null),
  }), [local, content, online, leader, isOwner, adminOpen, composerOpen, adminTask, push, liveAlert, shabbatOpen, googleReady, appleReady, unreadFeed, newEvents, goingCount, goingNames, postMeta, broadcasts, flip, patch, refresh, keep, openTarget, registerToken]);

  const bus = useRef<{ value: Ctx; subs: Set<() => void> }>({ value, subs: new Set() });
  bus.current.value = value;
  const busApi = useMemo(() => ({ get: () => bus.current.value, subscribe: (cb: () => void) => { bus.current.subs.add(cb); return () => { bus.current.subs.delete(cb); }; } }), []);
  useEffect(() => { bus.current.subs.forEach((cb) => cb()); }, [value]);
  return <StoreBus.Provider value={busApi}><StoreCtx.Provider value={value}>{children}</StoreCtx.Provider></StoreBus.Provider>;
}

// ───────── dates ─────────
const MONTHS = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const day = (s: string) => {
  const [y, m, d] = s.split('-').map(Number);
  return new Date(y, m - 1, d);
};
const iso = (d: Date) => `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`;

export function todayIso() {
  return iso(new Date());
}
export function dateLabel(e: { start: string; end: string }) {
  const a = day(e.start), b = day(e.end);
  const left = `${MONTHS[a.getMonth()]} ${a.getDate()}`;
  if (e.start === e.end) return `${left}, ${a.getFullYear()}`;
  const right = a.getMonth() === b.getMonth() && a.getFullYear() === b.getFullYear() ? `${b.getDate()}` : `${MONTHS[b.getMonth()]} ${b.getDate()}`;
  return `${left} – ${right}, ${b.getFullYear()}`;
}
export function daysUntil(start: string) {
  const n = new Date();
  return Math.round((day(start).getTime() - new Date(n.getFullYear(), n.getMonth(), n.getDate()).getTime()) / 86400000);
}
export function countdown(e: EventItem) {
  const n = daysUntil(e.start);
  if (n > 1) return `In ${n} days`;
  if (n === 1) return 'Tomorrow';
  if (n === 0) return 'Today';
  return daysUntil(e.end) >= 0 ? 'Happening now' : 'Past';
}
// The next date (YYYY-MM-DD) a weekly event lands on, today or later; '' once the series has ended.
// Non-repeating events return their own start while they haven't passed.
export function nextOccurrence(e: EventItem): string {
  if (e.repeat !== 'weekly') return daysUntil(e.end) >= 0 ? e.start : '';
  const start = day(e.start);
  const now = new Date();
  const today = new Date(now.getFullYear(), now.getMonth(), now.getDate());
  const cur = new Date(start);
  if (cur < today) {
    const weeks = Math.ceil(Math.round((today.getTime() - cur.getTime()) / 86400000) / 7); // (whole days: a daylight-saving change must not add a week)
    cur.setDate(start.getDate() + weeks * 7);
    if (cur < today) cur.setDate(cur.getDate() + 7);
  }
  // today's session is over (it started more than its length ago): the occurrence is next week, on every screen
  if (cur.getTime() === today.getTime() && isOver({ start: iso(cur), end: iso(cur), time: e.time }, now.getTime())) cur.setDate(cur.getDate() + 7);
  const until = e.repeatUntil && /^\d{4}-\d{2}-\d{2}$/.test(e.repeatUntil) ? day(e.repeatUntil) : new Date(today.getTime() + 190 * 86400000);
  return cur <= until ? iso(cur) : '';
}
// Every date (YYYY-MM-DD) this event lands on inside [from, to] — one for a single event (its span),
// weekly dates for a repeating one. Used by the calendar.
export function occurrencesInRange(e: EventItem, from: string, to: string): string[] {
  const out: string[] = [];
  const lo = day(from), hi = day(to);
  if (e.repeat === 'weekly') {
    const start = day(e.start);
    const until = e.repeatUntil && /^\d{4}-\d{2}-\d{2}$/.test(e.repeatUntil) ? day(e.repeatUntil) : hi;
    const cur = new Date(start);
    if (cur < lo) { const weeks = Math.floor((lo.getTime() - cur.getTime()) / (7 * 86400000)); cur.setDate(start.getDate() + weeks * 7); }
    for (let i = 0; i < 60 && cur <= hi; i++) { if (cur >= lo && cur >= start && cur <= until) out.push(iso(cur)); cur.setDate(cur.getDate() + 7); }
    return out;
  }
  const s = day(e.start), en = day(e.end || e.start);
  const d = new Date(Math.max(s.getTime(), lo.getTime()));
  const end = new Date(Math.min(en.getTime(), hi.getTime()));
  for (let i = 0; i < 400 && d <= end; i++) { out.push(iso(d)); d.setDate(d.getDate() + 1); }
  return out;
}
// A weekly event as it should be shown right now: on its next date. Anything else is returned as is.
/**
 * The key an RSVP is kept under: the event's id, and for a weekly event also the date of the week
 * (`id@2026-11-29`), so each week has its own sign-ups and a new week starts out not signed up.
 * Pass the event as it is shown (its `start` is then the date of that occurrence).
 */
/** Where an event stands: over, cancelled, sold out or full (from the optional fields), or null when it is simply on. */
export type EventState = 'past' | 'cancelled' | 'soldout' | 'full';
export function eventState(e: Pick<EventItem, 'end' | 'start' | 'status'>): EventState | null {
  if (e.status === 'cancelled' || e.status === 'soldout' || e.status === 'full') return e.status;
  return daysUntil(e.end || e.start) < 0 ? 'past' : null;
}
/**
 * THE one place the key of an RSVP is made. A weekly event always gets the date of its next occurrence (today, or
 * next week once today's session is over), whatever copy of the event is passed (raw, dated, or a list copy), so
 * Home, Events, the event page, the calendar and the account all read and write the same entry.
 */
export const occurrenceKey = (e: Pick<EventItem, 'id' | 'repeat' | 'start' | 'end' | 'time' | 'repeatUntil'>): string => {
  if (e.repeat !== 'weekly') return e.id;
  return `${e.id}@${nextOccurrence(e as EventItem) || e.start}`;
};
export const goingKey = occurrenceKey;
/** 'in' (signed up), 'out' (said I'm out), or 'none'. 'in' wins if both are somehow set. */
export function rsvpState(e: Pick<EventItem, 'id' | 'repeat' | 'start' | 'end' | 'time' | 'repeatUntil'>, going: string[], out: string[] = []): 'in' | 'out' | 'none' {
  const key = occurrenceKey(e);
  return going.includes(key) ? 'in' : out.includes(key) ? 'out' : 'none';
}

export function withNextDate(e: EventItem): EventItem {
  if (e.repeat !== 'weekly') return e;
  const d = nextOccurrence(e);
  return d ? { ...e, start: d, end: d } : e;
}
// "Every Sunday" for a weekly event, '' for a one-time event.
export function repeatLabel(e: EventItem): string {
  if (e.repeat !== 'weekly') return '';
  return 'Every ' + ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday'][day(e.start).getDay()];
}
// Upcoming events, soonest first. A weekly event appears as a one-day event on its next date,
// so its countdown and sort reflect the next time it actually happens.
export function upcoming(events: EventItem[]): EventItem[] {
  return events
    .map((e) => {
      if (e.repeat === 'weekly') { const d = nextOccurrence(e); return d ? { ...e, start: d, end: d } : null; }
      return daysUntil(e.end) >= 0 ? e : null;
    })
    .filter((e): e is EventItem => !!e)
    .sort((a, b) => a.start.localeCompare(b.start));
}
// Opens the event as a calendar file: on iPhone this shows Apple's "Add to Calendar" screen.
export function calendarUrl(e: EventItem) {
  return `${API}/events/${e.id}/ics`;
}
export function hourLabel(h: number) {
  return `${((h + 11) % 12) + 1}:00 ${h < 12 ? 'AM' : 'PM'}`;
}

// ───────── challenge math ─────────
export function periodKey(every: 'day' | 'week', d = new Date()) {
  const t = new Date(d.getFullYear(), d.getMonth(), d.getDate());
  if (every === 'week') t.setDate(t.getDate() - t.getDay());
  return iso(t);
}
export function doneThisPeriod(ch: Challenge, checks: Record<string, string[]>) {
  return (checks[ch.id] ?? []).includes(periodKey(ch.every));
}
// Periods in a row, ending now. Daily streaks skip Saturday (Shabbat).
export function streak(ch: Challenge, checks: Record<string, string[]>) {
  const have = new Set(checks[ch.id] ?? []);
  const step = ch.every === 'week' ? 7 : 1;
  const cur = day(periodKey(ch.every));
  let n = 0;
  for (let i = 0; i < 400; i++) {
    if (have.has(iso(cur))) n++;
    else if (ch.every === 'day' && cur.getDay() === 6) {
      // Shabbat never breaks a streak
    } else if (i > 0) break;
    cur.setDate(cur.getDate() - step);
  }
  return n;
}

// ───────── Shabbat times for Great Neck (Hebcal, live) ─────────
export type Shabbat = { candles?: string; havdalah?: string; parsha?: string; candlesAt?: number; havdalahAt?: number };
let shabbatNow: Promise<Shabbat> | null = null;
let shabbatNowAt = 0;
// One request, shared by the header, the Friday tab, the reminders and every page that shows the times; asked again after half an hour.
function fetchShabbat(): Promise<Shabbat> {
  if (shabbatNow && Date.now() - shabbatNowAt < 30 * 60000) return shabbatNow;
  shabbatNowAt = Date.now();
  shabbatNow = fetch(`https://www.hebcal.com/shabbat?cfg=json&zip=${CHAPTER.zip}&M=on`)
    .then((r) => r.json())
    .then((j) => {
        const items: { category: string; title: string; date: string }[] = j.items ?? [];
        const time = (cat: string) => {
          const m = /T(\d{2}):(\d{2})/.exec(items.find((i) => i.category === cat)?.date ?? '');
          if (!m) return undefined;
          const h = Number(m[1]);
          return `${((h + 11) % 12) + 1}:${m[2]} ${h < 12 ? 'AM' : 'PM'}`;
        };
        const at = (cat: string) => { const d = items.find((i) => i.category === cat)?.date; return d ? new Date(d).getTime() : undefined; };
        return { candles: time('candles'), havdalah: time('havdalah'), parsha: items.find((i) => i.category === 'parashat')?.title.replace(/^Parashat /, ''), candlesAt: at('candles'), havdalahAt: at('havdalah') } as Shabbat;
    })
    .catch((e) => { shabbatNow = null; throw e; });
  return shabbatNow;
}
export function useShabbat() {
  const [data, setData] = useState<Shabbat | null | 'error'>(null);
  useEffect(() => {
    let alive = true;
    fetchShabbat().then((d) => alive && setData(d)).catch(() => alive && setData('error'));
    return () => {
      alive = false;
    };
  }, []);
  return data;
}

/**
 * One event's RSVP: are you in, did you say you are out, how many are going, and the actions.
 * `e` is the event as shown (a weekly event with its next date). I'M OUT cancels a sign-up for real
 * (and puts it back if the call fails) and remembers the answer on this phone.
 */
export function useRsvp(e: EventItem) {
  const { going, out, goingCount, goingNames, name, signup, setOut, openEvent } = useStoreSlice((s) => ({ going: s.going, out: s.out, goingCount: s.goingCount, goingNames: s.goingNames, name: s.name, signup: s.signup, setOut: s.setOut, openEvent: s.openEvent }));
  const key = occurrenceKey(e);
  const date = e.repeat === 'weekly' ? key.split('@')[1] : undefined;
  const rs = rsvpState(e, going, out);
  const mine = rs === 'in';
  const isOut = rs === 'out';
  const state = eventState(e);
  const full = state === 'soldout' || state === 'full' || (!!e.capacity && goingCount[key] !== undefined && goingCount[key] >= e.capacity);
  const blocked = !mine && (state === 'cancelled' || state === 'past' || full);
  const [busy, setBusy] = useState(false);
  const [err, setErr] = useState<string | null>(null);
  useEffect(() => { setErr(null); }, [key]);
  const run = async (skipName: boolean): Promise<boolean> => {
    if (blocked) return false;
    if (!name && !skipName) { openEvent(e.id); return false; } // no name on the profile yet: the event page asks for it
    setBusy(true); setErr(null);
    const failed = await signup(e.id, true, date);
    if (!failed) setOut(key, false);
    setErr(failed);
    setBusy(false);
    return !failed;
  };
  const imIn = () => run(false);
  const imInNamed = () => run(true); // right after the name was asked for
  const imOut = async () => {
    setBusy(true); setErr(null);
    const failed = mine ? await signup(e.id, false, date) : null;
    if (!failed) setOut(key, true);
    setErr(failed);
    setBusy(false);
  };
  return { key, date, mine, isOut, busy, err, state, full, blocked, count: goingCount[key] ?? 0, names: goingNames[key] ?? [], imIn, imInNamed, imOut };
}
