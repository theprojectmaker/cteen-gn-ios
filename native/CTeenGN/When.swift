import Foundation

// Dates and times, always in New York time (the chapter's), the way the Expo app reads them.

enum When {
    static let ny = TimeZone(identifier: "America/New_York")!

    static let cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = ny
        return c
    }()

    private static let dayFormat: DateFormatter = {
        let f = DateFormatter()
        f.calendar = cal
        f.timeZone = ny
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    /// "2026-12-10" -> midnight of that day in New York.
    static func day(_ s: String?) -> Date? {
        guard let s, !s.isEmpty else { return nil }
        return dayFormat.date(from: String(s.prefix(10)))
    }

    /// A day back to "2026-12-10".
    static func iso(_ d: Date) -> String { dayFormat.string(from: d) }

    static func startOfToday(_ now: Date = .now) -> Date { cal.startOfDay(for: now) }

    static func daysBetween(_ a: Date, _ b: Date) -> Int {
        cal.dateComponents([.day], from: cal.startOfDay(for: a), to: cal.startOfDay(for: b)).day ?? 0
    }

    private static let weekdays = ["SUN", "MON", "TUE", "WED", "THU", "FRI", "SAT"]
    private static let weekdayNames = ["SUNDAY", "MONDAY", "TUESDAY", "WEDNESDAY", "THURSDAY", "FRIDAY", "SATURDAY"]
    private static let months = ["JAN", "FEB", "MAR", "APR", "MAY", "JUN", "JUL", "AUG", "SEP", "OCT", "NOV", "DEC"]

    static func weekday(_ d: Date) -> String { weekdays[cal.component(.weekday, from: d) - 1] }
    static func weekdayName(_ d: Date) -> String { weekdayNames[cal.component(.weekday, from: d) - 1] }
    static func month(_ d: Date) -> String { months[cal.component(.month, from: d) - 1] }
    static func dayNumber(_ d: Date) -> Int { cal.component(.day, from: d) }

    /// "DEC 10", or "DEC 10–11", or "JAN 30–FEB 2".
    static func range(_ start: Date, _ end: Date) -> String {
        let a = "\(month(start)) \(dayNumber(start))"
        guard daysBetween(start, end) > 0 else { return a }
        if month(start) == month(end) { return "\(a)–\(dayNumber(end))" }
        return "\(a)–\(month(end)) \(dayNumber(end))"
    }

    /// The first clock time typed in a time field: "6:00pm", "10:00 AM", "7:30 AM & 9:00 AM".
    static func clock(_ text: String?) -> (hour: Int, minute: Int)? {
        guard let text, !text.isEmpty else { return nil }
        let re = try! NSRegularExpression(pattern: #"(\d{1,2})(?::(\d{2}))?\s*([ap])\.?\s*m"#, options: .caseInsensitive)
        let ns = text as NSString
        guard let m = re.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)) else { return nil }
        var h = Int(ns.substring(with: m.range(at: 1))) ?? 0
        let min = m.range(at: 2).location != NSNotFound ? Int(ns.substring(with: m.range(at: 2))) ?? 0 : 0
        let pm = ns.substring(with: m.range(at: 3)).lowercased() == "p"
        if h == 12 { h = 0 }
        if pm { h += 12 }
        guard h < 24, min < 60 else { return nil }
        return (h, min)
    }

    /// (6, 0) -> ("6:00", "PM")
    static func clockParts(_ c: (hour: Int, minute: Int)) -> (time: String, ampm: String) {
        let h12 = c.hour % 12 == 0 ? 12 : c.hour % 12
        return (String(format: "%d:%02d", h12, c.minute), c.hour < 12 ? "AM" : "PM")
    }

    /// "THU, DEC 10"
    static func todayLine(_ now: Date = .now) -> String {
        "\(weekday(now)), \(month(now)) \(dayNumber(now))"
    }

    /// "29 Kislev"
    static func hebrewDate(_ now: Date = .now) -> String {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .hebrew)
        f.timeZone = ny
        f.locale = Locale(identifier: "en_US")
        f.dateFormat = "d MMMM"
        return f.string(from: now)
    }
}

/// One date an event happens on: a one-time event's own dates, or the next week of a weekly one.
struct Occurrence: Identifiable, Hashable {
    let event: EventItem
    let start: Date
    let end: Date
    var id: String { event.id }

    var clock: (hour: Int, minute: Int)? { When.clock(event.time) }

    /// The sign-up list this date belongs to: the event's own, or one per week for a weekly event ("id@2026-12-13").
    var rsvpKey: String { event.isWeekly ? "\(event.id)@\(When.iso(start))" : event.id }

    /// When it starts, to the minute, if a time was typed.
    var startsAt: Date? {
        guard let c = clock else { return nil }
        return When.cal.date(bySettingHour: c.hour, minute: c.minute, second: 0, of: start)
    }

    /// Over: past its last day, or (one-day events with a time) three hours after it started.
    func isOver(_ now: Date) -> Bool {
        if When.daysBetween(end, now) > 0 { return true }
        if When.daysBetween(start, end) == 0, let s = startsAt { return now > s.addingTimeInterval(3 * 3600) }
        return false
    }

    /// "THU, DEC 10–11"
    var dayText: String { "\(When.weekday(start)), \(When.range(start, end))" }

    /// "TONIGHT", "TOMORROW", "THIS SUNDAY", "HAPPENING NOW"... or nothing when it is far off.
    func tag(_ now: Date) -> String {
        let away = When.daysBetween(now, start)
        if away < 0 { return "HAPPENING NOW" }
        if away == 0 {
            if let s = startsAt, now >= s { return "HAPPENING NOW" }
            if let c = clock, c.hour >= 17 { return "TONIGHT" }
            return "TODAY"
        }
        if away == 1 { return "TOMORROW" }
        if away < 7 { return "THIS \(When.weekdayName(start))" }
        if away < 14 { return "NEXT \(When.weekdayName(start))" }
        return ""
    }

    /// The big time on the ticket: "6:00" + "PM", whatever was typed, or the date.
    var bigTime: (text: String, ampm: String) {
        if let c = clock { let p = When.clockParts(c); return (p.time, p.ampm) }
        let typed = (event.time ?? "").trimmingCharacters(in: .whitespaces)
        if !typed.isEmpty { return (typed.uppercased(), "") }
        return ("\(When.month(start)) \(When.dayNumber(start))", "")
    }
}

enum Schedule {
    /// Every event still to come, soonest first. A weekly event shows its next date.
    static func upcoming(_ events: [EventItem], now: Date = .now) -> [Occurrence] {
        var out: [Occurrence] = []
        for e in events {
            guard let start = When.day(e.start) else { continue }
            let end = max(start, When.day(e.end) ?? start)
            var o = Occurrence(event: e, start: start, end: end)
            if e.isWeekly {
                let until = When.day(e.repeatUntil)
                var guardCount = 0
                while o.isOver(now), guardCount < 520 {
                    let s = When.cal.date(byAdding: .day, value: 7, to: o.start)!
                    let en = When.cal.date(byAdding: .day, value: 7, to: o.end)!
                    o = Occurrence(event: e, start: s, end: en)
                    guardCount += 1
                }
                if let until, o.start > until { continue }
            }
            if o.isOver(now) { continue }
            out.append(o)
        }
        return out.sorted(by: soonerFirst)
    }

    static func soonerFirst(_ a: Occurrence, _ b: Occurrence) -> Bool {
        if a.start != b.start { return a.start < b.start }
        return (a.startsAt ?? .distantFuture) < (b.startsAt ?? .distantFuture)
    }

    /// The Home carousel: the soonest event first, then Featured ones, then by date. Up to three.
    static func carousel(_ list: [Occurrence]) -> [Occurrence] {
        guard let first = list.first else { return [] }
        let rest = list.dropFirst().sorted { a, b in
            let pa = a.event.priority == true, pb = b.event.priority == true
            if pa != pb { return pa }
            return soonerFirst(a, b)
        }
        return Array(([first] + rest).prefix(3))
    }
}
