import SwiftUI
import UIKit

// Home. Laid out like Apple's own "today" screens: a greeting, one big "Up next" card, a rail of what is
// coming after it, two glance tiles (the challenge and this Shabbat), the Chanukah contest, then posts and
// weekly events. Everything comes from the chapter's live content; nothing here writes to the server.

struct HomeView: View {
    @Environment(Store.self) private var store
    @State private var openEvent: Occurrence?
    @State private var openChallenge: Challenge?
    @State private var previewNote = false

    var body: some View {
        NavigationStack {
            ScrollView {
                let upcoming = store.upcoming
                let next = Schedule.carousel(upcoming).first
                let later = upcoming.filter { $0.id != next?.id }

                VStack(alignment: .leading, spacing: 0) {
                    Greeting()
                        .padding(.horizontal, 20)
                        .padding(.top, 4)

                    if let next {
                        UpNextCard(occ: next, onOpen: { openEvent = next }, onSignUp: { previewNote = true })
                            .padding(.horizontal, 16)
                            .padding(.top, 18)
                    } else {
                        EmptyState(loading: store.loading, failed: store.failed)
                            .padding(.horizontal, 20)
                            .padding(.top, 18)
                    }

                    if !later.isEmpty {
                        SectionTitle("Coming up")
                            .padding(.horizontal, 20)
                            .padding(.top, 30)
                        ComingUpRail(items: Array(later.prefix(8))) { openEvent = $0 }
                    }

                    GlanceRow(challenge: store.mainChallenge,
                              shabbat: store.shabbat,
                              teenMinyan: store.teenMinyan,
                              onChallenge: { if let c = store.mainChallenge { openChallenge = c } })
                        .padding(.horizontal, 16)
                        .padding(.top, 30)

                    if store.showShareLight {
                        ShareLightBanner()
                            .padding(.horizontal, 16)
                            .padding(.top, 12)
                    }

                    if !store.latestPosts.isEmpty {
                        SectionTitle("From Rabbi Zevy")
                            .padding(.horizontal, 20)
                            .padding(.top, 30)
                        PostRail(posts: store.latestPosts)
                    }

                    if !store.weekly.isEmpty {
                        SectionTitle("Every week")
                            .padding(.horizontal, 20)
                            .padding(.top, 30)
                        VStack(spacing: 0) {
                            ForEach(Array(store.weekly.enumerated()), id: \.element.id) { i, o in
                                Button { openEvent = o } label: { WeeklyRow(occ: o) }
                                    .buttonStyle(PressStyle())
                                if i < store.weekly.count - 1 {
                                    Divider().overlay(Palette.line).padding(.leading, 82)
                                }
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 4)
                        .background(Palette.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                        .padding(.horizontal, 16)
                    }
                }
                .padding(.bottom, 36)
            }
            .scrollIndicators(.hidden)
            .background(Backdrop())
            .refreshable { await store.load() }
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
}

// MARK: - Greeting

private struct Greeting: View {
    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    if let mark = bundledImage("mark") {
                        Image(uiImage: mark).resizable().scaledToFit().frame(height: 16).accessibilityHidden(true)
                    }
                    Text("\(When.todayLine()) · \(When.hebrewDate().uppercased())")
                        .font(Fonts.label(13))
                        .tracking(1.2)
                        .foregroundStyle(Palette.sub)
                }
                Text(greeting.uppercased())
                    .font(Fonts.display(38))
                    .foregroundStyle(Palette.ink)
                    .padding(.trailing, 5)
            }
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
    }

    private var greeting: String {
        let h = When.cal.component(.hour, from: .now)
        return h < 12 ? "Good morning" : h < 17 ? "Good afternoon" : "Good evening"
    }
}

private struct SectionTitle: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text)
            .font(.title3.weight(.bold))
            .foregroundStyle(Palette.ink)
            .padding(.bottom, 12)
            .accessibilityAddTraits(.isHeader)
    }
}

// MARK: - Up next

/// The next event as one big card: its picture, a "when" chip, the title, the facts and the button.
private struct UpNextCard: View {
    let occ: Occurrence
    let onOpen: () -> Void
    let onSignUp: () -> Void
    @Environment(\.openURL) private var openURL

    var body: some View {
        let e = occ.event
        let tag = occ.tag(.now)
        VStack(alignment: .leading, spacing: 0) {
            Button(action: onOpen) {
                PictureBox(picture: e.picture, date: occ.start)
                    .frame(height: 300)
                    .overlay(alignment: .topLeading) {
                        Text(tag.isEmpty ? "UP NEXT" : tag)
                            .font(Fonts.label(13))
                            .tracking(1.4)
                            .foregroundStyle(Palette.onOrange)
                            .padding(.horizontal, 10)
                            .frame(height: 26)
                            .background(Palette.orange, in: Capsule())
                            .padding(14)
                    }
            }
            .buttonStyle(PressStyle())
            .accessibilityLabel("\(e.title). Opens the event")

            VStack(alignment: .leading, spacing: 10) {
                Button(action: onOpen) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(e.title.uppercased())
                            .font(Fonts.display(30))
                            .foregroundStyle(Palette.ink)
                            .padding(.trailing, 4)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                        FactLine(occ: occ)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.plain)

                actions.padding(.top, 6)
            }
            .padding(16)
        }
        .background(Palette.card)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Color.white.opacity(0.06)))
        .shadow(color: .black.opacity(0.35), radius: 20, y: 10)
    }

    @ViewBuilder private var actions: some View {
        let e = occ.event
        if e.signsUpInApp {
            HStack(spacing: 10) {
                SlabButton(title: "I'm in", kind: .cyan, height: 50, action: onSignUp)
                SlabButton(title: "Can't make it", kind: .ghost, height: 50, action: onSignUp)
            }
        } else if let s = e.url, let u = URL(string: s) {
            SlabButton(title: "Register", kind: .cyan, height: 50) { openURL(u) }
        } else {
            SlabButton(title: "Details", kind: .ghost, height: 50, action: onOpen)
        }
    }
}

/// "Thu, Dec 10–11 · 6:00 PM" and the place, with small icons.
private struct FactLine: View {
    let occ: Occurrence
    var body: some View {
        let e = occ.event
        VStack(alignment: .leading, spacing: 4) {
            Label {
                Text(whenText).foregroundStyle(Palette.ink.opacity(0.9))
            } icon: {
                Image(systemName: "calendar").foregroundStyle(Palette.blue)
            }
            if let p = e.place, !p.isEmpty {
                Label {
                    Text(p).foregroundStyle(Palette.sub)
                } icon: {
                    Image(systemName: "mappin.and.ellipse").foregroundStyle(Palette.blue)
                }
            }
        }
        .font(.subheadline.weight(.medium))
        .labelStyle(TightLabel())
    }

    private var whenText: String {
        let day = occ.dayText.capitalized
        if let c = occ.clock { let p = When.clockParts(c); return "\(day) · \(p.time) \(p.ampm)" }
        if let t = occ.event.time, !t.isEmpty { return "\(day) · \(t)" }
        return day
    }
}

private struct TightLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 8) {
            configuration.icon.frame(width: 18)
            configuration.title
        }
    }
}

// MARK: - Coming up

private struct ComingUpRail: View {
    let items: [Occurrence]
    let onOpen: (Occurrence) -> Void

    var body: some View {
        ScrollView(.horizontal) {
            LazyHStack(alignment: .top, spacing: 12) {
                ForEach(items) { o in
                    Button { onOpen(o) } label: { ComingUpCard(occ: o) }
                        .buttonStyle(PressStyle())
                }
            }
            .scrollTargetLayout()
        }
        .contentMargins(.horizontal, 16, for: .scrollContent)
        .scrollTargetBehavior(.viewAligned)
        .scrollIndicators(.hidden)
    }
}

private struct ComingUpCard: View {
    let occ: Occurrence
    var body: some View {
        let e = occ.event
        let tag = occ.tag(.now)
        VStack(alignment: .leading, spacing: 8) {
            PictureBox(picture: e.picture, date: occ.start)
                .frame(width: 168, height: 210)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            Text(tag.isEmpty ? occ.dayText : tag)
                .font(Fonts.label(12))
                .tracking(1.2)
                .foregroundStyle(Palette.orangeText)
                .lineLimit(1)
            Text(e.title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Palette.ink)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .frame(width: 168, alignment: .leading)
        }
        .frame(width: 168, alignment: .leading)
    }
}

// MARK: - Glance tiles

private struct GlanceRow: View {
    let challenge: Challenge?
    let shabbat: ShabbatTimes?
    let teenMinyan: String?
    let onChallenge: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            if let challenge {
                Button(action: onChallenge) { ChallengeTile(challenge: challenge) }
                    .buttonStyle(PressStyle())
            }
            if let shabbat {
                ShabbatTile(times: shabbat, teenMinyan: teenMinyan)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

private struct Tile<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content }
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Palette.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Color.white.opacity(0.06)))
    }
}

private struct ChallengeTile: View {
    let challenge: Challenge
    var body: some View {
        Tile {
            Text(challenge.shortTitle.uppercased())
                .font(Fonts.label(12)).tracking(1.2).foregroundStyle(Palette.sub).lineLimit(1)
            HStack(alignment: .lastTextBaseline, spacing: 4) {
                Text("\(challenge.goal ?? 30)")
                    .font(Fonts.numeral(46)).foregroundStyle(Palette.blue).padding(.trailing, 4)
                Text(challenge.every == "week" ? "WEEKS" : "DAYS")
                    .font(Fonts.quiet(18)).foregroundStyle(Palette.faint)
            }
            .padding(.top, 2)
            if let prize = challenge.prize {
                Text("Win a \(prize.main.prefix(1).lowercased() + prize.main.dropFirst())")
                    .font(.footnote.weight(.medium)).foregroundStyle(Palette.ink.opacity(0.85))
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            Text("JOIN")
                .font(Fonts.display(16))
                .foregroundStyle(Palette.onBlue)
                .padding(.horizontal, 16).frame(height: 32)
                .background(Palette.blue, in: Capsule())
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(challenge.title). Join")
    }
}

private struct ShabbatTile: View {
    let times: ShabbatTimes
    let teenMinyan: String?
    var body: some View {
        Tile {
            Text(["SHABBAT", times.parsha?.uppercased()].compactMap { $0 }.joined(separator: " · "))
                .font(Fonts.label(12)).tracking(1.2).foregroundStyle(Palette.sub).lineLimit(1)
            VStack(alignment: .leading, spacing: 8) {
                row("flame.fill", Palette.orange, times.candles ?? "—", "Candles")
                row("moon.stars.fill", Palette.blue, times.havdalah ?? "—", "Ends")
                if let t = teenMinyan, !t.isEmpty {
                    row("person.3.fill", Palette.blue, t, "Teen Minyan")
                }
            }
            .padding(.top, 10)
        }
    }

    private func row(_ icon: String, _ tint: Color, _ value: String, _ label: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon).font(.caption).foregroundStyle(tint).frame(width: 16)
            VStack(alignment: .leading, spacing: 0) {
                Text(value).font(Fonts.numeral(20)).foregroundStyle(Palette.ink).padding(.trailing, 3)
                Text(label).font(.caption2).foregroundStyle(Palette.sub)
            }
        }
    }
}

// MARK: - Contest banner

private struct ShareLightBanner: View {
    @Environment(\.openURL) private var openURL
    var body: some View {
        Button { openURL(Store.shareLightURL) } label: {
            HStack(spacing: 14) {
                Image(systemName: "flame.fill")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(Palette.onOrange)
                    .frame(width: 48, height: 48)
                    .background(Palette.orange, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text("SHARE THE LIGHT")
                        .font(Fonts.display(22)).foregroundStyle(Palette.ink).padding(.trailing, 3)
                    Text("Chanukah contest: light, give menorahs, win prizes")
                        .font(.footnote).foregroundStyle(Palette.sub).lineLimit(2)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Palette.faint)
            }
            .padding(14)
            .background(
                LinearGradient(colors: [Palette.orange.opacity(0.22), Palette.orange.opacity(0.06)], startPoint: .leading, endPoint: .trailing),
                in: RoundedRectangle(cornerRadius: 20, style: .continuous)
            )
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Palette.orange.opacity(0.25)))
        }
        .buttonStyle(PressStyle())
    }
}

// MARK: - Posts

private struct PostRail: View {
    let posts: [Post]
    var body: some View {
        ScrollView(.horizontal) {
            LazyHStack(alignment: .top, spacing: 12) {
                ForEach(posts) { PostCard(post: $0) }
            }
            .scrollTargetLayout()
        }
        .contentMargins(.horizontal, 16, for: .scrollContent)
        .scrollTargetBehavior(.viewAligned)
        .scrollIndicators(.hidden)
    }
}

private struct PostCard: View {
    let post: Post
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let s = post.photos?.first, let u = URL(string: s) {
                PictureBox(picture: .remote(u, poster: false), date: .now, fill: true)
                    .frame(height: 150)
            } else {
                ZStack(alignment: .bottomLeading) {
                    LinearGradient(colors: [Palette.blue.opacity(0.35), Palette.raised], startPoint: .topTrailing, endPoint: .bottomLeading)
                    Image(systemName: "megaphone.fill")
                        .font(.system(size: 26, weight: .semibold))
                        .foregroundStyle(Palette.ink.opacity(0.85))
                        .padding(14)
                }
                .frame(height: 150)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(post.title.capitalizedIfShouting)
                    .font(.subheadline.weight(.semibold)).foregroundStyle(Palette.ink).lineLimit(2)
                if let b = post.body, !b.isEmpty {
                    Text(b).font(.footnote).foregroundStyle(Palette.sub).lineLimit(2)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, minHeight: 86, alignment: .topLeading)
        }
        .frame(width: 250)
        .background(Palette.card)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

// MARK: - Weekly

private struct WeeklyRow: View {
    let occ: Occurrence
    var body: some View {
        let e = occ.event
        let line = [e.time ?? "", e.place ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")
        HStack(spacing: 14) {
            VStack(spacing: 0) {
                Text(When.weekday(occ.start)).font(Fonts.label(12)).tracking(1.2).foregroundStyle(Palette.orangeText)
                Text("\(When.dayNumber(occ.start))").font(Fonts.numeral(28)).foregroundStyle(Palette.ink).padding(.trailing, 3)
            }
            .frame(width: 54, height: 56)
            .background(Palette.raised, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                Text(e.title).font(.headline).foregroundStyle(Palette.ink).lineLimit(2)
                Text("Every \(When.weekdayName(occ.start).capitalized)\(line.isEmpty ? "" : " · " + line)")
                    .font(.subheadline).foregroundStyle(Palette.sub).lineLimit(2)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Palette.faint)
        }
        .padding(.vertical, 12)
        .contentShape(Rectangle())
    }
}

private struct EmptyState: View {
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
        .frame(maxWidth: .infinity, minHeight: 260, alignment: .leading)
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

/// A picture that fills whatever frame it is given. A flyer (a poster, or anything taller than wide) is shown
/// whole, never cropped, over a soft blurred copy of itself; a landscape photo fills the frame.
struct PictureBox: View {
    let picture: EventItem.Picture?
    let date: Date
    /// Always fill the frame (photos in posts), even when the picture is tall.
    var fill: Bool = false
    @State private var image: UIImage?
    @State private var failed = false

    init(picture: EventItem.Picture?, date: Date, fill: Bool = false) {
        self.picture = picture
        self.date = date
        self.fill = fill
        _image = State(initialValue: Pictures.cached(picture))
    }

    var body: some View {
        ZStack {
            Palette.raised
            if let image {
                let ratio = image.size.width / max(image.size.height, 1)
                if !fill && (Pictures.isPoster(picture) || ratio < 0.95) {
                    // each layer is pinned to the frame, so the blurred copy can never make the flyer bigger
                    Color.clear
                        .overlay { Image(uiImage: image).resizable().scaledToFill().blur(radius: 24).opacity(0.5) }
                        .clipped()
                    Color.black.opacity(0.15)
                    Image(uiImage: image).resizable().scaledToFit()
                        .shadow(color: .black.opacity(0.4), radius: 10, y: 4)
                        .padding(.vertical, 12)
                } else {
                    Color.clear
                        .overlay { Image(uiImage: image).resizable().scaledToFill() }
                        .clipped()
                }
            } else if picture == nil || failed {
                DatePoster(date: date)
            } else {
                ProgressView().tint(Palette.sub)
            }
        }
        .clipped()
        .task(id: picture) {
            guard image == nil, picture != nil else { return }
            let ui = await Pictures.load(picture)
            withAnimation(.easeOut(duration: 0.25)) { image = ui }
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
                Text(When.weekday(date)).font(Fonts.label(14)).tracking(1.6).foregroundStyle(Palette.blue)
                Text("\(When.dayNumber(date))").font(Fonts.numeral(110)).foregroundStyle(Palette.ink).padding(.trailing, 14)
                Text(When.month(date)).font(Fonts.label(14)).tracking(1.6).foregroundStyle(Palette.sub)
            }
            .padding(16)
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
