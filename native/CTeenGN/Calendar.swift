import SwiftUI

// Calendar tab: a month grid of chapter events. Tap a day to see what is on.

extension Schedule {
    /// Every date an event falls on between two days (weekly events repeat), keyed by "yyyy-MM-dd".
    static func byDay(_ events: [EventItem], from: Date, to: Date) -> [String: [Occurrence]] {
        var out: [String: [Occurrence]] = [:]
        for e in events {
            guard let start = When.day(e.start) else { continue }
            let end = max(start, When.day(e.end) ?? start)
            var o = Occurrence(event: e, start: start, end: end)
            let until = e.isWeekly ? (When.day(e.repeatUntil) ?? to) : end
            var n = 0
            while o.start <= to, o.start <= until, n < 600 {
                if o.end >= from {
                    var d = max(o.start, from)
                    while d <= min(o.end, to) {
                        out[When.iso(d), default: []].append(o)
                        d = When.cal.date(byAdding: .day, value: 1, to: d)!
                    }
                }
                guard e.isWeekly else { break }
                o = Occurrence(event: e,
                               start: When.cal.date(byAdding: .day, value: 7, to: o.start)!,
                               end: When.cal.date(byAdding: .day, value: 7, to: o.end)!)
                n += 1
            }
        }
        return out.mapValues { $0.sorted(by: soonerFirst) }
    }
}

struct CalendarView: View {
    @Environment(Store.self) private var store
    /// First day of the month on screen.
    @State private var month = CalendarView.monthStart(.now)
    @State private var picked = When.startOfToday()
    @State private var openEvent: Occurrence?
    /// The blue tile's flight: where it was, where it is going, and how far along (0 to 1).
    @State private var swarmFrom = 0
    @State private var swarmTo: Int?
    @State private var swarm: Double = 1
    /// The squares have (nearly) arrived, so the day under them can switch to dark text.
    @State private var landed = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// A day's place in its month's grid, counted left to right, top to bottom.
    private static func slot(_ d: Date) -> Int {
        When.cal.component(.weekday, from: monthStart(d)) - 1 + When.dayNumber(d) - 1
    }

    private func fly(from old: Int, to slot: Int) {
        var still = Transaction(); still.disablesAnimations = true
        withTransaction(still) { swarmFrom = old; swarmTo = slot; swarm = reduceMotion ? 1 : 0 }
        guard !reduceMotion, old != slot else { swarm = 1; landed = true; return }
        withTransaction(still) { landed = false }
        var seconds = 0.55
        #if DEBUG
        // `-slowPixels` at launch stretches it out so it can be looked at.
        if ProcessInfo.processInfo.arguments.contains("-slowPixels") { seconds = 8 }
        #endif
        DispatchQueue.main.async { withAnimation(.easeInOut(duration: seconds)) { swarm = 1 } }
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds * 0.72) {
            if swarmTo == slot { withAnimation(.easeOut(duration: 0.12)) { landed = true } }
        }
    }

    private static func monthStart(_ d: Date) -> Date {
        When.cal.date(from: When.cal.dateComponents([.year, .month], from: d))!
    }

    private static let titleFormat: DateFormatter = {
        let f = DateFormatter()
        f.timeZone = When.ny
        f.locale = Locale(identifier: "en_US")
        f.dateFormat = "MMMM yyyy"
        return f
    }()

    var body: some View {
        let count = When.cal.range(of: .day, in: .month, for: month)!.count
        let last = When.cal.date(byAdding: .day, value: count - 1, to: month)!
        let days = Schedule.byDay(store.content.events, from: month, to: last)
        let lead = When.cal.component(.weekday, from: month) - 1
        let today = When.startOfToday()
        let onPicked = days[When.iso(picked)] ?? []
        let jewishPicked = store.jewish[When.iso(picked)] ?? []
        let year = When.cal.component(.year, from: month)

        StampPage(title: "Calendar") {
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 8) {
                    Text(Self.titleFormat.string(from: month).uppercased())
                        .font(blockFont(30)).foregroundStyle(.white)
                    Spacer(minLength: 0)
                    if month != Self.monthStart(today) {
                        Button { go(to: Self.monthStart(today), days: nil) } label: {
                            Text("TODAY").font(blockFont(15)).foregroundStyle(Brand.ink)
                                .padding(.horizontal, 10).frame(height: 36).background(Brand.orange)
                        }
                        .buttonStyle(PressStyle())
                    }
                    arrow("chevron.left", "Previous month") { step(-1) }
                    arrow("chevron.right", "Next month") { step(1) }
                }

                VStack(spacing: 6) {
                    HStack(spacing: 4) {
                        ForEach(Array(["S", "M", "T", "W", "T", "F", "S"].enumerated()), id: \.offset) { _, d in
                            Text(d).font(blockFont(14)).foregroundStyle(.white.opacity(0.45)).frame(maxWidth: .infinity)
                        }
                    }
                    .accessibilityHidden(true)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7), spacing: 4) {
                        // (the blue tile under the picked day is drawn by PickSwarm, behind the whole grid)
                        ForEach(Array(0..<lead).map { -1 - $0 }, id: \.self) { _ in Color.clear.frame(height: DayCell.height) }
                        ForEach(0..<count, id: \.self) { i in
                            let d = When.cal.date(byAdding: .day, value: i, to: month)!
                            let list = days[When.iso(d)] ?? []
                            let j = store.jewish[When.iso(d)] ?? []
                            let light = j.first { $0.kind == .candles } ?? j.first { $0.kind == .havdalah }
                            DayCell(number: i + 1, events: list.count, mine: list.contains(where: store.isGoing),
                                    time: light?.time?.replacingOccurrences(of: " AM", with: "").replacingOccurrences(of: " PM", with: ""),
                                    timeLabel: light.map { "\($0.title) \($0.time ?? "")" },
                                    holiday: j.contains { $0.kind == .holiday },
                                    isToday: d == today, picked: d == picked && landed, past: d < today) {
                                withAnimation(.snappy(duration: 0.2)) { picked = d }
                            }
                        }
                    }
                    .modifier(PickSwarm(progress: swarm, from: swarmFrom, to: swarmTo ?? Self.slot(picked)))
                }
                .padding(10)
                .background(Brand.panel, in: RoundedRectangle(cornerRadius: 6))
                .onChange(of: picked) { old, new in fly(from: Self.slot(old), to: Self.slot(new)) }
                .gesture(DragGesture(minimumDistance: 30).onEnded { g in
                    guard abs(g.translation.width) > abs(g.translation.height) * 1.5 else { return }
                    step(g.translation.width < 0 ? 1 : -1)
                })

                VStack(alignment: .leading, spacing: 10) {
                    Text(picked == today ? "TODAY · \(When.todayLine(picked))" : "\(When.weekdayName(picked)), \(When.month(picked)) \(When.dayNumber(picked))")
                        .font(blockFont(20)).foregroundStyle(Brand.orange)
                    if !jewishPicked.isEmpty { JewishPanel(items: jewishPicked) }
                    if onPicked.isEmpty && jewishPicked.isEmpty {
                        Text(days.isEmpty ? "Nothing on the calendar this month." : "Nothing on this day. Days with a dot have events.")
                            .font(.subheadline).foregroundStyle(.white.opacity(0.65))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(14)
                            .background(Brand.panel, in: RoundedRectangle(cornerRadius: 6))
                    } else {
                        ForEach(onPicked) { o in
                            Button { openEvent = o } label: { DayRow(occ: o) }.buttonStyle(PressStyle())
                        }
                    }
                }
            }
            .padding(.horizontal, 20)
            .sensoryFeedback(.selection, trigger: picked)
        }
        .sheet(item: $openEvent) { o in EventSheet(occ: o) }
        .task(id: year) { await store.loadJewishYear(year) }
    }

    private func arrow(_ icon: String, _ label: String, _ run: @escaping () -> Void) -> some View {
        Button(action: run) {
            Image(systemName: icon).font(.system(size: 15, weight: .black)).foregroundStyle(.white)
                .frame(width: 44, height: 36).background(Brand.panel)
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(label)
    }

    private func step(_ by: Int) {
        let m = When.cal.date(byAdding: .month, value: by, to: month)!
        let count = When.cal.range(of: .day, in: .month, for: m)!.count
        let last = When.cal.date(byAdding: .day, value: count - 1, to: m)!
        go(to: m, days: Schedule.byDay(store.content.events, from: m, to: last))
    }

    /// Opens a month on today (if it is this month), else its first day with an event, else the 1st.
    private func go(to m: Date, days: [String: [Occurrence]]?) {
        let today = When.startOfToday()
        withAnimation(.snappy(duration: 0.25)) {
            month = m
            if m == Self.monthStart(today) { picked = today }
            else if let first = days?.keys.sorted().first, let d = When.day(first) { picked = d }
            else { picked = m }
        }
    }
}

private struct DayCell: View {
    let number: Int
    let events: Int
    let mine: Bool
    /// Candle lighting or Havdalah that day, "4:09".
    let time: String?
    let timeLabel: String?
    let holiday: Bool
    let isToday: Bool
    static let height: CGFloat = 58
    let picked: Bool
    let past: Bool
    let tap: () -> Void
    var body: some View {
        Button(action: tap) {
            VStack(spacing: 2) {
                Text("\(number)").font(blockFont(19))
                    .foregroundStyle(picked ? Brand.ink : isToday ? Brand.orange : .white.opacity(past ? 0.4 : 0.9))
                Text(time ?? " ").font(blockFont(12).monospacedDigit())
                    .foregroundStyle(picked ? Brand.ink : Brand.orange)
                    .opacity(past && !picked ? 0.5 : 1)
                    .lineLimit(1).minimumScaleFactor(0.8)
                HStack(spacing: 3) {
                    ForEach(0..<min(events, 3), id: \.self) { _ in
                        Rectangle().fill(picked ? Brand.ink : mine ? Brand.orange : Brand.aqua).frame(width: 5, height: 5)
                    }
                }
                .frame(height: 5)
                .opacity(past && !picked ? 0.5 : 1)
            }
            .frame(maxWidth: .infinity).frame(height: Self.height)
            .overlay(alignment: .top) {
                // A holiday: a thin orange rule over the day.
                if holiday && !picked { Rectangle().fill(Brand.orange.opacity(past ? 0.4 : 1)).frame(height: 2).padding(.horizontal, 6) }
            }
            .overlay { if isToday && !picked { Rectangle().strokeBorder(Brand.orange, lineWidth: 2) } }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(number)\(isToday ? ", today" : "")\(holiday ? ", holiday" : "")\(timeLabel.map { ", \($0)" } ?? "")\(events > 0 ? ", \(events) event\(events == 1 ? "" : "s")" : "")")
        .accessibilityAddTraits(picked ? .isSelected : [])
    }
}

/// The Jewish calendar for the picked day: holidays and the parsha on top, then the times.
private struct JewishPanel: View {
    let items: [JewishItem]
    var body: some View {
        let names = items.filter { $0.time == nil || $0.kind == .holiday }
        let times = items.filter { $0.time != nil && $0.kind != .holiday }
        VStack(alignment: .leading, spacing: 0) {
            ForEach(names) { n in
                Text(n.title.uppercased()).font(blockFont(n.kind == .holiday ? 20 : 16))
                    .foregroundStyle(n.kind == .holiday ? .white : .white.opacity(0.6))
                    .padding(.horizontal, 14).padding(.vertical, 5)
            }
            if !names.isEmpty && !times.isEmpty {
                Rectangle().fill(.white.opacity(0.08)).frame(height: 1).padding(.vertical, 6)
            }
            ForEach(times) { t in
                HStack(alignment: .firstTextBaseline) {
                    Text(t.title).font(.subheadline.weight(.medium)).foregroundStyle(.white.opacity(0.8))
                    Spacer(minLength: 12)
                    Text(t.time ?? "").font(blockFont(20).monospacedDigit()).foregroundStyle(Brand.orange)
                }
                .padding(.horizontal, 14).padding(.vertical, 5)
                .accessibilityElement(children: .combine)
            }
        }
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Brand.panel)
        .overlay(alignment: .leading) { Rectangle().fill(Brand.orange).frame(width: 4) }
        .clipShape(RoundedRectangle(cornerRadius: 6))
    }
}

private struct DayRow: View {
    let occ: Occurrence
    @Environment(Store.self) private var store
    var body: some View {
        let e = occ.event
        HStack(spacing: 14) {
            VStack(spacing: 0) {
                if let c = occ.clock {
                    let p = When.clockParts(c)
                    Text(p.time).font(blockFont(22)).foregroundStyle(Brand.aqua)
                    Text(p.ampm).font(blockFont(13)).foregroundStyle(Brand.aqua.opacity(0.8))
                } else {
                    Text("ALL").font(blockFont(20)).foregroundStyle(Brand.aqua)
                    Text("DAY").font(blockFont(13)).foregroundStyle(Brand.aqua.opacity(0.8))
                }
            }
            .frame(width: 58)
            VStack(alignment: .leading, spacing: 3) {
                Text(e.title.uppercased()).font(blockFont(20)).foregroundStyle(.white)
                    .lineLimit(2).multilineTextAlignment(.leading)
                if let p = e.place, !p.isEmpty {
                    Text(p).font(.subheadline).foregroundStyle(.white.opacity(0.65)).lineLimit(1)
                }
                if store.isGoing(occ) { Stamp(text: "You're in", color: Brand.orange, size: 13) }
                else if e.scope == "intl" { Stamp(text: "International", color: .white, size: 13) }
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.system(size: 13, weight: .black)).foregroundStyle(.white.opacity(0.4))
        }
        .padding(14)
        .background(Brand.panel, in: RoundedRectangle(cornerRadius: 6))
        .overlay(alignment: .leading) { Rectangle().fill(Brand.aqua).frame(width: 4) }
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .accessibilityElement(children: .combine)
    }
}
