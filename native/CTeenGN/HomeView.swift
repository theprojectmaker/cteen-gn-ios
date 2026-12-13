import SwiftUI
import UIKit
import CoreImage

// Home in the Stamp look (from the CTeen GN app icon): near-black, aqua and orange stamp blocks with a worn
// finish, block capitals. A native top bar with the stamped logo, big swipeable event cards, this Shabbat's times,
// and the challenge and contest on the chapter's own photos. (Look still knows the two looks that were tried
// and not chosen, Bright and Poster; Home only uses Stamp.) Nothing here writes to the server.

/// The CTeen GN look, taken from the logo: an aqua stamp block, an orange label, heavy upright block capitals,
/// a worn, sprayed finish, on near-black.
enum Brand {
    static let aqua = Color(hex: 0x4FE3DA)
    static let orange = Color(hex: 0xFF9A2A)
    static let ink = Color(hex: 0x0A0F1C)
    static let night = Color(hex: 0x0B111E)
    static let panel = Color(hex: 0x131B2B)
}

/// Heavy block capitals like "TEEN" and "GN" in the logo (upright, condensed, not slanted).
func blockFont(_ size: CGFloat) -> Font { .system(size: size, weight: .black).width(.condensed) }

/// Worn specks, like the logo's sprayed stamp. Same pattern every time (seeded), so nothing flickers.
struct Distress: View {
    var color: Color = Brand.ink
    var density: Double = 1
    var seed: UInt64 = 7
    var body: some View {
        Canvas { ctx, size in
            var r = seed &* 6364136223846793005 &+ 1442695040888963407
            func next() -> Double { r = r &* 6364136223846793005 &+ 1442695040888963407; return Double(r >> 33) / Double(1 << 31) }
            let n = Int(size.width * size.height / 40 * density)
            for _ in 0..<n {
                let x = next() * size.width, y = next() * size.height
                let d = 0.6 + pow(next(), 3) * 3.2
                ctx.opacity = 0.35 + next() * 0.5
                ctx.fill(Path(ellipseIn: CGRect(x: x, y: y, width: d, height: d * (0.6 + next() * 0.8))), with: .color(color))
            }
        }
        .allowsHitTesting(false)
    }
}

/// A word stamped on a coloured block, like "TEEN" on the logo.
struct Stamp: View {
    let text: String
    var color: Color = Brand.aqua
    var size: CGFloat = 20
    var tilt: Double = 0
    var body: some View {
        Text(text.uppercased())
            .font(blockFont(size))
            .foregroundStyle(Brand.ink)
            .padding(.horizontal, size * 0.4)
            .padding(.vertical, size * 0.12)
            .background(color)
            .rotationEffect(.degrees(tilt))
            .accessibilityLabel(text)
    }
}

enum LookKind: String, CaseIterable, Identifiable {
    case stamp = "A", bright = "B", poster = "C"
    var id: String { rawValue }
    var name: String {
        switch self { case .stamp: "A  Stamp"; case .bright: "B  Bright"; case .poster: "C  Poster" }
    }
}

/// Everything that differs between the three looks.
struct Look {
    let kind: LookKind
    var bg: Color { switch kind { case .stamp: Brand.night; case .bright: Color(hex: 0xF2F6F9); case .poster: Color(hex: 0x070A12) } }
    var panel: Color { switch kind { case .stamp: Brand.panel; case .bright: .white; case .poster: Brand.orange } }
    var text: Color { kind == .bright ? Color(hex: 0x0B1220) : .white }
    var sub: Color { kind == .bright ? Color(hex: 0x5B6B80) : .white.opacity(0.55) }
    var accent: Color { kind == .bright ? Color(hex: 0x0BAFE6) : Brand.aqua }
    var radius: CGFloat { switch kind { case .stamp: 6; case .bright: 26; case .poster: 0 } }
    var margin: CGFloat { kind == .poster ? 0 : 20 }
    var cardHeight: CGFloat { switch kind { case .stamp: 540; case .bright: 500; case .poster: 600 } }
    var scheme: ColorScheme { kind == .bright ? .light : .dark }
    var caps: Bool { kind != .bright }
    func title(_ size: CGFloat) -> Font {
        switch kind {
        case .stamp: blockFont(size)
        case .bright: .system(size: size * 0.8, weight: .bold)
        case .poster: .system(size: size * 1.2, weight: .black).width(.compressed)
        }
    }
    func words(_ t: String) -> String { caps ? t.uppercased() : t.capitalizedIfShouting }
}

private struct LookKey: EnvironmentKey { static let defaultValue = Look(kind: .stamp) }
extension EnvironmentValues {
    var look: Look { get { self[LookKey.self] } set { self[LookKey.self] = newValue } }
}

/// The chapter mark for the top bar: the stamped "C" block, then TEEN / GREAT NECK.
private struct Wordmark: View {
    var nameColor: Color = Brand.aqua
    var body: some View {
        HStack(spacing: 8) {
            Text("C")
                .font(blockFont(30))
                .foregroundStyle(Brand.ink)
                .frame(width: 34, height: 38)
                .background(Brand.aqua)
            VStack(alignment: .leading, spacing: 2) {
                Text("TEEN")
                    .font(blockFont(14))
                    .foregroundStyle(Brand.ink)
                    .padding(.horizontal, 5)
                    .background(Brand.orange)
                Text("GREAT NECK")
                    .font(blockFont(15))
                    .foregroundStyle(nameColor)
            }
        }
        .fixedSize()
        .accessibilityElement()
        .accessibilityLabel("CTeen Great Neck")
    }
}

/// Home's top bar: the real CTeen GN logo (assets/mark.png) on the left, account on the right.
/// Clear at the top of the page; once you scroll it turns solid with an orange rule underneath.
struct TopBar: View {
    var scrolled: Bool
    @Environment(Store.self) private var store
    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            if let logo = bundledImage("logo-mark") {
                Image(uiImage: logo).resizable().scaledToFit()
                    .frame(height: 40)
                    .padding(.leading, -5)
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: -2) {
                Text("CTEEN").font(blockFont(13)).foregroundStyle(Brand.aqua).kerning(1.5)
                Text("GREAT NECK").font(blockFont(22)).foregroundStyle(.white)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("CTeen Great Neck")
            Spacer()
            Button { store.showAccount = true } label: {
                Image(systemName: "person.fill")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(Brand.ink)
                    .frame(width: 36, height: 36)
                    .background(Brand.aqua)
            }
            .buttonStyle(PressStyle())
            .accessibilityLabel("Account")
        }
        .padding(.horizontal, 20)
        .padding(.top, 2)
        .padding(.bottom, 8)
        .background {
            Brand.night.opacity(scrolled ? 1 : 0)
                .overlay(alignment: .bottom) {
                    Rectangle().fill(.white.opacity(0.08)).frame(height: 1).opacity(scrolled ? 1 : 0)
                }
                .ignoresSafeArea(edges: .top)
        }
        .animation(.easeOut(duration: 0.2), value: scrolled)
    }
}

struct HomeView: View {
    @Environment(Store.self) private var store
    @Environment(\.openURL) private var openURL
    @State private var page: String?
    @State private var openEvent: Occurrence?
    @State private var openChallenge: Challenge?
    @State private var openPost: Post?
    @State private var scrolled = false

    private let look = Look(kind: .stamp)

    var body: some View {
        let L = look
        NavigationStack {
            GeometryReader { screen in
            ScrollView {
                VStack(alignment: .leading, spacing: 34) {
                    let events = Array(store.upcoming.prefix(3))
                    let alert = store.liveAlert
                    if let alert { AlertBanner(alert: alert).padding(.bottom, -28) }
                    if events.isEmpty {
                        EmptyState(loading: store.loading, failed: store.failed)
                            .frame(maxWidth: .infinity, minHeight: screen.size.height - 20)
                    } else {
                        // The opening screen: the next three events, one card filling the space between the bars.
                        upNext(events, L, cardHeight: max(420, screen.size.height - 38 - StampTabBar.height - (alert == nil ? 0 : 84)))
                    }
                    if let sh = store.shabbat { shabbat(sh, L) }
                    goingOn(L)
                    if !events.isEmpty { thisWeek }
                    if !store.latestPosts.isEmpty { fromRabbi(store.latestPosts) }
                    signOff
                }
                .padding(.top, 4)
                .padding(.bottom, 40 + StampTabBar.height)
            }
            .scrollIndicators(.hidden)
            }
            .background { background(L) }
            .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 8 } action: { _, v in
                withAnimation(.easeOut(duration: 0.2)) { scrolled = v }
            }
            .safeAreaInset(edge: .top, spacing: 0) { TopBar(scrolled: scrolled) }
            .toolbarVisibility(.hidden, for: .navigationBar)
            .refreshable { await store.load() }
        }
        .environment(\.look, L)
        .sheet(item: $openEvent) { o in
            EventSheet(occ: o)
        }
        .sheet(item: $openPost) { PostSheet(post: $0) }
        .fullScreenCover(item: $openChallenge) { ch in
            ChallengeSheet(challenge: ch)
        }
    }

    @ViewBuilder private func background(_ L: Look) -> some View {
        ZStack(alignment: .topTrailing) {
            L.bg
            if L.kind == .stamp {
                if let g = bundledImage("grain") {
                    Image(uiImage: g).resizable(resizingMode: .tile).opacity(0.5).blendMode(.overlay)
                }
            }
        }
        .ignoresSafeArea()
    }

    private var greeting: String {
        let h = When.cal.component(.hour, from: .now)
        return h < 12 ? "Good morning" : h < 17 ? "Good afternoon" : "Good evening"
    }

    @ViewBuilder private func dateLine(_ L: Look) -> some View {
        let text = "\(When.todayLine()) · \(When.hebrewDate())"
        Group {
            switch L.kind {
            case .stamp:
                VStack(alignment: .leading, spacing: 0) {
                    Text(text.uppercased()).font(blockFont(16)).foregroundStyle(L.sub)
                    Text(greeting.uppercased()).font(blockFont(46)).foregroundStyle(.white)
                }
            case .bright:
                VStack(alignment: .leading, spacing: 2) {
                    Text(greeting).font(.largeTitle.weight(.bold)).foregroundStyle(L.text)
                    Text(text.capitalized).font(.subheadline).foregroundStyle(L.sub)
                }
            case .poster: Text(text.uppercased()).font(blockFont(18)).foregroundStyle(Brand.aqua)
            }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, -16)
    }

    // MARK: 1. Up next

    private func upNext(_ events: [Occurrence], _ L: Look, cardHeight: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            GeometryReader { g in
                ScrollView(.horizontal) {
                    LazyHStack(spacing: L.kind == .poster ? 0 : 12) {
                        ForEach(events) { o in
                            EventStory(occ: o, insets: EdgeInsets(top: 16, leading: 0, bottom: 20, trailing: 0),
                                       size: CGSize(width: g.size.width - L.margin * 2, height: cardHeight)) {
                                eventWords(o, L)
                            }
                            .clipShape(RoundedRectangle(cornerRadius: L.radius, style: .continuous))
                            .contentShape(RoundedRectangle(cornerRadius: L.radius, style: .continuous))
                            .shadow(color: .black.opacity(L.kind == .bright ? 0.18 : 0), radius: 16, y: 8)
                            .onTapGesture { openEvent = o }
                            .scrollTransition(.interactive, axis: .horizontal) { v, phase in
                                v.scaleEffect(phase.isIdentity ? 1 : 0.92)
                                 .opacity(phase.isIdentity ? 1 : 0.55)
                            }
                            .id(o.id)
                        }
                    }
                    .scrollTargetLayout()
                }
                .contentMargins(.horizontal, L.margin, for: .scrollContent)
                .scrollTargetBehavior(.viewAligned)
                .scrollPosition(id: $page)
                .sensoryFeedback(.selection, trigger: page)
                .scrollIndicators(.hidden)
                .scrollClipDisabled(L.kind == .bright)
            }
            .frame(height: cardHeight)
            if events.count > 1 {
                HStack(spacing: 5) {
                    ForEach(events) { o in
                        let on = (page ?? events[0].id) == o.id
                        RoundedRectangle(cornerRadius: L.kind == .bright ? 3 : 0)
                            .fill(on ? L.accent : L.sub.opacity(0.4))
                            .frame(width: on ? 22 : 8, height: L.kind == .bright ? 6 : 4)
                    }
                }
                .animation(.snappy, value: page)
                .frame(maxWidth: .infinity)
                .accessibilityHidden(true)
            }
        }
    }

    @ViewBuilder private func eventWords(_ o: Occurrence, _ L: Look) -> some View {
        let e = o.event
        if e.posterOnly {
            // Poster only: the flyer says the rest.
            if e.signsUpInApp {
                RSVPButton(occ: o, wide: true, needsName: { openEvent = o })
            } else if let s = e.url, let u = URL(string: s) {
                SheetButton(title: "Register", icon: "arrow.up.right") { openURL(u) }
            } else {
                SheetButton(title: "Details", icon: nil) { openEvent = o }
            }
        } else {
        VStack(alignment: .leading, spacing: 8) {
            let tag = o.tag(.now)
            HStack(spacing: 8) {
                if !tag.isEmpty { Tag(text: tag) }
                Countdown(start: o.startsAt)
            }
            Text(L.words(e.title))
                .font(L.title(e.title.count > 22 ? 30 : 38))
                .foregroundStyle(.white)
                .lineLimit(3)
                .minimumScaleFactor(0.75)
                .fixedSize(horizontal: false, vertical: true)
            Text(L.caps ? whenWhere(o).uppercased() : whenWhere(o))
                .font(L.caps ? blockFont(19) : .subheadline.weight(.semibold))
                .foregroundStyle(L.kind == .stamp ? Brand.aqua : .white.opacity(0.85))
            HStack(spacing: 10) {
                if e.signsUpInApp {
                    RSVPButton(occ: o, wide: false, needsName: { openEvent = o })
                } else if let s = e.url, let u = URL(string: s) {
                    PrimaryButton(title: "Register", icon: "arrow.up.right") { openURL(u) }
                }
                GlassButton(title: "Details") { openEvent = o }
            }
            .padding(.top, 6)
        }
        }
    }

    private func whenWhere(_ o: Occurrence) -> String {
        var parts = [o.dayText.capitalized]
        if let c = o.clock { let p = When.clockParts(c); parts.append("\(p.time) \(p.ampm)") }
        else if let t = o.event.time, !t.isEmpty { parts.append(t) }
        if let p = o.event.place, !p.isEmpty { parts.append(p) }
        return parts.joined(separator: " · ")
    }

    // MARK: 2. This Shabbat

    private func shabbat(_ sh: ShabbatTimes, _ L: Look) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if L.kind != .poster {
                SectionTitle("This Shabbat", color: Brand.orange, detail: sh.parsha.map { "Parashat \($0)" })
            }
            if L.kind == .stamp {
                HStack(spacing: 0) {
                    StampTime(label: "Candles", value: sh.candles ?? "—", color: Brand.orange)
                    Rectangle().fill(.white.opacity(0.1)).frame(width: 1)
                    StampTime(label: "Ends", value: sh.havdalah ?? "—", color: Brand.aqua)
                    if let m = store.teenMinyan, !m.isEmpty {
                        Rectangle().fill(.white.opacity(0.1)).frame(width: 1)
                        StampTime(label: "Teen Minyan", value: m, color: Brand.aqua)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(.vertical, 18)
                .background(Brand.panel)
                .overlay(alignment: .top) { Rectangle().fill(Brand.orange).frame(height: 4) }
                .padding(.horizontal, L.margin)
            } else {
            VStack(alignment: .leading, spacing: 0) {
                if L.kind == .poster {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("THIS SHABBAT").font(L.title(44)).foregroundStyle(Brand.ink)
                        if let p = sh.parsha { Text("PARASHAT \(p.uppercased())").font(blockFont(18)).foregroundStyle(Brand.ink.opacity(0.7)) }
                    }
                    .padding(.horizontal, 20).padding(.top, 22).padding(.bottom, 8)
                }
                TimeRow(icon: "flame.fill", tint: Brand.orange, label: "Candle lighting", value: sh.candles ?? "—")
                Divider().overlay(L.kind == .poster ? Brand.ink.opacity(0.2) : L.sub.opacity(0.25)).padding(.leading, 58)
                TimeRow(icon: "moon.stars.fill", tint: L.accent, label: "Shabbat ends", value: sh.havdalah ?? "—")
                if let m = store.teenMinyan, !m.isEmpty {
                    Divider().overlay(L.kind == .poster ? Brand.ink.opacity(0.2) : L.sub.opacity(0.25)).padding(.leading, 58)
                    TimeRow(icon: "person.3.fill", tint: L.accent, label: "Teen Minyan", value: m)
                }
            }
            .padding(.bottom, L.kind == .poster ? 12 : 0)
            .background(L.panel, in: RoundedRectangle(cornerRadius: L.kind == .bright ? 22 : L.radius, style: .continuous))
            .shadow(color: .black.opacity(L.kind == .bright ? 0.06 : 0), radius: 10, y: 4)
            .padding(.horizontal, L.margin)
            }
        }
    }

    // MARK: 3. Going on now

    @ViewBuilder private func goingOn(_ L: Look) -> some View {
        let c = store.mainChallenge
        if c != nil || store.showShareLight {
            VStack(alignment: .leading, spacing: 12) {
                SectionTitle("Going on now", color: Brand.aqua)
                if let c, store.showShareLight {
                    // Two things on: side by side, so neither takes a whole screen.
                    HStack(alignment: .top, spacing: 10) {
                        ChallengeTile(art: c.id == "tefillin" ? .tefillin : .menorah, color: Brand.aqua,
                                      eyebrow: "Challenge", title: c.shortTitle,
                                      line: c.prize.map { "Win a \($0.main.prefix(1).lowercased() + $0.main.dropFirst())" }
                                          ?? "\(c.goal ?? 30) days in a row",
                                      button: store.isJoined(c.id) ? "Check in" : "Join") { openChallenge = c }
                        ChallengeTile(art: .menorah, color: Brand.orange,
                                      eyebrow: "Chanukah contest", title: "Share the Light",
                                      line: "Light, give menorahs, win prizes",
                                      button: "Join") { openURL(Store.shareLightURL) }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, L.margin)
                } else {
                VStack(spacing: L.kind == .poster ? 0 : 12) {
                    if let c {
                        ChallengeBanner(art: c.id == "tefillin" ? .tefillin : .menorah, color: Brand.aqua,
                                        eyebrow: "Challenge", title: c.shortTitle,
                                        line: c.prize.map { "Win a \($0.main.prefix(1).lowercased() + $0.main.dropFirst())" }
                                            ?? "\(c.goal ?? 30) days in a row",
                                        button: store.isJoined(c.id) ? "Check in" : "Join") { openChallenge = c }
                    }
                    if store.showShareLight {
                        ChallengeBanner(art: .menorah, color: Brand.orange,
                                        eyebrow: "Chanukah contest", title: "Share the Light",
                                        line: "Light, give menorahs, win prizes",
                                        button: "Join") { openURL(Store.shareLightURL) }
                    }
                }
                .padding(.horizontal, L.margin)
                }
            }
        }
    }
}

// MARK: - More sections (Stamp look)

extension HomeView {
    /// The newest posts from the Feed, as a sideways row of photo cards.
    func fromRabbi(_ posts: [Post]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "From Rabbi Zevy", color: Brand.orange) { store.goTo = .feed }
            ScrollView(.horizontal) {
                LazyHStack(spacing: 12) {
                    ForEach(posts) { p in
                        Button { openPost = p } label: { PostCard(post: p) }
                            .buttonStyle(PressStyle())
                    }
                }
                .scrollTargetLayout()
            }
            .contentMargins(.horizontal, 20, for: .scrollContent)
            .scrollTargetBehavior(.viewAligned)
            .scrollIndicators(.hidden)
        }
    }

    /// The next seven days: tap a day to see what is on.
    var thisWeek: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "This week", color: Brand.aqua, link: "Calendar") { store.goTo = .calendar }
            WeekStrip { openEvent = $0 }
        }
    }

    /// Weekly events: a stamped day block, the name, and when.
    func everyWeek(_ list: [Occurrence]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle("Every week", color: Brand.aqua)
            VStack(spacing: 10) {
                ForEach(list) { o in
                    Button { openEvent = o } label: { WeeklyRow(occ: o) }
                        .buttonStyle(PressStyle())
                }
            }
            .padding(.horizontal, 20)
        }
    }

    var signOff: some View {
        VStack(spacing: 6) {
            Text("C").font(blockFont(26)).foregroundStyle(Brand.ink)
                .frame(width: 30, height: 34).background(Brand.aqua)
            Text("CTEEN GREAT NECK").font(blockFont(16)).foregroundStyle(.white.opacity(0.7))
            Text("Chabad of Great Neck").font(.footnote).foregroundStyle(.white.opacity(0.4))
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 10)
        .accessibilityElement(children: .combine)
    }
}

/// The rabbi's live banner: an orange block with his words.
struct AlertBanner: View {
    let alert: LiveAlert
    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: "megaphone.fill").font(.system(size: 18, weight: .bold)).foregroundStyle(Brand.ink)
            VStack(alignment: .leading, spacing: 1) {
                if let t = alert.title, !t.isEmpty {
                    Text(t.uppercased()).font(blockFont(20)).foregroundStyle(Brand.ink).lineLimit(1).minimumScaleFactor(0.7)
                }
                if let t = alert.text, !t.isEmpty {
                    Text(t).font(.subheadline.weight(.medium)).foregroundStyle(Brand.ink.opacity(0.85)).lineLimit(2)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .frame(height: 72)
        .background(Brand.orange)
        .padding(.horizontal, 20)
        .accessibilityElement(children: .combine)
    }
}

/// "In 2h 15m" next to the tag while an event that starts today hasn't started yet. Ticks every minute.
private struct Countdown: View {
    let start: Date?
    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { ctx in
            if let s = start, s > ctx.date, s.timeIntervalSince(ctx.date) < 12 * 3600 {
                let m = Int(s.timeIntervalSince(ctx.date) / 60) + 1
                let text = m < 60 ? "In \(m) min" : "In \(m / 60)h \(m % 60)m"
                Stamp(text: text, color: Brand.aqua, size: 15)
            }
        }
    }
}

/// A Feed post, full: photo, title, words.
struct PostSheet: View {
    let post: Post
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    let urls = (post.photos ?? []).compactMap { URL(string: $0) }
                    if urls.count == 1 {
                        FitPhoto(url: urls[0])
                    } else if !urls.isEmpty {
                        ScrollView(.horizontal) {
                            LazyHStack(spacing: 0) {
                                ForEach(urls, id: \.self) { u in
                                    PostPhoto(url: u).containerRelativeFrame(.horizontal).frame(height: 360).clipped()
                                }
                            }
                            .scrollTargetLayout()
                        }
                        .scrollTargetBehavior(.paging)
                        .scrollIndicators(.hidden)
                        .frame(height: 360)
                        .overlay(alignment: .bottomTrailing) {
                            if urls.count > 1 {
                                Text("\(urls.count) PHOTOS · SWIPE").font(blockFont(13)).foregroundStyle(.white)
                                    .padding(.horizontal, 8).padding(.vertical, 4)
                                    .background(.black.opacity(0.6)).padding(10)
                            }
                        }
                    }
                    VStack(alignment: .leading, spacing: 12) {
                        if post.pinned == true { Stamp(text: "Pinned", color: Brand.orange, size: 15) }
                        Text(post.title.uppercased()).font(blockFont(34)).foregroundStyle(.white)
                            .fixedSize(horizontal: false, vertical: true)
                        if let b = post.body, !b.isEmpty {
                            Text(b).font(.body).foregroundStyle(.white.opacity(0.8))
                        }
                    }
                    .padding(.horizontal, 20)
                }
                .padding(.bottom, 40)
            }
            .ignoresSafeArea(edges: .top)
            .background(Brand.night.ignoresSafeArea())
            .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(role: .close) { dismiss() }
                }
            }
        }
        .presentationDragIndicator(.visible)
    }
}

private struct PostCard: View {
    let post: Post
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Color.clear.frame(width: 240, height: 200)
                .overlay {
                    if let s = post.photos?.first, let u = URL(string: s) {
                        PostPhoto(url: u)
                    } else {
                        ZStack { Brand.panel; Distress(color: Brand.orange, density: 0.1, seed: 3) }
                    }
                }
                .clipped()
            VStack(alignment: .leading, spacing: 4) {
                Text(post.title.uppercased())
                    .font(blockFont(20)).foregroundStyle(.white)
                    .lineLimit(2).minimumScaleFactor(0.7)
                    .multilineTextAlignment(.leading)
                if let b = post.body, !b.isEmpty {
                    Text(b).font(.footnote).foregroundStyle(.white.opacity(0.6)).lineLimit(2)
                }
            }
            .padding(12)
            .frame(width: 240, height: 92, alignment: .topLeading)
        }
        .background(Brand.panel)
        .overlay(alignment: .top) { Rectangle().fill(Brand.orange).frame(height: 3) }
        .clipShape(RoundedRectangle(cornerRadius: 6))
    }
}

struct PostPhoto: View {
    let url: URL
    @State private var image: UIImage?
    var body: some View {
        ZStack {
            Brand.panel
            if let image { Image(uiImage: image).resizable().scaledToFill() }
        }
        .task(id: url) {
            guard image == nil else { return }
            let ui = await Pictures.load(.remote(url, poster: false))
            withAnimation(.easeOut(duration: 0.25)) { image = ui }
        }
    }
}

struct WeeklyRow: View {
    let occ: Occurrence
    var body: some View {
        HStack(spacing: 14) {
            VStack(spacing: 0) {
                Text(When.weekday(occ.start).prefix(3).uppercased()).font(blockFont(14)).foregroundStyle(Brand.ink)
                Text("\(When.cal.component(.day, from: occ.start))").font(blockFont(28)).foregroundStyle(Brand.ink)
            }
            .frame(width: 56, height: 60)
            .background(Brand.orange)
            VStack(alignment: .leading, spacing: 3) {
                Text(occ.event.title.uppercased()).font(blockFont(20)).foregroundStyle(.white).lineLimit(2)
                Text(weeklyLine).font(blockFont(15)).foregroundStyle(Brand.aqua).lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.subheadline.weight(.bold)).foregroundStyle(.white.opacity(0.35))
        }
        .padding(12)
        .background(Brand.panel, in: RoundedRectangle(cornerRadius: 6))
        .accessibilityElement(children: .combine)
    }
    private var weeklyLine: String {
        var parts = ["EVERY \(When.weekdayName(occ.start).uppercased())"]
        if let c = occ.clock { let p = When.clockParts(c); parts.append("\(p.time) \(p.ampm)") }
        if let p = occ.event.place, !p.isEmpty { parts.append(p.uppercased()) }
        return parts.joined(separator: " · ")
    }
}

// MARK: - Section pieces

struct SectionTitle: View {
    @Environment(\.look) private var L
    let title: String
    var color: Color
    var detail: String? = nil
    init(_ title: String, color: Color, detail: String? = nil) { self.title = title; self.color = color; self.detail = detail }
    var body: some View {
        HStack(alignment: .center) {
            switch L.kind {
            case .stamp:
                HStack(spacing: 10) {
                    Rectangle().fill(color).frame(width: 4, height: 22)
                    Text(title.uppercased()).font(blockFont(26)).foregroundStyle(.white)
                }
            case .bright: Text(title).font(.title2.weight(.bold)).foregroundStyle(L.text)
            case .poster: Text(title.uppercased()).font(L.title(44)).foregroundStyle(color)
            }
            Spacer()
            if let detail {
                Text(L.caps ? detail.uppercased() : detail)
                    .font(L.caps ? blockFont(15) : .subheadline)
                    .foregroundStyle(L.sub)
            }
        }
        .padding(.horizontal, 20)
        .accessibilityAddTraits(.isHeader)
    }
}

/// One of this Shabbat's times, stamped: small label, big block numerals.
private struct StampTime: View {
    let label: String
    let value: String
    let color: Color
    var body: some View {
        let p = When.clock(value).map(When.clockParts) ?? (time: value, ampm: "")
        VStack(spacing: 2) {
            Text(label.uppercased()).font(blockFont(14)).foregroundStyle(color)
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(p.time).font(blockFont(36).monospacedDigit()).foregroundStyle(.white)
                Text(p.ampm.uppercased()).font(blockFont(14)).foregroundStyle(.white.opacity(0.6))
            }
            .lineLimit(1).minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

/// "Today", "This Sunday" on an event card.
struct Tag: View {
    @Environment(\.look) private var L
    let text: String
    var body: some View {
        switch L.kind {
        case .stamp: Stamp(text: text, color: Brand.orange, size: 15)
        case .bright:
            Text(text.capitalized).font(.caption.weight(.bold)).foregroundStyle(.white)
                .padding(.horizontal, 10).frame(height: 24).background(Brand.orange, in: Capsule())
        case .poster:
            Text(text.uppercased()).font(blockFont(17)).foregroundStyle(Brand.ink)
                .padding(.horizontal, 8).padding(.vertical, 2).background(Brand.aqua)
        }
    }
}

private struct TimeRow: View {
    @Environment(\.look) private var L
    let icon: String
    let tint: Color
    let label: String
    let value: String
    var body: some View {
        let onOrange = L.kind == .poster
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(onOrange ? Brand.orange : (L.kind == .bright ? .white : Brand.ink))
                .frame(width: 30, height: 30)
                .background(onOrange ? Brand.ink : tint,
                            in: RoundedRectangle(cornerRadius: L.kind == .bright ? 15 : 0))
            Text(label).font(onOrange ? blockFont(20) : .body).foregroundStyle(onOrange ? Brand.ink : L.text)
            Spacer()
            Text(value)
                .font(L.kind == .bright ? .body.weight(.semibold).monospacedDigit() : blockFont(22).monospacedDigit())
                .foregroundStyle(onOrange ? Brand.ink : (L.kind == .bright ? L.sub : .white))
        }
        .padding(.horizontal, 14)
        .frame(height: 54)
    }
}

/// A wide photo card: one of the chapter's photos with a title and a Join button on it.
private struct PhotoBanner: View {
    @Environment(\.look) private var L
    let photo: String
    let tint: Color
    var badge: String? = nil
    var badgeColor: Color = Brand.aqua
    let eyebrow: String
    let title: String
    let line: String
    let button: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            ZStack(alignment: .bottomLeading) {
                Color.clear.frame(height: L.kind == .poster ? 260 : 190)
                    .overlay {
                        if let ui = bundledImage(photo) {
                            Image(uiImage: ui).resizable().scaledToFill()
                        }
                    }
                    .clipped()
                LinearGradient(colors: [.clear, tint.mix(with: .black, by: 0.5).opacity(0.95)],
                               startPoint: .top, endPoint: .bottom)
                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(L.caps ? eyebrow.uppercased() : eyebrow)
                            .font(L.caps ? blockFont(14) : .caption.weight(.bold))
                            .foregroundStyle(L.kind == .bright ? .white.opacity(0.8) : Brand.aqua)
                        Text(L.words(title)).font(L.title(30)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.7)
                        Text(line).font(.subheadline).foregroundStyle(.white.opacity(0.85)).lineLimit(1)
                    }
                    Spacer(minLength: 12)
                    Group {
                        if L.kind == .bright {
                            Text(button).font(.subheadline.weight(.bold)).foregroundStyle(.white)
                                .padding(.horizontal, 18).frame(height: 36).background(Brand.orange, in: Capsule())
                        } else {
                            Text(button.uppercased()).font(blockFont(18)).foregroundStyle(Brand.ink)
                                .padding(.horizontal, 16).frame(height: 38).background(Brand.orange)
                        }
                    }
                }
                .padding(L.kind == .poster ? 20 : 16)
            }

            .clipShape(RoundedRectangle(cornerRadius: L.kind == .bright ? 22 : L.radius, style: .continuous))
        }
        .buttonStyle(PressStyle())
    }
}

// MARK: - Small pieces

private struct PrimaryButton: View {
    @Environment(\.look) private var L
    let title: String
    var icon: String? = nil
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            switch L.kind {
            case .stamp:
                label(blockFont(22), caps: true)
                    .foregroundStyle(Brand.ink)
                    .padding(.horizontal, 26).frame(height: 50)
                    .background(Brand.aqua)
            case .bright:
                label(.headline, caps: false)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 26).frame(height: 50)
                    .background(Brand.orange, in: Capsule())
            case .poster:
                label(blockFont(24), caps: true)
                    .foregroundStyle(Brand.ink)
                    .padding(.horizontal, 28).frame(height: 54)
                    .background(Brand.orange)
            }
        }
        .buttonStyle(PressStyle())
    }
    private func label(_ f: Font, caps: Bool) -> some View {
        HStack(spacing: 8) {
            if let icon { Image(systemName: icon).font(.subheadline.weight(.black)) }
            Text(caps ? title.uppercased() : title).font(f)
        }
    }
}

private struct GlassButton: View {
    @Environment(\.look) private var L
    let title: String
    let action: () -> Void
    var body: some View {
        switch L.kind {
        case .stamp:
            Button(action: action) {
                Text(title.uppercased()).font(blockFont(22)).foregroundStyle(.white)
                    .padding(.horizontal, 22).frame(height: 50)
                    .overlay(Rectangle().strokeBorder(.white.opacity(0.85), lineWidth: 2))
            }
            .buttonStyle(PressStyle())
        case .bright:
            Button(action: action) {
                Text(title).font(.headline).foregroundStyle(.white)
                    .padding(.horizontal, 22).frame(height: 50)
            }
            .glassEffect(.regular.interactive(), in: .capsule)
        case .poster:
            Button(action: action) {
                Text(title.uppercased()).font(blockFont(24)).foregroundStyle(Brand.ink)
                    .padding(.horizontal, 22).frame(height: 54)
                    .background(.white)
            }
            .buttonStyle(PressStyle())
        }
    }
}

/// One of the chapter's own photos, tinted, darker toward the bottom where the words go.
private struct PhotoBackdrop: View {
    let name: String
    let tint: Color
    var body: some View {
        GeometryReader { g in
            ZStack {
                if let ui = bundledImage(name) {
                    Image(uiImage: ui).resizable().scaledToFill()
                        .frame(width: g.size.width, height: g.size.height).clipped()
                }
                tint.opacity(0.35).blendMode(.multiply)
                LinearGradient(stops: [
                    .init(color: .black.opacity(0.45), location: 0),
                    .init(color: .clear, location: 0.22),
                    .init(color: .clear, location: 0.42),
                    .init(color: .black.opacity(0.75), location: 0.7),
                    .init(color: .black.opacity(0.95), location: 1),
                ], startPoint: .top, endPoint: .bottom)
            }
        }
    }
}

struct EmptyState: View {
    let loading: Bool
    let failed: Bool
    @Environment(Store.self) private var store
    var body: some View {
        VStack(spacing: 12) {
            if loading {
                ProgressView().controlSize(.large).tint(Brand.aqua)
                Text("LOADING").font(blockFont(18)).foregroundStyle(.white.opacity(0.6))
            } else {
                Image(systemName: failed ? "wifi.slash" : "calendar")
                    .font(.system(size: 22, weight: .bold)).foregroundStyle(Brand.ink)
                    .frame(width: 56, height: 56).background(failed ? Brand.orange : Brand.aqua)
                Text(failed ? "CAN'T REACH THE CHAPTER" : "NOTHING HERE YET")
                    .font(blockFont(28)).foregroundStyle(.white).multilineTextAlignment(.center)
                Text(failed ? "Check your connection and try again." : "When the rabbi adds something it shows up here.")
                    .font(.subheadline).foregroundStyle(.white.opacity(0.65)).multilineTextAlignment(.center)
                if failed {
                    Button { Task { await store.load() } } label: {
                        Text("TRY AGAIN").font(blockFont(20)).foregroundStyle(Brand.ink)
                            .padding(.horizontal, 24).frame(height: 46).background(Brand.aqua)
                    }
                    .buttonStyle(PressStyle())
                    .padding(.top, 6)
                }
            }
        }
        .padding(32)
    }
}

/// An event story.
/// Photo (landscape): fills the whole screen, shaded so the words on it read.
/// Flyer (tall): stacked above the words, as big as the room left allows, on a backdrop in the flyer's own colour,
/// so the words never cover the flyer.
private struct EventStory<Words: View>: View {
    let occ: Occurrence
    let insets: EdgeInsets
    let size: CGSize
    @ViewBuilder let words: () -> Words
    @Environment(\.look) private var L
    @State private var image: UIImage?
    @State private var tone: Color?
    @State private var failed = false

    init(occ: Occurrence, insets: EdgeInsets, size: CGSize, @ViewBuilder words: @escaping () -> Words) {
        self.occ = occ
        self.insets = insets
        self.size = size
        self.words = words
        let ui = Pictures.cached(occ.event.picture)
        _image = State(initialValue: ui)
        _tone = State(initialValue: ui.flatMap(Tone.of))
    }

    private var picture: EventItem.Picture? { occ.event.picture }

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            if let image, Pictures.isPoster(picture) || image.size.width / max(image.size.height, 1) < 0.95 {
                if L.kind == .stamp {
                    ZStack(alignment: .topTrailing) {
                        Brand.panel
                        Distress(color: Brand.aqua, density: 0.12, seed: UInt64(occ.id.count * 7 + 1))
                            .mask(RadialGradient(colors: [.white, .clear], center: .topTrailing, startRadius: 0, endRadius: 320))
                        LinearGradient(colors: [.clear, .black.opacity(0.6)], startPoint: .center, endPoint: .bottom)
                    }
                } else {
                    let base = tone ?? Palette.bg
                    LinearGradient(colors: [base, base.mix(with: .black, by: 0.6), .black], startPoint: .top, endPoint: .bottom)
                }
                VStack(alignment: .leading, spacing: 18) {
                    Image(uiImage: image).resizable().scaledToFit()
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                        .shadow(color: .black.opacity(0.5), radius: 24, y: 12)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    words().fixedSize(horizontal: false, vertical: true)
                }
                .padding(.top, insets.top)
                .padding(.horizontal, 20)
                .padding(.bottom, insets.bottom)
            } else {
                Group {
                    if let image {
                        Image(uiImage: image).resizable().scaledToFill()
                            .frame(width: size.width, height: size.height).clipped()
                    } else if picture == nil || failed {
                        LinearGradient(colors: [Palette.raised, .black], startPoint: .top, endPoint: .bottom)
                    } else {
                        Color.black
                        ProgressView().tint(.white).frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
                LinearGradient(stops: [
                    .init(color: .black.opacity(0.5), location: 0),
                    .init(color: .clear, location: 0.2),
                    .init(color: .clear, location: 0.45),
                    .init(color: .black.opacity(0.8), location: 0.75),
                    .init(color: .black.opacity(0.95), location: 1),
                ], startPoint: .top, endPoint: .bottom)
                words()
                    .padding(.horizontal, 20)
                    .padding(.bottom, insets.bottom)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .frame(width: size.width, height: size.height)
        .task(id: occ.event.id) {
            guard image == nil, picture != nil else { return }
            let ui = await Pictures.load(picture)
            let t = ui.flatMap(Tone.of)
            withAnimation(.easeOut(duration: 0.3)) { image = ui; tone = t }
            failed = ui == nil
        }
    }
}

/// The average colour of a picture, a little darker, for the backdrop behind a flyer.
enum Tone {
    private static let context = CIContext(options: [.workingColorSpace: NSNull()])
    private static var cache: [ObjectIdentifier: Color] = [:]

    static func of(_ ui: UIImage) -> Color? {
        if let c = cache[ObjectIdentifier(ui)] { return c }
        guard let ci = CIImage(image: ui),
              let f = CIFilter(name: "CIAreaAverage",
                               parameters: [kCIInputImageKey: ci, kCIInputExtentKey: CIVector(cgRect: ci.extent)]),
              let out = f.outputImage else { return nil }
        var px = [UInt8](repeating: 0, count: 4)
        context.render(out, toBitmap: &px, rowBytes: 4, bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
                       format: .RGBA8, colorSpace: nil)
        var h: CGFloat = 0, sat: CGFloat = 0, br: CGFloat = 0, al: CGFloat = 0
        UIColor(red: CGFloat(px[0]) / 255, green: CGFloat(px[1]) / 255, blue: CGFloat(px[2]) / 255, alpha: 1)
            .getHue(&h, saturation: &sat, brightness: &br, alpha: &al)
        let c = Color(hue: Double(h), saturation: min(1, Double(sat) * 1.8 + 0.15), brightness: 0.42)
        cache[ObjectIdentifier(ui)] = c
        return c
    }
}

// MARK: - Pictures

/// Loads and caches event pictures (bundled ones are there at once).
enum Pictures {
    static let cache = NSCache<NSURL, UIImage>()

    static func cached(_ p: EventItem.Picture?) -> UIImage? {
        switch p {
        case .bundled(let name): return bundledImage(name)
        case .remote(let url, _): return cache.object(forKey: url as NSURL)
        case nil: return nil
        }
    }

    static func load(_ p: EventItem.Picture?) async -> UIImage? {
        if let hit = cached(p) { return hit }
        guard case .remote(let url, _) = p,
              let (data, _) = try? await URLSession.shared.data(from: url),
              let ui = UIImage(data: data) else { return nil }
        cache.setObject(ui, forKey: url as NSURL)
        return ui
    }

    static func isPoster(_ p: EventItem.Picture?) -> Bool {
        if case .remote(_, let poster) = p { return poster }
        return false
    }
}

/// The event page's picture: always shown whole, full width, at its own shape.
struct EventPicture: View {
    let occ: Occurrence
    @State private var image: UIImage?
    @State private var failed = false

    init(occ: Occurrence) {
        self.occ = occ
        _image = State(initialValue: Pictures.cached(occ.event.picture))
    }

    var body: some View {
        let pic = occ.event.picture
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(maxWidth: .infinity)
            } else if pic == nil || failed {
                LinearGradient(colors: [Palette.raised, Palette.bg], startPoint: .top, endPoint: .bottom).frame(height: 240)
            } else {
                ZStack { Palette.raised; ProgressView().tint(Palette.sub) }.frame(height: 320)
            }
        }
        .task(id: occ.event.id) {
            guard image == nil, pic != nil else { return }
            let ui = await Pictures.load(pic)
            withAnimation(.easeOut(duration: 0.25)) { image = ui }
            failed = ui == nil
        }
    }
}

// MARK: - helpers

/// Pictures bundled with the app (png or jpg).
func bundledImage(_ name: String) -> UIImage? {
    UIImage(named: name)
        ?? Bundle.main.path(forResource: name, ofType: "jpg").flatMap(UIImage.init(contentsOfFile:))
        ?? Bundle.main.path(forResource: name, ofType: "png").flatMap(UIImage.init(contentsOfFile:))
}

extension String {
    /// "SUNDAY TEEN MINYAN" -> "Sunday Teen Minyan"; normal titles stay as typed.
    var capitalizedIfShouting: String {
        let letters = self.filter(\.isLetter)
        return !letters.isEmpty && letters == letters.uppercased() ? self.capitalized : self
    }
}
