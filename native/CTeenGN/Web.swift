import SwiftUI
import WebKit

// The CTeen website inside the app. Pages open in a browser that lives in the app and keeps its
// cookies on the phone, so a teen signs in to the CTeen portal once and stays signed in: events,
// service hours, photo uploads and donating all work without leaving CTeen GN.

struct WebLink: Identifiable, Equatable {
    let url: URL
    var id: String { url.absoluteString }

    // The same addresses the Expo app uses.
    static let portal = URL(string: "https://myportal.cteen.com/")!
    static let service = URL(string: "https://myportal.cteen.com/service")!
    static let donate = URL(string: "https://www.chabadgn.com/donate")!
    static let join = URL(string: "https://www.chabadgn.com/article.asp?aid=6581881")!
    static let instagram = URL(string: "https://www.instagram.com/_cteengn/")!
    static let facebook = URL(string: "https://www.facebook.com/chabadgnteens/")!

    /// CTeen's and the chapter's own sites open inside the app. Everything else (Maps, Instagram) leaves it.
    static func opensInApp(_ url: URL) -> Bool {
        guard url.scheme == "https" || url.scheme == "http", let h = url.host()?.lowercased() else { return false }
        return ["cteen.com", "chabadgn.com"].contains { h == $0 || h.hasSuffix("." + $0) }
    }

    var title: String {
        let h = url.host()?.lowercased() ?? ""
        if h.hasSuffix("cteen.com") { return "CTeen" }
        if h.hasSuffix("chabadgn.com") { return "Chabad of Great Neck" }
        return h
    }
}

@MainActor @Observable
final class WebModel: NSObject, WKNavigationDelegate, WKUIDelegate {
    let view: WKWebView
    let start: URL
    var canBack = false
    var canForward = false
    var loading = true
    var progress = 0.0
    var failed = false
    /// Signed in to the CTeen portal (nil until a portal page has been looked at).
    var signedIn: Bool?
    /// A pop-up window the page opened (the portal's sign-in). It sits on top until it closes itself.
    /// Sign-in opens a window that opens another (Google's), so they stack; the last one is on top.
    var popups: [WKWebView] = []
    var popup: WKWebView? { popups.last }
    @ObservationIgnored private var watching: [NSKeyValueObservation] = []

    // Apple sign-in does not work inside an embedded browser, so that one button is hidden.
    private static let hideApple = """
    (function(){function hide(){try{
    var els=document.querySelectorAll('button,a,[role=button],div[id*=apple i],div[class*=apple i]');
    els.forEach(function(e){var t=((e.textContent||'')+' '+(e.getAttribute('aria-label')||'')+' '+(e.getAttribute('title')||'')).toLowerCase();
    if(t.length<120&&/sign in with apple|continue with apple|apple id/.test(t)&&!/chabad/.test(t)){e.style.setProperty('display','none','important');}});}catch(x){}}
    hide();new MutationObserver(hide).observe(document.documentElement,{childList:true,subtree:true});})();
    """
    // True when the portal's own page holds a sign-in session. Only yes or no leaves the page.
    private static let hasSession = """
    (function(){function jwt(v){try{var o=JSON.parse(v);return !!(o&&typeof o.token==='string'&&o.token.split('.').length===3);}catch(e){return false;}}
    try{if(jwt(localStorage.getItem('merkos-sdk-session')))return true;
    for(var i=0;i<localStorage.length;i++){if(jwt(localStorage.getItem(localStorage.key(i))))return true;}}catch(e){}
    return false;})();
    """
    private static let safari = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.5 Mobile/15E148 Safari/604.1"

    init(url: URL) {
        start = url
        let c = WKWebViewConfiguration()
        c.websiteDataStore = .default()   // kept on the phone between visits
        c.allowsInlineMediaPlayback = true
        // The portal signs in through a pop-up window that reports back to the page behind it and then closes itself.
        c.preferences.javaScriptCanOpenWindowsAutomatically = true
        c.userContentController.addUserScript(WKUserScript(source: Self.hideApple, injectionTime: .atDocumentEnd, forMainFrameOnly: true))
        #if DEBUG
        // `-portalLog` at launch writes down what the website asks its server for (Caches/portal-log.txt), to learn its shapes.
        if ProcessInfo.processInfo.arguments.contains("-portalLog") {
            c.userContentController.add(PortalLog(), name: "plog")
            c.userContentController.addUserScript(WKUserScript(source: PortalLog.script, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        }
        #endif
        view = WKWebView(frame: .zero, configuration: c)
        super.init()
        view.customUserAgent = Self.safari
        view.allowsBackForwardNavigationGestures = true
        view.navigationDelegate = self
        view.uiDelegate = self
        view.isOpaque = false
        view.backgroundColor = UIColor(Brand.night)
        watching = [
            view.observe(\.estimatedProgress) { [weak self] v, _ in Task { @MainActor in self?.progress = v.estimatedProgress } },
            view.observe(\.canGoBack) { [weak self] v, _ in Task { @MainActor in self?.canBack = v.canGoBack } },
            view.observe(\.canGoForward) { [weak self] v, _ in Task { @MainActor in self?.canForward = v.canGoForward } },
            view.observe(\.isLoading) { [weak self] v, _ in Task { @MainActor in self?.loading = v.isLoading } },
        ]
        view.load(URLRequest(url: url))
    }

    func back() {
        if let p = popup { if p.canGoBack { p.goBack() } else { close(p) } } else { view.goBack() }
    }

    func close(_ p: WKWebView) {
        guard let i = popups.firstIndex(where: { $0 === p }) else { return }
        // Windows opened from this one go with it.
        popups.removeSubrange(i...)
        if popups.isEmpty { checkSession(after: 1.5) }
    }

    private func checkSession(after seconds: Double = 0) {
        Task { @MainActor in
            if seconds > 0 { try? await Task.sleep(for: .seconds(seconds)) }
            guard view.url?.host()?.lowercased().hasSuffix("cteen.com") == true else { return }
            if let yes = try? await view.evaluateJavaScript(Self.hasSession) as? Bool { signedIn = yes }
        }
    }

    func retry() {
        if let p = popup { p.reload(); return }
        failed = false
        if view.url == nil { view.load(URLRequest(url: start)) } else { view.reload() }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        if webView === view { checkSession() }
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        let e = error as NSError
        // A cancelled load (a redirect, or tapping another link first) is not a failure.
        if e.domain == NSURLErrorDomain, e.code == NSURLErrorCancelled { return }
        if e.domain == "WebKitErrorDomain" { return }
        if webView === view { failed = true }
    }

    /// A page asked for a new window: give it a real one on top, so it can talk to the page that opened it.
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        let p = WKWebView(frame: .zero, configuration: configuration)
        p.customUserAgent = Self.safari
        p.allowsBackForwardNavigationGestures = true
        p.navigationDelegate = self
        p.uiDelegate = self
        popups.append(p)
        return p
    }

    /// The pop-up closed itself (sign-in done).
    func webViewDidClose(_ webView: WKWebView) {
        close(webView)
    }
}

private struct WebBox: UIViewRepresentable {
    let view: WKWebView
    func makeUIView(context: Context) -> WKWebView { view }
    func updateUIView(_ view: WKWebView, context: Context) {}
}

/// A website as a full page: Close on the left, back, forward and reload on the right.
struct WebSheet: View {
    let link: WebLink
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var model: WebModel?

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Button { dismiss() } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "xmark").font(.system(size: 13, weight: .heavy))
                        Text("CLOSE").font(blockFont(18))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14).frame(height: 40)
                    .background(Brand.panel)
                }
                .buttonStyle(PressStyle())
                Text(link.title.uppercased()).font(blockFont(18)).foregroundStyle(.white.opacity(0.7))
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 4)
                tool("chevron.left", "Back", on: model?.canBack == true || model?.popup != nil) { model?.back() }
                tool("chevron.right", "Forward", on: model?.canForward == true && model?.popup == nil) { model?.view.goForward() }
                tool("arrow.clockwise", "Reload", on: true) { model?.retry() }
            }
            .padding(.horizontal, 16).padding(.vertical, 8)
            .background(Brand.night)
            // How far the page has loaded.
            GeometryReader { g in
                Rectangle().fill(Brand.aqua)
                    .frame(width: g.size.width * (model?.progress ?? 0))
                    .opacity(model?.loading == true ? 1 : 0)
                    .animation(.easeOut(duration: 0.2), value: model?.progress)
            }
            .frame(height: 2).background(.white.opacity(0.08))
            ZStack {
                Brand.night
                if let model {
                    WebBox(view: model.view).opacity(model.failed ? 0 : 1)
                    ForEach(model.popups, id: \.self) { p in WebBox(view: p).background(Color.white) }
                    if model.failed {
                        VStack(spacing: 12) {
                            Text("CAN'T LOAD THIS PAGE").font(blockFont(24)).foregroundStyle(.white)
                            Text("Check your connection and try again.").font(.subheadline).foregroundStyle(.white.opacity(0.65))
                            Button { model.retry() } label: {
                                Text("TRY AGAIN").font(blockFont(18)).foregroundStyle(Brand.ink)
                                    .padding(.horizontal, 22).frame(height: 44).background(Brand.aqua)
                            }
                            .buttonStyle(PressStyle())
                        }
                        .padding(30)
                    }
                }
            }
            .ignoresSafeArea(edges: .bottom)
        }
        .background(Brand.night)
        .task { if model == nil { model = WebModel(url: link.url) } }
        // Signing in or out on the website changes what the app can show from it.
        .onDisappear { Task { await store.loadContest() } }
        .onChange(of: model?.signedIn) { _, v in
            if let v, store.me.portalIn != v { store.me.portalIn = v }
        }
    }

    private func tool(_ icon: String, _ name: String, on: Bool, go: @escaping () -> Void) -> some View {
        Button(action: go) {
            Image(systemName: icon).font(.system(size: 15, weight: .heavy))
                .foregroundStyle(.white.opacity(on ? 1 : 0.25))
                .frame(width: 40, height: 40).background(Brand.panel)
        }
        .buttonStyle(PressStyle())
        .disabled(!on)
        .accessibilityLabel(name)
    }
}

/// Any link on this screen that points at CTeen or the chapter opens inside the app.
private struct InAppLinks: ViewModifier {
    @State private var page: WebLink?
    func body(content: Content) -> some View {
        content
            .environment(\.openURL, OpenURLAction { url in
                guard WebLink.opensInApp(url) else { return .systemAction }
                page = WebLink(url: url)
                return .handled
            })
            .fullScreenCover(item: $page) { WebSheet(link: $0) }
    }
}

extension View {
    func inAppLinks() -> some View { modifier(InAppLinks()) }
}

extension Store {
    /// Forget the CTeen website login and everything else the in-app browser kept.
    func forgetWebsite() async {
        let all = WKWebsiteDataStore.allWebsiteDataTypes()
        await WKWebsiteDataStore.default().removeData(ofTypes: all, modifiedSince: .distantPast)
        me.portalIn = nil
    }
}

/// The CTeen website, as a short list: what a teen can do there without leaving the app.
struct WebsiteCard: View {
    @Environment(Store.self) private var store
    @Environment(\.openURL) private var openURL

    var body: some View {
        let inside = store.me.portalIn == true
        VStack(spacing: 0) {
            row("person.crop.circle", inside ? "My CTeen account" : "Sign in to CTeen",
                inside ? "Events, trips and your profile. You're signed in." : "Events and trips. Sign in once, the app remembers you.", WebLink.portal)
            line
            row("clock.fill", "Service hours", "Log and see your hours", WebLink.service)
            line
            row("heart.fill", "Donate", "Support Chabad of Great Neck", WebLink.donate)
        }
        .background(Brand.panel, in: RoundedRectangle(cornerRadius: 6))
    }

    private var line: some View { Rectangle().fill(.white.opacity(0.08)).frame(height: 1).padding(.leading, 54) }

    private func row(_ icon: String, _ title: String, _ sub: String, _ url: URL) -> some View {
        Button { openURL(url) } label: {
            HStack(spacing: 12) {
                Image(systemName: icon).font(.system(size: 18, weight: .bold)).foregroundStyle(Brand.aqua).frame(width: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title.uppercased()).font(blockFont(19)).foregroundStyle(.white)
                    Text(sub).font(.footnote).foregroundStyle(.white.opacity(0.6))
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.subheadline.weight(.bold)).foregroundStyle(.white.opacity(0.35))
            }
            .padding(.horizontal, 14).padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
    }
}

#if DEBUG
final class PortalLog: NSObject, WKScriptMessageHandler {
    static let script = """
    (function(){var send=function(o){try{window.webkit.messageHandlers.plog.postMessage(JSON.stringify(o));}catch(e){}};
    var of=window.fetch;window.fetch=function(i,o){var u=(typeof i==='string')?i:(i&&i.url)||'';var m=(o&&o.method)||(i&&i.method)||'GET';var b=(o&&typeof o.body==='string')?o.body.slice(0,400):'';
    return of.apply(this,arguments).then(function(r){try{if(/apiv/.test(u)){r.clone().text().then(function(t){send({m:m,u:u,s:r.status,b:b,t:t.slice(0,1500)});});}}catch(e){}return r;});};
    var oo=XMLHttpRequest.prototype.open,os=XMLHttpRequest.prototype.send;
    XMLHttpRequest.prototype.open=function(m,u){this.__m=m;this.__u=u;return oo.apply(this,arguments);};
    XMLHttpRequest.prototype.send=function(b){var x=this;x.addEventListener('load',function(){try{if(/apiv/.test(x.__u)){send({m:x.__m,u:x.__u,s:x.status,b:(typeof b==='string')?b.slice(0,400):'',t:String(x.responseText||'').slice(0,1500)});}}catch(e){}});return os.apply(this,arguments);};})();
    """
    func userContentController(_ c: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let line = message.body as? String,
              let dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first else { return }
        let url = dir.appending(path: "portal-log.txt")
        if let h = try? FileHandle(forWritingTo: url) { h.seekToEndOfFile(); h.write(Data((line + "\n").utf8)); try? h.close() }
        else { try? Data((line + "\n").utf8).write(to: url) }
    }
}
#endif
