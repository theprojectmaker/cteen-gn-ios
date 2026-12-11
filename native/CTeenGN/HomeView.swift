import SwiftUI
import UIKit

// Home, rebuilt with Apple's own pieces: a swipeable ticket carousel of the next events,
// the challenge scoreboard, the Chanukah contest, weekly events, the newest posts and this Shabbat.

struct HomeView: View {
    @Environment(Store.self) private var store
    @State private var openEvent: Occurrence?
    @State private var openChallenge: Challenge?
    @State private var previewNote = false
    @State private var current: String?

    var body: some View {
        NavigationStack {
            GeometryReader { geo in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        header
                            .padding(.horizontal, 20)

                        let pages = Schedule.carousel(store.upcoming)
                        dateRow(pages: pages)
                            .padding(.horizontal, 20)
                            .padding(.top, 10)

                        if pages.isEmpty {
                            EmptyCarousel(loading: store.loading, failed: store.failed)
                                .padding(.horizontal, 20)
                                .padding(.top, 12)
                        } else {
                            // Like the real app, the first screen is exactly the carousel: from under the
                            // date row down to just above the tab bar.
                            TicketCarousel(pages: pages,
                                           width: geo.size.width - 40,
                                           height: max(420, geo.size.height - 52 - 42 - 16),
                                           current: $current,
                                           onOpen: { openEvent = $0 },
                                           onSignUp: { _ in previewNote = true })
                        }

                        VStack(alignment: .leading, spacing: 32) {
                            if let ch = store.mainChallenge {
                                Scoreboard(challenge: ch) { openChallenge = ch }
                            }
                            if store.showShareLight {
                                ShareLightCard()
                            }
                            if !store.weekly.isEmpty {
                                HomeSection(title: "Weekly events") {
                                    ForEach(Array(store.weekly.enumerated()), id: \.element.id) { i, o in
                                        Button { openEvent = o } label: { WeeklyRow(occ: o) }
                                            .buttonStyle(PressStyle())
                                        if i < store.weekly.count - 1 { Divider().overlay(Palette.line) }
                                    }
                                }
                            }
                            if !store.latestPosts.isEmpty {
                                HomeSection(title: "From Rabbi Zevy") {
                                    ForEach(Array(store.latestPosts.enumerated()), id: \.element.id) { i, p in
                                        PostRow(post: p)
                                        if i < store.latestPosts.count - 1 { Divider().overlay(Palette.line) }
                                    }
                                }
                            }
                            if let sh = store.shabbat {
                                ShabbatBand(times: sh, teenMinyan: store.teenMinyan)
                            }
                        }
                        .padding(.horizontal, 20)
                        .padding(.top, 40)
                        .padding(.bottom, 40)
                    }
                }
                .scrollIndicators(.hidden)
                .background(Backdrop())
                .refreshable { await store.load() }
            }
            .toolbar(.hidden, for: .navigationBar)
            .sheet(item: $openEvent) { o in
                EventSheet(occ: o, onSignUp: { previewNote = true })
            }
            .sheet(item: $openChallenge) { ch in
                ChallengeSheet(challenge: ch, onJoin: { previewNote = true })
            }
            .alert("Preview", isPresented: $previewNote) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("This native version doesn't sign you up yet. Sign-ups still happen in the current app.")
            }
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            if let mark = bundledImage("mark") {
                Image(uiImage: mark)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 30, height: 38)
                    .accessibilityHidden(true)
            }
            Text("CTEEN GREAT NECK")
                .font(Fonts.display(28))
                .foregroundStyle(Palette.ink)
                .padding(.trailing, 4)
            Spacer()
            Button {} label: {
                Image(systemName: "person.fill")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Palette.ink)
                    .frame(width: 44, height: 44)
            }
            .glassEffect(.regular.interactive(), in: .circle)
            .accessibilityLabel("Account")
        }
        .frame(height: 44)
        .padding(.top, 8)
    }

    /// "THU, DEC 10  30 KISLEV" on the left, the page marker on the right (as in the real app).
    private func dateRow(pages: [Occurrence]) -> some View {
        HStack(spacing: 8) {
            Text(When.todayLine()).foregroundStyle(Palette.sub)
            Text(When.hebrewDate().uppercased()).foregroundStyle(Palette.faint)
            Spacer()
            if pages.count > 1 {
                let index = pages.firstIndex(where: { $0.id == current }) ?? 0
                Button {
                    let next = pages[(index + 1) % pages.count].id
                    withAnimation(.snappy) { current = next }
                } label: {
                    SlantBars(count: pages.count, index: index).padding(.vertical, 10)
                }
                .buttonStyle(.plain)
            }
        }
        .font(Fonts.label(13))
        .tracking(1.2)
        .frame(height: 32)
    }
}

// MARK: - The ticket carousel

private struct TicketCarousel: View {
    let pages: [Occurrence]
    let width: CGFloat
    let height: CGFloat
    @Binding var current: String?
    let onOpen: (Occurrence) -> Void
    let onSignUp: (Occurrence) -> Void

    var body: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 20) {
                ForEach(pages) { o in
                    Ticket(occ: o, width: width, height: height, onOpen: { onOpen(o) }, onSignUp: { onSignUp(o) })
                }
            }
            .scrollTargetLayout()
        }
        .contentMargins(.horizontal, 20, for: .scrollContent)
        .scrollTargetBehavior(.viewAligned)
        .scrollPosition(id: $current)
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
        .sensoryFeedback(.selection, trigger: current)
        .frame(height: height)
    }
}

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

    /// The shape to assume until the picture has loaded.
    static func fallbackRatio(_ p: EventItem.Picture?) -> CGFloat { isPoster(p) ? 0.77 : 1.6 }
}

/// One event as a ticket, sized the way the real app does it (src/home.tsx EventPage): the stub takes what it
/// needs, the picture gets the rest. A flyer (a poster, or any picture taller than wide) is shown WHOLE: when it is
/// as wide as the ticket it runs edge to edge, otherwise it sits on the ticket's own paper with a 10 pt margin.
/// Only a landscape photo is cropped to fill. The ticket sits at the bottom of its page, so the buttons never move.
private struct Ticket: View {
    let occ: Occurrence
    let width: CGFloat
    let height: CGFloat
    let onOpen: () -> Void
    let onSignUp: () -> Void
    @Environment(\.openURL) private var openURL
    @State private var image: UIImage?
    @State private var loadFailed = false
    @State private var stubH: CGFloat = 196

    init(occ: Occurrence, width: CGFloat, height: CGFloat, onOpen: @escaping () -> Void, onSignUp: @escaping () -> Void) {
        self.occ = occ
        self.width = width
        self.height = height
        self.onOpen = onOpen
        self.onSignUp = onSignUp
        _image = State(initialValue: Pictures.cached(occ.event.picture))
    }

    var body: some View {
        let e = occ.event
        let pic = e.picture
        let W = width
        let ratio = image.map { $0.size.width / max($0.size.height, 1) } ?? Pictures.fallbackRatio(pic)
        let whole = pic != nil && (Pictures.isPoster(pic) || ratio < 0.95)
        let area = max(160, height - stubH)
        let fullH = floor(W / ratio)
        let bleed = whole && fullH <= area
        let pad: CGFloat = whole && !bleed ? 10 : 0
        let tileH: CGFloat = whole ? (bleed ? fullH : area) : floor(min(area, W * 1.5))
        let flyerH = tileH - 2 * pad
        let flyerW = whole ? (bleed ? W : min(W - 2 * pad, floor(flyerH * ratio))) : W

        VStack(spacing: 0) {
            Spacer(minLength: 0)
            VStack(spacing: 0) {
                Button(action: onOpen) {
                    ZStack {
                        Palette.card
                        if let image {
                            if whole {
                                Image(uiImage: image)
                                    .resizable()
                                    .frame(width: flyerW, height: flyerH)
                                    .clipShape(RoundedRectangle(cornerRadius: pad > 0 ? 8 : 0, style: .continuous))
                            } else {
                                Image(uiImage: image)
                                    .resizable()
                                    .scaledToFill()
                                    .frame(width: W, height: tileH)
                                    .clipped()
                            }
                        } else if pic == nil || loadFailed {
                            DatePoster(date: occ.start)
                        } else {
                            ProgressView().tint(Palette.sub)
                        }
                    }
                    .frame(width: W, height: tileH)
                    .clipped()
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressStyle())
                .accessibilityLabel("\(e.title). Opens the event")

                Perforation()

                stub
                    .onGeometryChange(for: CGFloat.self) { $0.size.height + 20 } action: { h in
                        if abs(h - stubH) > 0.5 { stubH = h }
                    }
            }
            .frame(width: W)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .shadow(color: .black.opacity(0.45), radius: 18, y: 12)
        }
        .frame(width: W, height: height)
        .animation(.easeOut(duration: 0.25), value: tileH)
        .task(id: e.id) {
            guard image == nil, pic != nil else { return }
            let ui = await Pictures.load(pic)
            image = ui
            loadFailed = ui == nil
        }
    }

    private var stub: some View {
        let e = occ.event
        let tag = occ.tag(.now)
        let big = occ.bigTime
        return VStack(alignment: .leading, spacing: 14) {
            Button(action: onOpen) {
                HStack(alignment: .top, spacing: 12) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text([tag, occ.dayText].filter { !$0.isEmpty }.joined(separator: " · "))
                            .font(Fonts.label(13))
                            .tracking(1.4)
                            .foregroundStyle(Palette.orangeText)
                            .lineLimit(1)
                        HStack(alignment: .lastTextBaseline, spacing: 4) {
                            Text(big.text)
                                .font(Fonts.numeral(big.text.count > 6 ? 44 : 60))
                                .foregroundStyle(Palette.ink)
                                .padding(.trailing, 4)
                                .lineLimit(1)
                                .minimumScaleFactor(0.6)
                            if !big.ampm.isEmpty {
                                Text(big.ampm)
                                    .font(Fonts.display(22))
                                    .foregroundStyle(Palette.orangeText)
                                    .padding(.trailing, 3)
                            }
                        }
                    }
                    .fixedSize(horizontal: true, vertical: false)

                    Text(e.title.uppercased())
                        .font(Fonts.display(20))
                        .foregroundStyle(Palette.ink)
                        .multilineTextAlignment(.trailing)
                        .lineLimit(2)
                        .padding(.trailing, 3)
                        .padding(.top, 20)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
            .buttonStyle(.plain)

            action
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.card)
    }

    @ViewBuilder private var action: some View {
        let e = occ.event
        if e.signsUpInApp {
            HStack(spacing: 12) {
                SlabButton(title: "I'm in", kind: .cyan, action: onSignUp)
                SlabButton(title: "I'm out", kind: .ghost, action: onSignUp)
                    .frame(width: (width - 28 - 12) * 0.38)
            }
        } else if let s = e.url, let u = URL(string: s) {
            SlabButton(title: "Register", kind: .cyan) { openURL(u) }
        } else {
            SlabButton(title: "Details", kind: .ghost, action: onOpen)
        }
    }
}

/// The tear line between the picture and the stub, with a notch bitten out of each side.
private struct Perforation: View {
    var body: some View {
        ZStack {
            Palette.card
            GeometryReader { g in
                Path { p in
                    p.move(to: CGPoint(x: 16, y: g.size.height / 2))
                    p.addLine(to: CGPoint(x: g.size.width - 16, y: g.size.height / 2))
                }
                .stroke(Palette.bg, style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [10, 6]))
            }
            HStack {
                Circle().fill(Palette.bg).frame(width: 18, height: 18).offset(x: -9)
                Spacer()
                Circle().fill(Palette.bg).frame(width: 18, height: 18).offset(x: 9)
            }
        }
        .frame(height: 20)
        .accessibilityHidden(true)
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
                DatePoster(date: occ.start).frame(height: 320)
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

/// No picture: the date stands where a poster would.
private struct DatePoster: View {
    let date: Date
    var body: some View {
        ZStack(alignment: .bottomLeading) {
            LinearGradient(colors: [Palette.raised, Palette.card], startPoint: .top, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 0) {
                Text(When.weekday(date)).font(Fonts.label(15)).tracking(1.6).foregroundStyle(Palette.blue)
                Text("\(When.dayNumber(date))").font(Fonts.numeral(170)).foregroundStyle(Palette.ink).padding(.trailing, 20)
                Text(When.month(date)).font(Fonts.label(15)).tracking(1.6).foregroundStyle(Palette.sub)
            }
            .padding(20)
        }
    }
}

private struct EmptyCarousel: View {
    let loading: Bool
    let failed: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if loading {
                ProgressView().tint(Palette.sub)
            } else {
                Text(failed ? "Can't reach the chapter" : "Nothing on the calendar yet")
                    .font(Fonts.display(30)).foregroundStyle(Palette.ink)
                Text(failed ? "Check your connection, then pull down to try again." : "When the rabbi adds an event it shows up here.")
                    .font(.body).foregroundStyle(Palette.sub)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 300, alignment: .leading)
    }
}

// MARK: - The rest of the page

private struct HomeSection<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.title3.weight(.bold))
                .foregroundStyle(Palette.ink)
                .padding(.bottom, 6)
                .accessibilityAddTraits(.isHeader)
            content
        }
    }
}

/// A full-width band (scoreboard, Shabbat, the contest).
private struct Band<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        content
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                LinearGradient(colors: [Color.white.opacity(0.07), Color.white.opacity(0.03)], startPoint: .top, endPoint: .bottom),
                in: RoundedRectangle(cornerRadius: 18, style: .continuous)
            )
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.white.opacity(0.08)))
    }
}

private struct Scoreboard: View {
    let challenge: Challenge
    let onOpen: () -> Void
    var body: some View {
        Button(action: onOpen) {
            Band {
                HStack(alignment: .bottom, spacing: 12) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(challenge.shortTitle.uppercased())
                            .font(Fonts.label(14)).tracking(1.4).foregroundStyle(Palette.sub)
                        HStack(alignment: .lastTextBaseline, spacing: 4) {
                            Text("\(challenge.goal ?? 30)")
                                .font(Fonts.numeral(58)).foregroundStyle(Palette.blue).padding(.trailing, 6)
                            Text(challenge.every == "week" ? "WEEKS" : "DAYS")
                                .font(Fonts.quiet(24)).foregroundStyle(Palette.faint)
                        }
                    }
                    Spacer(minLength: 8)
                    VStack(alignment: .trailing, spacing: 4) {
                        if let prize = challenge.prize {
                            Text("WIN").font(Fonts.label(13)).tracking(1.6).foregroundStyle(Palette.orangeText)
                            Text(prize.main)
                                .font(.subheadline.weight(.semibold)).foregroundStyle(Palette.ink)
                                .multilineTextAlignment(.trailing).lineLimit(2)
                        }
                        Text("JOIN")
                            .font(Fonts.display(17))
                            .foregroundStyle(Palette.onBlue)
                            .padding(.horizontal, 18).frame(height: 36)
                            .background(Palette.blue, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                            .padding(.top, 6)
                    }
                }
            }
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel("\(challenge.title). Opens the challenge")
    }
}

private struct ShareLightCard: View {
    @Environment(\.openURL) private var openURL
    var body: some View {
        Button { openURL(Store.shareLightURL) } label: {
            Band {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("CHANUKAH CONTEST").font(Fonts.label(14)).tracking(1.4).foregroundStyle(Palette.sub)
                        Spacer()
                        Image(systemName: "flame.fill").foregroundStyle(Palette.orange)
                    }
                    Text("SHARE THE LIGHT").font(Fonts.display(34)).foregroundStyle(Palette.ink).padding(.trailing, 4)
                    Text("Light your menorah, give menorahs, and win prizes this Chanukah.")
                        .font(.subheadline).foregroundStyle(Palette.sub)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Join the contest")
                        .font(.callout.weight(.bold))
                        .foregroundStyle(Palette.onOrange)
                        .padding(.horizontal, 18).frame(height: 44)
                        .background(Palette.orange, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .padding(.top, 8)
                }
            }
        }
        .buttonStyle(PressStyle())
    }
}

private struct WeeklyRow: View {
    let occ: Occurrence
    var body: some View {
        let e = occ.event
        let every = "Every " + When.weekdayName(occ.start).capitalized
        let line = [every, e.time ?? "", e.place ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")
        HStack(spacing: 14) {
            VStack(spacing: 0) {
                Text(When.weekday(occ.start)).font(Fonts.label(12)).tracking(1.2).foregroundStyle(Palette.orangeText)
                Text("\(When.dayNumber(occ.start))").font(Fonts.numeral(30)).foregroundStyle(Palette.ink).padding(.trailing, 3)
            }
            .frame(width: 52, height: 56)
            .background(Palette.card, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                Text(e.title).font(.headline).foregroundStyle(Palette.ink).lineLimit(2)
                Text(line).font(.subheadline).foregroundStyle(Palette.sub).lineLimit(2)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Palette.faint)
        }
        .padding(.vertical, 10)
        .contentShape(Rectangle())
    }
}

private struct PostRow: View {
    let post: Post
    var body: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                Text(post.title.capitalizedIfShouting).font(.headline).foregroundStyle(Palette.ink).lineLimit(2)
                if let b = post.body, !b.isEmpty {
                    Text(b).font(.subheadline).foregroundStyle(Palette.sub).lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            if let s = post.photos?.first, let u = URL(string: s) {
                AsyncImage(url: u) { img in
                    img.resizable().scaledToFill()
                } placeholder: {
                    Palette.card
                }
                .frame(width: 56, height: 56)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
        }
        .padding(.vertical, 10)
    }
}

private struct ShabbatBand: View {
    let times: ShabbatTimes
    let teenMinyan: String?
    var body: some View {
        Band {
            VStack(alignment: .leading, spacing: 12) {
                Text(["Shabbat", times.parsha].compactMap { $0 }.joined(separator: " · "))
                    .font(.subheadline.weight(.semibold)).foregroundStyle(Palette.sub)
                HStack(spacing: 0) {
                    column(times.candles ?? "—", "Candles", Palette.ink)
                    Divider().overlay(Palette.lineStrong).padding(.horizontal, 12)
                    column(times.havdalah ?? "—", "Ends", Palette.ink)
                    if let t = teenMinyan, !t.isEmpty {
                        Divider().overlay(Palette.lineStrong).padding(.horizontal, 12)
                        column(t, "Teen Minyan", Palette.blue)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func column(_ value: String, _ label: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value).font(Fonts.numeral(24)).foregroundStyle(color).padding(.trailing, 3).lineLimit(1).minimumScaleFactor(0.7)
            Text(label).font(.footnote).foregroundStyle(Palette.sub).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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
