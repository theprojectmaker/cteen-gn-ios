import Foundation
import Observation

// Reads the chapter's content and this week's Shabbat times, and keeps who you are (first name and grade)
// and your event sign-ups. Sign-ups go to the chapter server, the same lists the current app writes to.

@MainActor
@Observable
final class Store {
    static let api = URL(string: "https://cteen-gn.pages.dev/api")!
    static let shareLightURL = URL(string: "https://myportal.cteen.com/contest?chapter=97ff22c9-e354-4a0e-8d95-0e98c2e14f26")!
    static let shareLightUntil = "2026-12-31"

    /// Starts from the copy saved last time, so the app opens with content at once and refreshes behind it.
    var content = Store.savedContent() ?? ChapterContent()
    var shabbat: ShabbatTimes?
    var loading = false
    var failed = false

    /// Who is using this phone. Saved on the phone; the name and grade go to the server only with a sign-up.
    var me = Me.load() { didSet { me.save() } }
    /// How many are going, per sign-up list.
    var goingCount: [String: Int] = [:]
    var showAccount = false

    func load() async {
        loading = true
        defer { loading = false }
        async let c: Void = loadContent()
        async let s: Void = loadShabbat()
        async let g: Void = loadCounts()
        _ = await (c, s, g)
    }

    private func loadContent() async {
        do {
            var req = URLRequest(url: Self.api.appending(path: "content"))
            req.timeoutInterval = 10
            let (data, _) = try await URLSession.shared.data(for: req)
            content = try JSONDecoder().decode(ChapterContent.self, from: data)
            failed = false
            try? data.write(to: Self.contentFile, options: .atomic)
            if me.seenPosts == nil { markFeedSeen() } // first run: nothing counts as new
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

    private static let contentFile = URL.cachesDirectory.appending(path: "content.json")

    private static func savedContent() -> ChapterContent? {
        guard let d = try? Data(contentsOf: contentFile) else { return nil }
        return try? JSONDecoder().decode(ChapterContent.self, from: d)
    }

    /// The rabbi's live banner, while it is on.
    var liveAlert: LiveAlert? { content.alert.flatMap { $0.isLive() ? $0 : nil } }

    /// Posts added since the Feed tab was last opened.
    var unreadPosts: Int {
        guard let seen = me.seenPosts else { return 0 }
        return content.posts.filter { !seen.contains($0.id) }.count
    }

    func markFeedSeen() {
        let ids = Set(content.posts.map(\.id))
        if me.seenPosts != ids, !ids.isEmpty || me.seenPosts == nil { me.seenPosts = ids }
    }

    private func loadCounts() async {
        struct Counts: Decodable { let counts: [String: Int] }
        guard let (data, _) = try? await URLSession.shared.data(from: Self.api.appending(path: "events/counts")),
              let c = try? JSONDecoder().decode(Counts.self, from: data) else { return }
        goingCount = c.counts
    }

    // MARK: sign-ups

    func isGoing(_ o: Occurrence) -> Bool { me.going.contains(o.rsvpKey) }

    /// Events you signed up for that are still to come.
    var mySignups: [Occurrence] { upcoming.filter(isGoing) }

    /// Sign up for an event, or take the sign-up back. Returns what went wrong, or nil when it worked.
    func signup(_ o: Occurrence, on: Bool) async -> String? {
        var body: [String: String] = ["device": me.device, "name": me.name, "grade": me.grade]
        if o.event.isWeekly { body["date"] = When.iso(o.start) }
        do {
            let r = try await post("events/\(o.event.id)/\(on ? "signup" : "cancel")", body)
            if on { me.going.insert(o.rsvpKey) } else { me.going.remove(o.rsvpKey) }
            if let n = r["count"] as? Int { goingCount[o.rsvpKey] = n }
            return nil
        } catch let e as ServerError {
            return e.message
        } catch {
            return "Can't reach CTeen GN right now. Check your connection."
        }
    }

    /// Removes this phone's sign-ups from the server and forgets the name and grade.
    func deleteMyData() async -> String? {
        do {
            _ = try await post("account/delete", ["device": me.device])
            var blank = Me.fresh()
            blank.seenPosts = me.seenPosts
            me = blank
            await loadCounts()
            return nil
        } catch let e as ServerError {
            return e.message
        } catch {
            return "Can't reach CTeen GN right now. Check your connection."
        }
    }

    struct ServerError: Error { let message: String }

    private func post(_ path: String, _ body: [String: String]) async throws -> [String: Any] {
        var req = URLRequest(url: Self.api.appending(path: path))
        req.httpMethod = "POST"
        req.timeoutInterval = 30
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, res) = try await URLSession.shared.data(for: req)
        let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        if let http = res as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw ServerError(message: obj["error"] as? String ?? "Something went wrong. Try again.")
        }
        return obj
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

/// What this phone remembers about its owner: a random id for the phone, first name, grade, and sign-ups.
struct Me: Codable, Equatable {
    var device: String
    var name = ""
    var grade = ""
    var going: Set<String> = []
    /// Feed posts already seen (nil until the first load, so nothing shows as new on day one).
    var seenPosts: Set<String>?

    static let grades = ["8", "9", "10", "11", "12"]
    private static let key = "cteengn.native.me"

    var hasProfile: Bool { name.trimmingCharacters(in: .whitespaces).count >= 2 && !grade.isEmpty }

    static func fresh() -> Me {
        Me(device: "d" + UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased().prefix(20))
    }

    static func load() -> Me {
        if let d = UserDefaults.standard.data(forKey: key), let m = try? JSONDecoder().decode(Me.self, from: d) { return m }
        let m = fresh()
        m.save()
        return m
    }

    func save() {
        if let d = try? JSONEncoder().encode(self) { UserDefaults.standard.set(d, forKey: Self.key) }
    }
}
