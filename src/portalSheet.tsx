import React, { useRef, useState } from 'react';
import { ActivityIndicator, Linking, Platform, Pressable, StyleSheet, Text, View } from 'react-native';
import { useSafeAreaInsets } from 'react-native-safe-area-context';
import { C } from './theme';
import { SHARE_LIGHT_URL } from './config';

// The CTeen portal in a mini browser inside the app. The WebView keeps its cookies and storage on the
// phone (the system's own cookie jar), so the teen logs in once and stays logged in.
const HEADER = '#111B30';

// Google and Apple sign-in do not work inside an embedded browser, so hide those buttons (best effort; the page keeps changing).
const HIDE_BROKEN_LOGINS = `(function(){function hide(){try{
var els=document.querySelectorAll('button,a,[role=button],iframe,div[id*=google i],div[class*=google i],div[id*=apple i],div[class*=apple i]');
els.forEach(function(e){var t=((e.textContent||'')+' '+(e.getAttribute('aria-label')||'')+' '+(e.getAttribute('title')||'')+' '+(e.getAttribute('src')||'')).toLowerCase();
if(t.length<120&&/google|accounts\.google|sign in with apple|continue with apple|apple id/.test(t)&&!/chabad/.test(t)){e.style.setProperty('display','none','important');}});}catch(x){}}
hide();new MutationObserver(hide).observe(document.documentElement,{childList:true,subtree:true});})();true;`;

function isPortal(url: string) {
  // any https page stays in the sheet: the sign-in may bounce through Chabad.org, Google or Apple and back
  try { return new URL(url).protocol === 'https:'; }
  catch { return false; }
}

// The portal itself, in a mini browser. Used to sign in, and as the fallback for anything the native screens cannot do.
export function PortalSheet({ onClose, closeLabel = 'Close' }: { onClose: () => void; closeLabel?: string }) {
  const insets = useSafeAreaInsets();
  const [loading, setLoading] = useState(Platform.OS !== 'web');
  const [failed, setFailed] = useState(false);
  const [canBack, setCanBack] = useState(false);
  const [canFwd, setCanFwd] = useState(false);
  const ref = useRef<any>(null);
  const close = onClose;

  let body: React.ReactNode;
  if (Platform.OS === 'web') {
    // react-native-webview has no browser build: show the page in a frame, with a link out for sites that refuse framing.
    body = (
      <View style={{ flex: 1 }}>
        {React.createElement('iframe', { src: SHARE_LIGHT_URL, title: 'Share the Light', style: { flex: 1, border: 0, width: '100%', height: '100%', background: '#fff' } })}
        <Pressable accessibilityRole="link" onPress={() => Linking.openURL(SHARE_LIGHT_URL)} style={st.webLink}>
          <Text style={st.webLinkText}>Open in browser</Text>
        </Pressable>
      </View>
    );
  } else {
    const { WebView } = require('react-native-webview');
    body = (
      <View style={{ flex: 1 }}>
        {failed ? (
          <View style={st.fail}>
            <Text style={st.failTitle}>Could not load the portal</Text>
            <Text style={st.failSub}>Check your connection and try again.</Text>
            <Pressable accessibilityRole="button" onPress={() => { setFailed(false); setLoading(true); ref.current?.reload(); }} style={st.retry}>
              <Text style={st.retryText}>Retry</Text>
            </Pressable>
          </View>
        ) : null}
        <WebView
          ref={ref}
          source={{ uri: SHARE_LIGHT_URL }}
          style={[{ flex: 1, backgroundColor: C.bg }, failed ? { opacity: 0, position: 'absolute', width: 1, height: 1 } : null]}
          javaScriptEnabled
          domStorageEnabled
          sharedCookiesEnabled
          thirdPartyCookiesEnabled
          incognito={false}
          cacheEnabled
          pullToRefreshEnabled
          allowsBackForwardNavigationGestures
          setSupportMultipleWindows={false}
          startInLoadingState={false}
          onLoadStart={() => { setLoading(true); setFailed(false); }}
          injectedJavaScript={HIDE_BROKEN_LOGINS}
          onLoadEnd={() => setLoading(false)}
          onError={() => { setFailed(true); setLoading(false); }}
          onHttpError={(e: { nativeEvent: { statusCode: number } }) => { if (e.nativeEvent.statusCode >= 500) { setFailed(true); setLoading(false); } }}
          onNavigationStateChange={(s: { canGoBack: boolean; canGoForward: boolean }) => { setCanBack(s.canGoBack); setCanFwd(s.canGoForward); }}
          onShouldStartLoadWithRequest={(r: { url: string }) => {
            if (r.url === 'about:blank' || isPortal(r.url)) return true;
            // Only non-https links (mailto:, tel:, app links) open outside the app.
            Linking.openURL(r.url).catch(() => {});
            return false;
          }}
        />
      </View>
    );
  }

  return (
    <View style={{ flex: 1, backgroundColor: C.bg }}>
      <View style={[st.header, { paddingTop: Platform.OS === 'ios' ? 14 : insets.top + 8 }]}>
        <View style={st.side}>
          {Platform.OS !== 'web' ? (
            <>
              <Pressable accessibilityRole="button" accessibilityLabel="Back" disabled={!canBack} onPress={() => ref.current?.goBack()} hitSlop={8} style={st.nav}>
                <Text style={[st.navText, !canBack && st.dim]}>‹</Text>
              </Pressable>
              <Pressable accessibilityRole="button" accessibilityLabel="Forward" disabled={!canFwd} onPress={() => ref.current?.goForward()} hitSlop={8} style={st.nav}>
                <Text style={[st.navText, !canFwd && st.dim]}>›</Text>
              </Pressable>
            </>
          ) : null}
        </View>
        <Text style={st.title} numberOfLines={1}>Share the Light</Text>
        <View style={[st.side, { justifyContent: 'flex-end' }]}>
          <Pressable accessibilityRole="button" accessibilityLabel={closeLabel} onPress={close} hitSlop={8}>
            <Text style={st.close}>{closeLabel}</Text>
          </Pressable>
        </View>
      </View>
      <View style={st.barTrack}>{loading ? <ActivityIndicator size="small" color={C.blue} style={st.spin} /> : null}{loading ? <View style={st.bar} /> : null}</View>
      {body}
    </View>
  );
}

const st = StyleSheet.create({
  header: { backgroundColor: HEADER, paddingBottom: 10, paddingHorizontal: 16, flexDirection: 'row', alignItems: 'center' },
  side: { width: 84, flexDirection: 'row', alignItems: 'center' },
  nav: { width: 36, height: 32, alignItems: 'center', justifyContent: 'center' },
  navText: { color: C.blue, fontSize: 30, lineHeight: 32 },
  dim: { opacity: 0.3 },
  title: { flex: 1, textAlign: 'center', color: C.ink, fontSize: 17, fontWeight: '600' },
  close: { color: C.blue, fontSize: 17, fontWeight: '600' },
  barTrack: { height: 2, backgroundColor: HEADER },
  bar: { height: 2, width: '40%', backgroundColor: C.blue },
  spin: { position: 'absolute', right: 12, top: 6 },
  fail: { flex: 1, alignItems: 'center', justifyContent: 'center', padding: 32 },
  failTitle: { color: C.ink, fontSize: 20, fontWeight: '700' },
  failSub: { color: C.sub, fontSize: 15, marginTop: 8, textAlign: 'center' },
  retry: { marginTop: 24, backgroundColor: C.blue, borderRadius: 14, paddingHorizontal: 28, paddingVertical: 12 },
  retryText: { color: C.onBlue, fontSize: 17, fontWeight: '700' },
  webLink: { position: 'absolute', bottom: 16, alignSelf: 'center', backgroundColor: HEADER, borderRadius: 14, paddingHorizontal: 20, paddingVertical: 10 },
  webLinkText: { color: C.blue, fontSize: 15, fontWeight: '600' },
});
