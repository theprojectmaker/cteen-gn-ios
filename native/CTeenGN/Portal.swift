import SwiftUI
import WebKit

// What the app reads from the CTeen website (myportal.cteen.com) so it shows up natively:
//  - the website's events, which are public, go straight into the Events tab and the calendar;
//  - the live contest (a photo challenge like Share the Light), which needs the teen's own sign-in,
//    is asked for through the signed-in browser the app already keeps.

/// A contest running on the CTeen website.
struct PortalContest: Equatable {
    let id: String
    let title: String
    let status: String

    /// Anything the website has not closed.
    var live: Bool { !["ended", "closed", "draft", "archived", "cancelled"].contains(status.lowercased()) }
    /// The contest's own page, where photos are uploaded.
    var page: URL { URL(string: "https://myportal.cteen.com/contest?chapter=\(Portal.chapter)")! }
}

enum Portal {
    // CTeen's ids on the website, the same ones its own pages send.
    static let network = "fa25d413-e7f9-420a-841f-4e903657580d"
    static let shop = "41c701cb-45e9-411e-8073-8ce767c0cb13"
    /// Great Neck, NY.
    static let chapter = "97ff22c9-e354-4a0e-8d95-0e98c2e14f26"
    static let origin = URL(string: "https://myportal.cteen.com")!

    /// The website's event list, as the app's own kind of event. No sign-in needed.
    static func events() async -> [EventItem]? {
        var req = URLRequest(url: origin.appending(path: "apiv4/shop/public/catalog/list"))
        req.httpMethod = "POST"
        req.timeoutInterval = 30
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let body: [String: Any] = [
            "filters": ["shopIds": [shop], "itemTypes": ["event"], "communityId": chapter, "forNetworkId": network],
            "pageParams": ["limit": 60],
        ]
        req.httpBody = try? JSONSerialization.data(withJSONObject: body)
        guard let (data, res) = try? await URLSession.shared.data(for: req),
              (res as? HTTPURLResponse)?.statusCode == 200,
              let list = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return nil }
        return list.compactMap { o in
            guard let id = o["uuid"] as? String, let name = o["name"] as? String,
                  let start = o["programStartDate"] as? String, start.count >= 10,
                  (o["status"] as? String ?? "published") == "published" else { return nil }
            let slug = o["slug"] as? String ?? ""
            var e = EventItem(id: "portal-" + id, title: name, start: String(start.prefix(10)))
            if let end = o["programEndDate"] as? String, end.count >= 10, end.prefix(10) != start.prefix(10) { e.end = String(end.prefix(10)) }
            if let p = o["locationLabel"] as? String, !p.isEmpty { e.place = p }
            if let p = o["priceDisplayText"] as? String, !p.isEmpty { e.price = p }
            if let photo = (o["photos"] as? [String])?.first, !photo.isEmpty { e.cover = photo }
            e.scope = "intl"
            if !slug.isEmpty { e.url = origin.appending(path: "events/\(slug)").absoluteString }
            // "male" / "female" when the trip is for boys or for girls only.
            e.onlyFor = o["limitedGender"] as? String
            return e
        }
    }
}

/// A hidden page on the CTeen website. Questions that need the teen's sign-in are asked from inside it,
/// so they use the very login the in-app browser made. Nothing but the answer leaves the page.
@MainActor
final class PortalBridge: NSObject, WKNavigationDelegate {
    static let shared = PortalBridge()
    private var view: WKWebView?
    private var waiting: [CheckedContinuation<Void, Never>] = []
    private var ready = false

    private static let ask = """
    var H = {'content-type': 'application/json'};
    try {
      var tok = null;
      var jwt = function(v){ try { var o = JSON.parse(v); return o && typeof o.token === 'string' && o.token.split('.').length === 3 ? o.token : null; } catch(e) { return null; } };
      tok = jwt(localStorage.getItem('merkos-sdk-session'));
      for (var i = 0; i < localStorage.length && !tok; i++) { tok = jwt(localStorage.getItem(localStorage.key(i))); }
      if (tok) { H.authorization = 'Bearer ' + tok; }
    } catch (e) {}
    var r = await fetch(path, {method: 'GET', credentials: 'include', headers: H});
    return {status: r.status, text: await r.text()};
    """

    private func page() async -> WKWebView {
        if view == nil {
            let c = WKWebViewConfiguration()
            c.websiteDataStore = .default()
            let v = WKWebView(frame: .zero, configuration: c)
            v.navigationDelegate = self
            view = v
            // Any small page on the website will do as the place to ask from.
            v.load(URLRequest(url: Portal.origin.appending(path: "robots.txt")))
        }
        if !ready { await withCheckedContinuation { waiting.append($0) } }
        return view!
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { done() }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { done() }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { done() }
    private func done() {
        ready = true
        let w = waiting; waiting = []
        w.forEach { $0.resume() }
    }

    /// GET a path on the website as the signed-in teen. nil when it can't be reached.
    func get(_ path: String) async -> (status: Int, json: Any?)? {
        let v = await page()
        guard let r = try? await v.callAsyncJavaScript(Self.ask, arguments: ["path": path], in: nil, contentWorld: .page) as? [String: Any],
              let status = r["status"] as? Int else { return nil }
        let text = r["text"] as? String ?? ""
        return (status, try? JSONSerialization.jsonObject(with: Data(text.utf8)))
    }
}

extension Store {
    /// Events from the chapter and from the CTeen website, without doubles.
    var allEvents: [EventItem] {
        let mine = content.events
        let links = Set(mine.compactMap { $0.url?.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "/")) })
        let intlDays = Set(mine.filter { $0.scope == "intl" }.map(\.start))
        let want = me.gender == "boy" ? "male" : me.gender == "girl" ? "female" : nil
        let extra = portalEvents.filter { e in
            // The rabbi already listed it (same page, or an international event starting the same day).
            if let u = e.url?.lowercased(), links.contains(u) { return false }
            if intlDays.contains(e.start) { return false }
            // Boys' and girls' trips: show the one that fits, or both when the app doesn't know.
            if let only = e.onlyFor, !only.isEmpty, let want, only != want { return false }
            return true
        }
        return mine + extra
    }

    func loadPortal() async {
        if let list = await Portal.events() { portalEvents = list }
        await loadContest()
    }

    /// The contest running on the website right now, if the teen is signed in there.
    func loadContest() async {
        #if DEBUG
        // `-demoContest` at launch shows the contest card without a live contest (for checking the look).
        if ProcessInfo.processInfo.arguments.contains("-demoContest") {
            portalContest = PortalContest(id: "demo", title: "Share the Light", status: "active"); return
        }
        #endif
        guard me.portalIn == true else { portalContest = nil; return }
        guard let r = await PortalBridge.shared.get("/apiv4/shop/me/contests/active?networkId=\(Portal.network)") else { return }
        #if DEBUG
        // What the website answered, for checking (Caches/contest.txt).
        if let dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first {
            try? "\(r.status) \(String(describing: r.json))".write(to: dir.appending(path: "contest.txt"), atomically: true, encoding: .utf8)
        }
        #endif
        if r.status == 401 { me.portalIn = false; portalContest = nil; return }
        guard r.status == 200, let c = (r.json as? [String: Any])?["contest"] as? [String: Any],
              let id = c["itemId"] as? String else { portalContest = nil; return }
        portalContest = PortalContest(id: id, title: c["title"] as? String ?? "CTeen contest", status: c["status"] as? String ?? "")
    }
}

/// "Live on CTeen": the website's contest, one tap from uploading a photo.
struct ContestCard: View {
    let contest: PortalContest
    @Environment(\.openURL) private var openURL

    var body: some View {
        Button { openURL(contest.page) } label: {
            HStack(spacing: 14) {
                Image(systemName: "camera.fill").font(.system(size: 20, weight: .bold)).foregroundStyle(Brand.ink)
                    .frame(width: 52, height: 52).background(Brand.orange)
                VStack(alignment: .leading, spacing: 3) {
                    Text("LIVE ON CTEEN").font(blockFont(14)).foregroundStyle(Brand.orange).kerning(1)
                    Text(contest.title.uppercased()).font(blockFont(24)).foregroundStyle(.white)
                        .lineLimit(2).multilineTextAlignment(.leading)
                    Text("Upload your photo. It goes straight to the CTeen website.")
                        .font(.footnote).foregroundStyle(.white.opacity(0.65)).multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.subheadline.weight(.bold)).foregroundStyle(.white.opacity(0.4))
            }
            .padding(14)
            .background(Brand.panel)
            .overlay(alignment: .leading) { Rectangle().fill(Brand.orange).frame(width: 4) }
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel("Live on CTeen: \(contest.title). Upload your photo.")
    }
}
