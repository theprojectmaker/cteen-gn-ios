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
    /// Events and the live contest read from the CTeen website.
    var portalEvents: [EventItem] = []
    var portalContest: PortalContest?
    var loading = false
    var failed = false

    /// Who is using this phone. Saved on the phone; the name and grade go to the server only with a sign-up.
    var me = Me.load() { didSet { me.save() } }
    /// How many are going, per sign-up list.
    var goingCount: [String: Int] = [:]
    /// The `-demoPopup` sample has been closed (debug only).
    var popupDemoDone = false
    var showAccount = false
    /// The confirmation on screen right now, if any.
    var toast: Toast?
    /// Set to jump to another tab (a "See all" on Home).
    var goTo: AppTab?
    var showNotes = false
    /// Whether iPhone lets the app send notifications. nil = never asked.
    var notifyAllowed: Bool?
    var welcomeDemoDone = false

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

    // MARK: Jewish calendar (Shabbat times and holidays for a whole year)

    /// "2026-12-11" -> that day's holidays and times.
    var jewish: [String: [JewishItem]] = [:]
    private var jewishYears: Set<Int> = []

    /// Loads one year of Shabbat times and holidays. Saved on the phone, so each year downloads once.
    func loadJewishYear(_ year: Int) async {
        guard !jewishYears.contains(year) else { return }
        let file = URL.cachesDirectory.appending(path: "hebcal-\(year).json")
        var data = try? Data(contentsOf: file)
        if data == nil,
           let url = URL(string: "https://www.hebcal.com/hebcal?v=1&cfg=json&maj=on&min=on&mod=on&nx=on&ss=on&s=on&c=on&M=on&zip=11024&year=\(year)"),
           let (d, r) = try? await URLSession.shared.data(from: url), (r as? HTTPURLResponse)?.statusCode == 200 {
            data = d
            try? d.write(to: file, options: .atomic)
        }
        struct Hebcal: Decodable {
            struct Item: Decodable { let title: String; let date: String; let category: String; let subcat: String? }
            let items: [Item]
        }
        guard let data, let h = try? JSONDecoder().decode(Hebcal.self, from: data) else { return }
        var out = jewish
        for i in h.items {
            let kind: JewishItem.Kind
            switch (i.category, i.subcat) {
            case ("candles", _): kind = .candles
            case ("havdalah", _): kind = .havdalah
            case ("parashat", _): kind = .parsha
            case ("roshchodesh", _): kind = .roshChodesh
            case ("holiday", "shabbat"): kind = .parsha // a named Shabbat, not a holiday
            case ("holiday", _): kind = .holiday
            case ("zmanim", "fast"): kind = .fast
            default: continue
            }
            var time: String?
            if let t = i.date.split(separator: "T").dropFirst().first {
                let hm = t.prefix(5).split(separator: ":").compactMap { Int($0) }
                if hm.count == 2 { let p = When.clockParts((hour: hm[0], minute: hm[1])); time = "\(p.time) \(p.ampm)" }
            }
            let title = kind == .candles ? "Candle lighting" : kind == .havdalah ? "Havdalah" : i.title
            let item = JewishItem(kind: kind, title: title, time: time)
            let day = String(i.date.prefix(10))
            if !(out[day] ?? []).contains(item) { out[day, default: []].append(item) }
        }
        jewish = out
        jewishYears.insert(year)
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
            var body: [String: Any] = ["device": me.device]
            if let id = me.accountId, let token = me.token { body["id"] = id; body["token"] = token }
            _ = try await post("account/delete", body)
            var blank = Me.fresh()
            blank.seenPosts = me.seenPosts
            blank.welcomed = true
            blank.remindersOff = me.remindersOff
            me = blank
            await forgetWebsite()
            await loadCounts()
            return nil
        } catch let e as ServerError {
            return e.message
        } catch {
            return "Can't reach CTeen GN right now. Check your connection."
        }
    }

    struct ServerError: Error { let message: String }

    func post(_ path: String, _ body: [String: Any]) async throws -> [String: Any] {
        var req = URLRequest(url: Self.api.appending(path: path))
        req.httpMethod = "POST"
        req.timeoutInterval = 45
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

    var upcoming: [Occurrence] { Schedule.upcoming(allEvents) }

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
        let code = MinyanWords.code(raw)
        guard code.hasPrefix("@") else { return raw }
        let parts = code.dropFirst().split(separator: "+")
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
    /// The account on the chapter server, made the first time a challenge is joined (the photo wall needs one).
    var accountId: String?
    var token: String?
    /// Challenges joined.
    var joined: Set<String>?
    /// Notifications already looked at.
    var seenNotes: Set<String>?
    /// The first-launch welcome has been seen.
    var welcomed: Bool?
    /// Reminders turned off in the app (iPhone may still allow them).
    var remindersOff: Bool?
    /// Asked at sign-up, same as the Expo app: how old, and boy or girl ("boy" / "girl").
    var age: Int?
    var gender: String?
    /// Signed in to the CTeen website inside the app.
    var portalIn: Bool?
    /// The last leaders' pop-up this phone closed.
    var seenPopup: String?
    /// Answers to personal invitations: invitation id -> "yes" / "no".
    var inviteAnswers: [String: String]?
    /// Invitations swiped off Home (they stay on the Events tab until answered).
    var invitesHidden: Set<String>?

    static let ages = [12, 13, 14, 15, 16, 17, 18]
    /// "10th grade · 15 · Boy"
    var about: String {
        var parts = ["\(grade)th grade"]
        if let age { parts.append(age >= 18 ? "18+" : "\(age)") }
        if let g = gender, !g.isEmpty { parts.append(g.capitalized) }
        return parts.joined(separator: " · ")
    }

    static let grades = ["8", "9", "10", "11", "12"]
    private static let key = "cteengn.native.me"

    var hasProfile: Bool { name.trimmingCharacters(in: .whitespaces).count >= 2 && !grade.isEmpty }

    static func fresh() -> Me {
        Me(device: "d" + UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased().prefix(20))
    }

    static func load() -> Me {
        if let d = UserDefaults.standard.data(forKey: key), let m = try? JSONDecoder().decode(Me.self, from: d) { return m }
        // First launch: carry over the profile from the first CTeen GN app if this phone had it.
        let m = OldApp.me() ?? fresh()
        m.save()
        return m
    }

    func save() {
        if let d = try? JSONEncoder().encode(self) { UserDefaults.standard.set(d, forKey: Self.key) }
    }
}
