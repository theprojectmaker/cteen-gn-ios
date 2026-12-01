import React, { useEffect, useRef, useState } from 'react';
import { Animated, Easing, Image, Platform, Pressable, StyleSheet, View } from 'react-native';
import Svg, { Path } from 'react-native-svg';
import { C, F, PREFS } from './theme';
import { Backdrop } from './look';
import { brushPath } from './brush';

// The opening animation (1.7 s at most, tap to skip). The app's own backdrop (navy, glow, grain), the
// CTeen mark rising in, GREAT NECK revealed letter by letter in the headline face, an orange brush stroke
// swiping in under it, then a quick smooth scale and fade into the app. Off when Settings > Opening
// animation or Reduce motion is set.
const ND = Platform.OS !== 'web';
const WORD = 'GREAT NECK';
const ease = Easing.bezier(0.22, 1, 0.36, 1);
const BRUSH_W = 190, BRUSH_H = 26;

// Once per cold launch. A module flag stops a remount of the root (router, fast refresh) from playing it again, and a stamp
// in a tiny file (read synchronously) stops it replaying when the app reloads itself to switch to an over-the-air update a
// few seconds after opening: that reload restarts all the JavaScript, so a flag in memory cannot know it already ran.
let played = false;
const RECENT_MS = 2 * 60 * 1000;
function stampFile(): { exists: boolean; textSync(): string; write(s: string): void; create(): void } | null {
  try { const { File, Paths } = require('expo-file-system'); return new File(Paths.document, 'cteengn-intro.txt'); } catch { return null; }
}
function playedRecently(): boolean {
  try {
    if (Platform.OS === 'web') { const t = Number((globalThis as { sessionStorage?: { getItem(k: string): string | null } }).sessionStorage?.getItem('cteengn.intro') || 0); return Date.now() - t < RECENT_MS; }
    const f = stampFile();
    return !!f && f.exists && Date.now() - Number(f.textSync()) < RECENT_MS;
  } catch { return false; }
}
function stampNow() {
  try {
    if (Platform.OS === 'web') { (globalThis as { sessionStorage?: { setItem(k: string, v: string): void } }).sessionStorage?.setItem('cteengn.intro', String(Date.now())); return; }
    const f = stampFile();
    if (!f) return;
    if (!f.exists) f.create();
    f.write(String(Date.now()));
  } catch {}
}

export function Intro({ onDone }: { onDone?: () => void }) {
  const [done, setDone] = useState(() => !PREFS.intro || PREFS.reduceMotion || played || playedRecently());
  useEffect(() => { if (done) onDone?.(); }, [done]);
  const logo = useRef(new Animated.Value(0)).current;
  const brush = useRef(new Animated.Value(0)).current;
  const letters = useRef([...WORD].map(() => new Animated.Value(0))).current;
  const out = useRef(new Animated.Value(0)).current;

  useEffect(() => {
    if (done) return;
    played = true;
    stampNow();
    const seq = Animated.sequence([
      Animated.timing(logo, { toValue: 1, duration: 420, easing: ease, useNativeDriver: ND }),
      Animated.parallel([
        Animated.stagger(34, letters.map((l) => Animated.timing(l, { toValue: 1, duration: 320, easing: ease, useNativeDriver: ND }))),
        Animated.sequence([Animated.delay(160), Animated.timing(brush, { toValue: 1, duration: 420, easing: ease, useNativeDriver: ND })]),
      ]),
      Animated.delay(240),
      Animated.timing(out, { toValue: 1, duration: 320, easing: Easing.bezier(0.64, 0, 0.78, 0), useNativeDriver: ND }),
    ]);
    seq.start(({ finished }) => finished && setDone(true));
    const failsafe = setTimeout(() => setDone(true), 3000); // never block the app, even if animations are paused
    return () => { seq.stop(); clearTimeout(failsafe); };
  }, [done]);

  if (done) return null;
  const skip = () => { Animated.timing(out, { toValue: 1, duration: 200, useNativeDriver: ND }).start(() => setDone(true)); };
  return (
    <Animated.View style={[StyleSheet.absoluteFill, st.root, { opacity: out.interpolate({ inputRange: [0, 0.6, 1], outputRange: [1, 0.9, 0] }) }]}>
      <Backdrop />
      <Pressable style={StyleSheet.absoluteFill} onPress={skip} accessibilityRole="button" accessibilityLabel="Skip intro" />
      <Animated.View pointerEvents="none" style={[st.center, { transform: [{ scale: out.interpolate({ inputRange: [0, 1], outputRange: [1, 1.1] }) }] }]}>
        <Animated.View style={{ opacity: logo, transform: [{ translateY: logo.interpolate({ inputRange: [0, 1], outputRange: [22, 0] }) }, { scale: logo.interpolate({ inputRange: [0, 1], outputRange: [0.85, 1] }) }] }}>
          <Image source={require('../assets/mark.png')} style={st.logo} resizeMode="contain" />
        </Animated.View>
        <View style={st.word}>
          {[...WORD].map((ch, i) => (
            <Animated.Text key={i} style={[st.letter, { opacity: letters[i], transform: [{ translateY: letters[i].interpolate({ inputRange: [0, 1], outputRange: [14, 0] }) }] }]}>
              {ch === ' ' ? ' ' : ch}
            </Animated.Text>
          ))}
        </View>
        <Animated.View style={[st.brush, { opacity: brush, transform: [{ translateX: brush.interpolate({ inputRange: [0, 1], outputRange: [-40, 0] }) }, { scaleX: brush.interpolate({ inputRange: [0, 1], outputRange: [0.2, 1] }) }] }]}>
          <Svg width={BRUSH_W} height={BRUSH_H}><Path d={brushPath(BRUSH_W, BRUSH_H, 11)} fill={C.orange} /></Svg>
        </Animated.View>
      </Animated.View>
    </Animated.View>
  );
}

const st = StyleSheet.create({
  root: { backgroundColor: C.bg, zIndex: 1000, overflow: 'hidden' },
  center: { flex: 1, alignItems: 'center', justifyContent: 'center' },
  logo: { width: 93, height: 120 },
  word: { flexDirection: 'row', marginTop: 20 },
  letter: { color: C.ink, fontSize: 34, lineHeight: 38, fontFamily: F.display, letterSpacing: 3, textTransform: 'uppercase' },
  brush: { marginTop: 8, transformOrigin: 'left center' },
});
