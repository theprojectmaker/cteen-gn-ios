import React, { useEffect, useRef, useState } from 'react';
import { everyWhileActive } from './ticker';
import { Animated, Easing, Pressable, StyleSheet, Text, View } from 'react-native';
import { useSafeAreaInsets } from 'react-native-safe-area-context';
import { C, F, PREFS, numeral } from './theme';
import Svg, { Path } from 'react-native-svg';
import { Icon } from './icons';
import { Label, Slab } from './look';
import { MINYAN_FALLBACK, minyanTime } from './minyan';
import { useShabbat, useStore, useStoreSlice } from './store';
import { isFriday } from './zmanim';

// FRIDAY SIDE TAB. On Fridays (until Shabbat starts, through Shabbat itself, and on Saturday until it
// ends) a small tab sits on the right screen edge with a pulsing candle. Tapping it slides out a
// compact panel with this Shabbat's times; in the last hour before candle lighting the pulse is faster
// and the panel counts down. Tapping outside, or the x, closes it. A Shabbat notification opens it too.

// A pair of Shabbat candles, drawn in two layers: wax bodies in ink, flames in orange with an amber core,
// on one small dish. Legible from 24 to 40 pt. The glow behind the flames is drawn separately (it pulses).
export function Candle({ size = 28 }: { size?: number }) {
  const flame = (cx: number, top: number, h: number) => {
    const w = h * 0.34;
    return (
      <>
        <Path d={`M${cx} ${top} C${cx + w * 0.9} ${top + h * 0.34} ${cx + w} ${top + h * 0.56} ${cx + w} ${top + h * 0.7} a${w} ${w} 0 0 1 ${-w * 2} 0 C${cx - w} ${top + h * 0.56} ${cx - w * 0.9} ${top + h * 0.34} ${cx} ${top}z`} fill={C.orange} />
        <Path d={`M${cx} ${top + h * 0.38} C${cx + w * 0.5} ${top + h * 0.55} ${cx + w * 0.55} ${top + h * 0.68} ${cx + w * 0.55} ${top + h * 0.76} a${w * 0.55} ${w * 0.55} 0 0 1 ${-w * 1.1} 0 C${cx - w * 0.55} ${top + h * 0.68} ${cx - w * 0.5} ${top + h * 0.55} ${cx} ${top + h * 0.38}z`} fill="#FFC46B" />
      </>
    );
  };
  return (
    <Svg width={size} height={size} viewBox="0 0 28 28" fill="none">
      {/* the dish */}
      <Path d="M4.500 25.500h19" stroke={C.ink} strokeWidth={2} strokeLinecap="round" />
      {/* tall candle: a slim body with a slight taper at the top, and a short wick */}
      <Path d="M7.300 25V12.800c0-.6.400-1 1-1h3.400c.6 0 1 .4 1 1V25" stroke={C.ink} strokeWidth={1.700} strokeLinejoin="round" />
      <Path d="M10 11.800V10.200" stroke={C.ink} strokeWidth={1.500} strokeLinecap="round" />
      {flame(10, 2.200, 8)}
      {/* short candle */}
      <Path d="M15.300 25V17.300c0-.6.400-1 1-1h3.400c.6 0 1 .4 1 1V25" stroke={C.ink} strokeWidth={1.700} strokeLinejoin="round" />
      <Path d="M18 16.300V14.800" stroke={C.ink} strokeWidth={1.500} strokeLinecap="round" />
      {flame(18, 7.800, 6.800)}
    </Svg>
  );
}

// The button that sits in the header on Fridays: the candles, with a soft glow pulsing behind the flames.
export function ShabbatButton() {
  const { shabbatOpen, setShabbatOpen } = useStoreSlice((s) => ({ shabbatOpen: s.shabbatOpen, setShabbatOpen: s.setShabbatOpen }));
  const { show, lastHour } = useShabbatDay();
  const pulse = useRef(new Animated.Value(0)).current;
  useEffect(() => {
    if (PREFS.reduceMotion) { pulse.setValue(0); return; }
    const loop = Animated.loop(Animated.sequence([
      Animated.timing(pulse, { toValue: 1, duration: lastHour ? 600 : 1300, easing: Easing.inOut(Easing.quad), useNativeDriver: true }),
      Animated.timing(pulse, { toValue: 0, duration: lastHour ? 600 : 1300, easing: Easing.inOut(Easing.quad), useNativeDriver: true }),
    ]));
    loop.start();
    return () => loop.stop();
  }, [lastHour]);
  if (!show) return null;
  return (
    <Pressable onPress={() => setShabbatOpen(!shabbatOpen)} style={({ pressed }) => [st.btn, pressed && { opacity: 0.6 }]} hitSlop={{ top: 4, bottom: 4, left: 2, right: 2 }}
      accessibilityRole="button" accessibilityLabel="Shabbat times" accessibilityState={{ expanded: shabbatOpen }} accessibilityHint="Opens the candle lighting time">
      <Animated.View pointerEvents="none" style={[st.glow, { opacity: pulse.interpolate({ inputRange: [0, 1], outputRange: [0.1, 0.38] }), transform: [{ scale: pulse.interpolate({ inputRange: [0, 1], outputRange: [0.9, 1.3] }) }] }]} />
      <Candle size={28} />
    </Pressable>
  );
}

/** Is it Shabbat time for the button (Fridays, through Shabbat, Saturday until it ends)? And is it the last hour? */
export function useShabbatDay() {
  const sh = useShabbat();
  const data = sh && sh !== 'error' ? sh : null;
  const [now, setNow] = useState(() => Date.now());
  const left = data?.candlesAt ? data.candlesAt - now : null;
  const lastHour = left !== null && left > 0 && left <= HOUR;
  useEffect(() => {
    return everyWhileActive(() => setNow(Date.now()), lastHour ? 1000 : 30000);
  }, [lastHour]);
  const show = isFriday(new Date(now)) || (isSaturday(now) && !!data?.havdalahAt && now < data.havdalahAt);
  return { sh, data, now, left, lastHour, show };
}

const TAB_W = 28, TAB_H = 52, PANEL_W = 262;
const HOUR = 3600000;

const isSaturday = (t: number) => new Intl.DateTimeFormat('en-US', { timeZone: 'America/New_York', weekday: 'short' }).format(new Date(t)) === 'Sat';

function until(ms: number): string {
  const m = Math.max(0, Math.round(ms / 60000));
  return m >= 60 ? `${Math.floor(m / 60)}h ${m % 60}m` : `${m}m`;
}

export function ShabbatTab() {
  const { shabbatOpen, setShabbatOpen, go, content } = useStoreSlice((s) => ({ shabbatOpen: s.shabbatOpen, setShabbatOpen: s.setShabbatOpen, go: s.go, content: s.content }));
  const { sh, data, left, lastHour, show } = useShabbatDay();
  const insets = useSafeAreaInsets();

  // the panel slides in from the right edge, under the header
  const slide = useRef(new Animated.Value(shabbatOpen ? 0 : 1)).current;
  const [mounted, setMounted] = useState(shabbatOpen);
  useEffect(() => {
    if (shabbatOpen) {
      setMounted(true);
      if (PREFS.reduceMotion) slide.setValue(0); else Animated.spring(slide, { toValue: 0, friction: 9, tension: 70, useNativeDriver: true }).start();
    } else if (mounted) {
      if (PREFS.reduceMotion) { slide.setValue(1); setMounted(false); }
      else Animated.timing(slide, { toValue: 1, duration: 180, easing: Easing.in(Easing.quad), useNativeDriver: true }).start(() => setMounted(false));
    }
  }, [shabbatOpen]);
  if (!show && !shabbatOpen) return null;

  const top = insets.top + 4 + 54 + 12; // right under the header bar
  const m = content.minyan ?? MINYAN_FALLBACK;
  const teen = m.shabbat.find((r) => /teen/i.test(r.label));
  const started = left !== null && left <= 0;
  const closeIt = () => setShabbatOpen(false);

  return (
    <>
      {mounted ? (
        <Pressable onPress={closeIt} style={st.scrim} accessibilityRole="button" accessibilityLabel="Close the Shabbat times" />
      ) : null}
      {mounted ? (
        <Animated.View style={[st.panel, { top, width: PANEL_W, transform: [{ translateX: slide.interpolate({ inputRange: [0, 1], outputRange: [0, PANEL_W + 20] }) }] }]}>
          <View style={st.head}>
            <Text style={st.headText} numberOfLines={1}>Shabbat{data?.parsha ? ` · ${data.parsha}` : ''}</Text>
            <Pressable onPress={closeIt} hitSlop={12} accessibilityRole="button" accessibilityLabel="Close"><Icon name="x" size={18} color={C.sub} stroke={2.4} /></Pressable>
          </View>
          {data ? (
            <>
              <Text style={st.big} numberOfLines={1}>{data.candles ?? '—'}</Text>
              <Text style={st.label}>Candle lighting</Text>
              {left !== null && left > 0 && left < 24 * HOUR ? (
                lastHour ? (
                  <Text style={st.count}>{`${String(Math.floor(left / 60000)).padStart(2, '0')}:${String(Math.floor((left % 60000) / 1000)).padStart(2, '0')}`} left</Text>
                ) : <Text style={st.count}>in {until(left)}</Text>
              ) : started ? <Text style={st.count}>Shabbat Shalom</Text> : null}
              <View style={st.rule} />
              <View style={st.row}>
                <Text style={st.rowLabel}>Shabbat ends</Text>
                <Text style={st.rowTime}>{data.havdalah ?? '—'}</Text>
              </View>
              {teen ? (
                <View style={st.row}>
                  <Text style={st.rowLabel} numberOfLines={1}>{teen.label}</Text>
                  <Text style={[st.rowTime, { color: C.blue }]}>{teen.time ? minyanTime(teen.time, data).time : ''}</Text>
                </View>
              ) : null}
            </>
          ) : (
            <Text style={st.calm}>{sh === 'error' ? 'The times are not available right now.' : 'Loading this week’s times…'}</Text>
          )}
          <Slab size="md" kind="ghost" label="All times" onPress={() => { closeIt(); go('Chapter'); }} style={{ marginTop: 16 }} accessibilityLabel="All Shabbat and minyan times" />
        </Animated.View>
      ) : null}
    </>
  );
}

const st = StyleSheet.create({
  btn: { width: 40, height: 44, alignItems: 'center', justifyContent: 'center' },
  glow: { position: 'absolute', top: 1, width: 24, height: 24, borderRadius: 12, backgroundColor: C.orange },
  scrim: { position: 'absolute', left: 0, right: 0, top: 0, bottom: 0, zIndex: 40 },
  panel: { position: 'absolute', right: 0, zIndex: 41, borderTopLeftRadius: 14, borderBottomLeftRadius: 14, backgroundColor: C.raised, borderWidth: 1, borderRightWidth: 0, borderColor: C.lineStrong, paddingHorizontal: 18, paddingTop: 16, paddingBottom: 18, shadowColor: '#000000', shadowOpacity: 0.5, shadowRadius: 24, shadowOffset: { width: -6, height: 10 }, elevation: 12 },
  head: { flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between', gap: 10 },
  headText: { flex: 1, fontSize: 14, lineHeight: 20, fontWeight: '600', color: C.sub },
  big: { ...numeral(44, C.ink), marginTop: 14 },
  label: { fontSize: 15, lineHeight: 21, color: C.sub, marginTop: 2 },
  count: { fontSize: 16, lineHeight: 22, fontWeight: '700', color: C.orangeText, marginTop: 6 },
  rule: { height: 1, backgroundColor: C.line, marginVertical: 16 },
  row: { flexDirection: 'row', alignItems: 'baseline', justifyContent: 'space-between', gap: 10, marginBottom: 10 },
  rowLabel: { flex: 1, fontSize: 15, lineHeight: 21, fontWeight: '600', color: C.ink },
  rowTime: { ...numeral(24, C.ink) },
  calm: { fontSize: 15, lineHeight: 21, color: C.sub, marginTop: 14 },
});
