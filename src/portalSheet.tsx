import React, { useRef, useState } from 'react';
import { ActivityIndicator, Linking, Platform, Pressable, StyleSheet, Text, View } from 'react-native';
import { useSafeAreaInsets } from 'react-native-safe-area-context';
import { C, F } from './theme';
import { SHARE_LIGHT_URL } from './config';

// The CTeen portal in a mini browser inside the app. The WebView keeps its cookies and storage on the
// phone (the system's own cookie jar), so the teen logs in once and stays logged in.
const HEADER = '#111B30';

// Apple sign-in does not work inside an embedded browser, so hide that button. Google is kept: the WebView claims to be Safari (SAFARI_UA) so Google may accept it (best effort; the page keeps changing).
const HIDE_BROKEN_LOGINS = `(function(){function hide(){try{
var els=document.querySelectorAll('button,a,[role=button],div[id*=apple i],div[class*=apple i]');
els.forEach(function(e){var t=((e.textContent||'')+' '+(e.getAttribute('aria-label')||'')+' '+(e.getAttribute('title')||'')+' '+(e.getAttribute('src')||'')).toLowerCase();
if(t.length<120&&/sign in with apple|continue with apple|apple id/.test(t)&&!/chabad/.test(t)){e.style.setProperty('display','none','important');}});}catch(x){}}
hide();new MutationObserver(hide).observe(document.documentElement,{childList:true,subtree:true});})();true;`;

// Google refuses sign-in from embedded browsers it recognises by the user agent (no "Safari" token). Present as mobile Safari.
const SAFARI_UA = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.5 Mobile/15E148 Safari/604.1";

// The portal opens its sign-in in a pop-up window (window.open) and shows 'allow pop-ups' when that returns nothing; an iPhone WebView
// has no pop-up windows. So open the page in this same window instead and hand back a stub, so the portal does not complain.
// Coming back to the portal afterwards signs in with the session the sign-in page just set.
const OPEN_IN_SAME_WINDOW = `(function(){try{window.open=function(u){try{if(u){window.location.href=String(u);}}catch(e){}
return {closed:false,close:function(){},focus:function(){},blur:function(){},postMessage:function(){},location:{href:''}};};}catch(e){}})();true;`;

function isPortal(url: string) {
  // any https page stays in the sheet: the sign-in may bounce through Chabad.org, Google or Apple and back
  try { return new URL(url).protocol === 'https:'; }
  catch { return false; }
}

// The portal itself, in a mini browser. Used to sign in, and as the fallback for anything the native screens cannot do.
export function PortalSheet({ onClose, closeLabel = 'Close', url = SHARE_LIGHT_URL, title = 'Share the Light', topPad }: { onClose: () => void; closeLabel?: string; url?: string; title?: string; topPad?: number }) {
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
        {React.createElement('iframe', { src: url, title, style: { flex: 1, border: 0, width: '100%', height: '100%', background: '#fff' } })}
        <Pressable accessibilityRole="link" onPress={() => Linking.openURL(url)} style={st.webLink}>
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
          source={{ uri: url }}
          style={[{ flex: 1, backgroundColor: C.bg }, failed ? { opacity: 0, position: 'absolute', width: 1, height: 1 } : null]}
          userAgent={SAFARI_UA}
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
          injectedJavaScriptBeforeContentLoaded={OPEN_IN_SAME_WINDOW}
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
      <View style={[st.header, { paddingTop: topPad ?? (Platform.OS === 'ios' ? 14 : insets.top + 8) }]}>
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
        <Text style={st.title} numberOfLines={1}>{title}</Text>
        <View style={[st.side, { justifyContent: 'flex-end' }]}>
          <Pressable accessibilityRole="button" accessibilityLabel={closeLabel} onPress={close} hitSlop={8}>
            <Text style={st.close}>{closeLabel}</Text>
          </Pressable>
        </View>
      </View>
      <View style={st.barTrack}>{loading ? <ActivityIndicator size="small" color={C.blue} style={st.spin} /> : null}{loading ? <View style={st.bar} /> : null}</View>
      {body}
      {Platform.OS !== 'web' ? (
        // Google refuses to sign in inside an app, so there is always a way out to Safari
        <Pressable accessibilityRole="link" onPress={() => Linking.openURL(url)} style={[st.safari, { paddingBottom: Math.max(insets.bottom, 10) }]}>
          <Text style={st.safariText}>Signing in with Google? Open in Safari</Text>
        </Pressable>
      ) : null}
    </View>
  );
}

const st = StyleSheet.create({
  header: { backgroundColor: HEADER, paddingBottom: 10, paddingHorizontal: 16, flexDirection: 'row', alignItems: 'center' },
  side: { width: 84, flexDirection: 'row', alignItems: 'center' },
  nav: { width: 36, height: 32, alignItems: 'center', justifyContent: 'center' },
  navText: { color: C.blue, fontSize: 30, lineHeight: 32 },
  dim: { opacity: 0.3 },
  title: { flex: 1, textAlign: 'center', fontFamily: F.display, color: C.ink, fontSize: 21, lineHeight: 26, textTransform: 'uppercase', letterSpacing: 0.4, paddingRight: 3 },
  close: { fontFamily: F.bold, color: C.blue, fontSize: 19, letterSpacing: 0.6, textTransform: 'uppercase' },
  barTrack: { height: 2, backgroundColor: HEADER },
  bar: { height: 2, width: '40%', backgroundColor: C.blue },
  spin: { position: 'absolute', right: 12, top: 6 },
  fail: { flex: 1, alignItems: 'center', justifyContent: 'center', padding: 32 },
  failTitle: { color: C.ink, fontSize: 20, fontWeight: '700' },
  failSub: { color: C.sub, fontSize: 15, marginTop: 8, textAlign: 'center' },
  retry: { marginTop: 24, backgroundColor: C.blue, borderRadius: 14, paddingHorizontal: 28, paddingVertical: 12 },
  retryText: { color: C.onBlue, fontSize: 17, fontWeight: '700' },
  safari: { backgroundColor: HEADER, paddingTop: 10, alignItems: 'center' },
  safariText: { color: C.blue, fontSize: 14, fontWeight: '600' },
  webLink: { position: 'absolute', bottom: 16, alignSelf: 'center', backgroundColor: HEADER, borderRadius: 14, paddingHorizontal: 20, paddingVertical: 10 },
  webLinkText: { color: C.blue, fontSize: 15, fontWeight: '600' },
});
