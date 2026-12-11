import Foundation
import Observation

// Reads the chapter's content and this week's Shabbat times. Read only: this preview never writes to the server.

@MainActor
@Observable
final class Store {
    static let api = URL(string: "https://cteen-gn.pages.dev/api")!
    static let shareLightURL = URL(string: "https://myportal.cteen.com/contest?chapter=97ff22c9-e354-4a0e-8d95-0e98c2e14f26")!
    static let shareLightUntil = "2026-12-31"

    var content = ChapterContent()
    var shabbat: ShabbatTimes?
    var loading = false
    var failed = false

    func load() async {
        loading = true
        defer { loading = false }
        async let c: Void = loadContent()
        async let s: Void = loadShabbat()
        _ = await (c, s)
    }

    private func loadContent() async {
        do {
            var req = URLRequest(url: Self.api.appending(path: "content"))
            req.timeoutInterval = 10
            let (data, _) = try await URLSession.shared.data(for: req)
            content = try JSONDecoder().decode(ChapterContent.self, from: data)
            failed = false
        } catch {
            if content.events.isEmpty { failed = true }
        }
    }

    private func loadShabbat() async {
        struct Hebcal: Decodable {
            struct Item: Decodable { let title: String; let category: String }
            let items: [Item]
        }
        guard let url = URL(string: "https://www.hebcal.com/shabbat?cfg=json&zip=11024&M=on") else { return }
        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            let h = try JSONDecoder().decode(Hebcal.self, from: data)
            func time(_ category: String) -> String? {
                guard let t = h.items.first(where: { $0.category == category })?.title,
                      let c = When.clock(t) else { return nil }
                let p = When.clockParts(c)
                return "\(p.time) \(p.ampm)"
            }
            let parsha = h.items.first(where: { $0.category == "parashat" })?.title
                .replacingOccurrences(of: "Parashat ", with: "")
            shabbat = ShabbatTimes(parsha: parsha, candles: time("candles"), havdalah: time("havdalah"))
        } catch {
            // the band simply stays hidden
        }
    }

    // MARK: what Home shows

    var upcoming: [Occurrence] { Schedule.upcoming(content.events) }

    var mainChallenge: Challenge? {
        let live = content.challenges.filter { $0.active == true }
        return live.first(where: { $0.id == "tefillin" }) ?? live.first
    }

    var weekly: [Occurrence] { Array(upcoming.filter { $0.event.isWeekly }.prefix(3)) }

    /// The newest posts, pinned first (not the food post).
    var latestPosts: [Post] {
        content.posts
            .filter { $0.kind != "Food" }
            .sorted { a, b in
                if (a.pinned == true) != (b.pinned == true) { return a.pinned == true }
                return (a.at ?? "") > (b.at ?? "")
            }
            .prefix(3)
            .map { $0 }
    }

    /// Every post for the Feed tab: pinned first, then newest.
    var allPosts: [Post] {
        content.posts.sorted { a, b in
            if (a.pinned == true) != (b.pinned == true) { return a.pinned == true }
            return (a.at ?? "") > (b.at ?? "")
        }
    }

    /// A minyan time as typed, or worked out from this week's Shabbat times ("@candles", "@havdalah+10").
    func minyanTime(_ raw: String?) -> String? {
        guard let raw = raw?.trimmingCharacters(in: .whitespaces), !raw.isEmpty else { return nil }
        guard raw.hasPrefix("@") else { return raw }
        let parts = raw.dropFirst().split(separator: "+")
        let base = parts.first.map(String.init) ?? ""
        let add = parts.count > 1 ? Int(parts[1]) ?? 0 : 0
        guard let from = base == "candles" ? shabbat?.candles : base == "havdalah" ? shabbat?.havdalah : nil,
              let c = When.clock(from) else { return nil }
        let total = c.hour * 60 + c.minute + add
        let p = When.clockParts((hour: (total / 60) % 24, minute: total % 60))
        return "\(p.time) \(p.ampm)"
    }

    var teenMinyan: String? {
        content.minyan?.shabbat?.first(where: { $0.label.localizedCaseInsensitiveContains("teen") })?.time
    }

    var showShareLight: Bool {
        let f = DateFormatter()
        f.timeZone = When.ny
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: .now) <= Self.shareLightUntil
    }
}
