import SwiftUI

// More leader panel screens: minyan times, challenges, challenge photos, writing with AI, and comment alerts.
// They use routes the chapter server already has (the leader website uses them too).

// MARK: - Minyan times

/// "@candles" and "@havdalah+10" are how a time that follows this week's Shabbat times is stored. The leader sees
/// and types plain words ("Candle lighting", "10 min after Shabbat ends"); both apps understand either.
enum MinyanWords {
    static func words(_ v: String) -> String {
        if v == "@candles" { return "Candle lighting" }
        if v.hasPrefix("@havdalah") {
            let n = Int(v.split(separator: "+").last.map(String.init) ?? "") ?? 0
            return n == 0 ? "When Shabbat ends" : "\(n) min after Shabbat ends"
        }
        return v
    }

    static func code(_ v: String) -> String {
        let t = v.trimmingCharacters(in: .whitespaces)
        if t.hasPrefix("@") { return t }
        let low = t.lowercased()
        if low.contains("candle") { return "@candles" }
        if low == "when shabbat ends" || low == "shabbat ends" { return "@havdalah+0" }
        if let r = low.range(of: #"^(\d+)\s*min[a-z]*\s+after"#, options: .regularExpression) {
            let n = low[r].prefix { $0.isNumber }
            return "@havdalah+\(n)"
        }
        return t
    }
}

struct MinyanEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State private var m: J = [:]
    @State private var pasted = ""
    @State private var reading = false
    @State private var busy = false
    @State private var problem: String?
    @State private var readNote: String?

    private let parts: [(key: String, title: String)] = [("shabbat", "Shabbat"), ("weekday", "Weekdays"), ("sunday", "Sunday")]

    var body: some View {
        LPage(title: "Minyan times") {
            LNote("What teens see on the Chapter tab. Change a time, add a row, or paste the shul's weekly message and let the AI fill in the times.")
            VStack(alignment: .leading, spacing: 8) {
                LField(label: "Paste a schedule (optional)", text: $pasted, limit: 4000, tall: true, hint: "Paste the weekly times message")
                Button { read() } label: {
                    HStack(spacing: 8) {
                        if reading { ProgressView().tint(Brand.aqua) } else { Image(systemName: "sparkles") }
                        Text("FILL IN THE TIMES FROM IT").font(blockFont(16))
                    }
                    .foregroundStyle(Brand.aqua).padding(.horizontal, 14).frame(height: 42)
                    .overlay(Rectangle().strokeBorder(Brand.aqua.opacity(0.6), lineWidth: 2))
                }
                .buttonStyle(PressStyle())
                .disabled(reading || pasted.trimmingCharacters(in: .whitespacesAndNewlines).count < 5)
                .opacity(pasted.trimmingCharacters(in: .whitespacesAndNewlines).count < 5 ? 0.45 : 1)
                if let readNote { Text(readNote).font(.footnote.weight(.semibold)).foregroundStyle(Brand.aqua) }
            }
            ForEach(parts, id: \.key) { part in section(part.key, part.title) }
            LNote("For a time that moves with Shabbat, type \"Candle lighting\" or \"10 min after Shabbat ends\". The app works out the clock time each week.")
            LField(label: "Note under the times", text: noteBinding, limit: 300, tall: true)
            LProblem(text: problem)
            LSend(title: "Save times", busy: busy) { save() }
        }
        .onAppear {
            guard m.isEmpty else { return }
            m = Leader.shared.doc["minyan"] as? J ?? [:]
            for key in ["weekday", "shabbat", "sunday"] {
                m[key] = rows(key).map { r in var r = r; r["time"] = MinyanWords.words(r["time"] as? String ?? ""); return r }
            }
        }
    }

    private var noteBinding: Binding<String> {
        Binding { m["note"] as? String ?? "" } set: { m["note"] = $0 }
    }

    private func rows(_ key: String) -> [J] { m[key] as? [J] ?? [] }

    private func row(_ key: String, _ i: Int, _ field: String) -> Binding<String> {
        Binding {
            let r = rows(key)
            return i < r.count ? r[i][field] as? String ?? "" : ""
        } set: { v in
            var r = rows(key)
            guard i < r.count else { return }
            r[i][field] = String(v.prefix(field == "label" ? 50 : 40))
            m[key] = r
        }
    }

    private func section(_ key: String, _ title: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title.uppercased()).font(blockFont(16)).foregroundStyle(key == "shabbat" ? Brand.orange : Brand.aqua)
            ForEach(Array(rows(key).indices), id: \.self) { i in
                HStack(spacing: 8) {
                    TextField("What", text: row(key, i, "label"))
                        .foregroundStyle(.white).padding(.horizontal, 12).frame(height: 46).background(Brand.panel)
                    TextField("Time", text: row(key, i, "time"))
                        .foregroundStyle(.white).padding(.horizontal, 12).frame(width: 150, height: 46).background(Brand.panel)
                    Button {
                        var r = rows(key); r.remove(at: i); m[key] = r
                    } label: {
                        Image(systemName: "minus").font(.system(size: 14, weight: .black)).foregroundStyle(.white.opacity(0.6))
                            .frame(width: 40, height: 46).background(Brand.panel)
                    }
                    .accessibilityLabel("Remove this row")
                }
            }
            if rows(key).count < 12 {
                Button {
                    m[key] = rows(key) + [["label": "", "time": ""]]
                } label: {
                    Label("Add a row", systemImage: "plus").font(.subheadline.weight(.semibold)).foregroundStyle(Brand.aqua)
                        .frame(height: 36)
                }
            }
        }
    }

    private func read() {
        reading = true; readNote = nil; problem = nil
        Task {
            do {
                let r = try await Leader.shared.call("POST", "admin/minyan-from-text", ["text": pasted])
                if let fresh = r["minyan"] as? J {
                    var changed = 0
                    for key in ["weekday", "shabbat", "sunday"] {
                        guard let new = fresh[key] as? [J] else { continue }
                        let old = rows(key)
                        changed += zip(old, new).filter { ($0["time"] as? String) != ($1["time"] as? String) }.count + max(0, new.count - old.count)
                        m[key] = new
                    }
                    readNote = changed == 0 ? "No times changed. Check the message." : "\(changed) \(changed == 1 ? "time" : "times") filled in. Check them, then save."
                }
            } catch let e as LeaderError { problem = e.message } catch { problem = "Something went wrong. Try again." }
            reading = false
        }
    }

    private func save() {
        busy = true; problem = nil
        var clean = m
        for key in ["weekday", "shabbat", "sunday"] {
            clean[key] = rows(key)
                .filter { !(($0["label"] as? String) ?? "").trimmingCharacters(in: .whitespaces).isEmpty }
                .map { r in var r = r; r["time"] = MinyanWords.code(r["time"] as? String ?? ""); return r }
        }
        Task {
            if let p = await Leader.shared.set("minyan", clean) { problem = p } else {
                Leader.shared.flash = "Minyan times saved."
                dismiss()
            }
            busy = false
        }
    }
}

// MARK: - Challenges

struct ChallengeList: View {
    var body: some View {
        let list = Leader.shared.list("challenges")
        LPage(title: "Challenges") {
            LNote("Turn a challenge on or off, and change what teens read about it. Prizes and the number of days stay as they are.")
            if list.isEmpty { LNote("There are no challenges right now.") }
            ForEach(Array(list.enumerated()), id: \.offset) { _, c in
                NavigationLink { ChallengeEditor(item: c) } label: {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text((c["title"] as? String ?? "Challenge").uppercased()).font(blockFont(20)).foregroundStyle(.white)
                                .multilineTextAlignment(.leading)
                            Text(c["active"] as? Bool == false ? "Off" : "On, teens can join")
                                .font(.footnote).foregroundStyle(c["active"] as? Bool == false ? .white.opacity(0.45) : Brand.aqua)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").font(.system(size: 13, weight: .black)).foregroundStyle(.white.opacity(0.35))
                    }
                    .padding(14).background(Brand.panel).clipShape(RoundedRectangle(cornerRadius: 6))
                }
                .buttonStyle(PressStyle())
            }
        }
    }
}

private struct ChallengeEditor: View {
    let item: J
    @Environment(\.dismiss) private var dismiss
    @State private var c: J = [:]
    @State private var rules = ""
    @State private var busy = false
    @State private var problem: String?

    var body: some View {
        let managed = item["managed"] as? Bool == true
        LPage(title: "Challenge") {
            if managed { LNote("This challenge is set in the app's code, so it can't be changed here. Ask Solomon.") }
            LToggle(label: "Challenge is on", sub: "Off hides it from the app", on: $c.flag("active"))
            LField(label: "Name", text: $c.str("title"), limit: 60)
            LField(label: "About", text: $c.str("about"), limit: 400, tall: true)
            LField(label: "Rules, one per line", text: $rules, limit: 2000, tall: true)
            LProblem(text: problem)
            if !managed {
                LSend(title: "Save", busy: busy, off: (c["title"] as? String ?? "").trimmingCharacters(in: .whitespaces).count < 2) { save() }
            }
        }
        .onAppear {
            guard c.isEmpty else { return }
            c = item
            if c["active"] == nil { c["active"] = true }
            rules = (item["rules"] as? [String] ?? []).joined(separator: "\n")
        }
    }

    private func save() {
        busy = true; problem = nil
        var next = c
        next["rules"] = rules.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.prefix(12).map { String($0) }
        Task {
            if let p = await Leader.shared.put("challenges", next) { problem = p } else {
                Leader.shared.flash = "Challenge saved."
                dismiss()
            }
            busy = false
        }
    }
}

// MARK: - Challenge photos

struct PhotoReview: View {
    @State private var challenge = ""
    @State private var photos: [J] = []
    @State private var loading = false
    @State private var problem: String?

    var body: some View {
        let list = Leader.shared.list("challenges").filter { $0["photo"] as? Bool == true }
        LPage(title: "Challenge photos") {
            LNote("Check-in photos from the last seven days. Mark one as checked, or hide it from the photo wall.")
            if list.count > 1 {
                LChips(label: "Challenge", options: list.map { (title: $0["title"] as? String ?? "Challenge", value: $0["id"] as? String ?? "") }, value: $challenge)
            }
            LProblem(text: problem)
            if loading { ProgressView().tint(Brand.aqua).frame(maxWidth: .infinity).padding(.top, 20) }
            else if photos.isEmpty, problem == nil { LNote(list.isEmpty ? "No challenge takes photos right now." : "No photos this week yet.") }
            ForEach(Array(photos.enumerated()), id: \.offset) { i, p in
                PhotoRow(photo: p) { status in photos[i]["status"] = status }
            }
        }
        .task(id: challenge) {
            if challenge.isEmpty, let first = list.first?["id"] as? String { challenge = first; return }
            await load()
        }
        .refreshable { await load() }
    }

    private func load() async {
        guard !challenge.isEmpty else { return }
        loading = true; problem = nil
        do {
            let r = try await Leader.shared.call("GET", "admin/photos", query: [URLQueryItem(name: "challenge", value: challenge)])
            photos = r["photos"] as? [J] ?? []
        } catch let e as LeaderError { problem = e.message } catch { problem = "Something went wrong. Pull down to try again." }
        loading = false
    }
}

private struct PhotoRow: View {
    let photo: J
    let changed: (String) -> Void
    @State private var image: UIImage?
    @State private var gone: Set<String> = []
    @State private var busy = false
    @State private var problem: String?

    var body: some View {
        let status = photo["status"] as? String ?? ""
        let key = photo["key"] as? String ?? ""
        VStack(alignment: .leading, spacing: 0) {
        HStack(alignment: .top, spacing: 12) {
            Group {
                if let image { Image(uiImage: image).resizable().scaledToFill() } else { Brand.night.overlay { ProgressView().tint(.white.opacity(0.4)) } }
            }
            .frame(width: 92, height: 116).clipped()
            .opacity(status == "hidden" ? 0.35 : 1)
            VStack(alignment: .leading, spacing: 6) {
                Text((photo["name"] as? String ?? "Someone").uppercased()).font(blockFont(20)).foregroundStyle(.white)
                Text(dayLine).font(.footnote).foregroundStyle(.white.opacity(0.55))
                if status == "checked" { Stamp(text: "Checked", color: Brand.aqua, size: 12) }
                if status == "hidden" { Stamp(text: "Hidden", color: Brand.orange, size: 12) }
                HStack(spacing: 8) {
                    small(status == "checked" ? "Unmark" : "Checked", status == "checked" ? "" : "checked", key)
                    small(status == "hidden" ? "Show" : "Hide", status == "hidden" ? "" : "hidden", key)
                }
                if let problem { Text(problem).font(.caption.weight(.semibold)).foregroundStyle(Brand.orange) }
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        comments(key)
        }
        .background(Brand.panel).clipShape(RoundedRectangle(cornerRadius: 6))
        .task(id: key) { await loadImage(key) }
    }

    @ViewBuilder private func comments(_ key: String) -> some View {
        let list = (photo["comments"] as? [J] ?? []).filter { !gone.contains($0["at"] as? String ?? "") }
        if !list.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(list.enumerated()), id: \.offset) { _, c in
                    CommentLine(comment: c) {
                        _ = try await Leader.shared.call("POST", "admin/comment-delete", ["key": key, "at": c["at"] as? String ?? ""])
                        gone.insert(c["at"] as? String ?? "")
                    }
                }
            }
            .padding(.horizontal, 10).padding(.bottom, 8).padding(.leading, 16)
        }
    }

    private var dayLine: String {
        guard let d = When.day(photo["day"] as? String) else { return "" }
        return d.formatted(.dateTime.weekday(.wide).month(.abbreviated).day())
    }

    private func small(_ title: String, _ status: String, _ key: String) -> some View {
        Button {
            busy = true; problem = nil
            Task {
                do {
                    _ = try await Leader.shared.call("POST", "admin/photo-status", ["key": key, "status": status])
                    changed(status)
                } catch let e as LeaderError { problem = e.message } catch { problem = "Try again." }
                busy = false
            }
        } label: {
            Text(title.uppercased()).font(blockFont(14)).foregroundStyle(.white)
                .padding(.horizontal, 10).frame(height: 32)
                .overlay(Rectangle().strokeBorder(.white.opacity(0.35), lineWidth: 1.5))
        }
        .buttonStyle(PressStyle())
        .disabled(busy)
    }

    private func loadImage(_ key: String) async {
        guard image == nil, !key.isEmpty,
              let r = try? await Leader.shared.call("GET", "admin/photo", query: [URLQueryItem(name: "key", value: key)]),
              let b64 = r["photo"] as? String, let data = Data(base64Encoded: b64) else { return }
        image = UIImage(data: data)
    }
}

// MARK: - Writing with AI

/// Paste the WhatsApp message (a post) or describe the idea (an event); the AI fills in the form, which the
/// leader checks before saving. It keeps the facts given and adds none.
struct AIHelper: View {
    enum Kind { case post, event }
    let kind: Kind
    let fill: (J) -> Void
    @State private var open = false
    @State private var text = ""
    @State private var busy = false
    @State private var problem: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button { withAnimation(.snappy) { open.toggle() } } label: {
                HStack(spacing: 10) {
                    Image(systemName: "sparkles").font(.system(size: 15, weight: .bold))
                    Text(kind == .post ? "WRITE IT FROM A WHATSAPP MESSAGE" : "PLAN IT WITH AI").font(blockFont(16))
                    Spacer(minLength: 0)
                    Image(systemName: open ? "chevron.up" : "chevron.down").font(.system(size: 12, weight: .black))
                }
                .foregroundStyle(Brand.aqua).padding(.horizontal, 14).frame(height: 46)
                .overlay(Rectangle().strokeBorder(Brand.aqua.opacity(0.5), lineWidth: 2))
            }
            .buttonStyle(PressStyle())
            if open {
                LField(label: kind == .post ? "The message" : "What is it?", text: $text, limit: kind == .post ? 4000 : 600, tall: true,
                       hint: kind == .post ? "Paste it here" : "Pizza and learning next Thursday at 7 at the JCC")
                LNote("The AI keeps every date, time, place and price as you wrote them, and makes up none. Check the form before you save.")
                LProblem(text: problem)
                LSend(title: "Fill in the form", busy: busy, off: text.trimmingCharacters(in: .whitespacesAndNewlines).count < 5) { go() }
            }
        }
    }

    private func go() {
        busy = true; problem = nil
        Task {
            do {
                let r = kind == .post
                    ? try await Leader.shared.call("POST", "admin/ai-draft", ["text": text])
                    : try await Leader.shared.call("POST", "admin/ai-event", ["prompt": text, "keep": true])
                fill(r)
                withAnimation(.snappy) { open = false }
                text = ""
            } catch let e as LeaderError { problem = e.message } catch { problem = "Something went wrong. Try again." }
            busy = false
        }
    }
}

// MARK: - Comment alerts

/// A leader's phone can get a notification for every new comment on the photo wall and the Feed.
struct CommentAlertsRow: View {
    @Environment(Store.self) private var store
    @AppStorage("leader.commentAlerts") private var on = false
    @State private var busy = false
    @State private var problem: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 14) {
                Image(systemName: on ? "bell.and.waves.left.and.right.fill" : "bell.fill")
                    .font(.system(size: 18, weight: .bold)).foregroundStyle(Brand.ink)
                    .frame(width: 42, height: 42).background(Brand.aqua)
                VStack(alignment: .leading, spacing: 2) {
                    Text("COMMENT ALERTS").font(blockFont(20)).foregroundStyle(.white)
                    Text(on ? "On. This phone hears about every new comment." : "A notification on this phone for each new comment")
                        .font(.footnote).foregroundStyle(.white.opacity(0.55)).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                if !on {
                    Button { turnOn() } label: {
                        Group { if busy { ProgressView().tint(Brand.ink) } else { Text("TURN ON").font(blockFont(15)) } }
                            .foregroundStyle(Brand.ink).padding(.horizontal, 12).frame(height: 36).background(Brand.aqua)
                    }
                    .buttonStyle(PressStyle()).disabled(busy)
                }
            }
            LProblem(text: problem)
        }
        .padding(12).background(Brand.panel).clipShape(RoundedRectangle(cornerRadius: 6))
    }

    private func turnOn() {
        busy = true; problem = nil
        Task {
            if store.notifyAllowed != true { _ = await store.askNotify() }
            if store.notifyAllowed == true {
                do {
                    _ = try await Leader.shared.call("POST", "admin/push-me", ["device": store.me.device])
                    on = true
                } catch let e as LeaderError { problem = e.message } catch { problem = "Something went wrong. Try again." }
            } else {
                problem = "Notifications are off for CTeen GN. Turn them on in iPhone Settings first."
            }
            busy = false
        }
    }
}

// MARK: - Chapter info cards

/// The cards on the Chapter tab: where we meet, who we are, and so on.
struct InfoList: View {
    var body: some View {
        let items = Leader.shared.list("info")
        LPage(title: "Chapter info") {
            LNote("The cards on the Chapter tab. Tap one to change it.")
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                NavigationLink { InfoEditor(item: item) } label: {
                    HStack(spacing: 12) {
                        Image(systemName: InfoEditor.symbol(item["icon"] as? String)).font(.system(size: 16, weight: .bold))
                            .foregroundStyle(Brand.aqua).frame(width: 28)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item["title"] as? String ?? "").font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                            Text(item["body"] as? String ?? "").font(.caption).foregroundStyle(.white.opacity(0.5)).lineLimit(2)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").font(.system(size: 12, weight: .black)).foregroundStyle(.white.opacity(0.3))
                    }
                    .padding(12).background(Brand.panel)
                }
                .buttonStyle(PressStyle())
            }
            NavigationLink { InfoEditor(item: [:]) } label: {
                Text("ADD A CARD").font(blockFont(18)).foregroundStyle(Brand.aqua)
                    .frame(maxWidth: .infinity).frame(height: 48)
                    .overlay(Rectangle().strokeBorder(Brand.aqua.opacity(0.6), lineWidth: 2))
            }
            .buttonStyle(PressStyle())
        }
    }
}

private struct InfoEditor: View {
    let item: J
    @Environment(\.dismiss) private var dismiss
    @State private var c: J = [:]
    @State private var icon = "info"
    @State private var busy = false
    @State private var problem: String?
    @State private var asking = false

    static let icons: [(title: String, value: String)] = [
        ("Info", "info"), ("Place", "pin"), ("People", "users"), ("World", "globe"), ("Food", "food"),
        ("School", "cap"), ("Learning", "book"), ("Heart", "heart"), ("Star", "star"), ("Calendar", "calendar"),
    ]
    static func symbol(_ icon: String?) -> String {
        switch icon ?? "" {
        case "pin": "mappin.and.ellipse"
        case "users": "person.2.fill"
        case "globe": "globe"
        case "food": "fork.knife"
        case "cap": "graduationcap.fill"
        case "book": "book.fill"
        case "heart": "heart.fill"
        case "star": "star.fill"
        case "calendar": "calendar"
        default: "info.circle.fill"
        }
    }

    var body: some View {
        let isNew = (item["id"] as? String ?? "").isEmpty
        LPage(title: isNew ? "New card" : "Card") {
            LChips(label: "Icon", options: Self.icons, value: $icon)
            LField(label: "Title", text: $c.str("title"), limit: 60)
            LField(label: "Text", text: $c.str("body"), limit: 600, tall: true)
            LProblem(text: problem)
            LSend(title: "Save", busy: busy, off: (c["title"] as? String ?? "").trimmingCharacters(in: .whitespaces).count < 2) { save() }
            if !isNew {
                Button { asking = true } label: {
                    Text("REMOVE THIS CARD").font(blockFont(16)).foregroundStyle(Brand.orange)
                        .frame(maxWidth: .infinity).frame(height: 44)
                }
                .buttonStyle(PressStyle())
                .confirmationDialog("Remove this card from the Chapter tab?", isPresented: $asking, titleVisibility: .visible) {
                    Button("Remove", role: .destructive) { remove() }
                }
            }
        }
        .onAppear {
            guard c.isEmpty else { return }
            c = item
            if (c["id"] as? String ?? "").isEmpty { c["id"] = Leader.newId("i") }
            icon = item["icon"] as? String ?? "info"
        }
    }

    private func save() {
        busy = true; problem = nil
        var next = c
        next["icon"] = icon
        Task {
            if let p = await Leader.shared.put("info", next) { problem = p } else {
                Leader.shared.flash = "Chapter info saved."
                dismiss()
            }
            busy = false
        }
    }

    private func remove() {
        busy = true; problem = nil
        Task {
            if let p = await Leader.shared.remove("info", id: c["id"] as? String ?? "") { problem = p } else {
                Leader.shared.flash = "Card removed."
                dismiss()
            }
            busy = false
        }
    }
}

// MARK: - Comments on Feed posts

/// Every Feed post that has comments, newest first, with a way to remove one.
struct CommentReview: View {
    @State private var rows: [(post: J, comments: [J])] = []
    @State private var loading = false
    @State private var problem: String?

    var body: some View {
        LPage(title: "Feed comments") {
            LNote("Comments teens wrote on Feed posts. Remove anything that shouldn't be there. Photo comments are under Challenge photos.")
            LProblem(text: problem)
            if loading && rows.isEmpty { ProgressView().tint(Brand.aqua).frame(maxWidth: .infinity).padding(.top, 20) }
            else if rows.isEmpty, problem == nil { LNote("No comments yet.") }
            ForEach(Array(rows.enumerated()), id: \.offset) { i, row in
                VStack(alignment: .leading, spacing: 8) {
                    Text((row.post["title"] as? String ?? "Post").uppercased()).font(blockFont(18)).foregroundStyle(.white).lineLimit(2)
                    ForEach(Array(row.comments.enumerated()), id: \.offset) { _, c in
                        CommentLine(comment: c) {
                            try await Leader.shared.call("POST", "admin/post-comment-delete", ["post": row.post["id"] as? String ?? "", "at": c["at"] as? String ?? ""])
                            rows[i].comments.removeAll { $0["at"] as? String == c["at"] as? String }
                        }
                    }
                }
                .padding(12).frame(maxWidth: .infinity, alignment: .leading).background(Brand.panel)
            }
        }
        .task { await load() }
        .refreshable { await load() }
    }

    private func load() async {
        loading = true; problem = nil
        let posts = Leader.shared.list("posts")
        var out: [(post: J, comments: [J])] = []
        if Leader.demo { rows = []; loading = false; return }
        for p in posts.prefix(40) {
            guard let id = p["id"] as? String,
                  let url = Optional(Store.api.appendingPathComponent("posts/\(id)/comments")),
                  let (data, _) = try? await URLSession.shared.data(from: url),
                  let j = try? JSONSerialization.jsonObject(with: data) as? J,
                  let list = j["comments"] as? [J], !list.isEmpty else { continue }
            out.append((p, list.reversed()))
        }
        rows = out.sorted { ($0.comments.first?["at"] as? String ?? "") > ($1.comments.first?["at"] as? String ?? "") }
        loading = false
    }
}

/// One comment with a Remove button that asks first.
struct CommentLine: View {
    let comment: J
    let remove: () async throws -> Void
    @State private var asking = false
    @State private var busy = false
    @State private var problem: String?

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(comment["name"] as? String ?? "Someone").font(.caption.weight(.bold)).foregroundStyle(Brand.aqua)
                Text(comment["text"] as? String ?? "").font(.footnote).foregroundStyle(.white).fixedSize(horizontal: false, vertical: true)
                if let problem { Text(problem).font(.caption.weight(.semibold)).foregroundStyle(Brand.orange) }
            }
            Spacer(minLength: 0)
            Button { asking = true } label: {
                Image(systemName: busy ? "hourglass" : "trash").font(.system(size: 13, weight: .bold)).foregroundStyle(Brand.orange)
                    .frame(width: 34, height: 34)
            }
            .buttonStyle(PressStyle())
            .disabled(busy)
            .accessibilityLabel("Remove comment")
            .confirmationDialog("Remove this comment?", isPresented: $asking, titleVisibility: .visible) {
                Button("Remove", role: .destructive) {
                    busy = true; problem = nil
                    Task {
                        do { try await remove() } catch let e as LeaderError { problem = e.message } catch { problem = "Try again." }
                        busy = false
                    }
                }
            }
        }
    }
}
