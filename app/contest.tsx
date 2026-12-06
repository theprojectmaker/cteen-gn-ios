import React, { useEffect, useRef, useState } from 'react';
import { Linking, Platform, Pressable, StyleSheet, Text, View } from 'react-native';
import { router } from 'expo-router';
import * as WebBrowser from 'expo-web-browser';
import { useSafeAreaInsets } from 'react-native-safe-area-context';
import { C } from '../src/theme';
import { SHARE_LIGHT_URL } from '../src/config';
import { Slab } from '../src/look';
import { PortalSheet } from '../src/portalSheet';
import { PortalBridge } from '../src/portalBridge';
import { APP_REDIRECT, ContestError, api, applySsoToken, findContest, ssoSignInUrl, tokenFromReturnUrl } from '../src/contestApi';
import { Diagnostics, NativeContest, useContest } from '../src/contestNative';

// Share the Light: native screens over the portal's own contest API. Sign-in happens on the portal's page (PortalSheet),
// and "Open the full portal" is always there as the fallback.
const HEADER = '#111B30';

export default function Contest() {
  const insets = useSafeAreaInsets();
  const close = () => { if (router.canGoBack()) router.back(); else router.replace('/'); };
  const [portal, setPortal] = useState(false); // showing the portal's own page
  const [showDiag, setShowDiag] = useState(false);
  const [key, setKey] = useState(0);
  const c = useContest(key);
  const [working, setWorking] = useState(false);
  const [note, setNote] = useState('');
  // Google blocks sign-in inside an embedded WebView, so sign in in the system browser and hand the token back to the app.
  const systemSignIn = async () => {
    setWorking(true); setNote('');
    try {
      const r = await WebBrowser.openAuthSessionAsync(ssoSignInUrl(), APP_REDIRECT);
      if (r.type === 'success') {
        const token = tokenFromReturnUrl(r.url);
        if (!token) { setNote('The sign-in page came back without a login. Try again, or use email.'); }
        else { await applySsoToken(token); setKey((k) => k + 1); }
      } else setNote('Sign-in was not completed. If you did sign in, tap continue below; otherwise use email sign-in.');
    } catch (e: any) { setNote('Could not finish sign-in: ' + String(e?.message || e)); }
    setWorking(false);
  };
  const known = useRef<string | null>(null);
  useEffect(() => { if (c.contest) known.current = c.contest.itemId; }, [c.contest]);

  // While the portal page is up for signing in, watch for the session to appear and come back to the native screens.
  useEffect(() => {
    if (!portal || c.phase !== 'signedOut') return;
    const t = setInterval(async () => {
      try {
        if (known.current) await api.entries(known.current); else if (!(await findContest())) return;
        setPortal(false); setKey((k) => k + 1);
      } catch (e) { if (!(e instanceof ContestError)) return; }
    }, 5000);
    return () => clearInterval(t);
  }, [portal, c.phase]);

  if (Platform.OS === 'web') {
    return (
      <View style={[st.web, { paddingTop: insets.top + 24 }]}>
        <Text style={st.webTitle}>Share the Light</Text>
        <Text style={st.webSub}>The contest screens run in the phone app.</Text>
        <View style={{ marginTop: 24, gap: 12, alignSelf: 'stretch', maxWidth: 360 }}>
          <Slab label="Open in browser" onPress={() => Linking.openURL(SHARE_LIGHT_URL)} />
          <Slab label="Close" kind="ghost" onPress={close} />
        </View>
      </View>
    );
  }

  return (
    <View style={{ flex: 1, backgroundColor: C.bg }}>
      <PortalBridge />
      {portal ? (
        <PortalSheet closeLabel="Done" onClose={() => { setPortal(false); setKey((k) => k + 1); }} />
      ) : (
        <>
          <View style={[st.header, { paddingTop: Platform.OS === 'ios' ? 14 : insets.top + 8 }]}>
            <View style={st.side}>
              <Pressable accessibilityRole="button" accessibilityLabel="Open the full portal" onPress={() => setPortal(true)} hitSlop={8}><Text style={st.link}>Portal</Text></Pressable>
            </View>
            <Pressable style={{ flex: 1 }} onLongPress={() => setShowDiag((v) => !v)} delayLongPress={600} accessibilityRole="header">
              <Text style={st.title} numberOfLines={1}>Share the Light</Text>
            </Pressable>
            <View style={[st.side, { justifyContent: 'flex-end' }]}>
              <Pressable accessibilityRole="button" accessibilityLabel="Close" onPress={close} hitSlop={8}><Text style={st.link}>Close</Text></Pressable>
            </View>
          </View>
          <NativeContest {...c} onSignIn={() => setPortal(true)} onSystem={systemSignIn} onContinue={() => setKey((k) => k + 1)} note={note} working={working} onPortal={() => setPortal(true)} />
          {showDiag ? <Diagnostics onClose={() => setShowDiag(false)} /> : null}
        </>
      )}
    </View>
  );
}

const st = StyleSheet.create({
  header: { backgroundColor: HEADER, paddingBottom: 10, paddingHorizontal: 16, flexDirection: 'row', alignItems: 'center' },
  side: { width: 84, flexDirection: 'row', alignItems: 'center' },
  title: { textAlign: 'center', color: C.ink, fontSize: 17, fontWeight: '600' },
  link: { color: C.blue, fontSize: 17, fontWeight: '600' },
  web: { flex: 1, backgroundColor: C.bg, alignItems: 'center', padding: 24 },
  webTitle: { color: C.ink, fontSize: 24, fontWeight: '700' },
  webSub: { color: C.sub, fontSize: 16, marginTop: 8, textAlign: 'center' },
});
