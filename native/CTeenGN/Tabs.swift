import SwiftUI

// The Events, Feed and Chapter tabs, in the same Stamp look as Home.

struct StampBackground: View {
    var body: some View {
        ZStack {
            Brand.night
            if let g = bundledImage("grain") {
                Image(uiImage: g).resizable(resizingMode: .tile).opacity(0.5).blendMode(.overlay)
            }
        }
        .ignoresSafeArea()
    }
}

/// The top bar on every tab but Home: the tab's name and the account button.
struct PageBar: View {
    let title: String
    var scrolled: Bool
    @Environment(Store.self) private var store
    var body: some View {
        HStack(alignment: .center) {
            Text(title.uppercased()).font(blockFont(34)).foregroundStyle(.white)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            HStack(spacing: 8) {
                BellButton()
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
    }
}

/// A scrolling tab page: title bar on top, room for the tab bar below, pull to refresh.
struct StampPage<Content: View>: View {
    let title: String
    @ViewBuilder let content: () -> Content
    @Environment(Store.self) private var store
    @State private var scrolled = false
    var body: some View {
        ScrollView {
            content()
                .padding(.top, 10)
                .padding(.bottom, 30 + StampTabBar.height)
        }
        .scrollIndicators(.hidden)
        .background(StampBackground())
        .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 8 } action: { _, v in
            withAnimation(.easeOut(duration: 0.2)) { scrolled = v }
        }
        .safeAreaInset(edge: .top, spacing: 0) { PageBar(title: title, scrolled: scrolled) }
        .refreshable { await store.load() }
    }
}

extension Occurrence {
    /// "THU, DEC 10–11 · 6:00 PM · JCC"
    var whenWhereLine: String {
        var parts = [dayText]
        if let c = clock { let p = When.clockParts(c); parts.append("\(p.time) \(p.ampm)") }
        else if let t = event.time, !t.isEmpty { parts.append(t) }
        if let p = event.place, !p.isEmpty { parts.append(p) }
        return parts.joined(separator: " · ").uppercased()
    }
}

// MARK: - Events

struct EventsView: View {
    @Environment(Store.self) private var store
    @State private var scope = "all"
    @State private var openEvent: Occurrence?

    var body: some View {
        let all = store.upcoming
        let hasBoth = all.contains { $0.event.scope == "intl" } && all.contains { $0.event.scope != "intl" }
        let list = all.filter { scope == "all" || (scope == "intl") == ($0.event.scope == "intl") }
        StampPage(title: "Events") {
            if all.isEmpty {
                EmptyState(loading: store.loading, failed: store.failed).frame(maxWidth: .infinity).padding(.top, 120)
            } else {
                LazyVStack(alignment: .leading, spacing: 16) {
                    if let c = store.portalContest, c.live {
                        ContestCard(contest: c).padding(.horizontal, 20)
                    }
                    if hasBoth {
                        HStack(spacing: 8) {
                            chip("All", "all"); chip("Great Neck", "gn"); chip("International", "intl")
                        }
                        .padding(.horizontal, 20)
                    }
                    ForEach(months(list), id: \.name) { m in
                        SectionTitle(m.name, color: Brand.orange).padding(.top, 8)
                        ForEach(m.items) { o in
                            Button { openEvent = o } label: { EventCard(occ: o) }
                                .buttonStyle(PressStyle())
                                .padding(.horizontal, 20)
                        }
                    }
                }
            }
        }
        .sheet(item: $openEvent) { o in EventSheet(occ: o) }
    }

    private func chip(_ title: String, _ value: String) -> some View {
        let on = scope == value
        return Button { withAnimation(.snappy) { scope = value } } label: {
            Text(title.uppercased()).font(blockFont(16))
                .foregroundStyle(on ? Brand.ink : .white.opacity(0.7))
                .padding(.horizontal, 14).frame(height: 36)
                .background(on ? Brand.aqua : Brand.panel)
        }
        .buttonStyle(PressStyle())
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func months(_ list: [Occurrence]) -> [(name: String, items: [Occurrence])] {
        let f = DateFormatter()
        f.timeZone = When.ny
        f.locale = Locale(identifier: "en_US")
        let thisYear = When.cal.component(.year, from: .now)
        var out: [(name: String, items: [Occurrence])] = []
        for o in list {
            f.dateFormat = When.cal.component(.year, from: o.start) == thisYear ? "MMMM" : "MMMM yyyy"
            let name = f.string(from: o.start)
            if out.last?.name == name { out[out.count - 1].items.append(o) } else { out.append((name, [o])) }
        }
        return out
    }
}

private struct EventCard: View {
    let occ: Occurrence
    @Environment(Store.self) private var store
    @State private var image: UIImage?
    var body: some View {
        let e = occ.event
        VStack(alignment: .leading, spacing: 0) {
            if let image, Pictures.isPoster(e.picture) || image.size.width / max(image.size.height, 1) < 0.95 {
                // A flyer: shown whole, at its own shape.
                Image(uiImage: image).resizable().aspectRatio(contentMode: .fit).frame(maxWidth: .infinity)
            } else {
                Color.clear.frame(height: 170)
                    .overlay {
                        ZStack {
                            Brand.panel.brightness(0.04)
                            if let image { Image(uiImage: image).resizable().scaledToFill() }
                        }
                    }
                    .clipped()
            }
            VStack(alignment: .leading, spacing: 6) {
                let tag = occ.tag(.now)
                if !tag.isEmpty || e.scope == "intl" {
                    HStack(spacing: 6) {
                        if !tag.isEmpty { Stamp(text: tag, color: Brand.orange, size: 14) }
                        if e.scope == "intl" { Stamp(text: "International", color: .white, size: 14) }
                    }
                }
                if store.isGoing(occ) { Stamp(text: "You're in", color: Brand.aqua, size: 14) }
                Text(e.title.uppercased()).font(blockFont(26)).foregroundStyle(.white)
                    .lineLimit(2).minimumScaleFactor(0.8).multilineTextAlignment(.leading)
                HStack(alignment: .firstTextBaseline) {
                    Text(occ.whenWhereLine).font(blockFont(16)).foregroundStyle(Brand.aqua)
                        .lineLimit(2).multilineTextAlignment(.leading)
                    Spacer(minLength: 8)
                    if let p = e.price, !p.isEmpty {
                        Text(p.uppercased()).font(blockFont(16)).foregroundStyle(.white.opacity(0.6))
                    }
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Brand.panel)
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .accessibilityElement(children: .combine)
        .task(id: e.id) {
            if image == nil { image = Pictures.cached(e.picture) }
            guard image == nil else { return }
            let ui = await Pictures.load(e.picture)
            withAnimation(.easeOut(duration: 0.25)) { image = ui }
        }
    }
}

// MARK: - Feed

struct FeedView: View {
    @Environment(Store.self) private var store
    @State private var openPost: Post?
    var body: some View {
        let posts = store.allPosts
        StampPage(title: "Feed") {
            if posts.isEmpty {
                EmptyState(loading: store.loading, failed: store.failed).frame(maxWidth: .infinity).padding(.top, 120)
            } else {
                LazyVStack(spacing: 16) {
                    ForEach(posts) { p in
                        Button { openPost = p } label: { FeedCard(post: p) }
                            .buttonStyle(PressStyle())
                    }
                }
                .padding(.horizontal, 20)
            }
        }
        .sheet(item: $openPost) { PostSheet(post: $0) }
    }
}

private struct FeedCard: View {
    let post: Post
    var body: some View {
        let urls = (post.photos ?? []).compactMap { URL(string: $0) }
        VStack(alignment: .leading, spacing: 0) {
            if let u = urls.first {
                FitPhoto(url: u)
                    .overlay(alignment: .bottomTrailing) {
                        if urls.count > 1 {
                            Text("\(urls.count) PHOTOS").font(blockFont(13)).foregroundStyle(.white)
                                .padding(.horizontal, 8).padding(.vertical, 4)
                                .background(.black.opacity(0.6)).padding(10)
                        }
                    }
            }
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    if post.pinned == true { Stamp(text: "Pinned", color: Brand.orange, size: 14) }
                    Text(meta).font(blockFont(15)).foregroundStyle(Brand.aqua)
                }
                Text(post.title.uppercased()).font(blockFont(24)).foregroundStyle(.white)
                    .lineLimit(3).multilineTextAlignment(.leading)
                if let b = post.body, !b.isEmpty {
                    Text(b).font(.subheadline).foregroundStyle(.white.opacity(0.7))
                        .lineLimit(3).multilineTextAlignment(.leading)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Brand.panel)
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .accessibilityElement(children: .combine)
    }

    /// "EVENTS · NOV 16"
    private var meta: String {
        var parts: [String] = []
        if let k = post.kind, !k.isEmpty { parts.append(k.uppercased()) }
        if let d = When.day(post.at.map { String($0.prefix(10)) }) { parts.append("\(When.month(d)) \(When.dayNumber(d))") }
        return parts.joined(separator: " · ")
    }
}

// MARK: - Chapter

struct ChapterView: View {
    @Environment(Store.self) private var store
    @Environment(\.openURL) private var openURL

    private func mapsURL(_ place: String) -> URL? {
        var c = URLComponents(string: "https://maps.apple.com/")
        c?.queryItems = [URLQueryItem(name: "q", value: place)]
        return c?.url
    }

    var body: some View {
        let m = store.content.minyan
        let shabbat = rows(m?.shabbat)
        let weekday = rows(m?.weekday)
        let place = store.content.info.first { $0.icon == "pin" }
        let about = store.content.info.filter { $0.id != place?.id }
        StampPage(title: "Chapter") {
            if store.content.info.isEmpty && shabbat.isEmpty && weekday.isEmpty {
                EmptyState(loading: store.loading, failed: store.failed).frame(maxWidth: .infinity).padding(.top, 120)
            } else {
                VStack(alignment: .leading, spacing: 34) {
                    hero(place)
                    if !shabbat.isEmpty || !weekday.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            SectionTitle("Minyan times", color: Brand.orange)
                            VStack(alignment: .leading, spacing: 10) {
                                if !shabbat.isEmpty { table("Shabbat", shabbat, Brand.orange) }
                                if !weekday.isEmpty { table("Weekdays", weekday, Brand.aqua) }
                                if let n = m?.note, !n.isEmpty {
                                    Text(n).font(.footnote).foregroundStyle(.white.opacity(0.55)).padding(.top, 2)
                                }
                            }
                            .padding(.horizontal, 20)
                        }
                    }
                    VStack(alignment: .leading, spacing: 12) {
                        SectionTitle("CTeen website", color: Brand.aqua)
                        WebsiteCard().padding(.horizontal, 20)
                    }
                    if !about.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            SectionTitle("About us", color: Brand.aqua)
                            VStack(spacing: 0) {
                                ForEach(Array(about.enumerated()), id: \.element.id) { i, item in
                                    if i > 0 { Rectangle().fill(.white.opacity(0.08)).frame(height: 1).padding(.leading, 14) }
                                    InfoCard(item: item)
                                }
                            }
                            .background(Brand.panel, in: RoundedRectangle(cornerRadius: 6))
                            .padding(.horizontal, 20)
                        }
                    }
                }
            }
        }
    }

    /// Who and where: the logo, the name, the address, and a way to get there.
    private func hero(_ place: InfoItem?) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                if let logo = bundledImage("logo-mark") {
                    Image(uiImage: logo).resizable().scaledToFit().frame(height: 64).accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: -2) {
                    Text("CTEEN").font(blockFont(16)).foregroundStyle(Brand.aqua).kerning(1.5)
                    Text("GREAT NECK").font(blockFont(34)).foregroundStyle(.white)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("CTeen Great Neck")
            }
            if let place, let b = place.body, !b.isEmpty {
                Text(b).font(.subheadline).foregroundStyle(.white.opacity(0.7))
                    .fixedSize(horizontal: false, vertical: true)
                if let u = mapsURL(b) {
                    Button { openURL(u) } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "location.fill").font(.system(size: 13, weight: .bold))
                            Text("DIRECTIONS").font(blockFont(18))
                        }
                        .foregroundStyle(Brand.ink)
                        .frame(maxWidth: .infinity).frame(height: 46)
                        .background(Brand.aqua)
                    }
                    .buttonStyle(PressStyle())
                }
            }
        }
        .padding(.horizontal, 20)
    }

    private func rows(_ list: [Minyan.Row]?) -> [(label: String, time: String)] {
        (list ?? []).compactMap { r in store.minyanTime(r.time).map { (r.label, $0) } }
    }

    /// Times as a plain list: the name on the left, the time on the right.
    private func table(_ title: String, _ list: [(label: String, time: String)], _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title.uppercased()).font(blockFont(15)).foregroundStyle(color)
                .padding(.horizontal, 14).padding(.top, 12).padding(.bottom, 4)
            ForEach(Array(list.enumerated()), id: \.offset) { i, r in
                if i > 0 { Rectangle().fill(.white.opacity(0.08)).frame(height: 1).padding(.leading, 14) }
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(r.label).font(.body).foregroundStyle(.white.opacity(0.85))
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                    Text(r.time.uppercased()).font(blockFont(20).monospacedDigit()).foregroundStyle(.white)
                        .lineLimit(1).fixedSize()
                }
                .padding(.horizontal, 14).padding(.vertical, 12)
                .accessibilityElement(children: .combine)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Brand.panel, in: RoundedRectangle(cornerRadius: 6))
    }
}

private struct InfoCard: View {
    let item: InfoItem
    var color: Color = Brand.aqua
    @Environment(\.openURL) private var openURL

    /// A web address written in the text ("cteenu.com"), so it can be opened.
    private var link: URL? {
        guard let b = item.body,
              let d = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return nil }
        return d.firstMatch(in: b, range: NSRange(b.startIndex..., in: b))?.url
    }

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(color)
                .frame(width: 28, height: 28)
            VStack(alignment: .leading, spacing: 4) {
                Text(item.title.uppercased()).font(blockFont(20)).foregroundStyle(.white)
                if let b = item.body, !b.isEmpty {
                    Text(b).font(.subheadline).foregroundStyle(.white.opacity(0.7))
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let link, let host = link.host() {
                    Button { openURL(link) } label: {
                        HStack(spacing: 5) {
                            Text(host.replacingOccurrences(of: "www.", with: "").uppercased()).font(blockFont(15))
                            Image(systemName: "arrow.up.right").font(.system(size: 11, weight: .black))
                        }
                        .foregroundStyle(color).padding(.top, 4)
                    }
                    .buttonStyle(PressStyle())
                }
            }
            Spacer(minLength: 0)
        }
        .padding(14)
    }

    private var symbol: String {
        switch item.icon ?? "" {
        case "pin": "mappin.and.ellipse"
        case "users": "person.2.fill"
        case "globe": "globe"
        case "food": "fork.knife"
        case "cap": "graduationcap.fill"
        case "book": "book.fill"
        case "heart": "heart.fill"
        case "star": "star.fill"
        case "calendar": "calendar"
        default: "info"
        }
    }
}

/// A post's picture shown whole, at its own shape: a tall poster makes a tall card, a wide photo a short one.
struct FitPhoto: View {
    let url: URL
    @State private var image: UIImage?
    init(url: URL) {
        self.url = url
        _image = State(initialValue: Pictures.cached(.remote(url, poster: false)))
    }
    var body: some View {
        Group {
            if let image {
                Image(uiImage: image).resizable().aspectRatio(contentMode: .fit).frame(maxWidth: .infinity)
            } else {
                Brand.panel.brightness(0.04).frame(height: 230)
            }
        }
        .task(id: url) {
            guard image == nil else { return }
            let ui = await Pictures.load(.remote(url, poster: false))
            withAnimation(.easeOut(duration: 0.25)) { image = ui }
        }
    }
}
