import SwiftUI
import PhotosUI

// The challenge page: join, streak, daily photo check-in, and the wall of everyone's photos.
// Works the way the Expo app does: the wall is for members, and members have an account on the
// chapter server (first name and grade only), made the first time they join.

// MARK: Data

struct Wall: Decodable {
    var day: String
    var posts: [Post]
    var waiting: [Waiting]
    var members: Int
    var me: Stats?

    struct Post: Decodable, Identifiable, Hashable {
        let key: String
        var name: String
        var at: String?
        var mine: Bool
        var caption: String?
        var reactions: [Reaction]
        var comments: [Comment]
        var url: String
        var id: String { key }
    }
    struct Reaction: Decodable, Hashable { let emoji: String; var count: Int; var mine: Bool }
    struct Comment: Decodable, Hashable { var name: String; var text: String; var at: String?; var leader: Bool? }
    struct Waiting: Decodable, Hashable { var name: String; var out: Bool; var mine: Bool }
    struct Stats: Decodable, Hashable {
        var count: Int; var streak: Int; var strikes: Int; var out: Bool; var goal: Int; var done: Bool
    }
}

extension Store {
    static let offline = "Can't reach CTeen GN right now. Check your connection."

    private func message(_ e: Error) -> String { (e as? ServerError)?.message ?? Self.offline }

    /// Who is asking, for the server: the account once there is one.
    private var creds: [String: Any] { ["id": me.accountId ?? "", "token": me.token ?? ""] }

    /// Makes the account the photo wall needs (first name and grade), once.
    private func ensureAccount() async throws {
        if me.accountId != nil, me.token != nil { return }
        let r = try await post("account", profileBody)
        guard let id = (r["account"] as? [String: Any])?["id"] as? String, let token = r["token"] as? String else {
            throw ServerError(message: "Something went wrong. Try again.")
        }
        me.accountId = id
        me.token = token
    }

    private var profileBody: [String: Any] {
        var b: [String: Any] = ["name": me.name, "grade": me.grade]
        if let a = me.age { b["age"] = a }
        if let g = me.gender, !g.isEmpty { b["gender"] = g }
        return b
    }

    /// After editing the profile: if the chapter server already has an account for this phone, update it too.
    func syncProfile() async {
        guard let id = me.accountId, let token = me.token else { return }
        var b = profileBody
        b["id"] = id; b["token"] = token
        _ = try? await post("account", b)
    }

    func isJoined(_ id: String) -> Bool { me.joined?.contains(id) == true }

    func joinChallenge(_ id: String) async -> String? {
        do {
            try await ensureAccount()
            _ = try await post("challenges/\(id)/join", creds)
            me.joined = (me.joined ?? []).union([id])
            return nil
        } catch { return message(error) }
    }

    func wall(_ id: String, day: String) async -> Result<Wall, ServerError> {
        var c = URLComponents(url: Self.api.appending(path: "challenges/\(id)/wall"), resolvingAgainstBaseURL: false)!
        c.queryItems = [URLQueryItem(name: "id", value: me.accountId), URLQueryItem(name: "token", value: me.token),
                        URLQueryItem(name: "day", value: day)]
        do {
            var req = URLRequest(url: c.url!)
            req.timeoutInterval = 30
            let (data, res) = try await URLSession.shared.data(for: req)
            if let http = res as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
                let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
                if http.statusCode == 403 { me.joined?.remove(id) }
                return .failure(ServerError(message: obj?["error"] as? String ?? "Something went wrong. Try again."))
            }
            return .success(try JSONDecoder().decode(Wall.self, from: data))
        } catch { return .failure(ServerError(message: Self.offline)) }
    }

    /// Posts today's photo (a small JPEG as base64). Nil when it worked.
    func checkin(_ id: String, photo: String, caption: String) async -> String? {
        var body = creds
        body["photo"] = photo
        body["caption"] = caption
        body["device"] = me.device
        do { _ = try await post("challenges/\(id)/checkin", body); return nil } catch { return message(error) }
    }

    func react(_ id: String, key: String, emoji: String) async {
        var body = creds
        body["key"] = key
        body["emoji"] = emoji
        _ = try? await post("challenges/\(id)/react", body)
    }

    func comment(_ id: String, key: String, text: String) async -> String? {
        var body = creds
        body["key"] = key
        body["text"] = text
        body["device"] = me.device
        do { _ = try await post("challenges/\(id)/comment", body); return nil } catch { return message(error) }
    }

    /// Tells the leaders about a photo so they can take it down.
    func report(_ id: String, post p: Wall.Post) async -> Bool {
        (try? await post("report", ["device": me.device, "kind": "photo", "name": p.name, "ref": p.key, "target": id])) != nil
    }
}

// MARK: Page

struct ChallengeSheet: View {
    let challenge: Challenge
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var wall: Wall?
    @State private var wallError: String?
    @State private var day = When.iso(ChallengeSheet.lastWrapDay())
    @State private var showRules = false
    @State private var busy = false
    @State private var problem: String?
    @State private var name = ""
    @State private var grade = ""
    @State private var camera = false
    @State private var library = false
    @State private var picked: PhotosPickerItem?
    @State private var shot: Shot?
    @State private var open: Wall.Post?

    private var joined: Bool { store.isJoined(challenge.id) }
    private var today: String { When.iso(When.startOfToday()) }
    /// No tefillin on Shabbat, so Saturdays have no photos and no wall.
    private static func isShabbat(_ d: Date) -> Bool { When.cal.component(.weekday, from: d) == 7 }
    private var shabbatToday: Bool { challenge.id == "tefillin" && Self.isShabbat(When.startOfToday()) }
    /// Today, or Friday when today is Shabbat.
    private static func lastWrapDay() -> Date {
        let t = When.startOfToday()
        return isShabbat(t) ? When.cal.date(byAdding: .day, value: -1, to: t)! : t
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                header
                if joined {
                    stats
                    checkInBlock
                    wallBlock
                }
                if joined {
                    // Already in: the prize and rules fold away so the page is just today, the wall and progress.
                    Button { withAnimation(.snappy(duration: 0.25)) { showRules.toggle() } } label: {
                        HStack {
                            Text("PRIZE AND RULES").font(blockFont(18)).foregroundStyle(.white.opacity(0.75))
                            Spacer()
                            Image(systemName: "chevron.down").font(.system(size: 13, weight: .heavy))
                                .foregroundStyle(.white.opacity(0.5)).rotationEffect(.degrees(showRules ? 180 : 0))
                        }
                        .padding(.horizontal, 14).frame(height: 46)
                        .background(Brand.panel, in: RoundedRectangle(cornerRadius: 6))
                    }
                    .buttonStyle(PressStyle())
                }
                if !joined || showRules {
                    prize
                    if let a = challenge.about, !a.isEmpty {
                        Text(a).font(.body).foregroundStyle(.white.opacity(0.8)).lineSpacing(3)
                    }
                }
                if !joined && !store.me.hasProfile {
                    // The name form sits on the page itself, so joining needs no second pop-up.
                    VStack(alignment: .leading, spacing: 10) {
                        Text("TO JOIN, ADD YOUR NAME").font(blockFont(22)).foregroundStyle(.white)
                        Text("The rabbi and the others in the challenge see your first name. That's all we ask for.")
                            .font(.footnote).foregroundStyle(.white.opacity(0.65))
                        ProfileFields(name: $name, grade: $grade)
                    }
                }
            }
            .padding(20)
            .padding(.top, 4)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollIndicators(.hidden)
        .refreshable { await loadWall() }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !joined {
                let ready = store.me.hasProfile || ProfileFields.ready(name, grade)
                VStack(spacing: 8) {
                    if let problem {
                        Text(problem).font(.footnote.weight(.semibold)).foregroundStyle(Brand.orange)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    SheetButton(title: busy ? "Joining…" : "Join the challenge") {
                        if !store.me.hasProfile {
                            store.me.name = name.trimmingCharacters(in: .whitespaces)
                            store.me.grade = grade
                        }
                        join()
                    }
                    .disabled(busy || !ready)
                    .opacity(ready ? 1 : 0.35)
                }
                .padding(.horizontal, 20).padding(.vertical, 12)
                .background(Brand.night)
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            HStack {
                Button { dismiss() } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "chevron.left").font(.system(size: 14, weight: .black))
                        Text("BACK").font(blockFont(18))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12).frame(height: 40)
                    .background(Brand.panel)
                }
                .buttonStyle(PressStyle())
                Spacer()
            }
            .padding(.horizontal, 20).padding(.vertical, 8)
            .background(Brand.night)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Brand.night.ignoresSafeArea())
        .toasts(lift: 24)
        .task(id: "\(joined)|\(day)") { if joined { await loadWall() } }
        .fullScreenCover(isPresented: $camera) {
            CameraPicker { img in if let img { shot = Shot(image: img) } }.ignoresSafeArea()
        }
        .photosPicker(isPresented: $library, selection: $picked, matching: .images)
        .onChange(of: picked) { _, item in
            guard let item else { return }
            Task {
                if let d = try? await item.loadTransferable(type: Data.self), let ui = UIImage(data: d) { shot = Shot(image: ui) }
                picked = nil
            }
        }
        .sheet(item: $shot) { s in
            PostPhotoSheet(image: s.image) { caption in
                guard let b64 = Shot.shrink(s.image) else { return "Couldn't read that photo. Try again." }
                let err = await store.checkin(challenge.id, photo: b64, caption: caption)
                if err == nil { day = today; await loadWall(); store.flash("Posted", "Your photo is on the wall") }
                return err
            }
        }
        .sheet(item: $open) { p in
            PhotoViewer(challengeId: challenge.id, key: p.key, wall: $wall) { await loadWall() }
        }
    }

    private func join() {
        busy = true
        Task {
            problem = await store.joinChallenge(challenge.id)
            busy = false
            if problem == nil { store.flash("You're in", challenge.title) }
        }
    }

    private func loadWall() async {
        guard joined else { return }
        switch await store.wall(challenge.id, day: day) {
        case .success(let w): withAnimation(.easeOut(duration: 0.2)) { wall = w }; wallError = nil
        case .failure(let e): if wall?.day != day { wall = nil }; wallError = e.message
        }
    }

    // MARK: pieces

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("CHALLENGE").font(blockFont(15)).foregroundStyle(Brand.aqua)
                Text(challenge.title.uppercased())
                    .font(blockFont(36)).foregroundStyle(.white)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            ChallengeArt(kind: challenge.id == "tefillin" ? .tefillin : .menorah,
                         color: challenge.id == "tefillin" ? Brand.aqua : .white)
                .frame(width: 84, height: 84)
        }
    }

    @ViewBuilder private var prize: some View {
        if let prize = challenge.prize {
            VStack(alignment: .leading, spacing: 2) {
                Text("PRIZE").font(blockFont(14)).foregroundStyle(Brand.orange)
                Text(prize.main.uppercased()).font(blockFont(24)).foregroundStyle(.white)
                    .fixedSize(horizontal: false, vertical: true)
                if !prize.detail.isEmpty {
                    Text(prize.detail).font(.subheadline).foregroundStyle(.white.opacity(0.6))
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Brand.panel)
            .overlay(alignment: .top) { Rectangle().fill(Brand.orange).frame(height: 4) }
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .accessibilityElement(children: .combine)
        }
    }

    /// One panel: how far along, as a number and a bar, with streak and misses as a single quiet line.
    private var stats: some View {
        let me = wall?.me
        let goal = max(1, me?.goal ?? 30)
        let count = me?.count ?? 0
        let unit = challenge.every == "week" ? "WEEKS" : "DAYS"
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(me == nil ? "–" : "\(count)").font(blockFont(52).monospacedDigit()).foregroundStyle(.white)
                Text("OF \(goal) \(unit)").font(blockFont(20)).foregroundStyle(Brand.aqua)
                Spacer(minLength: 0)
            }
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Rectangle().fill(.white.opacity(0.1))
                    Rectangle().fill(Brand.aqua).frame(width: g.size.width * min(1, CGFloat(count) / CGFloat(goal)))
                }
            }
            .frame(height: 8)
            if let me {
                let left = max(0, 3 - me.strikes)
                Text("Streak \(me.streak)  ·  \(left) \(left == 1 ? "miss" : "misses") left")
                    .font(.subheadline).foregroundStyle(.white.opacity(0.65))
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Brand.panel, in: RoundedRectangle(cornerRadius: 6))
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var checkInBlock: some View {
        if let me = wall?.me {
            if me.out {
                note("YOU'RE OUT", "You missed 3 days. Talk to Rabbi Zevy.", Brand.orange)
            } else if shabbatToday {
                note("SHABBAT", "No tefillin and no photos today. It doesn't count as a miss. See you Sunday.", Brand.aqua, icon: "moon.stars.fill")
            } else if me.done {
                note(challenge.every == "week" ? "DONE THIS WEEK" : "DONE TODAY", "Your photo is on the wall. See you next time.", Brand.aqua)
            } else {
                Button {
                    if UIImagePickerController.isSourceTypeAvailable(.camera) { camera = true } else { library = true }
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "camera.fill").font(.system(size: 17, weight: .bold))
                        Text(challenge.every == "week" ? "TAKE THIS WEEK'S PHOTO" : "TAKE TODAY'S PHOTO").font(blockFont(22))
                    }
                    .foregroundStyle(Brand.ink)
                    .frame(maxWidth: .infinity).frame(height: 56)
                    .background(Brand.aqua)
                }
                .buttonStyle(PressStyle())
            }
        }
    }

    private func note(_ title: String, _ text: String, _ color: Color, icon: String? = nil) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon ?? (color == Brand.aqua ? "checkmark" : "xmark"))
                .font(.system(size: 16, weight: .black)).foregroundStyle(Brand.ink)
                .frame(width: 40, height: 40).background(color)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(blockFont(22)).foregroundStyle(.white)
                Text(text).font(.subheadline).foregroundStyle(.white.opacity(0.7))
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(Brand.panel, in: RoundedRectangle(cornerRadius: 6))
        .accessibilityElement(children: .combine)
    }

    private var wallBlock: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("THE WALL").font(blockFont(24)).foregroundStyle(.white)
                Spacer()
                if let w = wall {
                    Text("\(w.posts.count) OF \(w.posts.count + w.waiting.count) IN").font(blockFont(15)).foregroundStyle(Brand.aqua)
                }
            }
            ScrollView(.horizontal) {
                HStack(spacing: 6) {
                    // The last week, without Shabbat (no photos that day).
                    let days = (0..<8).map { When.cal.date(byAdding: .day, value: -$0, to: When.startOfToday())! }
                        .filter { challenge.id != "tefillin" || !Self.isShabbat($0) }
                    ForEach(days, id: \.self) { d in
                        let back = When.cal.dateComponents([.day], from: d, to: When.startOfToday()).day ?? 0
                        let iso = When.iso(d)
                        let on = iso == day
                        Button { day = iso } label: {
                            Text(back == 0 ? "TODAY" : "\(When.weekday(d)) \(When.dayNumber(d))").font(blockFont(15))
                                .foregroundStyle(on ? Brand.ink : .white.opacity(0.7))
                                .padding(.horizontal, 12).frame(height: 34)
                                .background(on ? Brand.aqua : Brand.panel)
                        }
                        .buttonStyle(PressStyle())
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
            }
            .scrollIndicators(.hidden)

            if let w = wall, w.day == day {
                if w.posts.isEmpty {
                    Text(day == today ? "No photos yet today. Be the first." : "No photos that day.")
                        .font(.subheadline).foregroundStyle(.white.opacity(0.65))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(14).background(Brand.panel, in: RoundedRectangle(cornerRadius: 6))
                } else {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                        ForEach(w.posts) { p in
                            Button { open = p } label: { WallTile(post: p) }.buttonStyle(PressStyle())
                        }
                    }
                }
            } else if let wallError {
                Text(wallError).font(.subheadline).foregroundStyle(.white.opacity(0.65))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14).background(Brand.panel, in: RoundedRectangle(cornerRadius: 6))
            } else {
                ProgressView().tint(Brand.aqua).frame(maxWidth: .infinity).padding(.vertical, 30)
            }
        }
    }
}

// MARK: Photos

/// A photo just taken, waiting for its caption.
struct Shot: Identifiable {
    let id = UUID()
    let image: UIImage

    /// 720 wide JPEG as base64, the size the server takes.
    static func shrink(_ img: UIImage) -> String? {
        let scale = min(1, 720 / max(img.size.width, 1))
        let size = CGSize(width: img.size.width * scale, height: img.size.height * scale)
        let f = UIGraphicsImageRendererFormat()
        f.scale = 1
        let small = UIGraphicsImageRenderer(size: size, format: f).image { _ in img.draw(in: CGRect(origin: .zero, size: size)) }
        return small.jpegData(compressionQuality: 0.6)?.base64EncodedString()
    }
}

/// The phone's camera, front lens first (it's a selfie).
struct CameraPicker: UIViewControllerRepresentable {
    let done: (UIImage?) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let p = UIImagePickerController()
        p.sourceType = .camera
        if UIImagePickerController.isCameraDeviceAvailable(.front) { p.cameraDevice = .front }
        p.delegate = context.coordinator
        return p
    }
    func updateUIViewController(_ vc: UIImagePickerController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraPicker
        init(_ p: CameraPicker) { parent = p }
        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            parent.dismiss()
            parent.done(info[.originalImage] as? UIImage)
        }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.dismiss()
            parent.done(nil)
        }
    }
}

/// Look at the photo, add a few words, post it.
private struct PostPhotoSheet: View {
    let image: UIImage
    /// Sends it; returns what went wrong, or nil.
    let send: (String) async -> String?
    @Environment(\.dismiss) private var dismiss
    @State private var caption = ""
    @State private var busy = false
    @State private var problem: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("POST YOUR PHOTO").font(blockFont(32)).foregroundStyle(.white).padding(.trailing, 44)
                Image(uiImage: image).resizable().scaledToFit()
                    .frame(maxWidth: .infinity, maxHeight: 380)
                    .background(Brand.panel)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                TextField("Say something (optional)", text: $caption, axis: .vertical)
                    .lineLimit(1...3)
                    .padding(12)
                    .foregroundStyle(.white)
                    .background(Brand.panel, in: RoundedRectangle(cornerRadius: 6))
                    .onChange(of: caption) { _, v in if v.count > 140 { caption = String(v.prefix(140)) } }
                if let problem {
                    Text(problem).font(.subheadline.weight(.medium)).foregroundStyle(Brand.orange)
                }
                Text("Everyone in the challenge and the rabbi can see it. Photos are deleted after 30 days.")
                    .font(.footnote).foregroundStyle(.white.opacity(0.55))
            }
            .padding(20).padding(.top, 14)
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            SheetButton(title: busy ? "Posting…" : "Post it") {
                busy = true
                Task {
                    problem = await send(caption.trimmingCharacters(in: .whitespacesAndNewlines))
                    busy = false
                    if problem == nil { dismiss() }
                }
            }
            .disabled(busy)
            .padding(.horizontal, 20).padding(.vertical, 12)
            .background(Brand.night)
        }
        .overlay(alignment: .topTrailing) { CloseButton { dismiss() } }
        .presentationBackground(Brand.night)
        .interactiveDismissDisabled(busy)
    }
}

/// Wall photos, kept by their own key (their web address changes every time the wall loads).
private enum WallPhotos {
    static let cache = NSCache<NSString, UIImage>()
    static func load(_ p: Wall.Post) async -> UIImage? {
        if let hit = cache.object(forKey: p.key as NSString) { return hit }
        guard let u = URL(string: p.url), let (d, _) = try? await URLSession.shared.data(from: u), let ui = UIImage(data: d) else { return nil }
        cache.setObject(ui, forKey: p.key as NSString)
        return ui
    }
}

private struct WallImage: View {
    let post: Wall.Post
    var fill = true
    @State private var image: UIImage?
    var body: some View {
        ZStack {
            Brand.panel.brightness(0.04)
            if let image {
                Image(uiImage: image).resizable().aspectRatio(contentMode: fill ? .fill : .fit)
            } else {
                ProgressView().tint(.white.opacity(0.5))
            }
        }
        .task(id: post.key) {
            image = WallPhotos.cache.object(forKey: post.key as NSString)
            if image == nil { image = await WallPhotos.load(post) }
        }
    }
}

private struct WallTile: View {
    let post: Wall.Post
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Color.clear.aspectRatio(0.8, contentMode: .fit)
                .overlay { WallImage(post: post) }
                .clipped()
            HStack(spacing: 6) {
                Text((post.mine ? "You" : post.name).uppercased()).font(blockFont(16))
                    .foregroundStyle(post.mine ? Brand.aqua : .white).lineLimit(1)
                Spacer(minLength: 4)
                let n = post.reactions.reduce(0) { $0 + $1.count }
                if n > 0, let top = post.reactions.max(by: { $0.count < $1.count }) {
                    Text("\(top.emoji) \(n)").font(.footnote.weight(.semibold)).foregroundStyle(.white.opacity(0.8))
                }
                if !post.comments.isEmpty {
                    Image(systemName: "bubble.left.fill").font(.system(size: 10)).foregroundStyle(.white.opacity(0.5))
                    Text("\(post.comments.count)").font(.footnote.weight(.semibold)).foregroundStyle(.white.opacity(0.8))
                }
            }
            .padding(.horizontal, 10).frame(height: 36)
        }
        .background(Brand.panel)
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(post.mine ? "Your" : "\(post.name)'s") photo")
    }
}

/// One photo, big: reactions, comments, and a way to report it.
private struct PhotoViewer: View {
    let challengeId: String
    let key: String
    @Binding var wall: Wall?
    let reload: () async -> Void
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var sending = false
    @State private var note: String?
    @FocusState private var typing: Bool

    /// The five reactions Solomon asked for (the one place the app uses emoji).
    private static let reactions = ["❤️", "🔥", "💪", "👏", "🙌"]

    private var post: Wall.Post? { wall?.posts.first { $0.key == key } }

    var body: some View {
        ScrollView {
            if let p = post {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text((p.mine ? "You" : p.name).uppercased()).font(blockFont(30)).foregroundStyle(.white)
                        if let t = Self.clock(p.at) { Text(t).font(blockFont(15)).foregroundStyle(Brand.aqua) }
                    }
                    .padding(.trailing, 44)
                    WallImage(post: p, fill: false)
                        .frame(maxWidth: .infinity).frame(height: 420)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                    if let c = p.caption, !c.isEmpty {
                        Text(c).font(.body).foregroundStyle(.white.opacity(0.9))
                    }
                    HStack(spacing: 6) {
                        ForEach(Self.reactions, id: \.self) { e in
                            let r = p.reactions.first { $0.emoji == e }
                            Button {
                                Task { await store.react(challengeId, key: key, emoji: e); await reload() }
                            } label: {
                                HStack(spacing: 4) {
                                    Text(e).font(.system(size: 20))
                                    if let r { Text("\(r.count)").font(blockFont(16)).foregroundStyle(r.mine ? Brand.ink : .white) }
                                }
                                .frame(maxWidth: .infinity).frame(height: 44)
                                .background(r?.mine == true ? Brand.aqua : Brand.panel)
                            }
                            .buttonStyle(PressStyle())
                            .accessibilityLabel("React \(e)\(r.map { ", \($0.count)" } ?? "")")
                        }
                    }
                    .sensoryFeedback(.impact(weight: .light), trigger: p.reactions)

                    if !p.comments.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            ForEach(Array(p.comments.enumerated()), id: \.offset) { _, c in
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(c.name.uppercased()).font(blockFont(14))
                                        .foregroundStyle(c.leader == true ? Brand.orange : Brand.aqua)
                                    Text(c.text).font(.subheadline).foregroundStyle(.white.opacity(0.85))
                                }
                            }
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Brand.panel, in: RoundedRectangle(cornerRadius: 6))
                    }
                    if let note { Text(note).font(.subheadline.weight(.medium)).foregroundStyle(Brand.orange) }
                    if !p.mine {
                        Button {
                            Task { note = await store.report(challengeId, post: p) ? "Reported. The leaders will take a look." : Store.offline }
                        } label: {
                            Text("REPORT THIS PHOTO").font(blockFont(14)).foregroundStyle(.white.opacity(0.5))
                        }
                        .buttonStyle(PressStyle())
                    }
                }
                .padding(20).padding(.top, 14)
            } else {
                Text("That photo is gone.").font(.subheadline).foregroundStyle(.white.opacity(0.65)).padding(40)
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            HStack(spacing: 8) {
                TextField("Add a comment", text: $text)
                    .focused($typing)
                    .submitLabel(.send)
                    .onSubmit(send)
                    .padding(.horizontal, 12).frame(height: 46)
                    .foregroundStyle(.white)
                    .background(Brand.panel)
                Button(action: send) {
                    Image(systemName: "arrow.up").font(.system(size: 16, weight: .black)).foregroundStyle(Brand.ink)
                        .frame(width: 46, height: 46).background(Brand.aqua)
                }
                .buttonStyle(PressStyle())
                .disabled(sending || text.trimmingCharacters(in: .whitespaces).isEmpty)
                .opacity(text.trimmingCharacters(in: .whitespaces).isEmpty ? 0.4 : 1)
                .accessibilityLabel("Send comment")
            }
            .padding(.horizontal, 20).padding(.vertical, 10)
            .background(Brand.night)
        }
        .overlay(alignment: .topTrailing) { CloseButton { dismiss() } }
        .presentationBackground(Brand.night)
        .presentationDragIndicator(.visible)
    }

    private func send() {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, !sending else { return }
        sending = true
        Task {
            note = await store.comment(challengeId, key: key, text: t)
            if note == nil { text = ""; typing = false; await reload() }
            sending = false
        }
    }

    /// "2026-12-11T15:04:05.000Z" -> "10:04 AM"
    private static func clock(_ iso: String?) -> String? {
        guard let iso else { return nil }
        let p = ISO8601DateFormatter()
        p.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        guard let d = p.date(from: iso) ?? ISO8601DateFormatter().date(from: iso) else { return nil }
        let f = DateFormatter()
        f.timeZone = When.ny
        f.locale = Locale(identifier: "en_US")
        f.dateFormat = "h:mm a"
        return f.string(from: d)
    }
}
