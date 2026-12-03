import React, { useCallback, useEffect, useRef, useState } from 'react';
import { everyWhileActive } from './ticker';
import { Animated, AppState, Easing, Image, Platform, Pressable, RefreshControl, StyleSheet, Text, View, useWindowDimensions } from 'react-native';
import { useSafeAreaInsets } from 'react-native-safe-area-context';
import { headerMetrics, homeIndicatorInset, tabBarTotal } from './insets';
import { router, useFocusEffect } from 'expo-router';
import * as Updates from 'expo-updates';
import { NativeTabs } from 'expo-router/unstable-native-tabs';
import Svg, { Defs, LinearGradient, Rect, Stop } from 'react-native-svg';
import { C, F, PREFS, R, SP, T, numeral } from './theme';
import { Icon, challengeIcon } from './icons';
import { wrapWindow } from './zmanim';
import { WrapBanner, useWrapStatus } from './wrap';
import { ShabbatButton, ShabbatTab, useShabbatDay } from './shabbatTab';
import { Avatar, Backdrop, capsWidth, hebrewDate, Band, ScrollCtx, Hairline, Label, LiveDot, Print, Stat, eventPicture } from './look';
import { CHAPTER, challengeFits, doneThisPeriod, streak, upcoming, useShabbat, useStore, type Alert } from './store';
import { shortWhen, tagFor, useHeadline } from './headline';
import { spotlight } from './when';

const NATIVE_DRIVER = Platform.OS !== 'web';

// Over-the-air updates: every push to main publishes one. The app checks when it opens or comes
// back to the front, downloads quietly, and switches to it the next time it is opened.
export function useOtaUpdates() {
  useEffect(() => {
    if (__DEV__ || !Updates.isEnabled) return;
    let ready = false;
    let busy = false;
    const openedAt = Date.now();
    const check = async () => {
      if (ready) { Updates.reloadAsync().catch(() => {}); return; }
      if (busy) return;
      busy = true;
      try {
        const r = await Updates.checkForUpdateAsync();
        if (r.isAvailable) ready = (await Updates.fetchUpdateAsync()).isNew;
        // Fresh install or long gap: if the newer code arrives in the first few seconds (while the
        // opening animation plays), switch to it right away instead of waiting for the next open.
        // Otherwise a newly installed TestFlight build shows its older built-in code first.
        if (ready && Date.now() - openedAt < 8000) { Updates.reloadAsync().catch(() => {}); return; }
      } catch { /* offline: try again next time */ }
      busy = false;
    };
    check();
    const sub = AppState.addEventListener('change', (s) => { if (s === 'active') check(); });
    return () => sub.remove();
  }, []);
}


// The frame, measured from the mockup: the bar starts 4 pt under the status bar, is 54 tall,
// 16 pt from the screen edges, and the page starts 16 pt under it with an 18 pt gutter.
const PILL = 'rgba(255,255,255,0.09)';
const PILL_EDGE = 'rgba(255,255,255,0.14)';
const BAR_TOP = 4;
const BAR_H = 54;

// One tab's page: the Flyer backdrop (it does not scroll), the page itself, and the glass header
// bar pinned on top. Pull down to refresh. The first time a tab opens, the page eases in.
// `scoreboard`: this page shows the challenge scoreboard (Home). That band already carries the
// last hour (the live "left to wrap" clock and SNAP for a teen in the challenge, "MIN LEFT TODAY"
// beside JOIN for one who is not), so the solid orange last-hour banner is not drawn a second
// time above it. Every other tab still gets it.
export function Screen({ children, scoreboard, noShabbat }: { children: React.ReactNode; scoreboard?: boolean; noShabbat?: boolean }) {
  const insets = useSafeAreaInsets();
  const { refresh, liveAlert } = useStore();
  const wrap = useWrapStatus();
  const wrapBanner = !!wrap?.lastHour && !scoreboard;
  const [refreshing, setRefreshing] = useState(false);
  const enter = useRef(new Animated.Value(PREFS.reduceMotion ? 1 : 0)).current;
  const scrollY = useRef(new Animated.Value(0)).current;
  const scrollAt = useRef(0); // the same position as a plain number, for sections that measure themselves
  const scrollCtx = useRef({ y: scrollY, at: scrollAt }).current;
  // Ease in once when the page first opens; coming back to a tab is instant (no flicker).
  useEffect(() => {
    if (PREFS.reduceMotion) return;
    Animated.timing(enter, { toValue: 1, duration: 300, easing: Easing.bezier(0.22, 1, 0.36, 1), useNativeDriver: NATIVE_DRIVER }).start();
  }, []);
  useFocusEffect(useCallback(() => { refresh(); }, [refresh]));
  const onRefresh = async () => {
    setRefreshing(true);
    // the spinner is only for a refresh that is really running: it gives up after 8 seconds either way
    await Promise.race([refresh(true).catch(() => {}), new Promise((r) => setTimeout(r, 8000))]);
    setRefreshing(false);
  };
  const hm = headerMetrics(insets);
  const barBottom = hm.bottom;
  return (
    <View style={st.root}>
      <Backdrop />
      <Animated.ScrollView automaticallyAdjustKeyboardInsets keyboardDismissMode="interactive"
        style={st.fill}
        contentInsetAdjustmentBehavior="never"
        contentContainerStyle={{ paddingTop: barBottom + 14, paddingBottom: tabBarTotal(homeIndicatorInset(insets)) + 16 }}
        scrollIndicatorInsets={{ top: barBottom }}
        showsVerticalScrollIndicator={false}
        scrollEventThrottle={16}
        onScroll={Animated.event([{ nativeEvent: { contentOffset: { y: scrollY } } }], { useNativeDriver: NATIVE_DRIVER, listener: (e: { nativeEvent: { contentOffset: { y: number } } }) => { scrollAt.current = e.nativeEvent.contentOffset.y; } })}
        refreshControl={<RefreshControl refreshing={refreshing} onRefresh={onRefresh} tintColor={C.blue} colors={[C.blue]} progressViewOffset={barBottom + 14} />}>
        <View style={st.col}>
          {/* at most one banner at a time, the most urgent one */}
          {wrapBanner ? <WrapBanner /> : liveAlert ? <TopAlert alert={liveAlert} /> : noShabbat ? null : <ShabbatBanner />}
          <Animated.View style={{ opacity: enter, transform: [{ translateY: enter.interpolate({ inputRange: [0, 1], outputRange: [14, 0] }) }] }}>
            <ScrollCtx.Provider value={scrollCtx}>{children}</ScrollCtx.Provider>
          </Animated.View>
        </View>
      </Animated.ScrollView>
      {/* pinned: once the page has scrolled, a soft fade to the page color under the status bar
          (at rest it is clear, so the glow of the backdrop shows whole), then the glass bar */}
      <View style={st.pinned} pointerEvents="box-none">
        <Header top={hm.topPad} />
      </View>
      <ShabbatTab />
    </View>
  );
}

// Under the status bar and the header: fully the page color behind the header capsule (so nothing bright
// shows through the glass), then a 28 pt fade out below it. Clear at rest, so the backdrop glow shows.
function TopFade({ solid, height, scrollY }: { solid: number; height: number; scrollY: Animated.Value }) {
  const id = 'tf' + React.useId().replace(/[^a-zA-Z0-9]/g, '');
  return (
    <Animated.View pointerEvents="none" style={[st.topFade, { height, opacity: scrollY.interpolate({ inputRange: [0, 28], outputRange: [0, 1], extrapolate: 'clamp' }) }]}>
      <Svg width="100%" height="100%">
        <Defs>
          <LinearGradient id={id} x1="0" y1="0" x2="0" y2="1">
            <Stop offset="0" stopColor={C.bg} stopOpacity={1} />
            <Stop offset={solid / height} stopColor={C.bg} stopOpacity={1} />
            <Stop offset="1" stopColor={C.bg} stopOpacity={0} />
          </LinearGradient>
        </Defs>
        <Rect x="0" y="0" width="100%" height="100%" fill={`url(#${id})`} />
      </Svg>
    </Animated.View>
  );
}

// Web only: a very light fade behind the imitation tab bar (the phone's glass bar needs none).
function BottomFade({ solid, height }: { solid: number; height: number }) {
  const id = 'bf' + React.useId().replace(/[^a-zA-Z0-9]/g, '');
  return (
    <View pointerEvents="none" style={[st.bottomFade, { height }]}>
      <Svg width="100%" height="100%">
        <Defs>
          <LinearGradient id={id} x1="0" y1="1" x2="0" y2="0">
            <Stop offset="0" stopColor={C.bg} stopOpacity={0.45} />
            <Stop offset="1" stopColor={C.bg} stopOpacity={0} />
          </LinearGradient>
        </Defs>
        <Rect x="0" y="0" width="100%" height="100%" fill={`url(#${id})`} />
      </Svg>
    </View>
  );
}

// The top bar: one solid full-width bar (no glass, no blur) that also covers the status bar area. Under the status bar,
// one 44 pt row: the mark and the next event (the one on Home's current page, or the next coming up on the other tabs: when
// it is, over its name; tap it to open the event), then the streak, the inbox bell, the Friday candle and your profile.
function Header({ top }: { top: number }) {
  const { content, fits, openEvent } = useStore();
  const win = useWindowDimensions();
  const [now, setNow] = useState(() => Date.now());
  useEffect(() => everyWhileActive(() => setNow(Date.now()), 60000), []);
  const live = useHeadline();
  const next = React.useMemo(() => {
    const list = upcoming(content.events).filter(fits);
    const spot = spotlight(list, now);
    const e = spot?.event ?? list[0];
    if (!e) return null;
    return { id: e.id, title: e.title, line: shortWhen(spot?.tag ?? tagFor(e, now)) };
  }, [content.events, fits, now]);
  const shown = live ?? next;
  const d = new Date(now);
  const dayLine = [d.toLocaleDateString('en-US', { weekday: 'short', month: 'short', day: 'numeric', timeZone: 'America/New_York' }), hebrewDate(d)].filter(Boolean).join(' · ');
  const line1 = shown ? shown.line : 'TODAY';
  const line2 = shown ? shown.title : dayLine;
  // the title takes the biggest size (20 down to 15) at which the whole name fits the room the bar leaves it
  const [tw, setTw] = useState(0);
  const size = tw ? ([20, 19, 18, 17, 16, 15].find((n) => capsWidth(line2, n, 0.2) + Math.ceil(n * 0.12) + 2 <= tw) ?? 15) : 18;
  const body = (
    <>
      <Image source={require('../assets/mark.png')} style={st.hLogo} resizeMode="contain" />
      <View style={st.hText} onLayout={(ev) => { const w = Math.floor(ev.nativeEvent.layout.width); if (w !== tw) setTw(w); }}>
        <Text style={st.hKicker} numberOfLines={1}>{line1}</Text>
        <Text style={[st.hTitle, { fontSize: size, lineHeight: size + 3 }]} numberOfLines={1}>{line2}</Text>
      </View>
    </>
  );
  return (
    <View style={[st.solidBar, { paddingTop: top }]}>
      <View style={st.hRow}>
        {shown ? (
          <Pressable onPress={() => openEvent(shown.id)} style={({ pressed }) => [st.brand, pressed && { opacity: 0.6 }]} accessibilityRole="button" accessibilityLabel={`Next: ${shown.title} ${shown.line.toLowerCase()}`}>{body}</Pressable>
        ) : (
          <View style={st.brand} accessible accessibilityLabel={`${line1}. ${line2}`}>{body}</View>
        )}
        <HeaderButtons />
      </View>
    </View>
  );
}

// The streak chip (opens the main challenge, with a one-time tip). It lives in Home's date row, not in the top bar.
export function StreakChip() {
  const { content, checks, joined, tipSeen, hideTip, gender } = useStore();
  const live = content.challenges.filter((c) => c.active && challengeFits(c, gender));
  const main = live.find((c) => c.id === 'tefillin') ?? live[0];
  const mine = !!main && joined.includes(main.id);
  // pulses only while you can actually do it (tefillin: sunrise to sunset, not Shabbat)
  const due = !!main && (!mine || !doneThisPeriod(main, checks)) && (main.id !== 'tefillin' || wrapWindow().state === 'open');
  const pulse = useRef(new Animated.Value(0)).current;
  useEffect(() => {
    if (!due || PREFS.reduceMotion) { pulse.stopAnimation(); pulse.setValue(0); return; }
    const loop = Animated.loop(Animated.sequence([
      Animated.timing(pulse, { toValue: 1, duration: 1100, easing: Easing.out(Easing.quad), useNativeDriver: NATIVE_DRIVER }),
      Animated.delay(500),
    ]));
    pulse.setValue(0);
    loop.start();
    return () => loop.stop();
  }, [due]);
  useEffect(() => {
    if (!main || tipSeen) return;
    const timer = setTimeout(hideTip, 9000);
    return () => clearTimeout(timer);
  }, [main?.id, tipSeen]);
  if (!main) return null;
  const openIt = () => { hideTip(); router.push(`/challenge/${main.id}`); };
  return (
    <View style={st.streakWrap}>
      <Pressable onPress={openIt} style={({ pressed }) => pressed && { opacity: 0.6 }} hitSlop={{ top: 8, bottom: 8, left: 8, right: 8 }} accessibilityRole="button" accessibilityLabel={mine ? `${main.title}, ${streak(main, checks)} in a row` : `Join ${main.title}`}>
        {due && !PREFS.reduceMotion ? (
          <Animated.View pointerEvents="none" style={[st.ring, {
            opacity: pulse.interpolate({ inputRange: [0, 0.2, 1], outputRange: [0, 0.75, 0] }),
            transform: [{ scaleX: pulse.interpolate({ inputRange: [0, 1], outputRange: [1, 1.22] }) }, { scaleY: pulse.interpolate({ inputRange: [0, 1], outputRange: [1, 1.5] }) }],
          }]} />
        ) : null}
        <View style={st.chip}>
          <Icon name={challengeIcon(main)} size={16} color="#FF8D42" stroke={2.1} />
          <Text style={st.chipText}>{mine ? streak(main, checks) : 'Join'}</Text>
        </View>
      </Pressable>
      {!tipSeen ? (
        <Pressable onPress={openIt} style={st.tip} accessibilityRole="button" accessibilityLabel={`New: ${main.title}`}>
          <View style={st.tipArrow} />
          <Text style={st.tipText}>{main.title}</Text>
        </Pressable>
      ) : null}
    </View>
  );
}

// The right side of the top bar: the Friday candle, the inbox bell and your profile.
function HeaderButtons() {
  const { name, inboxUnread } = useStore();
  return (
    <View style={st.hBtns}>
      <ShabbatButton />
      <Pressable onPress={() => router.push('/inbox')} style={({ pressed }) => pressed && { opacity: 0.6 }} hitSlop={{ top: 0, bottom: 0, left: 2, right: 2 }} accessibilityRole="button" accessibilityLabel={inboxUnread ? `Inbox, ${inboxUnread} new` : 'Inbox'}>
        <View style={st.bell}>
          <Icon name="bell" size={22} color={C.ink} stroke={1.9} />
          {inboxUnread ? <View style={st.bellDot} /> : null}
        </View>
      </Pressable>
      <Pressable onPress={() => router.push('/settings')} style={({ pressed }) => pressed && { opacity: 0.6 }} hitSlop={{ top: 6, bottom: 6, left: 4, right: 6 }} accessibilityRole="button" accessibilityLabel="Profile and settings">
        <Avatar name={name} size={40} ring={2} />
      </Pressable>
    </View>
  );
}

// Fridays: candle-lighting time. In the last hour: a live countdown. During Shabbat: Shabbat Shalom.
function ShabbatBanner() {
  const sh = useShabbat();
  const wrap = useWrapStatus();
  const [now, setNow] = useState(Date.now());
  const candles = sh && sh !== 'error' ? sh.candlesAt : undefined;
  const ends = sh && sh !== 'error' ? sh.havdalahAt : undefined;
  const sameDay = !!candles && new Date(candles).toDateString() === new Date(now).toDateString();
  const left = candles ? candles - now : 0;
  const counting = !!candles && left > 0 && left <= 3600 * 1000;
  const during = !!candles && !!ends && now >= candles && now < ends;
  useEffect(() => {
    if (!candles) return;
    return everyWhileActive(() => setNow(Date.now()), counting ? 1000 : 30000);
  }, [candles, counting]);
  if (!sh || sh === 'error' || !candles) return null;
  if (wrap?.lastHour && wrap.win.friday) return null; // the wrap-before-Shabbat banner comes first
  if (!(sameDay && left > 0) && !during) return null;
  const pad = (n: number) => String(n).padStart(2, '0');
  const mm = Math.floor(left / 60000), ss = Math.floor((left % 60000) / 1000);
  // one slim line (Home and Chapter show the times themselves, so they do not show this at all)
  const text = counting ? `Shabbat starts in ${pad(mm)}:${pad(ss)} · candle lighting ${sh.candles}`
    : during ? `Shabbat Shalom · Shabbat ends ${sh.havdalah}`
    : `Candle lighting tonight ${sh.candles}`;
  return (
    <View style={st.banner} accessibilityLiveRegion={counting ? 'polite' : 'none'}>
      <Band style={st.slim}>
        <Text style={st.slimText} numberOfLines={1}>{text}</Text>
      </Band>
    </View>
  );
}

// The rabbi's live banner: a band at the top of every page. A red dot and LIVE, the message, a
// link, and the event's poster as a small print when it points to an event. Tap to open, x to dismiss.
function TopAlert({ alert }: { alert: Alert }) {
  const { dismissAlert, openTarget, content } = useStore();
  const ev = alert.target?.type === 'event' ? content.events.find((e) => e.id === alert.target!.id) : undefined;
  const picture = ev ? eventPicture(ev) : null;
  return (
    <View style={st.banner}>
      <Band>
        <Pressable style={st.liveMain} onPress={() => openTarget(alert.target)} disabled={!alert.target} accessibilityRole={alert.target ? 'button' : 'text'} accessibilityLabel={`Live: ${alert.title}. ${alert.text}`}>
          <View style={st.liveText}>
            <View style={st.liveTag}>
              <LiveDot />
              <Label tone="red">Live</Label>
            </View>
            <Text style={[T.h3, { marginTop: 8 }]} numberOfLines={2}>{alert.title}</Text>
            {alert.text ? <Text style={[T.small, { marginTop: 4 }]} numberOfLines={2}>{alert.text}</Text> : null}
            {alert.target ? <Label tone="blue" style={{ marginTop: 8 }}>{ev ? 'See the event' : 'Open'}</Label> : null}
          </View>
          {picture ? <Print source={picture.source} width={54} /> : null}
        </Pressable>
        <Pressable onPress={dismissAlert} hitSlop={12} style={st.liveClose} accessibilityRole="button" accessibilityLabel="Dismiss banner">
          <Icon name="x" size={14} color={C.sub} stroke={2.6} />
        </Pressable>
      </Band>
    </View>
  );
}

// The live banner inside the iOS 26 tab bar accessory (the glass strip above the tabs).
export function LiveAccessory({ alert }: { alert: Alert }) {
  const { dismissAlert, openTarget } = useStore();
  const inline = NativeTabs.BottomAccessory.usePlacement() === 'inline';
  return (
    <View style={st.acc}>
      <Pressable style={st.accMain} onPress={() => openTarget(alert.target)} accessibilityRole="button" accessibilityLabel={`${alert.title}. ${alert.text}`}>
        <View style={st.accDot} />
        <View style={{ flex: 1 }}>
          <Text style={st.accTitle} numberOfLines={1}>{alert.title}</Text>
          {!inline && alert.text ? <Text style={st.accText} numberOfLines={1}>{alert.text}</Text> : null}
        </View>
      </Pressable>
      {!inline ? (
        <Pressable onPress={dismissAlert} hitSlop={10} style={st.accClose} accessibilityRole="button" accessibilityLabel="Dismiss banner">
          <Icon name="x" size={15} color={C.sub} stroke={2.4} />
        </Pressable>
      ) : null}
    </View>
  );
}


const st = StyleSheet.create({
  root: { flex: 1, backgroundColor: C.bg },
  fill: { flex: 1 },
  col: { width: '100%', maxWidth: 560, alignSelf: 'center', paddingHorizontal: SP.gutter },
  pinned: { position: 'absolute', left: 0, right: 0, top: 0, zIndex: 20 },
  topFade: { position: 'absolute', left: 0, right: 0, top: 0, zIndex: 19 },
  bottomFade: { position: 'absolute', left: 0, right: 0, bottom: 0, zIndex: 19 },
  barCol: { width: '100%', maxWidth: 560, alignSelf: 'center', paddingHorizontal: 16 },
  // the header bar
  // No shadow under it: on the mockup the glow of the page carries on, undimmed, right below the bar.
  // floating pieces: flat translucent white, a hairline edge, fully round
  hRow: { height: 44, flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between' },
  solidBar: { backgroundColor: C.card, borderBottomWidth: StyleSheet.hairlineWidth * 2, borderBottomColor: C.line, paddingHorizontal: 16 },
  brand: { flex: 1, minWidth: 0, flexDirection: 'row', alignItems: 'center', gap: 10, minHeight: 44 },
  hText: { flex: 1, minWidth: 0 },
  hKicker: { fontFamily: F.bold, fontSize: 12, lineHeight: 15, letterSpacing: 2.1, color: C.orangeText, textTransform: 'uppercase' },
  hTitle: { fontFamily: F.display, fontSize: 20, lineHeight: 23, letterSpacing: 0.2, color: C.ink, textTransform: 'uppercase', paddingRight: 3 },
  hLogo: { width: 26, height: 34 },
  logo: { width: 28, height: 36 },
  bell: { width: 44, height: 44, alignItems: 'center', justifyContent: 'center' },
  bellDot: { position: 'absolute', top: 9, right: 9, width: 10, height: 10, borderRadius: 5, backgroundColor: C.orange, borderWidth: 2, borderColor: C.bg },
  topName: { fontFamily: F.display, fontSize: 18, lineHeight: 22, letterSpacing: 0.7, color: C.ink, textTransform: 'uppercase', paddingRight: 4 },
  hBtns: { flexDirection: 'row', alignItems: 'center', gap: 2 },
  chip: { height: 28, flexDirection: 'row', alignItems: 'center', gap: 4, paddingHorizontal: 8, borderRadius: 14, backgroundColor: 'rgba(255,255,255,0.07)' },
  streakWrap: { alignItems: 'flex-end' },
  chipText: { fontFamily: F.display, fontSize: 18, lineHeight: 20, color: '#FF8D42', textTransform: 'uppercase', paddingRight: 4 },
  ring: { position: 'absolute', left: 0, right: 0, top: 0, bottom: 0, borderRadius: 14, borderWidth: 1.5, borderColor: C.orangeText },
  tip: { position: 'absolute', top: 36, right: 0, backgroundColor: C.paper, borderRadius: R.chip, paddingHorizontal: 12, paddingVertical: 8, minWidth: 150, zIndex: 10 },
  tipArrow: { position: 'absolute', top: -5, right: 26, width: 12, height: 12, backgroundColor: C.paper, transform: [{ rotate: '45deg' }] },
  tipText: { fontSize: 15, lineHeight: 21, fontWeight: '700', color: C.night },
  // banners
  banner: { marginBottom: 16 },
  slim: { paddingTop: 11, paddingBottom: 12 },
  slimText: { fontSize: 16, lineHeight: 21, fontWeight: '600', color: C.orangeText },
  shabRow: { flexDirection: 'row', alignItems: 'flex-end', gap: 12, marginTop: 4 },
  shabSide: { flex: 1, paddingBottom: 8 },
  shabTitle: { marginTop: 8 },
  liveMain: { flexDirection: 'row', alignItems: 'center', gap: 16, paddingRight: 32 },
  liveText: { flex: 1, minWidth: 0 },
  liveTag: { flexDirection: 'row', alignItems: 'center', gap: 8 },
  liveClose: { position: 'absolute', top: 6, right: SP.gutter - 8, width: 30, height: 30, alignItems: 'center', justifyContent: 'center' },
  // the tab bar accessory on iOS 26
  acc: { flex: 1, flexDirection: 'row', alignItems: 'center', paddingLeft: 16, paddingRight: 4 },
  accMain: { flex: 1, flexDirection: 'row', alignItems: 'center', gap: 12 },
  accDot: { width: 9, height: 9, borderRadius: 5, backgroundColor: C.red },
  accTitle: { fontSize: 14, fontWeight: '700', color: C.ink },
  accText: { fontSize: 13, color: C.sub },
  accClose: { width: 34, height: 34, alignItems: 'center', justifyContent: 'center' },
  // footer
  footer: { marginTop: 48, alignItems: 'center' },
  footRow: { flexDirection: 'row', justifyContent: 'center', flexWrap: 'wrap', gap: 24, marginTop: 24, marginBottom: 20 },
  footSmall: { fontSize: 13, color: C.faint, marginTop: 4 },
});
