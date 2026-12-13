import Foundation

// The same content the Expo app reads from https://cteen-gn.pages.dev/api/content.
// Every field the leader panel can leave empty is optional, so a missing field never breaks the app.

struct ChapterContent: Decodable {
    var events: [EventItem] = []
    var challenges: [Challenge] = []
    var posts: [Post] = []
    var minyan: Minyan?
    var info: [InfoItem] = []
    var alert: LiveAlert?
    var popup: Popup?
    var invites: [Invite] = []

    enum CodingKeys: String, CodingKey { case events, challenges, posts, minyan, info, alert, popup, invites }

    init() {}
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        events = (try? c.decode([EventItem].self, forKey: .events)) ?? []
        challenges = (try? c.decode([Challenge].self, forKey: .challenges)) ?? []
        posts = (try? c.decode([Post].self, forKey: .posts)) ?? []
        minyan = try? c.decode(Minyan.self, forKey: .minyan)
        info = (try? c.decode([InfoItem].self, forKey: .info)) ?? []
        alert = try? c.decode(LiveAlert.self, forKey: .alert)
        popup = try? c.decode(Popup.self, forKey: .popup)
        invites = (try? c.decode([Invite].self, forKey: .invites)) ?? []
    }
}

struct EventItem: Decodable, Identifiable, Hashable {
    let id: String
    let title: String
    let start: String
    var end: String?
    var time: String?
    var place: String?
    var price: String?
    var about: String?
    var image: String?
    var poster: String?
    var cover: String?
    var fullPoster: Bool?
    var signup: String?
    var url: String?
    var payUrl: String?
    var `repeat`: String?
    var repeatUntil: String?
    var priority: Bool?
    var scope: String?
    var photos: [String]?
    var showGoing: Bool?
    /// From the CTeen website: "male" or "female" when a trip is for boys or for girls only.
    var onlyFor: String?

    var isWeekly: Bool { `repeat` == "weekly" }
    var signsUpInApp: Bool { signup == "app" }

    /// The leader chose "Poster only": the flyer fills the Home card with just a button under it.
    var posterOnly: Bool { fullPoster == true && !(cover ?? "").isEmpty }

    /// The event's main picture: a leader's cover photo, a poster, or one of the pictures bundled with the app.
    var picture: Picture? {
        if let cover, !cover.isEmpty, let u = URL(string: cover) { return .remote(u, poster: fullPoster == true) }
        if let poster, !poster.isEmpty, let u = URL(string: poster) { return .remote(u, poster: true) }
        if let image, !image.isEmpty { return .bundled(image) }
        return nil
    }

    enum Picture: Hashable {
        case remote(URL, poster: Bool)
        case bundled(String)
    }
}

struct Challenge: Decodable, Identifiable, Hashable {
    let id: String
    let title: String
    var every: String?
    var goal: Int?
    var about: String?
    var active: Bool?
    var photo: Bool?
    var rewards: [Reward]?

    struct Reward: Decodable, Hashable {
        var at: Int?
        var prize: String?
    }

    /// "30 Day Tefillin Challenge" -> "Tefillin Challenge"
    var shortTitle: String {
        let trimmed = title.replacingOccurrences(of: #"^\s*\d+[\s-]*(day|week)s?\s+"#, with: "", options: [.regularExpression, .caseInsensitive])
        return trimmed.isEmpty ? title : trimmed
    }

    /// "Luxury EZRI backpack (valued at $300)" -> ("Luxury EZRI backpack", "(valued at $300)")
    var prize: (main: String, detail: String)? {
        guard let p = rewards?.last?.prize, !p.isEmpty else { return nil }
        if let r = p.range(of: #"\s*\([^()]*\)\s*$"#, options: .regularExpression) {
            return (String(p[..<r.lowerBound]), p[r].trimmingCharacters(in: .whitespaces))
        }
        return (p, "")
    }
}

struct Post: Decodable, Identifiable, Hashable {
    let id: String
    let title: String
    var kind: String?
    var pinned: Bool?
    var body: String?
    var photos: [String]?
    var at: String?
}

/// The rabbi's live banner ("Bus leaves at 5"), shown at the top of Home while it is on.
struct LiveAlert: Decodable, Hashable {
    var id: String?
    var on: Bool?
    var title: String?
    var text: String?
    var until: String?

    func isLive(_ now: Date = .now) -> Bool {
        guard on == true, !(title ?? "").isEmpty || !(text ?? "").isEmpty else { return false }
        guard let until, !until.isEmpty else { return true }
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let end = f.date(from: until) ?? ISO8601DateFormatter().date(from: until)
        return end.map { $0 > now } ?? true
    }
}

/// A card on the Chapter tab ("Where we meet", "Who runs it").
struct InfoItem: Decodable, Identifiable, Hashable {
    let id: String
    var icon: String?
    var title: String
    var body: String?
}

struct Minyan: Decodable, Hashable {
    var shabbat: [Row]?
    var weekday: [Row]?
    var note: String?
    struct Row: Decodable, Hashable {
        var label: String
        var time: String?
    }
}

/// This week's Shabbat times, from Hebcal for Great Neck (11024), like the Expo app.
struct ShabbatTimes: Hashable {
    var parsha: String?
    var candles: String?
    var havdalah: String?
}

/// One line of the Jewish calendar for a day: a holiday, the parsha, candle lighting, Havdalah, a fast's start or end.
/// From Hebcal for Great Neck (11024).
struct JewishItem: Hashable, Identifiable {
    enum Kind { case holiday, parsha, candles, havdalah, roshChodesh, fast }
    let kind: Kind
    let title: String
    /// "4:09 PM", when the line has a clock time.
    let time: String?
    var id: String { "\(title)|\(time ?? "")" }
}

/// Where a pop-up or a banner leads: an event, a challenge or a Feed post.
struct Target: Decodable, Hashable {
    var type: String?
    var id: String?
}

/// The leaders' pop-up card, shown once per phone each time a leader saves a new one.
struct Popup: Decodable, Hashable {
    var on: Bool?
    var id: String?
    var title: String?
    var body: String?
    var button: String?
    var image: String?
    var more: String?
    var target: Target?

    var live: Bool { on == true && !((title ?? "").isEmpty && (image ?? "").isEmpty) }
}

/// A personal invitation from the rabbi ("{name}, come to ..."), answered with yes or no.
struct Invite: Decodable, Identifiable, Hashable {
    let id: String
    var on: Bool?
    var title: String
    var message: String?
    var details: String?
    var eventId: String?
    var image: String?
    /// "all", "boys" or "girls"
    var audience: String?
    /// Last day it shows, "2026-12-20", or empty.
    var until: String?
    /// The rabbi asked for reminders until it is answered (on unless he turned it off).
    var remind: Bool?

    /// The made-up one `-demoInvite` shows. Its answers never leave the phone.
    static let demoId = "sample"
}
