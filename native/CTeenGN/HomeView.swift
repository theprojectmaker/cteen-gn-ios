import SwiftUI
import UIKit

// Home, rebuilt with Apple's own pieces: a swipeable ticket carousel of the next events,
// the challenge scoreboard, the Chanukah contest, weekly events, the newest posts and this Shabbat.

struct HomeView: View {
    @Environment(Store.self) private var store
    @State private var openEvent: Occurrence?
    @State private var openChallenge: Challenge?
    @State private var previewNote = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    header
                        .padding(.horizontal, 20)

                    let pages = Schedule.carousel(store.upcoming)
                    if pages.isEmpty {
                        EmptyCarousel(loading: store.loading, failed: store.failed)
                            .padding(.horizontal, 20)
                            .padding(.top, 20)
                    } else {
                        TicketCarousel(pages: pages, onOpen: { openEvent = $0 }, onSignUp: { _ in previewNote = true })
                            .padding(.top, 18)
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
                    .padding(.top, 32)
                    .padding(.bottom, 40)
                }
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

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            if let mark = bundledImage("mark") {
                Image(uiImage: mark)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 34, height: 44)
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("CTEEN GREAT NECK")
                    .font(Fonts.display(28))
                    .foregroundStyle(Palette.ink)
                    .padding(.trailing, 4)
                HStack(spacing: 8) {
                    Text(When.todayLine()).foregroundStyle(Palette.sub)
                    Text(When.hebrewDate().uppercased()).foregroundStyle(Palette.faint)
                }
                .font(Fonts.label(13))
                .tracking(1.2)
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
        .padding(.top, 8)
    }
}

// MARK: - The ticket carousel

private struct TicketCarousel: View {
    let pages: [Occurrence]
    let onOpen: (Occurrence) -> Void
    let onSignUp: (Occurrence) -> Void
    @State private var current: String?

    private var index: Int { pages.firstIndex(where: { $0.id == current }) ?? 0 }

    var body: some View {
        VStack(spacing: 14) {
            ScrollView(.horizontal) {
                LazyHStack(spacing: 12) {
                    ForEach(pages) { o in
                        Ticket(occ: o, onOpen: { onOpen(o) }, onSignUp: { onSignUp(o) })
                            .containerRelativeFrame(.horizontal)
                            .scrollTransition(.interactive, axis: .horizontal) { view, phase in
                                view
                                    .scaleEffect(phase.isIdentity ? 1 : 0.94)
                                    .opacity(phase.isIdentity ? 1 : 0.6)
                            }
                    }
                }
                .scrollTargetLayout()
            }
            .contentMargins(.horizontal, 20, for: .scrollContent)
            .scrollTargetBehavior(.viewAligned)
            .scrollPosition(id: $current)
            .scrollIndicators(.hidden)
            .sensoryFeedback(.selection, trigger: current)

            if pages.count > 1 {
                SlantBars(count: pages.count, index: index)
            }
        }
    }
}

/// One event as a ticket: the picture, a tear line, and the stub with the day, the big time, the title and the button.
private struct Ticket: View {
    let occ: Occurrence
    let onOpen: () -> Void
    let onSignUp: () -> Void
    @Environment(\.openURL) private var openURL

    var body: some View {
        let e = occ.event
        let tag = occ.tag(.now)
        let big = occ.bigTime
        VStack(spacing: 0) {
            Button(action: onOpen) {
                Color.clear
                    .frame(maxWidth: .infinity)
                    .frame(height: 340)
                    .overlay { EventPicture(occ: occ) }
                    .clipped()
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressStyle())
            .accessibilityLabel("\(e.title). Opens the event")

            Perforation()

            VStack(alignment: .leading, spacing: 14) {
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
                            .lineLimit(3)
                            .padding(.trailing, 3)
                            .padding(.top, 22)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                }
                .buttonStyle(.plain)

                action
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
            .background(Palette.card)
        }
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .shadow(color: .black.opacity(0.45), radius: 18, y: 12)
    }

    @ViewBuilder private var action: some View {
        let e = occ.event
        if e.signsUpInApp {
            HStack(spacing: 12) {
                SlabButton(title: "I'm in", kind: .cyan, action: onSignUp)
                SlabButton(title: "I'm out", kind: .ghost, action: onSignUp)
                    .frame(width: 120)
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
                .stroke(Palette.bg, style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [8, 7]))
            }
            HStack {
                Circle().fill(Palette.bg).frame(width: 20, height: 20).offset(x: -10)
                Spacer()
                Circle().fill(Palette.bg).frame(width: 20, height: 20).offset(x: 10)
            }
        }
        .frame(height: 20)
        .accessibilityHidden(true)
    }
}

/// The event's picture. Posters are shown whole on a blurred copy of themselves; photos fill the space.
struct EventPicture: View {
    let occ: Occurrence

    var body: some View {
        switch occ.event.picture {
        case .bundled(let name):
            if let ui = bundledImage(name) {
                Image(uiImage: ui).resizable().scaledToFill()
            } else {
                DatePoster(date: occ.start)
            }
        case .remote(let url, let poster):
            RemotePicture(url: url, poster: poster, date: occ.start)
        case nil:
            DatePoster(date: occ.start)
        }
    }
}

/// A picture from the chapter server. Posters, and any picture taller than it is wide, are shown whole
/// (never cropped) on a blurred copy of themselves; only landscape photos fill the space. Same rule as the Expo app.
private struct RemotePicture: View {
    let url: URL
    let poster: Bool
    let date: Date
    @State private var image: UIImage?
    @State private var failed = false

    private static let cache = NSCache<NSURL, UIImage>()

    var body: some View {
        ZStack {
            if let image {
                let whole = poster || image.size.width / max(image.size.height, 1) < 0.95
                if whole {
                    Image(uiImage: image).resizable().scaledToFill().blur(radius: 28).opacity(0.55)
                    Image(uiImage: image).resizable().scaledToFit().padding(10)
                } else {
                    Image(uiImage: image).resizable().scaledToFill()
                }
            } else if failed {
                DatePoster(date: date)
            } else {
                Palette.raised
                ProgressView().tint(Palette.sub)
            }
        }
        .task(id: url) { await load() }
    }

    private func load() async {
        if let hit = Self.cache.object(forKey: url as NSURL) { image = hit; return }
        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            guard let ui = UIImage(data: data) else { failed = true; return }
            Self.cache.setObject(ui, forKey: url as NSURL)
            withAnimation(.easeOut(duration: 0.25)) { image = ui }
        } catch {
            failed = true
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
