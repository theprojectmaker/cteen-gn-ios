import SwiftUI
import UIKit

// Home as full-screen stories. Each story is one thing happening: the next events (their flyer fills the screen),
// then the Tefillin challenge, the Chanukah contest and this Shabbat. Tap the right side or swipe for the next one,
// tap the left side to go back. No boxes: the words sit right on the picture. Nothing here writes to the server.

private enum Story: Identifiable {
    case event(Occurrence)
    case challenge(Challenge)
    case contest
    case shabbat(ShabbatTimes, teenMinyan: String?)

    var id: String {
        switch self {
        case .event(let o): "e-\(o.id)"
        case .challenge(let c): "c-\(c.id)"
        case .contest: "contest"
        case .shabbat: "shabbat"
        }
    }
}

struct HomeView: View {
    @Environment(Store.self) private var store
    @State private var index = 0
    @State private var openEvent: Occurrence?
    @State private var openChallenge: Challenge?
    @State private var previewNote = false

    private var stories: [Story] {
        var s: [Story] = store.upcoming.prefix(5).map { .event($0) }
        if let c = store.mainChallenge { s.append(.challenge(c)) }
        if store.showShareLight { s.append(.contest) }
        if let sh = store.shabbat { s.append(.shabbat(sh, teenMinyan: store.teenMinyan)) }
        return s
    }

    var body: some View {
        let list = stories
        GeometryReader { outer in
        let insets = outer.safeAreaInsets
        ZStack {
            Palette.bg.ignoresSafeArea()
            if list.isEmpty {
                EmptyState(loading: store.loading, failed: store.failed)
            } else {
                let i = min(index, list.count - 1)
                ZStack {
                    StoryPage(story: list[i],
                              insets: insets,
                              onPrev: { go(i - 1, count: list.count) },
                              onNext: { go(i + 1, count: list.count) },
                              onOpenEvent: { openEvent = $0 },
                              onOpenChallenge: { openChallenge = $0 },
                              onSignUp: { previewNote = true })
                        .id(list[i].id)
                        .transition(.opacity)
                }
                .ignoresSafeArea()
                .simultaneousGesture(
                    DragGesture(minimumDistance: 25).onEnded { v in
                        guard abs(v.translation.width) > abs(v.translation.height) else { return }
                        go(v.translation.width < 0 ? i + 1 : i - 1, count: list.count)
                    }
                )
                .sensoryFeedback(.selection, trigger: index)
            }
        }
        .overlay(alignment: .top) {
            TopBar(count: list.count, index: index)
        }
        }
        .onChange(of: list.count) { _, n in if index >= n { index = 0 } }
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

    private func go(_ i: Int, count: Int) {
        guard count > 0 else { return }
        withAnimation(.easeInOut(duration: 0.25)) { index = (i + count) % count }
    }
}

// MARK: - The bar on top: story progress, the chapter, the account button

private struct TopBar: View {
    let count: Int
    let index: Int

    var body: some View {
        VStack(spacing: 12) {
            if count > 1 {
                HStack(spacing: 4) {
                    ForEach(0..<count, id: \.self) { i in
                        Capsule()
                            .fill(.white.opacity(i <= index ? 0.95 : 0.3))
                            .frame(height: 3)
                    }
                }
                .animation(.easeOut(duration: 0.2), value: index)
                .accessibilityElement()
                .accessibilityLabel("Story \(index + 1) of \(count)")
            }
            HStack(spacing: 10) {
                if let mark = bundledImage("mark") {
                    Image(uiImage: mark).resizable().scaledToFit().frame(width: 26, height: 32).accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: 0) {
                    Text("CTeen Great Neck").font(.subheadline.weight(.bold))
                    Text("\(When.todayLine().capitalized) · \(When.hebrewDate())")
                        .font(.caption.weight(.medium)).opacity(0.75)
                }
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.35), radius: 6)
                Spacer()
                Button {} label: {
                    Image(systemName: "person.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 40, height: 40)
                }
                .glassEffect(.regular.interactive(), in: .circle)
                .accessibilityLabel("Account")
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 6)
    }
}

// MARK: - One story

private struct StoryPage: View {
    let story: Story
    let insets: EdgeInsets
    let onPrev: () -> Void
    let onNext: () -> Void
    let onOpenEvent: (Occurrence) -> Void
    let onOpenChallenge: (Challenge) -> Void
    let onSignUp: () -> Void
    @Environment(\.openURL) private var openURL

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .bottomLeading) {
                background
                    .frame(width: geo.size.width, height: geo.size.height)
                    .clipped()

                // shade top and bottom so the white words always read
                VStack(spacing: 0) {
                    LinearGradient(colors: [.black.opacity(0.55), .clear], startPoint: .top, endPoint: .bottom)
                        .frame(height: 170)
                    Spacer()
                    LinearGradient(colors: [.clear, .black.opacity(0.55), .black.opacity(0.9)], startPoint: .top, endPoint: .bottom)
                        .frame(height: geo.size.height * 0.5)
                }
                .allowsHitTesting(false)

                // tap left = back, tap right = next (like Instagram)
                HStack(spacing: 0) {
                    Color.clear.contentShape(Rectangle()).frame(width: geo.size.width * 0.3).onTapGesture(perform: onPrev)
                    Color.clear.contentShape(Rectangle()).onTapGesture(perform: onNext)
                }
                .accessibilityHidden(true)

                content
                    .padding(.horizontal, 22)
                    .padding(.bottom, insets.bottom + 18)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .ignoresSafeArea()
    }

    // MARK: picture or color behind the story

    @ViewBuilder private var background: some View {
        switch story {
        case .event(let o):
            StoryPicture(picture: o.event.picture, date: o.start, topInset: insets.top)
        case .challenge:
            ZStack {
                LinearGradient(colors: [Color(hex: 0x0A5C78), Palette.bg], startPoint: .topTrailing, endPoint: .bottomLeading)
                Image(systemName: "flame")
                    .font(.system(size: 360, weight: .ultraLight))
                    .foregroundStyle(Palette.blue.opacity(0.12))
                    .offset(x: 90, y: -120)
            }
        case .contest:
            ZStack {
                LinearGradient(colors: [Color(hex: 0xFF7A2F), Color(hex: 0x7A1E3C), Palette.bg], startPoint: .top, endPoint: .bottom)
                Image(systemName: "sparkles")
                    .font(.system(size: 300, weight: .ultraLight))
                    .foregroundStyle(.white.opacity(0.12))
                    .offset(x: 80, y: -140)
            }
        case .shabbat:
            ZStack {
                LinearGradient(colors: [Color(hex: 0x3B2A6B), Color(hex: 0x16274A), Palette.bg], startPoint: .top, endPoint: .bottom)
                Image(systemName: "moon.stars")
                    .font(.system(size: 300, weight: .ultraLight))
                    .foregroundStyle(.white.opacity(0.1))
                    .offset(x: 80, y: -150)
            }
        }
    }

    // MARK: the words and buttons at the bottom

    @ViewBuilder private var content: some View {
        switch story {
        case .event(let o):
            let e = o.event
            VStack(alignment: .leading, spacing: 10) {
                let tag = o.tag(.now)
                if !tag.isEmpty { Chip(text: tag.capitalized, color: Palette.orange) }
                Text(e.title)
                    .font(.system(size: 34, weight: .heavy))
                    .foregroundStyle(.white)
                    .fixedSize(horizontal: false, vertical: true)
                Text(whenWhere(o))
                    .font(.headline)
                    .foregroundStyle(.white.opacity(0.8))
                HStack(spacing: 10) {
                    if e.signsUpInApp {
                        PrimaryButton(title: "I'm in", action: onSignUp)
                    } else if let s = e.url, let u = URL(string: s) {
                        PrimaryButton(title: "Register") { openURL(u) }
                    }
                    GlassButton(title: "Details") { onOpenEvent(o) }
                }
                .padding(.top, 8)
            }
        case .challenge(let c):
            VStack(alignment: .leading, spacing: 10) {
                Chip(text: "Challenge", color: Palette.blue)
                Text(c.shortTitle)
                    .font(.system(size: 34, weight: .heavy)).foregroundStyle(.white)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("\(c.goal ?? 30)").font(.system(size: 64, weight: .heavy)).foregroundStyle(Palette.blue)
                    Text(c.every == "week" ? "weeks" : "days").font(.title2.weight(.semibold)).foregroundStyle(.white.opacity(0.7))
                }
                if let p = c.prize {
                    Text("Finish and win a \(p.main.prefix(1).lowercased() + p.main.dropFirst()).")
                        .font(.headline).foregroundStyle(.white.opacity(0.85))
                }
                HStack(spacing: 10) {
                    PrimaryButton(title: "Join", action: onSignUp)
                    GlassButton(title: "How it works") { onOpenChallenge(c) }
                }
                .padding(.top, 8)
            }
        case .contest:
            VStack(alignment: .leading, spacing: 10) {
                Chip(text: "Chanukah contest", color: .white, ink: Palette.bg)
                Text("Share the Light")
                    .font(.system(size: 40, weight: .heavy)).foregroundStyle(.white)
                Text("Light your menorah, give menorahs, and win prizes this Chanukah.")
                    .font(.headline).foregroundStyle(.white.opacity(0.85))
                    .fixedSize(horizontal: false, vertical: true)
                PrimaryButton(title: "Join the contest", color: .white) { openURL(Store.shareLightURL) }
                    .padding(.top, 8)
            }
        case .shabbat(let sh, let minyan):
            VStack(alignment: .leading, spacing: 14) {
                Chip(text: "This Shabbat", color: Color(hex: 0xB9A6FF), ink: Palette.bg)
                Text(sh.parsha.map { "Parashat \($0)" } ?? "Shabbat")
                    .font(.system(size: 34, weight: .heavy)).foregroundStyle(.white)
                VStack(alignment: .leading, spacing: 10) {
                    TimeLine(icon: "flame.fill", tint: Palette.orange, label: "Candle lighting", value: sh.candles ?? "—")
                    TimeLine(icon: "moon.stars.fill", tint: Color(hex: 0xB9A6FF), label: "Shabbat ends", value: sh.havdalah ?? "—")
                    if let m = minyan, !m.isEmpty {
                        TimeLine(icon: "person.3.fill", tint: Palette.blue, label: "Teen Minyan", value: m)
                    }
                }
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
}

// MARK: - Small pieces

private struct Chip: View {
    let text: String
    let color: Color
    var ink: Color = Palette.onOrange
    var body: some View {
        Text(text)
            .font(.footnote.weight(.bold))
            .foregroundStyle(ink)
            .padding(.horizontal, 10)
            .frame(height: 26)
            .background(color, in: Capsule())
    }
}

private struct PrimaryButton: View {
    let title: String
    var color: Color = Palette.blue
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.headline)
                .foregroundStyle(Palette.onBlue)
                .padding(.horizontal, 26)
                .frame(height: 50)
                .background(color, in: Capsule())
        }
        .buttonStyle(PressStyle())
    }
}

private struct GlassButton: View {
    let title: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.headline)
                .foregroundStyle(.white)
                .padding(.horizontal, 22)
                .frame(height: 50)
        }
        .glassEffect(.regular.interactive(), in: .capsule)
    }
}

private struct TimeLine: View {
    let icon: String
    let tint: Color
    let label: String
    let value: String
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon).font(.title3).foregroundStyle(tint).frame(width: 28)
            Text(label).font(.headline).foregroundStyle(.white.opacity(0.8))
            Spacer()
            Text(value).font(.system(size: 24, weight: .bold).monospacedDigit()).foregroundStyle(.white)
        }
    }
}

private struct EmptyState: View {
    let loading: Bool
    let failed: Bool
    var body: some View {
        VStack(spacing: 10) {
            if loading {
                ProgressView().tint(Palette.sub)
            } else {
                Text(failed ? "Can't reach the chapter" : "Nothing on the calendar yet")
                    .font(.title2.weight(.heavy)).foregroundStyle(Palette.ink)
                Text(failed ? "Check your connection and try again." : "When the rabbi adds an event it shows up here.")
                    .font(.body).foregroundStyle(Palette.sub).multilineTextAlignment(.center)
            }
        }
        .padding(32)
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

/// A story's full-screen picture. A photo fills the screen. A flyer is shown whole near the top
/// (so the words at the bottom don't cover it), over a blurred, darkened copy of itself that fills the rest.
private struct StoryPicture: View {
    let picture: EventItem.Picture?
    let date: Date
    let topInset: CGFloat
    @State private var image: UIImage?
    @State private var failed = false

    init(picture: EventItem.Picture?, date: Date, topInset: CGFloat) {
        self.picture = picture
        self.date = date
        self.topInset = topInset
        _image = State(initialValue: Pictures.cached(picture))
    }

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .top) {
                Palette.bg
                if let image {
                    let ratio = image.size.width / max(image.size.height, 1)
                    if Pictures.isPoster(picture) || ratio < 0.95 {
                        Image(uiImage: image).resizable().scaledToFill()
                            .frame(width: geo.size.width, height: geo.size.height)
                            .blur(radius: 40)
                            .overlay(Color.black.opacity(0.35))
                            .clipped()
                        Image(uiImage: image).resizable().scaledToFit()
                            .frame(maxWidth: geo.size.width - 24,
                                   maxHeight: max(200, geo.size.height - topInset - 92 - 330))
                            .frame(maxWidth: .infinity)
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .shadow(color: .black.opacity(0.5), radius: 20, y: 10)
                            .padding(.top, topInset + 92)
                    } else {
                        Image(uiImage: image).resizable().scaledToFill()
                            .frame(width: geo.size.width, height: geo.size.height)
                            .clipped()
                    }
                } else if picture == nil || failed {
                    LinearGradient(colors: [Palette.raised, Palette.bg], startPoint: .top, endPoint: .bottom)
                } else {
                    ProgressView().tint(.white).frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
        .task(id: picture) {
            guard image == nil, picture != nil else { return }
            let ui = await Pictures.load(picture)
            withAnimation(.easeOut(duration: 0.3)) { image = ui }
            failed = ui == nil
        }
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
