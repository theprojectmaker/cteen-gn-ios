// The tear-off: tapping I'M IN on a Home ticket rips the stub off along the perforation, and the torn stub grows to fill the
// screen and becomes the event's own page (shown signed in). Presentation only: the sign-up itself is the same call the button
// always made.
//   <RipOverlay ticket={...} onClose />   a full-screen Modal; it clones the two pieces where they are on the page (so the
//                                         swap is invisible), tears them, then grows the stub over the whole screen.
// Reduce motion: a plain cross-fade. Web preview: add ?rip=0.4 to the address and the sequence stops at that point (0..1).
import { FitImage } from './trim';
import React, { useEffect, useMemo, useRef, useState } from 'react';
import { Animated, Easing, Image, Modal, ScrollView, StyleSheet, Text, View, useWindowDimensions, type ImageSourcePropType } from 'react-native';
import Svg, { Path } from 'react-native-svg';
import { useSafeAreaInsets } from 'react-native-safe-area-context';
import { C, F, PREFS } from './theme';
import { tap, type EventItem } from './store';
import { Backdrop, CloseButton } from './look';
import { EventDetails, pictureSlot } from './events';
import { PortalSheet } from './portalSheet';

export type Rect = { x: number; y: number; w: number; h: number };
export type Ticket = {
  event: EventItem;
  tile: Rect; stub: Rect;
  source: ImageSourcePropType | null; whole: boolean; pad?: number;
  kicker: string; dayText: string; bigTime: string; ampm: string; title: string; place: string; going: number;
};

const NATIVE = false; // the pieces animate left/top/width/height, which the native driver cannot do (a short, small animation)
const TOTAL = 1100;

export function forcedProgress(): number | null {
  try {
    const q = (globalThis as { location?: { search?: string } }).location?.search || '';
    const m = /[?&]rip=([0-9.]+)/.exec(q);
    return m ? Math.min(1, Number(m[1])) : null;
  } catch { return null; }
}

// A ragged edge: a strip of the page colour with a zigzag along one side, laid over a piece's torn side.
function Torn({ width, edge, seed }: { width: number; edge: 'top' | 'bottom'; seed: number }) {
  const H = 9;
  const d = useMemo(() => {
    let s = seed * 9301 + 49297;
    const rnd = () => { s = (s * 9301 + 49297) % 233280; return s / 233280; };
    const pts: string[] = [];
    for (let x = 0; x <= width + 8; x += 8) pts.push(`${x} ${Math.round(2 + rnd() * (H - 3))}`);
    return edge === 'top' ? `M0 0 L${width} 0 L${[...pts].reverse().join(' L')} Z` : `M0 ${H} L${width} ${H} L${[...pts].map((p) => { const [x, y] = p.split(' '); return `${x} ${H - Number(y)}`; }).reverse().join(' L')} Z`;
  }, [width, edge, seed]);
  return (
    <Svg width={width} height={H} style={[ts.torn, edge === 'top' ? { top: 0 } : { bottom: 0 }]} pointerEvents="none">
      <Path d={d} fill={C.bg} />
    </Svg>
  );
}
const ts = StyleSheet.create({ torn: { position: 'absolute', left: 0 } });

export function RipOverlay({ ticket, onClose }: { ticket: Ticket; onClose: () => void }) {
  const win = useWindowDimensions();
  const insets = useSafeAreaInsets();
  const p = useRef(new Animated.Value(0)).current;
  const out = useRef(new Animated.Value(1)).current;
  const forced = useRef(forcedProgress()).current;
  const reduce = PREFS.reduceMotion;
  const [site, setSite] = useState<string | null>(null);
  useEffect(() => {
    if (forced !== null) { p.setValue(forced); return; }
    if (reduce) { p.setValue(0.35); Animated.timing(p, { toValue: 1, duration: 220, useNativeDriver: NATIVE }).start(); return; }
    tap();
    Animated.timing(p, { toValue: 1, duration: TOTAL, easing: Easing.bezier(0.3, 0.1, 0.2, 1), useNativeDriver: NATIVE }).start();
  }, []);
  const close = (after: () => void) => {
    if (forced !== null) { after(); return; }
    Animated.timing(out, { toValue: 0, duration: 220, useNativeDriver: NATIVE }).start(() => after());
  };

  const { tile, stub } = ticket;
  // where the event page draws its picture: reported by the page (laid out invisibly under the pieces from the first frame)
  const [dest, setDest] = useState<Rect | null>(null);
  useEffect(() => { pictureSlot.report = (r) => setDest((d) => (d && Math.abs(d.x - r.x) < 0.5 && Math.abs(d.y - r.y) < 0.5 && Math.abs(d.w - r.w) < 0.5 && Math.abs(d.h - r.h) < 0.5 ? d : r)); return () => { pictureSlot.report = null; }; }, []);
  const to = dest ?? tile;
  const land = (a: number, b: number) => p.interpolate({ inputRange: [0, 0.38, 0.85, 1], outputRange: [a, a, b, b], extrapolate: 'clamp' });
  const lerp = (a: number, b: number) => p.interpolate({ inputRange: [0, 0.38, 1], outputRange: [a, a, b], extrapolate: 'clamp' });
  const tearY = p.interpolate({ inputRange: [0, 0.38, 1], outputRange: [0, 22, 0], extrapolate: 'clamp' });
  const tileTop = Animated.add(land(tile.y, to.y), p.interpolate({ inputRange: [0, 0.38, 0.85], outputRange: [0, -6, 0], extrapolate: 'clamp' }));
  const stubTop = Animated.add(lerp(stub.y, 0), tearY);
  const stubRot = p.interpolate({ inputRange: [0, 0.38, 0.85], outputRange: ['0deg', '5deg', '0deg'], extrapolate: 'clamp' });
  const tileRot = p.interpolate({ inputRange: [0, 0.38, 0.85], outputRange: ['0deg', '-1deg', '0deg'], extrapolate: 'clamp' });
  const tileFade = p.interpolate({ inputRange: [0.96, 1], outputRange: [1, 0], extrapolate: 'clamp' });
  const radius = p.interpolate({ inputRange: [0, 0.38, 1], outputRange: [14, 14, 0], extrapolate: 'clamp' });
  const edge = p.interpolate({ inputRange: [0, 0.12, 0.45, 0.7], outputRange: [0, 1, 1, 0], extrapolate: 'clamp' });
  const fakeBtns = p.interpolate({ inputRange: [0, 0.3], outputRange: [1, 0], extrapolate: 'clamp' });
  const titleIn = p.interpolate({ inputRange: [0.25, 0.5], outputRange: [0, 1], extrapolate: 'clamp' });
  const contentOut = p.interpolate({ inputRange: [0.4, 0.62], outputRange: [1, 0], extrapolate: 'clamp' });
  const sheetIn = p.interpolate({ inputRange: [0.7, 1], outputRange: [0, 1], extrapolate: 'clamp' });
  const backdrop = p.interpolate({ inputRange: [0.3, 0.7], outputRange: [0, 1], extrapolate: 'clamp' });
  const bigSize = 56;

  return (
    <Modal visible transparent animationType="none" statusBarTranslucent onRequestClose={() => close(onClose)}>
      <Animated.View style={[StyleSheet.absoluteFill, { opacity: out }]}>
        <Animated.View style={[StyleSheet.absoluteFill, { backgroundColor: C.bg, opacity: backdrop }]} />
        {/* the stub: tears off, then its surface grows to fill the screen */}
        <Animated.View style={[rs.piece, rs.stub, { left: lerp(stub.x, 0), top: stubTop, width: lerp(stub.w, win.width), height: lerp(stub.h, win.height), borderBottomLeftRadius: radius, borderBottomRightRadius: radius, transform: [{ rotate: stubRot }] }]}>
          <Animated.View style={[StyleSheet.absoluteFill, rs.stubPad, { opacity: contentOut }]} pointerEvents="none">
            <Text style={rs.kicker} numberOfLines={1}>{[ticket.kicker, ticket.dayText].filter(Boolean).join(' · ')}</Text>
            <View style={rs.timeRow}>
              <Text style={[rs.time, { fontSize: bigSize, lineHeight: Math.ceil(bigSize * 0.93) }]} numberOfLines={1}>{ticket.bigTime}</Text>
              {ticket.ampm ? <Text style={rs.ampm}>{ticket.ampm}</Text> : null}
            </View>
            <Animated.Text style={[rs.title, { opacity: titleIn }]} numberOfLines={2}>{ticket.title}</Animated.Text>
            <Animated.View style={[rs.startRight, { opacity: fakeBtns }]}>
              <Text style={rs.startTitle} numberOfLines={2}>{ticket.title}</Text>
              {ticket.going > 0 ? <Text style={rs.startGoing}>{ticket.going} going</Text> : null}
            </Animated.View>
            <Animated.View style={[rs.fakeBtns, { opacity: fakeBtns }]}>
              <View style={rs.fakeIn}><Text style={rs.fakeInText}>I'm in</Text></View>
              <View style={rs.fakeOut}><Text style={rs.fakeOutText}>I'm out</Text></View>
            </Animated.View>
          </Animated.View>
          <Animated.View style={[StyleSheet.absoluteFill, { opacity: edge }]} pointerEvents="none"><Torn width={640} edge="top" seed={11} /></Animated.View>
        </Animated.View>
        {/* the event's own page, over the grown stub */}
        <Animated.View style={[StyleSheet.absoluteFill, rs.sheet, { opacity: sheetIn, }]} pointerEvents="box-none">
          <Backdrop />
          <ScrollView contentContainerStyle={{ paddingTop: insets.top + 8, paddingBottom: insets.bottom + 30 }} showsVerticalScrollIndicator={false}>
            <View style={rs.col}><EventDetails e={ticket.event} onSite={setSite} /></View>
          </ScrollView>
          <CloseButton onPress={() => close(onClose)} style={[rs.x, { top: insets.top + 8 }]} />
        </Animated.View>
        {/* the picture piece: tears off, then travels into the event page's picture slot and hands over to the real picture */}
        <Animated.View style={[rs.piece, rs.tile, { left: land(tile.x, to.x), top: tileTop, width: land(tile.w, to.w), height: land(tile.h, to.h), opacity: tileFade, transform: [{ rotate: tileRot }] }]}>
          {ticket.source ? (
            <Animated.View style={[rs.fill, { padding: p.interpolate({ inputRange: [0, 0.38, 0.85, 1], outputRange: [ticket.pad || 0, ticket.pad || 0, 0, 0], extrapolate: 'clamp' }) }]}>
              <FitImage source={ticket.source} style={rs.flex} resizeMode={ticket.whole ? 'contain' : 'cover'} />
            </Animated.View>
          ) : null}
          <Animated.View style={[StyleSheet.absoluteFill, { opacity: edge }]} pointerEvents="none"><Torn width={640} edge="bottom" seed={3} /></Animated.View>
        </Animated.View>
        {site ? <View style={StyleSheet.absoluteFill}><PortalSheet url={site} title={ticket.event.title} closeLabel="Back" topPad={insets.top + 8} onClose={() => setSite(null)} /></View> : null}
      </Animated.View>
    </Modal>
  );
}

const rs = StyleSheet.create({
  piece: { position: 'absolute', overflow: 'hidden' },
  fill: { position: 'absolute', left: 0, top: 0, width: '100%', height: '100%' },
  flex: { flex: 1 },
  tile: { backgroundColor: C.card, borderTopLeftRadius: 14, borderTopRightRadius: 14 },
  stub: { backgroundColor: C.card },
  stubPad: { paddingHorizontal: 14, paddingTop: 12 },
  sheet: { backgroundColor: C.bg },
  col: { width: '100%', maxWidth: 600, alignSelf: 'center' },
  kicker: { fontFamily: F.bold, fontSize: 13, lineHeight: 16, letterSpacing: 1.4, color: C.orangeText, textTransform: 'uppercase' },
  timeRow: { flexDirection: 'row', alignItems: 'flex-end', gap: 4 },
  time: { fontFamily: F.num, color: C.ink, paddingRight: 6 },
  ampm: { fontFamily: F.display, fontSize: 24, lineHeight: 28, color: C.orangeText, paddingRight: 4, paddingBottom: 2 },
  title: { fontFamily: F.display, fontSize: 22, lineHeight: 24, color: C.ink, textTransform: 'uppercase', marginTop: 8, paddingRight: 3 },
  startRight: { position: 'absolute', right: 14, top: 32, width: '48%', alignItems: 'flex-end' },
  startTitle: { fontFamily: F.display, fontSize: 20, lineHeight: 22, color: C.ink, textTransform: 'uppercase', textAlign: 'right', paddingRight: 3 },
  startGoing: { fontSize: 15, lineHeight: 20, fontWeight: '500', color: C.sub, marginTop: 4 },
  fakeBtns: { position: 'absolute', left: 14, right: 14, bottom: 14, height: 52, flexDirection: 'row', gap: 12 },
  fakeIn: { flex: 62, borderRadius: 12, backgroundColor: C.blue, alignItems: 'center', justifyContent: 'center' },
  fakeInText: { fontSize: 19, fontWeight: '700', color: C.onBlue },
  fakeOut: { flex: 38, borderRadius: 12, borderWidth: 1, borderColor: C.lineStrong, alignItems: 'center', justifyContent: 'center' },
  fakeOutText: { fontSize: 19, fontWeight: '700', color: C.ink },
  x: { position: 'absolute', right: 14 },
});
