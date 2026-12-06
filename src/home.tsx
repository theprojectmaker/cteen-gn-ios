import React, { useEffect, useMemo, useRef, useState } from 'react';
import { everyWhileActive } from './ticker';
import { router, useIsFocused } from 'expo-router';
import { AppState, Image, Linking, Platform, Pressable, ScrollView, StyleSheet, Text, View, useWindowDimensions, type NativeScrollEvent, type NativeSyntheticEvent, type StyleProp, type ViewStyle } from 'react-native';
import { useSafeAreaInsets } from 'react-native-safe-area-context';
import { headerMetrics, homeIndicatorInset, tabBarTotal } from './insets';
import { C, F, PREFS, R, SP, T, display, numeral } from './theme';
import { Icon } from './icons';
import { tap, challengeFits, goingKey, occurrenceKey, sortPosts, upcoming, useRsvp, useShabbat, useStore, type Challenge, type EventItem } from './store';
import { FitImage } from './trim';
import { Band, ScrollCtx, CountChip, DayBlock, Hairline, Label, Row, Slab, Ticks, eventPicture, galleryCount, hebrewDate, heroType, useAspect, capsWidth, pictureFallback, showsWhole } from './look';
import { useChallengeCard } from './rewards';
import { StreakChip } from './shell';
import { setHeadline, shortWhen, tagFor } from './headline';
import { RipOverlay, forcedProgress, type Ticket } from './ticketRip';
import { InviteCards, useMyInvites } from './invites';
import { MINYAN_FALLBACK, minyanTime } from './minyan';
import { audienceLabel } from './ui';
import { clockOf, clockText, prettyTime, dateRange, dayAndTime, daysAway, isOver, parseDay, spotlight, startsAt, whenWords } from './when';
import { nyDate, nyTime } from './zmanim';
import { SHARE_LIGHT_UNTIL, SHARE_LIGHT_URL } from './config';

// ───────────────────────── Home ─────────────────────────
// The first screen is a full-screen carousel: one event per page, a flyer each, swiped sideways.
//   Page 1  the event closest to now (the spotlight of ./when: happening now, today, tomorrow;
//           otherwise simply the soonest one coming).
//   Pages 2-3  the next events: those the rabbi marked Featured (`priority`) first, then the soonest.
// Under the carousel the page carries on downward: your scoreboard, the newest posts, the menu,
// and this Shabbat. A waiting invitation is a band above the carousel and nothing otherwise.
let autoRipped = false;
const PAGES = 3;
const DATE_ROW = 32; // the date line and the page marker above the carousel
const TAB_BAR = 56; // the floating tab bar, with its own margin
// The Screen fades content out behind the tab bar over (inset + 56 + 8) solid + 28 fading; the page must end 24 above that.
// The real glass bar's top is 48 pt above the bottom inset (82 pt from the bottom on an iPhone 16); the web imitation is 60.
// Where the tab bar's top is, measured up from the bottom inset: the real glass bar is 49 pt above it (769 on a 393x852 iPhone); the web imitation sits 88 pt above the screen bottom, whatever the inset.
const BUTTON_GAP = 18; // the buttons end this far above the top of the bar
const HINT_ROW = 0; // no scroll chevron: the next section simply starts below the fold // "more below" under it

export function Home() {
  const { content, fits, gender, age, liveAlert } = useStore();
  const now = useNow();
  const win = useWindowDimensions();
  const insets = useSafeAreaInsets();
  const ind = homeIndicatorInset(insets); // not insets.bottom: inside the tab bar that already includes the bar
  const dayKey = new Date(now).toDateString();
  // the upcoming list changes with the data, the viewer or the day, not with every redraw
  const events = useMemo(() => upcoming(content.events).filter(fits), [content.events, gender, age, dayKey]);
  const spot = spotlight(events, now);
  // The clock ticks once a minute, but the carousel only changes when the day or its events do.
  const listKey = `${nyDate(new Date(now))}|${spot?.event.id ?? ''}|${events.map((e) => e.id + e.start + (e.priority ? '*' : '')).join(',')}`;
  const pages = useMemo(() => carouselEvents(events, now, spot?.event.id), [listKey, content.events]);
  const live = content.challenges.filter((c) => c.active && challengeFits(c, gender));
  const main = live.find((c) => c.id === 'tefillin') ?? live[0];
  const others = live.filter((c) => c !== main);
  const invites = useMyInvites();
  // How tall the first screen is: from under the header bar to above the tab bar (an invitation
  // band above it takes its own height out of that).
  const [bandH, setBandH] = useState(0);
  // a banner above the page (a live alert, Shabbat) pushes it down: measure where it really starts
  const [startY, setStartY] = useState(0);
  const wrap = useRef<View>(null);
  const column = Math.min(win.width, 560);
  // the carousel is exactly as wide as the page column (measured, never margin math)
  const [cw, setCw] = useState(column - SP.gutter * 2);
  // Where the date row sits when the page is at rest. measureInWindow is where it is NOW, so the scroll offset is added back:
  // without it a minute tick that lands while the page is scrolled reads a smaller top, the page 'grows' by that much and the
  // buttons end up under the tab bar (the layout that drifted after a while on Home).
  const scrollAt = React.useContext(ScrollCtx)?.at;
  const measure = () => wrap.current?.measureInWindow((_x, y) => { const at = Math.round(y + (scrollAt?.current ?? 0) - bandH); if (Number.isFinite(at) && Math.abs(at - startY) > 3) setStartY(at); });
  useEffect(() => { const t = setTimeout(measure, 150); return () => clearTimeout(t); }, [liveAlert, now, bandH, win.height]);
  const baseTop = headerMetrics(insets).bottom + 14; // the date row's place with no banner above it: the page can never start higher than this
  const top = Math.max(baseTop, startY); // a banner above (live alert, Shabbat) legitimately pushes it lower; the first frame uses the base
  const visible = Math.max(340, win.height - top - tabBarTotal(ind) - BUTTON_GAP - (invites.length ? bandH : 0));
  const pageH = visible - DATE_ROW - HINT_ROW;
  // which page the carousel is on (the marker beside the date changes it too)
  const scroller = useRef<ScrollView>(null);
  const [index, setIndex] = useState(0);
  const count = Math.max(1, pages.length);
  useEffect(() => { if (index > count - 1) { setIndex(0); scroller.current?.scrollTo({ x: 0, animated: false }); } }, [count]);
  // a new first page (the data arrived, or the day turned) starts the carousel afresh, at its first page
  useEffect(() => { setIndex(0); }, [pages[0]?.id]);
  // tell the top bar which event this page shows (only while Home is the tab on screen)
  const focused = useIsFocused();
  useEffect(() => {
    const e = focused ? pages[Math.min(index, pages.length - 1)] : undefined;
    if (!e) { setHeadline(null); return; }
    const tag = index === 0 && e.id === spot?.event.id && spot?.tag ? spot.tag : tagFor(e, now);
    setHeadline({ id: e.id, title: e.title, line: shortWhen(tag) });
  }, [focused, pages, index, now, spot?.tag, spot?.event.id]);
  useEffect(() => () => setHeadline(null), []);
  const goTo = (i: number) => { setIndex(i); scroller.current?.scrollTo({ x: i * cw, animated: !PREFS.reduceMotion }); };

  return (
    <>
      <View onLayout={(e) => {
        const h = Math.ceil(e.nativeEvent.layout.height); if (h !== bandH) setBandH(h);
              }}>
        <InviteCards style={st.invites} />
      </View>
      <View ref={wrap} style={st.dateRow}>
        <DateLine now={now} />
        <View style={st.dateRight}>
          <StreakChip />
          {count > 1 ? <Marker index={index} count={count} onNext={() => goTo((index + 1) % count)} /> : null}
        </View>
      </View>
      <View onLayout={(ev) => { const w = Math.round(ev.nativeEvent.layout.width); if (w > 0 && w !== cw) setCw(w); }}>
        <Carousel pages={pages} spotTag={spot?.tag} spotId={spot?.event.id} now={now} width={cw} height={pageH} scroller={scroller} index={index} onIndex={setIndex} />
      </View>
      {/* the next section starts one normal gap after the page; at rest that is still under the solid tab bar, so nothing of it shows */}
      <View style={{ height: 24 }} />
      {main ? (
        <>
          <Scoreboard ch={main} />
          {others.map((c, i) => <ChallengeRow key={c.id} ch={c} last={i === others.length - 1} />)}
        </>
      ) : null}
      <ShareLight />
      <WeeklyEvents />
      <OnTheMenu />
      <FromRabbi />
      <ShabbatBand />
    </>
  );
}

// The page looks at the clock once a minute, on the minute, and whenever the app comes back to
// the front: an event can start, end, or become "tomorrow" while the page is open.
function useNow(everyMs = 60000) {
  const [now, setNow] = useState(() => Date.now());
  useEffect(() => {
    let timer: ReturnType<typeof setTimeout>;
    const wait = () => { timer = setTimeout(() => { setNow(Date.now()); wait(); }, everyMs - (Date.now() % everyMs) + 60); };
    wait();
    const sub = AppState.addEventListener('change', (s) => { if (s === 'active') setNow(Date.now()); });
    return () => { clearTimeout(timer); sub.remove(); };
  }, [everyMs]);
  return now;
}

// Which events are the pages, in order. Page 1 is the spotlight event, or the soonest one coming.
// Pages 2 and 3 are the next events: Featured first, then by date. Up to 3, each event once. A one-day
// event that is already over is left out; a weekly one that is over for today shows its next date.
export function carouselEvents(events: EventItem[], now: number, spotId?: string): EventItem[] {
  const all: EventItem[] = [];
  for (const e of events) {
    if (!isOver(e, now)) { all.push(e); continue; }
    continue; // (a weekly event that is over for today already arrives on its next date: upcoming() rolls it, like every other screen)
  }
  const byDate = (a: EventItem, b: EventItem) => a.start.localeCompare(b.start) || (startsAt(a) ?? Infinity) - (startsAt(b) ?? Infinity);
  all.sort(byDate);
  const first = all.find((e) => e.id === spotId) ?? all[0];
  if (!first) return [];
  const rest = all.filter((e) => e.id !== first.id).sort((a, b) => Number(!!b.priority) - Number(!!a.priority) || byDate(a, b));
  return [first, ...rest].slice(0, PAGES);
}

// "WED, NOV 25" and the Hebrew date.
function DateLine({ now }: { now: number }) {
  const d = new Date(now);
  const today = d.toLocaleDateString('en-US', { weekday: 'short', month: 'short', day: 'numeric', timeZone: 'America/New_York' });
  const hebrew = hebrewDate(d);
  return (
    <View style={st.dateLine} accessible accessibilityLabel={hebrew ? `${today}, ${hebrew}` : today}>
      <Label tone="sub" size={12}>{today}</Label>
      {hebrew ? <Label tone="faint" size={12}>{hebrew}</Label> : null}
    </View>
  );
}

// ───────────────────────── the carousel ─────────────────────────

function Carousel({ pages, spotTag, spotId, now, width, height, scroller, index, onIndex }: {
  pages: EventItem[]; spotTag?: string; spotId?: string; now: number; width: number; height: number;
  scroller: React.RefObject<ScrollView | null>; index: number; onIndex: (i: number) => void;
}) {
  const count = Math.max(1, pages.length);
  const onScroll = (e: NativeSyntheticEvent<NativeScrollEvent>) => {
    const i = Math.max(0, Math.min(count - 1, Math.round(e.nativeEvent.contentOffset.x / width)));
    if (i !== index) onIndex(i);
  };
  return (
    <View style={st.carousel}>
      <ScrollView key={pages[0]?.id ?? "none"} ref={scroller} horizontal pagingEnabled bounces={false} overScrollMode="never" showsHorizontalScrollIndicator={false} decelerationRate="fast" scrollEventThrottle={16} onScroll={onScroll}
        style={st.pagerScroll} contentContainerStyle={{ width: width * count }} scrollEnabled={count > 1}>
        {pages.length ? pages.map((e, i) => (
          <EventPage key={e.id} e={e} tag={i === 0 && e.id === spotId && spotTag ? spotTag : tagFor(e, now)} now={now} width={width} height={height} />
        )) : <EmptyPage width={width} height={height} />}
      </ScrollView>
    </View>
  );
}

// The page marker: slanted bars (the current one wide and cyan) and "1/3". Tapping it goes to the next page.
function Marker({ index, count, onNext }: { index: number; count: number; onNext: () => void }) {
  return (
    <Pressable onPress={onNext} hitSlop={{ top: 14, bottom: 14, left: 14, right: 4 }} style={({ pressed }) => [st.marker, pressed && st.dim]}
      accessibilityRole="button" accessibilityLabel={`Event ${index + 1} of ${count}. Next event`}>
      <View style={st.bars}>
        {Array.from({ length: count }, (_, i) => <View key={i} style={[st.bar, i === index && st.barOn]} />)}
      </View>
    </Pressable>
  );
}

// One event, one ticket: the flyer (or photo) on top as one big card, a dashed tear line, and under it the stub: the day
// and the big time on the left, the title and who is going on the right, then I'M IN / I'M OUT. The page is exactly `height`
// tall: the stub takes what it needs and the picture takes everything that is left, so the buttons never move.
const KICKER_RE = /^(TONIGHT|TODAY|TOMORROW|HAPPENING NOW|STARTING SOON|THIS [A-Z]+|NEXT [A-Z]+)/;
function EventPage({ e, tag, now, width, height }: { e: EventItem; tag: string; now: number; width: number; height: number }) {
  const { openEvent, goingCount } = useStore();
  const win = useWindowDimensions();
  const small = win.height < 740;
  const picture = eventPicture(e);
  const col = width;
  const ratio = useAspect(picture?.source, pictureFallback(picture?.kind));
  const open = () => openEvent(e.id);
  const isPoster = !!picture && showsWhole(picture.kind, ratio);
  const count = e.showGoing ? goingCount[goingKey(e)] ?? 0 : 0;
  // the stub's words, all from the same occurrence logic as the rest of Home (the tag comes from whenWords / the spotlight)
  const d = parseDay(e.start);
  const dayText = `${['SUN', 'MON', 'TUE', 'WED', 'THU', 'FRI', 'SAT'][d.getDay()]}, ${dateRange(e)}`;
  const kicker = KICKER_RE.exec(tag.toUpperCase())?.[1] ?? '';
  const clock = clockOf(e.time);
  const typed = (e.time || '').trim();
  let bigTime = '', ampm = '';
  if (clock) { const t = clockText(clock); bigTime = t.replace(/\s*[AP]M$/, ''); ampm = t.slice(-2); } else if (typed) bigTime = typed.toUpperCase(); else bigTime = dateRange(e).split(' ').slice(0, 2).join(' ');
  const timeSize = small ? 48 : 64;
  // the tear-off: where the two pieces are in the window when I'M IN is pressed
  const tileRef = useRef<View>(null);
  const stubRef = useRef<View>(null);
  const [rip, setRip] = useState<Ticket | null>(null);
  const startRip = () => {
    if (!tileRef.current || !stubRef.current) return;
    tileRef.current.measureInWindow((tx, ty, tw, th) => stubRef.current?.measureInWindow((sx, sy, sw, sh) => {
      setRip({ event: e, tile: { x: tx, y: ty, w: tw, h: th }, stub: { x: sx, y: sy, w: sw, h: sh }, source: picture ? picture.source : null, whole: isPoster, pad, kicker, dayText, bigTime, ampm, title: e.title, place: (e.place || '').trim(), going: count });
    }));
  };
  const [area, setArea] = useState({ w: 0, h: 0 });
  const guessH = Math.max(160, height - (small ? 150 : 176));
  const aw = area.w || col, ah = area.h || guessH;
  // photo tool only: an address with ?rip=0.4 starts the tear on the first page by itself and freezes it there
  useEffect(() => { if (forcedProgress() !== null && !autoRipped && area.h > 0 && tileRef.current) { autoRipped = true; setTimeout(startRip, 500); } }, [area.h]);
  // One ticket, always the full width of the page. A flyer is shown whole: when it is as wide as the ticket it bleeds to the
  // edges, otherwise it sits on the ticket's own paper (same colour as the stub, so no bands) with an even margin all round.
  const stubW = Math.round(aw), tileW = stubW;
  const PAD = 10;
  const fullH = isPoster ? Math.floor(tileW / ratio) : 0;
  const bleed = isPoster && fullH <= ah;
  const flyerW = isPoster ? (bleed ? tileW : Math.min(tileW - 2 * PAD, Math.floor((ah - 2 * PAD) * ratio))) : 0;
  const pad = isPoster && !bleed ? PAD : 0;
  const tileH = isPoster ? Math.floor(flyerW / ratio) + 2 * pad : Math.max(120, Math.floor(Math.min(ah, aw * 1.5)));
  return (
    <View style={[st.page, { width, height }]}>
      <View style={st.frameArea} onLayout={(ev) => { const { width: w, height: h } = ev.nativeEvent.layout; if (Math.abs(w - area.w) > 0.5 || Math.abs(h - area.h) > 0.5) setArea({ w, h }); }}>
        <Pressable ref={tileRef} collapsable={false} onPress={open} accessibilityRole="button"
          accessibilityLabel={picture ? `${e.title} poster. Opens the event` : `${e.title}, ${dayText}. Opens the event`}
          style={({ pressed }) => [st.tile, { width: tileW, height: tileH }, pressed && st.dim]}>
          {picture ? (
            pad ? <View style={{ width: flyerW, height: tileH - 2 * pad, borderRadius: 8, overflow: 'hidden' }}><FitImage source={picture.source} style={st.fill} resizeMode="contain" /></View>
              : <FitImage source={picture.source} style={st.fill} resizeMode={isPoster ? 'contain' : 'cover'} />
          ) : (
            <View style={st.typeIn}>
              <DateBig date={e.start} size={Math.max(110, Math.min(200, Math.round(tileH * 0.5)))} />
              <View style={st.typeBar} />
            </View>
          )}
          <CountChip n={galleryCount(e)} style={{ top: undefined, bottom: 8, right: 8 }} />
        </Pressable>
      </View>
      <Perforation width={tileW} />
      <View ref={stubRef} collapsable={false} style={[st.stub, { width: stubW }]}>
        <Pressable onPress={open} accessible={false} style={({ pressed }) => [st.stubRow, pressed && st.dim]}>
          <View accessible accessibilityLabel={`${kicker ? kicker.toLowerCase() + ', ' : ''}${dayText}, ${clock ? clockText(clock) : typed}`}>
            <Text style={st.stubKicker} numberOfLines={1}>{[kicker, dayText].filter(Boolean).join(' · ')}</Text>
            <View style={st.timeRow}>
              <Text style={[st.stubTime, { fontSize: timeSize, lineHeight: Math.ceil(timeSize * 0.93) }]} numberOfLines={1}>{bigTime}</Text>
              {ampm ? <Text style={st.stubAmpm}>{ampm}</Text> : null}
            </View>
          </View>
          <View style={st.stubRight}>
            <Text style={st.stubTitle} numberOfLines={2} accessibilityRole="button" accessibilityHint="Opens the event">{e.title}</Text>
            {count > 0 ? <Text style={st.stubGoing}>{count} going</Text> : null}
          </View>
        </Pressable>
        <Action e={e} onRip={startRip} onRipFail={() => setRip(null)} timeText={clock ? clockText(clock) : typed} />
      </View>
      {rip ? <RipOverlay ticket={rip} onClose={() => setRip(null)} /> : null}
    </View>
  );
}

// The tear line between the picture and the stub: dashes in the page colour across a strip of the card colour, with a notch
// bitten out of each end.
function Perforation({ width }: { width: number }) {
  const n = Math.max(4, Math.floor((width - 28) / 16));
  return (
    <View style={[st.perf, { width }]} pointerEvents="none">
      <View style={st.perfDashes}>{Array.from({ length: n }, (_, i) => <View key={i} style={st.perfDash} />)}</View>
      <View style={[st.notch, { left: -9 }]} />
      <View style={[st.notch, { right: -9 }]} />
    </View>
  );
}

// No picture: the date stands where a poster would.
function DateBig({ date, size }: { date: string; size: number }) {
  const d = parseDay(date);
  const weekday = ['SUN', 'MON', 'TUE', 'WED', 'THU', 'FRI', 'SAT'][d.getDay()];
  const month = ['JAN', 'FEB', 'MAR', 'APR', 'MAY', 'JUN', 'JUL', 'AUG', 'SEP', 'OCT', 'NOV', 'DEC'][d.getMonth()];
  return (
    <View accessible={false}>
      <Label tone="blue" size={13}>{weekday}</Label>
      <Text style={[st.dateNum, { fontSize: size, lineHeight: Math.round(size * 0.94), paddingRight: Math.round(size * 0.22) }]} numberOfLines={1} ellipsizeMode="clip">{d.getDate()}</Text>
      <Label size={13}>{month}</Label>
    </View>
  );
}

// The sign-up: I'M IN (or YOU'RE IN) with I'M OUT beside it, wired to the same sign-up the event page uses.
// I'M OUT really cancels (and puts it back if the call fails); after it the page says YOU'RE OUT and offers I'M IN again.
function Action({ e, onRip, onRipFail, timeText }: { e: EventItem; onRip?: () => void; onRipFail?: () => void; timeText?: string }) {
  const { openEvent, invites: answers, respondInvite, signup, setOut } = useStore();
  const invite = useMyInvites(true).find((v) => v.eventId === e.id);
  const r = useRsvp(e);
  if (e.signup === 'app' && r.blocked) return <Slab kind="ghost" label={r.state === 'cancelled' ? 'Cancelled' : r.state === 'past' ? 'Past' : r.state === 'soldout' ? 'Sold out' : 'Full'} disabled onPress={() => openEvent(e.id)} height={52} font={19} style={st.btn} accessibilityLabel={`${e.title}: ${r.state}`} />;
  if (e.signup !== 'app') return <Slab label="Details" onPress={() => openEvent(e.id)} height={52} font={19} style={st.btn} accessibilityLabel={`Details: ${e.title}`} />;
  const join = async () => {
    // I'M IN is also the answer to an invitation to this event that is still waiting; the ticket tears off at once
    onRip?.();
    const ok = await r.imIn();
    if (!ok) { onRipFail?.(); return; }
    if (invite && !(answers || {})[invite.id]) await respondInvite(invite.id, 'yes');
  };
  // back to the two buttons: take the sign-up back (or the "I'm out") without marking anything
  const undo = async () => { if (r.mine) await signup(e.id, false, r.date); setOut(r.key, false); };
  if (r.mine || r.isOut) {
    return (
      <View style={st.btn}>
        <View style={[st.strip, r.mine ? st.stripIn : st.stripOut]} accessible accessibilityLabel={r.mine ? `In: ${e.title}${timeText ? ', ' + timeText : ''}` : `Out: ${e.title}`}>
          <Text style={[st.stripText, { color: r.mine ? C.blue : C.sub }]} numberOfLines={1}>{r.mine ? `IN${timeText ? ' · ' + timeText : ''}` : 'OUT'}</Text>
          <Pressable onPress={undo} hitSlop={4} style={st.stripX} accessibilityRole="button" accessibilityLabel={r.mine ? `Cancel: I'm in for ${e.title}` : `Cancel: I'm out of ${e.title}`}>
            <Icon name="x" size={20} color={C.ink} stroke={2.4} />
          </Pressable>
        </View>
        {r.err ? <Text style={st.err} accessibilityLiveRegion="polite">{r.err}</Text> : null}
      </View>
    );
  }
  return (
    <View style={st.btn}>
      <View style={st.btnRow}>
        <Slab label="I'm in" disabled={r.busy} onPress={join} height={52} font={19} style={st.btnMain} accessibilityLabel={`I'm in: sign up for ${e.title}`} />
        <Slab kind="ghost" label="I'm out" disabled={r.busy} onPress={r.imOut} height={52} font={19} style={st.btnSide} accessibilityLabel={`I'm out: not coming to ${e.title}`} />
      </View>
      {r.err ? <Text style={st.err} accessibilityLiveRegion="polite">{r.err}</Text> : null}
    </View>
  );
}

// Nothing on the calendar: one clean flyer page that points at the Events tab.
function EmptyPage({ width, height }: { width: number; height: number }) {
  const { go } = useStore();
  return (
    <View style={[st.page, st.emptyPage, { width, height }]}>
      <Text style={[heroType('Nothing on the calendar yet', width - SP.gutter * 2), st.title]} accessibilityRole="header">Nothing on the calendar yet</Text>
      <Text style={st.emptyText}>New events are on the way. When the rabbi adds one it hangs here, and every event lives in the Events tab.</Text>
      <Slab kind="ghost" label="See all events" onPress={() => go('Events')} style={st.emptyBtn} />
    </View>
  );
}


// ───────────────────────── the scoreboard ─────────────────────────

const pad2 = (n: number) => String(n).padStart(2, '0');
// Shabbat ends at nightfall, not at sunset. 50 minutes after sunset is at or a little past the
// time the Shabbat band prints all year, so the scoreboard never says "over" early.
const SHABBAT_ENDS_MS = 50 * 60000;

// The main live challenge as a scoreboard band: which day you are on, out of how many, what is
// left of today, and the one thing to press. All of its facts come from useChallengeCard
// (rewards.tsx); SNAP starts the challenge page's own photo check-in.
// TEST ONLY: forces the "out" face of the scoreboard. Must stay false.
const FORCE_OUT = false;
const outCache: Record<string, boolean> = {};
// Has the server put this teen out of the challenge (3 missed days)? Asked once per day while
// the teen is in it (no polling); a failed answer counts as "not out".
function useIsOut(ch: Challenge, mine: boolean) {
  const { fetchWall } = useStore();
  const day = nyDate(new Date());
  const key = `${ch.id}|${day}`;
  const [out, setOut] = useState(() => !!outCache[key]);
  useEffect(() => {
    if (!mine || !ch.photo || key in outCache) return;
    let alive = true;
    fetchWall(ch.id, day).then((r) => {
      if ('error' in r) return;
      outCache[key] = !!r.me?.out;
      if (alive) setOut(outCache[key]);
    });
    return () => { alive = false; };
  }, [ch.id, mine, day]);
  return FORCE_OUT || (mine && out);
}

function Scoreboard({ ch, style }: { ch: Challenge; style?: StyleProp<ViewStyle> }) {
  const card = useChallengeCard(ch);
  const { mine, done, count, wrap } = card;
  const out = useIsOut(ch, mine);
  const daily = ch.every === 'day';
  const short = ch.title.replace(/^\s*\d+[\s-]*(?:day|week)s?\s+/i, '').trim() || ch.title; // "30 Day Tefillin Challenge" -> "Tefillin Challenge"
  const complete = count >= ch.goal;
  const state = wrap ? wrap.win.state : 'open';
  // today's bar is outlined while today can still be done (or has not opened yet)
  const pending = mine && !done && !complete && (state === 'open' || state === 'before');
  const number = !mine ? ch.goal : Math.min(ch.goal, pending ? count + 1 : count);
  // put out of the challenge (3 missed days, only when the server says so): no card at all
  if (out) return null;
  return (
    <Band group onPress={card.open} style={[st.status, style]}>
      <View style={st.scoreTop}>
        <View style={st.scoreLeft} accessible accessibilityRole="button" accessibilityLabel={`${ch.title}. ${card.line}`}>
          <Label numberOfLines={1} style={st.scoreLabel}>{short}</Label>
          <View style={st.scoreBig}>
            <Text style={st.scoreNum}>{number}</Text>
            <Text style={st.scoreOf}>{mine ? `/${ch.goal}` : daily ? 'days' : 'weeks'}</Text>
          </View>
        </View>
        <View style={st.scoreRight}>
          <ScoreSide ch={ch} card={card} complete={complete} />
        </View>
      </View>
    </Band>
  );
}

// The right half of the scoreboard: what today asks of you.
function ScoreSide({ ch, card, complete }: { ch: Challenge; card: ReturnType<typeof useChallengeCard>; complete: boolean }) {
  const { mine, done, wrap, fire } = card;
  const daily = ch.every === 'day';
  const friday = !!wrap?.win.friday;
  if (!mine) {
    // "Luxury EZRI backpack (valued at $300)": the prize on one line, what is in brackets under it
    const [, prize = card.prize, detail = ''] = /^(.+?)\s*(\([^()]*\))\s*$/.exec(card.prize) ?? [];
    return (
      <>
        {prize ? (
          <>
            {wrap?.lastHour ? <Label tone="orange" style={st.joinLeft}>{Math.max(1, Math.ceil(wrap.left / 60000))} min left today</Label> : null}
            <Label tone={wrap?.lastHour ? 'sub' : 'orange'}>Win</Label>
            <Text style={st.prize} numberOfLines={1}>{prize}</Text>
          </>
        ) : null}
        <Slab size="chip" label="Join" onPress={card.open} style={st.scoreBtn} accessibilityLabel={`Join: ${ch.title}`} />
      </>
    );
  }
  if (done || complete) {
    return (
      <>
        <View style={st.doneRow}>
          <Icon name="tick" size={24} color={C.blue} stroke={3.6} />
          <Text style={st.doneText}>Done</Text>
        </View>
        <Slab size="chip" kind="ghost" label={ch.photo ? 'Wall' : 'Open'} onPress={card.open} style={st.scoreBtn} accessibilityLabel={`${ch.photo ? "Today's wall" : 'Open'}: ${ch.title}`} />
      </>
    );
  }
  const state = wrap ? wrap.win.state : 'open';
  if (state === 'open') {
    return (
      <>
        {wrap ? <WrapClock until={wrap.win.set} /> : fire > 0 ? <Text style={st.clock}>{fire}</Text> : null}
        <Slab size="chip" kind="orange" label={ch.photo ? 'Snap' : 'Check in'} onPress={card.snap} style={st.scoreBtn} accessibilityLabel={ch.photo ? "Snap today's selfie" : 'Check in for today'} />
      </>
    );
  }
  // the window is closed: before sunrise, after sunset, or Shabbat
  return (
    <>
      {state === 'before' ? <Label tone="ink">Opens at {nyTime(wrap!.win.rise)}</Label>
        : state === 'shabbat' ? (
          // Saturday night: once Shabbat has ended the band stops saying it is Shabbat
          wrap!.now > wrap!.win.set + SHABBAT_ENDS_MS ? (
            <>
              <Label tone="ink">Shabbat is over</Label>
              <Label style={st.sideLabel}>Back tomorrow</Label>
            </>
          ) : <Label tone="ink">Shabbat · no wrap today</Label>
        )
          : (
            <>
              <Label tone="ink">{friday ? 'Candle lighting passed' : 'Sunset passed'}</Label>
              <Label style={st.sideLabel}>{friday ? 'Back Sunday' : 'Back tomorrow'}</Label>
            </>
          )}
      <Slab size="chip" kind="ghost" label="Wall" onPress={card.open} style={st.scoreBtn} accessibilityLabel={`Today's wall: ${ch.title}`} />
    </>
  );
}

// Hours, minutes and seconds until the window closes. The ticking stays in here: once a second
// this one line redraws and nothing else on the page does.
function WrapClock({ until }: { until: number }) {
  const [now, setNow] = useState(() => Date.now());
  useEffect(() => {
    return everyWhileActive(() => setNow(Date.now()), 1000);
  }, []);
  const s = Math.max(0, Math.floor((until - now) / 1000));
  const h = Math.floor(s / 3600), m = Math.floor((s % 3600) / 60);
  return <Text style={st.clock} accessibilityLabel={`${h} hours ${m} minutes left`}>{h}:{pad2(m)}:{pad2(s % 60)}</Text>;
}

// Any other live challenge: one row under the scoreboard.
function ChallengeRow({ ch, last }: { ch: Challenge; last?: boolean }) {
  const card = useChallengeCard(ch);
  return (
    <Row title={ch.title} meta={card.line} onPress={card.open} last={last} accessibilityLabel={`${ch.title}. ${card.line}`}
      right={<Slab size="chip" kind={!card.mine ? 'cyan' : card.done ? 'outline' : 'orange'} icon={card.done ? 'tick' : undefined} label={card.action} />} />
  );
}

// ───────────────────────── the rest of the page ─────────────────────────
// Every section down here has the same two levels: one condensed heading, then rows with a
// condensed title and one readable line of system text, a hairline between rows, and plenty of air.

const GAP = 32; // between sections

// A section's one heading, with an optional link at its right.
function Head({ title, action, onAction }: { title: string; action?: string; onAction?: () => void }) {
  return (
    <View style={st.head}>
      <Text style={st.headText} numberOfLines={1} accessibilityRole="header">{title}</Text>
      {action ? <Label tone="blue" size={13} onPress={onAction}>{action}</Label> : null}
    </View>
  );
}

// One row: an optional lead (a date, a picture), a title, one line under it, an optional chip.
function Line({ lead, title, line, lines = 1, thumb, right, onPress, last, label }: {
  lines?: number; lead?: React.ReactNode; title: string; line?: string; thumb?: string; right?: React.ReactNode; onPress: () => void; last?: boolean; label: string;
}) {
  return (
    <Pressable onPress={onPress} accessibilityRole="button" accessibilityLabel={label} style={({ pressed }) => [st.row, !last && st.rowRule, last && st.rowLast, pressed && st.dim]}>
      {lead}
      <View style={st.lineText}>
        <Text style={st.lineTitle} numberOfLines={2}>{title}</Text>
        {line ? <Text style={st.lineSub} numberOfLines={lines}>{line}</Text> : null}
      </View>
      {thumb ? <Image source={{ uri: thumb }} style={st.thumb} accessibilityIgnoresInvertColors /> : null}
      {right}
    </Pressable>
  );
}


// CTeen's national Chanukah contest lives on their portal: a card that opens it in the in-app browser.
const ShareLight = React.memo(function ShareLight() {
  if (nyDate(new Date()) > SHARE_LIGHT_UNTIL) return null;
  const go = async () => {
    tap();
    try { const WB = await import('expo-web-browser'); await WB.openBrowserAsync(SHARE_LIGHT_URL, { toolbarColor: '#0B1220', controlsColor: '#1FC3F0' }); }
    catch { Linking.openURL(SHARE_LIGHT_URL).catch(() => {}); }
  };
  return (
    <Band group onPress={go} style={[st.status, st.shareLight]}>
      <View accessible accessibilityRole="button" accessibilityLabel="Share the Light contest. Light your menorah, give menorahs, and win prizes this Chanukah.">
        <Label numberOfLines={1} style={st.scoreLabel}>Chanukah contest</Label>
        <Text style={st.shareTitle}>Share the Light</Text>
        <Text style={st.shareSub}>Light your menorah, give menorahs, and win prizes this Chanukah.</Text>
        <View style={st.shareBtn}><Text style={st.shareBtnText}>Join the contest</Text></View>
      </View>
    </Band>
  );
});

// The food post, while it is fresh (4 days).
const OnTheMenu = React.memo(function OnTheMenu() {
  const { content } = useStore();
  const food = [...content.posts].filter((p) => p.kind === 'Food' && Date.now() - new Date(p.at).getTime() < 4 * 864e5).sort((a, b) => b.at.localeCompare(a.at))[0];
  if (!food) return null;
  return (
    <View style={st.section}>
      <Head title="On the menu" />
      <Line title={food.title} line={food.body && food.body.length <= 42 ? food.body : undefined} thumb={food.photos?.[0]} last onPress={() => router.push(`/post/${food.id}`)} label={`On the menu: ${food.title}`} />
    </View>
  );
});

// Every event that repeats weekly, one row each: the weekday, the title, when and where, and the RSVP chips
// (each week has its own sign-up; a new week starts out not signed up).
const WeeklyEvents = React.memo(function WeeklyEvents() {
  const { content, fits } = useStore();
  const now = useNow();
  const list = upcoming(content.events).filter((e) => e.repeat === 'weekly' && fits(e)).slice(0, 3);
  if (!list.length) return null;
  return (
    <View style={st.section}>
      <Head title="Weekly events" />
      {list.map((e, i) => <WeeklyRow key={e.id} e={e} now={now} last={i === list.length - 1} />)}
    </View>
  );
});

function WeeklyRow({ e, now, last }: { e: EventItem; now: number; last: boolean }) {
  const { openEvent } = useStore();
  const r = useRsvp(e);
  const { day, time } = dayAndTime(e, now);
  const every = day.split(' ').map((w) => w.charAt(0) + w.slice(1).toLowerCase()).join(' '); // "Every Sunday"
  const line = [every, time, e.place].filter(Boolean).join(' · ');
  const chips = e.signup !== 'app' ? undefined : (
    <View style={st.chips}>
      {r.mine ? <Slab size="chip" kind="outline" icon="tick" label="In" /> : r.isOut ? <Slab size="chip" kind="ghost" label="Out" /> : <Slab size="chip" label="I'm in" disabled={r.busy} onPress={r.imIn} accessibilityLabel={`I'm in: sign up for ${e.title}`} />}
      {r.isOut ? <Slab size="chip" label="I'm in" disabled={r.busy} onPress={r.imIn} accessibilityLabel={`I'm in after all: ${e.title}`} /> : <Slab size="chip" kind="ghost" label="I'm out" disabled={r.busy} onPress={r.imOut} accessibilityLabel={`I'm out: not coming to ${e.title}`} />}
    </View>
  );
  return (
    <>
      <Line title={e.title} line={line} lines={2} last={last && !r.err} onPress={() => openEvent(e.id)} label={`${e.title}, ${line}`} lead={<DayBlock date={e.start} now={now} />} right={chips} />
      {r.err ? <Text style={[st.err, { textAlign: 'left', marginBottom: 8 }]}>{r.err}</Text> : null}
    </>
  );
}

// The three newest posts (pinned first): a title and one line each.
const FromRabbi = React.memo(function FromRabbi() {
  const { content, go } = useStore();
  const posts = sortPosts(content.posts).filter((p) => p.kind !== 'Food').slice(0, 3);
  if (!posts.length) return null;
  return (
    <View style={st.section}>
      <Head title="From Rabbi Zevy" action="See all" onAction={() => go('Feed')} />
      {posts.map((p, i) => (
        <Line key={p.id} title={p.title} line={p.body && p.body.length <= 42 ? p.body : undefined} thumb={p.photos?.[0]} last={i === posts.length - 1} onPress={() => router.push(`/post/${p.id}`)} label={p.title} />
      ))}
    </View>
  );
});

// This Shabbat, as a slim strip: candle lighting, Shabbat ends, and the Teen Minyan, side by side.
const ShabbatBand = React.memo(function ShabbatBand() {
  const sh = useShabbat();
  const { content } = useStore();
  if (sh === 'error') return null;
  const teen = (content.minyan?.shabbat ?? MINYAN_FALLBACK.shabbat).find((r) => /teen/i.test(r.label));
  return (
    <Band style={[st.status, st.shabbat]}>
      <Text style={st.shabHead} numberOfLines={1}>Shabbat{sh?.parsha ? ` · ${sh.parsha}` : ''}</Text>
      {sh ? (
        <View style={st.shabTimes}>
          <View style={st.shabCol}><Text style={st.shabTime} numberOfLines={1}>{sh.candles ?? '—'}</Text><Text style={st.shabLabel}>Candles</Text></View>
          <Hairline strong vertical />
          <View style={[st.shabCol, st.shabColNext]}><Text style={st.shabTime} numberOfLines={1}>{sh.havdalah ?? '—'}</Text><Text style={st.shabLabel}>Ends</Text></View>
          {teen ? (
            <>
              <Hairline strong vertical />
              <View style={[st.shabCol, st.shabColNext]}><Text style={[st.shabTime, { color: C.blue }]} numberOfLines={1}>{teen.time ? minyanTime(teen.time, sh).time : ''}</Text><Text style={st.shabLabel} numberOfLines={1}>Teen Minyan</Text></View>
            </>
          ) : null}
        </View>
      ) : <Text style={[T.small, { marginTop: 8 }]}>Loading this week's times…</Text>}
    </Band>
  );
});

const st = StyleSheet.create({
  section: { marginTop: GAP },
  head: { flexDirection: 'row', alignItems: 'baseline', justifyContent: 'space-between', gap: 12, marginBottom: 12 },
  headText: { ...T.h2, flexShrink: 1 },
  row: { flexDirection: 'row', alignItems: 'center', gap: 12, paddingVertical: 12, minHeight: 68 },
  rowRule: { borderBottomWidth: 1, borderBottomColor: C.line },
  rowLast: {},
  lineText: { flex: 1, minWidth: 0 },
  lineTitle: { ...T.h3 },
  lineSub: { fontSize: 15, lineHeight: 21, color: C.sub, marginTop: 4 },
  thumb: { width: 56, height: 56, borderRadius: R.print, backgroundColor: C.card },
  status: { paddingTop: 16, paddingBottom: 16 },
  shabbat: { marginTop: GAP },
  shareLight: { marginTop: GAP },
  shareTitle: { ...display(30, C.ink), marginTop: 6 },
  shareSub: { fontSize: 15, lineHeight: 21, color: C.sub, marginTop: 6 },
  shareBtn: { alignSelf: 'flex-start', marginTop: 14, backgroundColor: C.orange, borderRadius: 12, paddingVertical: 12, paddingHorizontal: 20, minHeight: 44, justifyContent: 'center' },
  shareBtnText: { fontFamily: F.bold, fontSize: 16, color: C.onOrange },
  shabHead: { fontSize: 14, lineHeight: 20, fontWeight: '600', color: C.sub },
  shabTimes: { flexDirection: 'row', alignItems: 'stretch', marginTop: 12 },
  shabCol: { flex: 1 },
  shabColNext: { paddingLeft: 12 },
  shabColRight: { paddingLeft: SP.gutter },
  shabTime: { ...numeral(22, C.ink) },
  shabLabel: { fontSize: 13, lineHeight: 17, color: C.sub, marginTop: 4 },
  shabTeen: { flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between', gap: 12, marginTop: 16, paddingTop: 12, borderTopWidth: 1, borderTopColor: C.line },
  shabTeenLabel: { flex: 1, fontSize: 15, lineHeight: 20, fontWeight: '600', color: C.ink },
  shabTeenTime: { ...display(24, C.blue) },
  invites: { marginTop: 0, marginBottom: 12 },
  dateRow: { height: DATE_ROW, flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between' },
  dateRight: { flexDirection: 'row', alignItems: 'center', gap: 12, zIndex: 5 },
  dateLine: { flexDirection: 'row', alignItems: 'center', gap: 8 },
  carousel: { overflow: 'hidden' },
  pagerScroll: { overflow: 'hidden' },
  marker: { flexDirection: 'row', alignItems: 'center', gap: 8 },
  bars: { flexDirection: 'row', alignItems: 'center', gap: 4 },
  bar: { width: 10, height: 6, borderRadius: 1.5, backgroundColor: C.tick, transform: [{ skewX: '-16deg' }] },
  barOn: { width: 18, backgroundColor: C.sub },
  markNum: { fontFamily: F.bold, fontSize: 11, lineHeight: 14, letterSpacing: 1.8, color: C.faint, textAlign: 'right', marginRight: -1.8 },
  // a flyer
  page: { paddingTop: 4, overflow: 'hidden' },
  tile: { borderTopLeftRadius: 14, borderTopRightRadius: 14, overflow: 'hidden', backgroundColor: C.card, alignItems: 'center', justifyContent: 'center' },
  perf: { height: 18, backgroundColor: C.card, alignSelf: 'center', justifyContent: 'center' },
  perfDashes: { flexDirection: 'row', justifyContent: 'center', gap: 6 },
  perfDash: { width: 10, height: 2, borderRadius: 1, backgroundColor: C.bg },
  notch: { position: 'absolute', top: 0, width: 18, height: 18, borderRadius: 9, backgroundColor: C.bg },
  stub: { alignSelf: 'center', backgroundColor: C.card, borderBottomLeftRadius: 14, borderBottomRightRadius: 14, paddingHorizontal: 14, paddingBottom: 14 },
  stubRow: { flexDirection: 'row', alignItems: 'flex-start', justifyContent: 'space-between', gap: 12 },
  stubKicker: { fontFamily: F.bold, fontSize: 13, lineHeight: 16, letterSpacing: 1.4, color: C.orangeText, textTransform: 'uppercase' },
  timeRow: { flexDirection: 'row', alignItems: 'flex-end', gap: 4 },
  stubTime: { fontFamily: F.num, color: C.ink, paddingRight: 6 },
  stubAmpm: { fontFamily: F.display, fontSize: 24, lineHeight: 28, color: C.orangeText, paddingRight: 4, paddingBottom: 2 },
  stubRight: { flex: 1, minWidth: 0, alignItems: 'flex-end', paddingTop: 20 },
  stubTitle: { fontFamily: F.display, fontSize: 20, lineHeight: 22, color: C.ink, textTransform: 'uppercase', textAlign: 'right', paddingRight: 3 },
  stubGoing: { fontSize: 15, lineHeight: 20, fontWeight: '500', color: C.sub, marginTop: 4 },
  frameArea: { flex: 1, minHeight: 0, alignItems: 'center', justifyContent: 'flex-end' },
  title: { marginTop: 12 },
  line: { fontSize: 15, lineHeight: 20, fontWeight: '500', color: C.sub, marginTop: 6 },
  small: { marginTop: 8 },
  btn: { marginTop: 12, marginBottom: 0 },
  strip: { height: 52, borderRadius: 12, flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between', paddingLeft: 16, paddingRight: 4, borderWidth: 1.5 },
  stripIn: { borderColor: C.blue, backgroundColor: 'rgba(31,195,240,0.08)' },
  stripOut: { borderColor: C.lineStrong, backgroundColor: 'transparent' },
  stripText: { fontFamily: F.display, fontSize: 24, lineHeight: 28, textTransform: 'uppercase', paddingRight: 3, flexShrink: 1 },
  stripX: { width: 44, height: 44, borderRadius: 22, alignItems: 'center', justifyContent: 'center' },
  btnRow: { flexDirection: 'row', alignItems: 'center', gap: 12 },
  btnMain: { flex: 62 },
  btnSide: { flex: 38 },
  chips: { gap: 8, alignItems: 'stretch' },
  panel: { marginTop: 0, marginBottom: 0, borderRadius: R.photo, overflow: 'hidden', backgroundColor: C.raised, alignItems: 'center', justifyContent: 'center' },
  panelType: { backgroundColor: C.raised },
  panelEdge: { position: 'absolute', left: 0, right: 0, top: 0, bottom: 0, borderRadius: R.photo, borderWidth: 1, borderColor: C.printEdge },
  fill: { position: 'absolute', left: 0, top: 0, width: '100%', height: '100%' },
  panelBare: { backgroundColor: 'transparent' },
  panelTile: { backgroundColor: C.card, borderRadius: 12 },
  posterPad: { padding: 12 },
  typeIn: { alignSelf: 'stretch', flex: 1, padding: 16, justifyContent: 'space-between' },
  typeBar: { width: 28, height: 5, borderRadius: 1.5, backgroundColor: C.blue, transform: [{ skewX: '-16deg' }] },
  dateNum: { ...numeral(132), marginTop: 4, marginLeft: -3, paddingRight: 16 },
  err: { fontSize: 13, lineHeight: 17, fontWeight: '700', color: C.red, textAlign: 'center' },
  emptyPage: { justifyContent: 'center', paddingBottom: 32 },
  emptyText: { ...T.body, color: C.sub, marginTop: 12 },
  emptyBtn: { marginTop: 24, alignSelf: 'flex-start' },
  more: { height: HINT_ROW, flexDirection: 'row', alignItems: 'center', justifyContent: 'flex-start', paddingLeft: 1 },
  moreIcon: { transform: [{ rotate: '90deg' }] },
  dim: { opacity: 0.5 },
  // the scoreboard
  scoreTop: { flexDirection: 'row', alignItems: 'flex-end', justifyContent: 'space-between', gap: 12 },
  scoreLeft: { flexShrink: 1, minWidth: 0 },
  scoreLabel: { lineHeight: 19, letterSpacing: 0 },
  // The number's own line is taller here than on the mockup (so its top is never clipped on the
  // phone); the two margins take that back, so the label above and the bars below sit where they do there.
  scoreBig: { flexDirection: 'row', alignItems: 'baseline', marginTop: 1.7, marginBottom: -2 },
  scoreNum: { fontFamily: F.num, fontSize: 54, lineHeight: 51, color: C.blue, paddingRight: 8 },
  scoreOf: { fontFamily: F.boldItalic, fontSize: 24, lineHeight: 26, color: C.faint, textTransform: 'uppercase', marginLeft: -2, paddingRight: 4 },
  scoreRight: { alignItems: 'flex-end', flexShrink: 0 },
  clock: { fontFamily: F.display, fontSize: 26, lineHeight: 28, letterSpacing: 0.3, color: C.orangeText, fontVariant: ['tabular-nums'], textAlign: 'right', paddingRight: 4, marginRight: -4, flexShrink: 0 },
  sideLabel: { marginTop: 4, lineHeight: 12, letterSpacing: 1.92, textAlign: 'right' },
  scoreBtn: { marginTop: 8, alignSelf: 'flex-end' },
  doneRow: { flexDirection: 'row', alignItems: 'center', gap: 4 },
  doneText: { fontSize: 22, lineHeight: 28, fontWeight: '700', color: C.blue },
  joinLeft: { marginBottom: 4, textAlign: 'right' },
  prize: { fontSize: 15, lineHeight: 19, fontWeight: '600', color: C.ink, textAlign: 'right', marginTop: 4 },
  prizeDetail: { fontSize: 13, lineHeight: 17, color: C.sub, textAlign: 'right' },
  ticks: { marginTop: 11 },
  // the rest
});
