// Share the Light, as native screens over the portal's contest API (see contestApi.ts for what is known vs guessed).
import React, { useCallback, useEffect, useRef, useState } from 'react';
import { ActivityIndicator, Alert, Image, Platform, Pressable, RefreshControl, ScrollView, StyleSheet, Text, TextInput, View } from 'react-native';
import * as ImagePicker from 'expo-image-picker';
import { manipulateAsync, SaveFormat } from 'expo-image-manipulator';
import { C, F, R, SP, eventTitle, numeral } from './theme';
import { Slab, TextTabs } from './look';
import {
  ContestError, api, diagLog, diagSubscribe, findContest, readEntries, readRows, readStanding, submitPhoto,
  type Contest, type Entry, type Row, type Standing,
} from './contestApi';

type Phase = 'loading' | 'signedOut' | 'noContest' | 'error' | 'ready';
const TABS = ['You', 'Board', 'Feed', 'Add photo'] as const;
type Tab = typeof TABS[number];

type Data = { standing: Standing | null; mine: Entry[]; feed: Entry[]; people: Row[]; chapters: Row[]; errors: string[] };
const EMPTY: Data = { standing: null, mine: [], feed: [], people: [], chapters: [], errors: [] };

export async function loadContestData(c: Contest): Promise<Data> {
  const names = ['standing', 'your entries', 'feed', 'leaderboard (people)', 'leaderboard (chapters)'];
  const res = await Promise.allSettled([api.standing(c.itemId), api.entries(c.itemId), api.feed(c.itemId), api.individuals(c.itemId), api.chapters(c.itemId)]);
  for (const r of res) if (r.status === 'rejected' && r.reason instanceof ContestError && r.reason.kind === 'signed-out') throw r.reason;
  const v = (i: number) => (res[i].status === 'fulfilled' ? (res[i] as PromiseFulfilledResult<unknown>).value : undefined);
  return {
    standing: res[0].status === 'fulfilled' ? readStanding(v(0)) : null,
    mine: readEntries(v(1)), feed: readEntries(v(2)), people: readRows(v(3)), chapters: readRows(v(4)),
    errors: res.map((r, i) => (r.status === 'rejected' ? `${names[i]}: ${(r.reason as Error)?.message ?? 'failed'}` : '')).filter(Boolean),
  };
}

export function useContest(reloadKey: number) {
  const [phase, setPhase] = useState<Phase>('loading');
  const [contest, setContest] = useState<Contest | null>(null);
  const [data, setData] = useState<Data>(EMPTY);
  const [message, setMessage] = useState('');
  const [busy, setBusy] = useState(false);
  const run = useCallback(async (quiet = false) => {
    if (!quiet) setPhase('loading');
    setBusy(true);
    try {
      const c = await findContest();
      if (!c) { setPhase('noContest'); return; }
      setContest(c);
      setData(await loadContestData(c));
      setPhase('ready');
    } catch (e: any) {
      if (e instanceof ContestError && e.kind === 'signed-out') setPhase('signedOut');
      else { setMessage(String(e?.message || e)); setPhase('error'); }
    } finally { setBusy(false); }
  }, []);
  useEffect(() => { run(); }, [run, reloadKey]);
  return { phase, contest, data, message, busy, reload: () => run(true), retry: () => run(false) };
}

// ───────── pieces ─────────
function Centered({ title, body, children }: { title: string; body?: string; children?: React.ReactNode }) {
  return (
    <View style={st.center}>
      <Text style={[eventTitle(34), { textAlign: 'center' }]}>{title}</Text>
      {body ? <Text style={st.centerBody}>{body}</Text> : null}
      <View style={{ marginTop: 24, gap: 12, alignSelf: 'stretch' }}>{children}</View>
    </View>
  );
}

export function SignedOut({ onSignIn, onSystem, onContinue, note, working, onPortal }: { onSignIn: () => void; onSystem: () => void; onContinue: () => void; note?: string; working?: boolean; onPortal: () => void }) {
  return (
    <Centered title="Share the Light" body="Sign in with your CTeen portal account to see your points, the leaderboard and add your photos here.">
      <Slab label={working ? 'Signing in...' : 'Sign in with Google or Chabad.org'} onPress={onSystem} disabled={working} />
      <Slab label="Sign in with email" kind="outline" onPress={onSignIn} />
      {note ? <Text style={[st.fine, { color: C.orangeText }]}>{note}</Text> : null}
      {note ? <Slab label="I'm signed in, continue" kind="ghost" size="md" onPress={onContinue} /> : null}
      <Slab label="Open the full portal" kind="ghost" size="md" onPress={onPortal} />
      <Text style={st.fine}>You sign in on the portal's own page. The app never sees your password.</Text>
    </Centered>
  );
}

function Num({ value, label, color }: { value?: number | string; label: string; color: string }) {
  return (
    <View style={{ flex: 1 }}>
      <Text style={numeral(54, color)}>{value ?? '-'}</Text>
      <Text style={st.numLabel}>{label}</Text>
    </View>
  );
}

function Thumb({ uri, h = 180 }: { uri?: string; h?: number }) {
  if (!uri) return <View style={[st.photo, { height: h, alignItems: 'center', justifyContent: 'center' }]}><Text style={st.fine}>No photo</Text></View>;
  return <Image source={{ uri }} style={[st.photo, { height: h }]} resizeMode="cover" />;
}

function YouTab({ c, d, onReload }: { c: Contest; d: Data; onReload: () => void }) {
  const s = d.standing;
  const [busy, setBusy] = useState('');
  const toggle = async (e: Entry) => {
    setBusy(e.id);
    try { await api.setShared(e.id, !e.shared); onReload(); } catch (x: any) { Alert.alert('Could not update', String(x?.message || x)); }
    setBusy('');
  };
  return (
    <View style={{ gap: 24 }}>
      <View>
        <Text style={eventTitle(34)}>{c.title}</Text>
        {c.endsAt ? <Text style={st.fine}>Ends {c.endsAt.slice(0, 10)}</Text> : null}
      </View>
      <View style={st.panel}>
        {s?.name ? <Text style={st.who}>{s.name}</Text> : null}
        <View style={{ flexDirection: 'row', gap: 16 }}>
          <Num value={s?.rank} label="Your rank" color={C.blue} />
          <Num value={s?.points ?? d.mine.length} label={s?.points != null ? 'Points' : 'Photos'} color={C.orangeText} />
        </View>
        {s && s.rank == null && s.points == null && s.lines.length ? (
          <View style={{ marginTop: 12 }}>{s.lines.map(([k, v]) => <Text key={k} style={st.line}>{k}: {v}</Text>)}</View>
        ) : null}
      </View>
      <View>
        <Text style={st.section}>Your photos</Text>
        {d.mine.length === 0 ? <Text style={st.fine}>No photos yet. Use "Add photo".</Text> : d.mine.map((e) => (
          <View key={e.id} style={st.entry}>
            <Thumb uri={e.photo} h={150} />
            <View style={st.entryRow}>
              <Text style={[st.line, { flex: 1 }]} numberOfLines={2}>{e.caption ?? (e.at ? e.at.slice(0, 10) : 'Photo')}</Text>
              {e.shared !== undefined ? <Slab size="chip" kind={e.shared ? 'outline' : 'cyan'} label={busy === e.id ? '...' : e.shared ? 'Shared' : 'Mark shared'} onPress={() => toggle(e)} /> : null}
            </View>
          </View>
        ))}
      </View>
      {d.errors.length ? <Text style={st.fine}>Some parts did not load ({d.errors.length}). Long-press the title for details.</Text> : null}
    </View>
  );
}

function BoardTab({ d }: { d: Data }) {
  const [which, setWhich] = useState<'People' | 'Chapters'>('People');
  const rows = which === 'People' ? d.people : d.chapters;
  return (
    <View style={{ gap: 12 }}>
      <TextTabs options={['People', 'Chapters'] as const} value={which} onChange={setWhich} />
      {rows.length === 0 ? <Text style={st.fine}>Nothing on this board yet.</Text> : rows.map((r) => {
        const hi = r.mine || r.chapter;
        return (
          <View key={r.key} style={[st.rank, hi && st.rankHi]}>
            <Text style={[numeral(26, hi ? C.orangeText : C.faint), { width: 44 }]}>{r.rank}</Text>
            <Text style={[st.rankName, hi && { color: C.orangeText }]} numberOfLines={1}>{r.name}{r.mine ? '  (you)' : r.chapter ? '  (our chapter)' : ''}</Text>
            {r.points !== undefined ? <Text style={numeral(26, C.blue)}>{r.points}</Text> : null}
          </View>
        );
      })}
    </View>
  );
}

function FeedTab({ d }: { d: Data }) {
  if (!d.feed.length) return <Text style={st.fine}>No photos in the feed yet.</Text>;
  return (
    <View style={{ gap: 20 }}>
      {d.feed.map((e) => (
        <View key={e.id}>
          <Thumb uri={e.photo} h={240} />
          <View style={{ paddingTop: 8 }}>
            {e.name ? <Text style={st.who}>{e.name}</Text> : null}
            {e.caption ? <Text style={st.line}>{e.caption}</Text> : null}
          </View>
        </View>
      ))}
    </View>
  );
}

function AddTab({ c, onDone, onPortal }: { c: Contest; onDone: () => void; onPortal: () => void }) {
  const [uri, setUri] = useState<string | null>(null);
  const [caption, setCaption] = useState('');
  const [state, setState] = useState<'idle' | 'busy' | 'ok' | 'fail'>('idle');
  const [msg, setMsg] = useState('');
  const pick = async () => {
    try {
      const perm = await ImagePicker.requestMediaLibraryPermissionsAsync();
      if (!perm.granted) { setMsg('CTeen GN needs access to your photos. Turn it on in Settings.'); setState('fail'); return; }
      const r = await ImagePicker.launchImageLibraryAsync({ mediaTypes: ['images'], quality: 1 });
      if (r.canceled || !r.assets?.[0]) return;
      const small = await manipulateAsync(r.assets[0].uri, [{ resize: { width: 1600 } }], { compress: 0.8, format: SaveFormat.JPEG });
      setUri(small.uri); setState('idle'); setMsg('');
    } catch { setMsg("Couldn't open your photos."); setState('fail'); }
  };
  const send = () => {
    if (!uri) return;
    Alert.alert('Post this photo?', 'It is added to your Share the Light account on the CTeen portal.', [
      { text: 'Cancel', style: 'cancel' },
      { text: 'Post', onPress: async () => {
        setState('busy'); setMsg('');
        try { await submitPhoto(c.itemId, uri, caption); setState('ok'); setUri(null); setCaption(''); onDone(); }
        catch (e: any) { setState('fail'); setMsg(String(e?.message || e)); }
      } },
    ]);
  };
  return (
    <View style={{ gap: 16 }}>
      <Text style={st.section}>Add a photo</Text>
      {uri ? <Image source={{ uri }} style={[st.photo, { height: 260 }]} resizeMode="cover" /> : <Pressable onPress={pick} style={[st.photo, { height: 160, alignItems: 'center', justifyContent: 'center' }]}><Text style={st.fine}>Tap to choose a photo</Text></Pressable>}
      <Slab label={uri ? 'Choose a different photo' : 'Choose a photo'} kind="ghost" onPress={pick} disabled={state === 'busy'} />
      <TextInput value={caption} onChangeText={setCaption} placeholder="Caption (optional)" placeholderTextColor={C.faint} style={st.input} maxLength={200} multiline />
      <Slab label={state === 'busy' ? 'Posting...' : 'Post to Share the Light'} onPress={send} disabled={!uri || state === 'busy'} />
      {state === 'busy' ? <ActivityIndicator color={C.blue} /> : null}
      {state === 'ok' ? <Text style={[st.line, { color: C.green }]}>Posted. It can take a moment to show up.</Text> : null}
      {state === 'fail' ? (
        <View style={{ gap: 12 }}>
          <Text style={[st.line, { color: C.red }]}>Could not post: {msg}</Text>
          <Slab label="Open the full portal" kind="outline" size="md" onPress={onPortal} />
        </View>
      ) : null}
    </View>
  );
}

export function NativeContest({ phase, contest, data, message, busy, reload, retry, onSignIn, onSystem, onContinue, note, working, onPortal }: ReturnType<typeof useContest> & { onSignIn: () => void; onSystem: () => void; onContinue: () => void; note?: string; working?: boolean; onPortal: () => void }) {
  const [tab, setTab] = useState<Tab>('You');
  const scroll = useRef<ScrollView>(null);
  if (phase === 'loading') return <View style={st.center}><ActivityIndicator color={C.blue} size="large" /><Text style={[st.fine, { marginTop: 12 }]}>Loading the contest...</Text></View>;
  if (phase === 'signedOut') return <SignedOut onSignIn={onSignIn} onSystem={onSystem} onContinue={onContinue} note={note} working={working} onPortal={onPortal} />;
  if (phase === 'noContest') return <Centered title="No contest found" body="The portal did not list an active contest for this chapter."><Slab label="Try again" onPress={retry} /><Slab label="Open the full portal" kind="ghost" onPress={onPortal} /></Centered>;
  if (phase === 'error' || !contest) return <Centered title="Could not load" body={message || 'Check your connection and try again.'}><Slab label="Try again" onPress={retry} /><Slab label="Open the full portal" kind="ghost" onPress={onPortal} /></Centered>;
  return (
    <ScrollView ref={scroll} style={{ flex: 1 }} contentContainerStyle={{ padding: SP.gutter, paddingBottom: 60, maxWidth: 560, width: '100%', alignSelf: 'center' }} keyboardShouldPersistTaps="handled" automaticallyAdjustKeyboardInsets
      refreshControl={<RefreshControl refreshing={busy} onRefresh={reload} tintColor={C.blue} />}>
      <TextTabs options={TABS} value={tab} onChange={setTab} style={{ marginBottom: 16 }} />
      {tab === 'You' ? <YouTab c={contest} d={data} onReload={reload} /> : null}
      {tab === 'Board' ? <BoardTab d={data} /> : null}
      {tab === 'Feed' ? <FeedTab d={data} /> : null}
      {tab === 'Add photo' ? <AddTab c={contest} onDone={reload} onPortal={onPortal} /> : null}
      <View style={{ marginTop: 32 }}><Slab label="Open the full portal" kind="ghost" size="md" onPress={onPortal} /></View>
    </ScrollView>
  );
}

// ───────── diagnostics (long-press the title) ─────────
export function Diagnostics({ onClose }: { onClose: () => void }) {
  const [, tick] = useState(0);
  useEffect(() => diagSubscribe(() => tick((n) => n + 1)), []);
  const log = diagLog();
  return (
    <View style={st.diag}>
      <View style={st.diagHead}><Text style={st.who}>Diagnostics</Text><Pressable onPress={onClose} hitSlop={10}><Text style={{ color: C.blue, fontSize: 16, fontWeight: '600' }}>Hide</Text></Pressable></View>
      <ScrollView style={{ maxHeight: 280 }}>
        {log.length === 0 ? <Text style={st.fine}>No requests yet.</Text> : log.map((e, i) => (
          <View key={i} style={st.diagRow}>
            <Text style={[st.mono, { color: e.status >= 200 && e.status < 300 ? C.green : C.red }]}>{e.method} {e.status} {e.ms}ms</Text>
            <Text style={st.mono} selectable>{e.url}</Text>
            <Text style={[st.mono, { color: C.sub }]} selectable>keys: {e.keys}</Text>
            {e.note ? <Text style={[st.mono, { color: C.orangeText }]} selectable>{e.note}</Text> : null}
          </View>
        ))}
      </ScrollView>
    </View>
  );
}

const mono = Platform.OS === 'ios' ? 'Menlo' : 'monospace';
const st = StyleSheet.create({
  center: { flex: 1, alignItems: 'center', justifyContent: 'center', padding: 28 },
  centerBody: { color: C.sub, fontSize: 16, lineHeight: 23, textAlign: 'center', marginTop: 12 },
  fine: { color: C.sub, fontSize: 14, lineHeight: 20 },
  line: { color: C.ink, fontSize: 16, lineHeight: 22 },
  who: { color: C.ink, fontSize: 17, fontWeight: '600', marginBottom: 4 },
  section: { fontFamily: F.display, fontSize: 24, lineHeight: 28, color: C.ink, textTransform: 'uppercase', paddingRight: 4, marginBottom: 12 },
  panel: { backgroundColor: C.card, borderRadius: R.input, padding: 16, borderWidth: 1, borderColor: C.line },
  numLabel: { color: C.sub, fontSize: 13, fontWeight: '600', marginTop: 2 },
  photo: { width: '100%', borderRadius: R.photo, backgroundColor: C.card, overflow: 'hidden' },
  entry: { marginBottom: 16 },
  entryRow: { flexDirection: 'row', alignItems: 'center', gap: 12, paddingTop: 8 },
  rank: { flexDirection: 'row', alignItems: 'center', paddingVertical: 10, paddingHorizontal: 12, borderRadius: R.chip, backgroundColor: C.card },
  rankHi: { backgroundColor: C.orangePale, borderWidth: 1, borderColor: C.orange },
  rankName: { flex: 1, color: C.ink, fontSize: 17, fontWeight: '600' },
  input: { color: C.ink, backgroundColor: C.card, borderRadius: R.input, borderWidth: 1, borderColor: C.lineStrong, padding: 12, fontSize: 16, minHeight: 64 },
  diag: { position: 'absolute', left: 0, right: 0, bottom: 0, backgroundColor: C.glassSolid, borderTopWidth: 1, borderColor: C.lineStrong, padding: 12 },
  diagHead: { flexDirection: 'row', justifyContent: 'space-between', alignItems: 'center', marginBottom: 6 },
  diagRow: { paddingVertical: 6, borderTopWidth: 1, borderColor: C.line },
  mono: { fontFamily: mono, fontSize: 11, lineHeight: 15, color: C.ink },
});
