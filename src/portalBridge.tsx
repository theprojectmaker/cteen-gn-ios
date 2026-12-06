// The portal signs API calls with a Bearer token its own page keeps in localStorage ("merkos-sdk-session"), not just a cookie,
// so the bridge reads that token and sends it too.
// A hidden WebView parked on myportal.cteen.com. API calls run INSIDE it (same-origin fetch with the page's cookies),
// and the result comes back through postMessage. That way the native screens use exactly the session the sign-in
// WebView created, with no cookie-jar syncing to get wrong. Native only: on the web preview this renders nothing.
import React, { useEffect, useRef } from 'react';
import { Platform, View } from 'react-native';
import { PORTAL_ORIGIN } from './config';
import { setTransport, type RawResult } from './contestApi';

// Any document on the portal's origin will do as the host page; a tiny static file keeps it cheap.
const HOST = PORTAL_ORIGIN + '/robots.txt';
type Pending = { resolve: (r: RawResult) => void; reject: (e: Error) => void; timer: ReturnType<typeof setTimeout> };

export function PortalBridge() {
  if (Platform.OS === 'web') return null;
  return <Bridge />;
}

function Bridge() {
  const { WebView } = require('react-native-webview');
  const ref = useRef<any>(null);
  const ready = useRef(false);
  const waiting = useRef<(() => void)[]>([]);
  const pending = useRef(new Map<number, Pending>());
  const seq = useRef(0);

  useEffect(() => {
    const send = (method: 'GET' | 'POST' | 'PUT', path: string, body?: unknown) => new Promise<RawResult>((resolve, reject) => {
      const id = ++seq.current;
      const timer = setTimeout(() => { pending.current.delete(id); reject(new Error('The portal did not answer in time')); }, 30000);
      pending.current.set(id, { resolve, reject, timer });
      const run = () => {
        const payload = JSON.stringify({ id, method, path, body: body === undefined ? null : JSON.stringify(body) }).replace(/\u2028/g, '\u2028').replace(/\u2029/g, '\u2029');
        ref.current?.injectJavaScript(`(function(){var P=${payload};var t0=Date.now();function out(o){window.ReactNativeWebView.postMessage(JSON.stringify(o));}
var H={'content-type':'application/json'};try{var tok=null;function jwt(v){try{var o=JSON.parse(v);return o&&typeof o.token==='string'&&o.token.split(".").length===3?o.token:null;}catch(e){return null;}}
tok=jwt(localStorage.getItem('merkos-sdk-session'));if(!tok){for(var i=0;i<localStorage.length&&!tok;i++){tok=jwt(localStorage.getItem(localStorage.key(i)));}}
if(!tok){for(var j=0;j<sessionStorage.length&&!tok;j++){tok=jwt(sessionStorage.getItem(sessionStorage.key(j)));}}
if(tok){H.authorization='Bearer '+tok;}}catch(e){}
fetch(P.path,{method:P.method,credentials:'include',headers:H,body:P.body===null?undefined:P.body})
.then(function(r){return r.text().then(function(t){out({id:P.id,status:r.status,text:t,ms:Date.now()-t0});});})
.catch(function(e){out({id:P.id,error:String(e&&e.message||e)});});})();true;`);
      };
      if (ready.current) run(); else waiting.current.push(run);
    });
    setTransport(send);
    return () => { setTransport(null); pending.current.forEach((p) => clearTimeout(p.timer)); pending.current.clear(); };
  }, []);

  return (
    <View pointerEvents="none" style={{ position: 'absolute', width: 1, height: 1, opacity: 0, left: 0, top: 0 }}>
      <WebView
        ref={ref}
        source={{ uri: HOST }}
        javaScriptEnabled
        domStorageEnabled
        sharedCookiesEnabled
        thirdPartyCookiesEnabled
        incognito={false}
        onLoadEnd={() => { ready.current = true; const q = waiting.current.splice(0); q.forEach((f) => f()); }}
        onError={() => { ready.current = false; }}
        onMessage={(e: { nativeEvent: { data: string } }) => {
          let m: any;
          try { m = JSON.parse(e.nativeEvent.data); } catch { return; }
          const p = pending.current.get(m.id);
          if (!p) return;
          pending.current.delete(m.id); clearTimeout(p.timer);
          if (m.error) p.reject(new Error(m.error)); else p.resolve({ status: m.status, text: m.text ?? '', ms: m.ms ?? 0 });
        }}
      />
    </View>
  );
}
