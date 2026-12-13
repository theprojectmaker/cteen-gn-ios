import SwiftUI

// The part of Home under the big event cards: the week at a glance, and the smaller challenge tiles.

/// The next seven days in a row. Tap a day to see what is on; Friday and Saturday show the Shabbat times.
struct WeekStrip: View {
    @Environment(Store.self) private var store
    let open: (Occurrence) -> Void
    @State private var picked = When.startOfToday()

    var body: some View {
        let today = When.startOfToday()
        let days = (0..<7).map { When.cal.date(byAdding: .day, value: $0, to: today)! }
        let byDay = Schedule.byDay(store.content.events, from: today, to: days[6])
        let list = byDay[When.iso(picked)] ?? []
        let times = (store.jewish[When.iso(picked)] ?? [])
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                ForEach(days, id: \.self) { d in
                    let on = d == picked
                    let n = byDay[When.iso(d)]?.count ?? 0
                    Button { picked = d } label: {
                        VStack(spacing: 2) {
                            Text(d == today ? "TODAY" : When.weekday(d)).font(blockFont(12))
                                .foregroundStyle(on ? Brand.ink.opacity(0.75) : .white.opacity(0.5))
                                .lineLimit(1).minimumScaleFactor(0.7)
                            Text("\(When.dayNumber(d))").font(blockFont(24).monospacedDigit())
                                .foregroundStyle(on ? Brand.ink : .white)
                            HStack(spacing: 3) {
                                ForEach(0..<min(n, 3), id: \.self) { _ in
                                    Rectangle().fill(on ? Brand.ink : Brand.orange).frame(width: 5, height: 5)
                                }
                            }
                            .frame(height: 5)
                        }
                        .frame(maxWidth: .infinity).frame(height: 66)
                        .background(on ? Brand.aqua : Brand.panel)
                    }
                    .buttonStyle(PressStyle())
                    .accessibilityLabel("\(When.weekdayName(d).capitalized) \(When.dayNumber(d)), \(n) event\(n == 1 ? "" : "s")")
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            .sensoryFeedback(.selection, trigger: picked)
            VStack(spacing: 8) {
                ForEach(list) { o in
                    Button { open(o) } label: { AgendaRow(occ: o) }.buttonStyle(PressStyle())
                }
                if !times.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(times) { t in
                            HStack(spacing: 10) {
                                Rectangle().fill(Brand.orange).frame(width: 3, height: 16)
                                Text(t.title).font(.subheadline.weight(.semibold)).foregroundStyle(.white.opacity(0.85))
                                    .lineLimit(1)
                                Spacer(minLength: 8)
                                if let time = t.time {
                                    Text(time).font(blockFont(18).monospacedDigit()).foregroundStyle(Brand.orange)
                                }
                            }
                        }
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Brand.panel)
                }
                if list.isEmpty && times.isEmpty {
                    Text("Nothing on the calendar this day.")
                        .font(.subheadline).foregroundStyle(.white.opacity(0.5))
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Brand.panel)
                }
            }
        }
        .padding(.horizontal, 20)
        .task {
            let c = When.cal
            await store.loadJewishYear(c.component(.year, from: today))
            let last = c.component(.year, from: days[6])
            if last != c.component(.year, from: today) { await store.loadJewishYear(last) }
        }
    }
}

/// One event on a day: the time as a block, then the name and place.
struct AgendaRow: View {
    let occ: Occurrence
    @Environment(Store.self) private var store
    var body: some View {
        let p = occ.clock.map(When.clockParts)
        HStack(spacing: 12) {
            VStack(spacing: 0) {
                Text(p?.time ?? "ALL").font(blockFont(20).monospacedDigit()).foregroundStyle(Brand.ink)
                Text(p?.ampm.uppercased() ?? "DAY").font(blockFont(12)).foregroundStyle(Brand.ink.opacity(0.7))
            }
            .frame(width: 62, height: 52)
            .background(Brand.orange)
            VStack(alignment: .leading, spacing: 2) {
                Text(occ.event.title.uppercased()).font(blockFont(19)).foregroundStyle(.white)
                    .lineLimit(2).multilineTextAlignment(.leading)
                if let place = occ.event.place, !place.isEmpty {
                    Text(place).font(.footnote).foregroundStyle(.white.opacity(0.6)).lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            if store.isGoing(occ) {
                Text("YOU'RE IN").font(blockFont(13)).foregroundStyle(Brand.ink)
                    .padding(.horizontal, 7).frame(height: 22).background(Brand.aqua)
            } else {
                Image(systemName: "chevron.right").font(.subheadline.weight(.bold)).foregroundStyle(.white.opacity(0.35))
            }
        }
        .padding(10)
        .background(Brand.panel)
        .accessibilityElement(children: .combine)
    }
}

/// A challenge as a half-width tile, for when two sit side by side.
struct ChallengeTile: View {
    let art: ChallengeArtKind
    var color: Color = Brand.aqua
    let eyebrow: String
    let title: String
    let line: String
    let button: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top) {
                    Text(eyebrow.uppercased()).font(blockFont(13)).foregroundStyle(color)
                        .lineLimit(2).multilineTextAlignment(.leading)
                    Spacer(minLength: 4)
                    ChallengeArt(kind: art, color: art == .menorah ? .white : Brand.aqua)
                        .frame(width: 54, height: 54)
                }
                Text(title.uppercased()).font(blockFont(23)).foregroundStyle(.white)
                    .lineLimit(2).minimumScaleFactor(0.75).multilineTextAlignment(.leading)
                    .padding(.top, 6)
                Text(line).font(.footnote).foregroundStyle(.white.opacity(0.65))
                    .lineLimit(2).multilineTextAlignment(.leading)
                    .padding(.top, 3)
                Spacer(minLength: 12)
                Text(button.uppercased()).font(blockFont(17)).foregroundStyle(Brand.ink)
                    .frame(maxWidth: .infinity).frame(height: 36).background(color)
            }
            .padding(12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Brand.panel)
            .overlay(alignment: .top) { Rectangle().fill(color).frame(height: 4) }
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(PressStyle())
    }
}

/// A section heading with a small "See all" on the right that jumps to a tab.
struct SectionHeader: View {
    let title: String
    let color: Color
    var link: String = "See all"
    let go: () -> Void
    var body: some View {
        ZStack(alignment: .trailing) {
            SectionTitle(title, color: color)
            Button(action: go) {
                HStack(spacing: 4) {
                    Text(link.uppercased()).font(blockFont(15))
                    Image(systemName: "chevron.right").font(.system(size: 11, weight: .black))
                }
                .foregroundStyle(color)
                .frame(height: 44).padding(.leading, 12)
                .contentShape(Rectangle())
            }
            .buttonStyle(PressStyle())
            .padding(.trailing, 20)
        }
    }
}
