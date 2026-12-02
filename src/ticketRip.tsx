// The tear-off: tapping I'M IN on a Home ticket rips the stub off along the perforation and the torn pieces settle into a
// full-screen confirmation ticket. Presentation only: the sign-up itself is the same call the button always made.
//   <RipOverlay ticket={...} onClose onCancel />   a full-screen Modal; it clones the two pieces where they are on the page
//                                                  (so the swap is invisible), tears them, then moves them to the centre.
// Reduce motion: a plain cross-fade. Web preview: add ?rip=0.4 to the address and the sequence stops at that point (0..1).
import React, { useEffect, useMemo, useRef } from 'react';
import { Animated, Easing, Image, Modal, Pressable, StyleSheet, Text, View, useWindowDimensions, type ImageSourcePropType } from 'react-native';
import Svg, { Path } from 'react-native-svg';
import { useSafeAreaInsets } from 'react-native-safe-area-context';
import { C, F, PREFS } from './theme';
import { Icon } from './icons';
import { tap } from './store';

export type Rect = { x: number; y: number; w: number; h: number };
export type Ticket = {
  tile: Rect; stub: Rect;
  source: ImageSourcePropType | null; whole: boolean;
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

export function RipOverlay({ ticket, onClose, onCancel }: { ticket: Ticket; onClose: () => void; onCancel: () => void }) {
  const win = useWindowDimensions();
  const insets = useSafeAreaInsets();
  const p = useRef(new Animated.Value(0)).current;
  const out = useRef(new Animated.Value(1)).current;
  const forced = useRef(forcedProgress()).current;
  const reduce = PREFS.reduceMotion;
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
  // where the two pieces end up: centred, narrower, a little apart and tilted
  const W2 = Math.min(win.width - 56, 320);
  const H2 = Math.round(Math.min(210, W2 * 0.62));
  const S2 = 214;
  const gap = 12;
  const total = H2 + gap + S2;
  const ty = Math.max(insets.top + 56, Math.round((win.height - total) / 2) - 24);
  const tx = Math.round((win.width - W2) / 2);
  const lerp = (a: number, b: number) => p.interpolate({ inputRange: [0, 0.38, 1], outputRange: [a, a, b], extrapolate: 'clamp' });
  const tearY = p.interpolate({ inputRange: [0, 0.38, 1], outputRange: [0, 22, 0], extrapolate: 'clamp' });
  const tileTop = Animated.add(lerp(tile.y, ty), p.interpolate({ inputRange: [0, 0.38, 1], outputRange: [0, -6, 0], extrapolate: 'clamp' }));
  const stubTop = Animated.add(lerp(stub.y, ty + H2 + gap), tearY);
  const stubRot = p.interpolate({ inputRange: [0, 0.38, 1], outputRange: ['0deg', '5deg', '-2deg'], extrapolate: 'clamp' });
  const tileRot = p.interpolate({ inputRange: [0, 0.38, 1], outputRange: ['0deg', '-1deg', '1.5deg'], extrapolate: 'clamp' });
  const backdrop = p.interpolate({ inputRange: [0, 0.3, 0.75], outputRange: [0, 0, 1], extrapolate: 'clamp' });
  const edge = p.interpolate({ inputRange: [0, 0.12], outputRange: [0, 1], extrapolate: 'clamp' });
  const extra = p.interpolate({ inputRange: [0.72, 1], outputRange: [0, 1], extrapolate: 'clamp' });
  const fakeBtns = p.interpolate({ inputRange: [0, 0.3], outputRange: [1, 0], extrapolate: 'clamp' });
  const titleIn = p.interpolate({ inputRange: [0.25, 0.6], outputRange: [0, 1], extrapolate: 'clamp' });
  const bigSize = Math.round(Math.min(64, 48 + (W2 - 250) * 0.2));

  return (
    <Modal visible transparent animationType="none" statusBarTranslucent onRequestClose={() => close(onClose)}>
      <Animated.View style={[StyleSheet.absoluteFill, { opacity: out }]}>
        <Animated.View style={[StyleSheet.absoluteFill, { backgroundColor: C.bg, opacity: backdrop }]} />
        {/* the picture piece */}
        <Animated.View style={[rs.piece, rs.tile, { left: lerp(tile.x, tx), top: tileTop, width: lerp(tile.w, W2), height: lerp(tile.h, H2), transform: [{ rotate: tileRot }] }]}>
          {ticket.source ? <Image source={ticket.source} style={StyleSheet.absoluteFill} resizeMode={ticket.whole ? 'contain' : 'cover'} /> : null}
          <Animated.View style={[StyleSheet.absoluteFill, { opacity: edge }]} pointerEvents="none"><Torn width={640} edge="bottom" seed={3} /></Animated.View>
        </Animated.View>
        {/* the stub piece */}
        <Animated.View style={[rs.piece, rs.stub, { left: lerp(stub.x, tx), top: stubTop, width: lerp(stub.w, W2), height: lerp(stub.h, S2), transform: [{ rotate: stubRot }] }]}>
          <Text style={rs.kicker} numberOfLines={1}>{[ticket.kicker, ticket.dayText].filter(Boolean).join(' · ')}</Text>
          <View style={rs.timeRow}>
            <Text style={[rs.time, { fontSize: bigSize, lineHeight: Math.ceil(bigSize * 0.93) }]} numberOfLines={1}>{ticket.bigTime}</Text>
            {ticket.ampm ? <Text style={rs.ampm}>{ticket.ampm}</Text> : null}
          </View>
          <Animated.Text style={[rs.title, { opacity: titleIn }]} numberOfLines={2}>{ticket.title}</Animated.Text>
          <Animated.View style={[rs.startRight, { opacity: fakeBtns }]} pointerEvents="none">
            <Text style={rs.startTitle} numberOfLines={2}>{ticket.title}</Text>
            {ticket.going > 0 ? <Text style={rs.startGoing}>{ticket.going} going</Text> : null}
          </Animated.View>
          <Animated.View style={[rs.fakeBtns, { opacity: fakeBtns }]} pointerEvents="none">
            <View style={rs.fakeIn}><Text style={rs.fakeInText}>I'm in</Text></View>
            <View style={rs.fakeOut}><Text style={rs.fakeOutText}>I'm out</Text></View>
          </Animated.View>
          <Animated.View style={[rs.more, { opacity: extra }]}>
            {ticket.place ? <Text style={rs.place} numberOfLines={1}>{ticket.place}</Text> : null}
            <View style={rs.goingRow}>
              <Icon name="tick" size={18} color={C.blue} stroke={2.8} />
              <Text style={rs.going}>You're going</Text>
              {ticket.going > 0 ? <Text style={rs.count}>· {ticket.going} going</Text> : null}
            </View>
          </Animated.View>
          <Animated.View style={[StyleSheet.absoluteFill, { opacity: edge }]} pointerEvents="none"><Torn width={640} edge="top" seed={11} /></Animated.View>
        </Animated.View>
        {/* close, and the way out */}
        <Animated.View style={[StyleSheet.absoluteFill, { opacity: extra }]} pointerEvents="box-none">
          <Pressable onPress={() => close(onClose)} hitSlop={8} style={[rs.x, { top: insets.top + 8 }]} accessibilityRole="button" accessibilityLabel="Close">
            <Icon name="x" size={22} color={C.ink} stroke={2.4} />
          </Pressable>
          <Pressable onPress={() => close(() => { onCancel(); })} style={[rs.cant, { top: ty + total + 28 }]} accessibilityRole="button" accessibilityLabel="Can't make it: cancel my sign-up">
            <Text style={rs.cantText}>Can't make it</Text>
          </Pressable>
        </Animated.View>
      </Animated.View>
    </Modal>
  );
}

const rs = StyleSheet.create({
  piece: { position: 'absolute', overflow: 'hidden' },
  tile: { backgroundColor: C.card, borderTopLeftRadius: 14, borderTopRightRadius: 14 },
  stub: { backgroundColor: C.card, borderBottomLeftRadius: 14, borderBottomRightRadius: 14, paddingHorizontal: 14, paddingTop: 12 },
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
  more: { position: 'absolute', left: 14, right: 14, bottom: 14 },
  place: { fontSize: 15, lineHeight: 20, color: C.sub },
  goingRow: { flexDirection: 'row', alignItems: 'center', gap: 6, marginTop: 8 },
  going: { fontFamily: F.display, fontSize: 24, lineHeight: 28, color: C.blue, textTransform: 'uppercase', paddingRight: 3 },
  count: { fontSize: 15, lineHeight: 20, color: C.sub },
  x: { position: 'absolute', right: 12, width: 44, height: 44, borderRadius: 22, alignItems: 'center', justifyContent: 'center', backgroundColor: 'rgba(255,255,255,0.09)' },
  cant: { position: 'absolute', alignSelf: 'center', left: 0, right: 0, height: 44, alignItems: 'center', justifyContent: 'center' },
  cantText: { fontSize: 16, lineHeight: 22, fontWeight: '600', color: C.sub, textDecorationLine: 'underline' },
});
