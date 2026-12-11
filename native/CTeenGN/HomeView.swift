import SwiftUI
import UIKit
import CoreImage

// Home: a native navigation bar (chapter name, today's date, account button) over one scrolling page.
// 1. Up next: big swipeable event cards, the flyer or photo with the title and I'm in on it.
// 2. This Shabbat: a plain list of the times.
// 3. Going on now: the Tefillin challenge and Share the Light, on the chapter's own photos.
// Nothing here writes to the server.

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
private func titleFont(_ size: CGFloat) -> Font { blockFont(size) }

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
    var tilt: Double = -1.5
    var body: some View {
        Text(text.uppercased())
            .font(blockFont(size))
            .foregroundStyle(Brand.ink)
            .padding(.horizontal, size * 0.4)
            .padding(.vertical, size * 0.12)
            .background(color)
            .overlay(Distress(color: Brand.ink, density: 0.5, seed: UInt64(text.count * 31 + 3)))
            .rotationEffect(.degrees(tilt))
            .accessibilityLabel(text)
    }
}

/// The chapter mark for the top bar: the stamped "C" block, then TEEN / GREAT NECK.
private struct Wordmark: View {
    var body: some View {
        HStack(spacing: 8) {
            Text("C")
                .font(blockFont(30))
                .foregroundStyle(Brand.ink)
                .frame(width: 34, height: 38)
                .background(Brand.aqua)
                .overlay(Distress(density: 0.9, seed: 11))
            VStack(alignment: .leading, spacing: 2) {
                Text("TEEN")
                    .font(blockFont(14))
                    .foregroundStyle(Brand.ink)
                    .padding(.horizontal, 5)
                    .background(Brand.orange)
                    .overlay(Distress(density: 0.6, seed: 5))
                Text("GREAT NECK")
                    .font(blockFont(15))
                    .foregroundStyle(Brand.aqua)
            }
        }
        .fixedSize()
        .accessibilityElement()
        .accessibilityLabel("CTeen Great Neck")
    }
}

struct HomeView: View {
    @Environment(Store.self) private var store
    @Environment(\.openURL) private var openURL
    @State private var page: String?
    @State private var openEvent: Occurrence?
    @State private var openChallenge: Challenge?
    @State private var previewNote = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 34) {
                    Text("\(When.todayLine()) · \(When.hebrewDate().uppercased())")
                        .font(blockFont(16))
                        .foregroundStyle(.white.opacity(0.55))
                        .padding(.horizontal, 20)
                        .padding(.bottom, -16)
                    let events = Array(store.upcoming.prefix(6))
                    if events.isEmpty {
                        EmptyState(loading: store.loading, failed: store.failed)
                            .frame(maxWidth: .infinity, minHeight: 300)
                    } else {
                        upNext(events)
                    }
                    if let sh = store.shabbat { shabbat(sh) }
                    goingOn
                }
                .padding(.top, 8)
                .padding(.bottom, 40)
            }
            .scrollIndicators(.hidden)
            .background {
                ZStack(alignment: .topTrailing) {
                    Brand.night
                    Distress(color: Brand.aqua, density: 0.05, seed: 21)
                        .frame(width: 260, height: 260)
                        .mask(RadialGradient(colors: [.white, .clear], center: .topTrailing, startRadius: 0, endRadius: 260))
                    if let g = bundledImage("grain") {
                        Image(uiImage: g).resizable(resizingMode: .tile).opacity(0.5).blendMode(.overlay)
                    }
                }
                .ignoresSafeArea()
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Wordmark() }
                    .sharedBackgroundVisibility(.hidden)
                ToolbarItem(placement: .topBarTrailing) {
                    Button { } label: { Image(systemName: "person.fill") }
                        .accessibilityLabel("Account")
                }
            }
            .refreshable { await store.load() }
        }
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

    // MARK: 1. Up next

    private func upNext(_ events: [Occurrence]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle("Up next", color: Brand.aqua)
            GeometryReader { g in
                ScrollView(.horizontal) {
                    LazyHStack(spacing: 12) {
                        ForEach(events) { o in
                            EventStory(occ: o, insets: EdgeInsets(top: 16, leading: 0, bottom: 20, trailing: 0),
                                       size: CGSize(width: g.size.width - 40, height: 540)) {
                                eventWords(o)
                            }
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                            .contentShape(RoundedRectangle(cornerRadius: 6))
                            .onTapGesture { openEvent = o }
                            .id(o.id)
                        }
                    }
                    .scrollTargetLayout()
                }
                .contentMargins(.horizontal, 20, for: .scrollContent)
                .scrollTargetBehavior(.viewAligned)
                .scrollPosition(id: $page)
                .scrollIndicators(.hidden)
            }
            .frame(height: 540)
            if events.count > 1 {
                HStack(spacing: 5) {
                    ForEach(events) { o in
                        Rectangle()
                            .fill((page ?? events[0].id) == o.id ? Brand.aqua : Color.white.opacity(0.25))
                            .frame(width: (page ?? events[0].id) == o.id ? 22 : 8, height: 4)
                    }
                }
                .animation(.snappy, value: page)
                .frame(maxWidth: .infinity)
                .accessibilityHidden(true)
            }
        }
    }

    @ViewBuilder private func eventWords(_ o: Occurrence) -> some View {
        let e = o.event
        VStack(alignment: .leading, spacing: 8) {
            let tag = o.tag(.now)
            if !tag.isEmpty {
                Stamp(text: tag, color: Brand.orange, size: 15)
            }
            Text(e.title.uppercased())
                .font(titleFont(e.title.count > 22 ? 30 : 38))
                .foregroundStyle(.white)
                .lineLimit(3)
                .minimumScaleFactor(0.75)
                .fixedSize(horizontal: false, vertical: true)
            Text(whenWhere(o))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white.opacity(0.85))
            HStack(spacing: 10) {
                if e.signsUpInApp {
                    PrimaryButton(title: "I'm in") { previewNote = true }
                } else if let s = e.url, let u = URL(string: s) {
                    PrimaryButton(title: "Register", icon: "arrow.up.right") { openURL(u) }
                }
                GlassButton(title: "Details") { openEvent = o }
            }
            .padding(.top, 6)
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

    private func shabbat(_ sh: ShabbatTimes) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle("This Shabbat", color: Brand.orange, detail: sh.parsha.map { "Parashat \($0)" })
            VStack(spacing: 0) {
                TimeRow(icon: "flame.fill", tint: Brand.orange, label: "Candle lighting", value: sh.candles ?? "—")
                Divider().overlay(Palette.line).padding(.leading, 56)
                TimeRow(icon: "moon.stars.fill", tint: Brand.aqua, label: "Shabbat ends", value: sh.havdalah ?? "—")
                if let m = store.teenMinyan, !m.isEmpty {
                    Divider().overlay(Palette.line).padding(.leading, 56)
                    TimeRow(icon: "person.3.fill", tint: Brand.aqua, label: "Teen Minyan", value: m)
                }
            }
            .background(Brand.panel, in: RoundedRectangle(cornerRadius: 6))
            .padding(.horizontal, 20)
        }
    }

    // MARK: 3. Going on now

    @ViewBuilder private var goingOn: some View {
        let c = store.mainChallenge
        if c != nil || store.showShareLight {
            VStack(alignment: .leading, spacing: 12) {
                SectionTitle("Going on now", color: Brand.aqua)
                VStack(spacing: 12) {
                    if let c {
                        PhotoBanner(photo: "teens-group", tint: Color(hex: 0x05384A),
                                    eyebrow: "Challenge", title: c.shortTitle.capitalizedIfShouting,
                                    line: c.prize.map { "\(c.goal ?? 30) days · win a \($0.main.prefix(1).lowercased() + $0.main.dropFirst())" }
                                        ?? "\(c.goal ?? 30) days in a row",
                                    button: "Join") { openChallenge = c }
                    }
                    if store.showShareLight {
                        PhotoBanner(photo: "teens-pair", tint: Color(hex: 0x7A2A08),
                                    eyebrow: "Chanukah contest", title: "Share the Light",
                                    line: "Light, give menorahs, win prizes",
                                    button: "Join") { openURL(Store.shareLightURL) }
                    }
                }
                .padding(.horizontal, 20)
            }
        }
    }
}

// MARK: - Section pieces

private struct SectionTitle: View {
    let title: String
    var color: Color
    var detail: String? = nil
    init(_ title: String, color: Color, detail: String? = nil) { self.title = title; self.color = color; self.detail = detail }
    var body: some View {
        HStack(alignment: .center) {
            Stamp(text: title, color: color, size: 22)
            Spacer()
            if let detail { Text(detail.uppercased()).font(blockFont(15)).foregroundStyle(.white.opacity(0.55)) }
        }
        .padding(.horizontal, 20)
        .accessibilityAddTraits(.isHeader)
    }
}

private struct TimeRow: View {
    let icon: String
    let tint: Color
    let label: String
    let value: String
    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Brand.ink)
                .frame(width: 30, height: 30)
                .background(tint)
            Text(label).font(.body).foregroundStyle(.white)
            Spacer()
            Text(value).font(blockFont(22).monospacedDigit()).foregroundStyle(.white)
        }
        .padding(.horizontal, 14)
        .frame(height: 54)
    }
}

/// A wide photo card: one of the chapter's photos with a title and a Join button on it.
private struct PhotoBanner: View {
    let photo: String
    let tint: Color
    let eyebrow: String
    let title: String
    let line: String
    let button: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            ZStack(alignment: .bottomLeading) {
                Color.clear.frame(height: 190)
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
                        Text(eyebrow.uppercased()).font(blockFont(14)).foregroundStyle(Brand.aqua)
                        Text(title.uppercased()).font(titleFont(30)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.7)
                        Text(line).font(.subheadline).foregroundStyle(.white.opacity(0.85)).lineLimit(1)
                    }
                    Spacer(minLength: 12)
                    Text(button.uppercased())
                        .font(blockFont(18))
                        .foregroundStyle(Brand.ink)
                        .padding(.horizontal, 16).frame(height: 38)
                        .background(Brand.orange)
                }
                .padding(16)
            }
            .clipShape(RoundedRectangle(cornerRadius: 6))
        }
        .buttonStyle(PressStyle())
    }
}

// MARK: - Small pieces

private struct PrimaryButton: View {
    let title: String
    var icon: String? = nil
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let icon { Image(systemName: icon).font(.subheadline.weight(.black)) }
                Text(title.uppercased()).font(blockFont(22))
            }
            .foregroundStyle(Brand.ink)
            .padding(.horizontal, 26)
            .frame(height: 50)
            .background(Brand.aqua)
            .overlay(Distress(density: 0.35, seed: 9))
        }
        .buttonStyle(PressStyle())
    }
}

private struct GlassButton: View {
    let title: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title.uppercased())
                .font(blockFont(22))
                .foregroundStyle(.white)
                .padding(.horizontal, 22)
                .frame(height: 50)
                .overlay(Rectangle().strokeBorder(.white.opacity(0.85), lineWidth: 2))
        }
        .buttonStyle(PressStyle())
    }
}

private struct BigTime: View {
    let label: String
    let value: String
    let tint: Color
    var body: some View {
        let parts = When.clock(value).map(When.clockParts) ?? (time: value, ampm: "")
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.footnote.weight(.semibold)).foregroundStyle(tint)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(parts.time)
                    .font(.system(size: 30, weight: .black).width(.expanded).monospacedDigit())
                    .foregroundStyle(.white)
                Text(parts.ampm).font(.caption.weight(.bold)).foregroundStyle(.white.opacity(0.6))
            }
            .lineLimit(1).minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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

/// An event story.
/// Photo (landscape): fills the whole screen, shaded so the words on it read.
/// Flyer (tall): stacked above the words, as big as the room left allows, on a backdrop in the flyer's own colour,
/// so the words never cover the flyer.
private struct EventStory<Words: View>: View {
    let occ: Occurrence
    let insets: EdgeInsets
    let size: CGSize
    @ViewBuilder let words: () -> Words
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
                let base = tone ?? Palette.bg
                LinearGradient(colors: [base, base.mix(with: .black, by: 0.6), .black], startPoint: .top, endPoint: .bottom)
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
