import SwiftUI
import PhotosUI

// The leader panel: what a leader sees. Every screen here only asks the server to do something;
// the server checks the leader again each time.

// MARK: - Ways in

/// The key button on Home. Only there once the server has said this phone is a leader's.
struct LeaderButton: View {
    @State private var open = false
    var body: some View {
        if Leader.shared.isLeader {
            Button { open = true } label: {
                Image(systemName: "key.fill")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Brand.ink)
                    .frame(width: 36, height: 36)
                    .background(Brand.orange)
            }
            .buttonStyle(PressStyle())
            .accessibilityLabel("Leader panel")
            .fullScreenCover(isPresented: $open) { LeaderPanel() }
        }
    }
}

/// On the account page: the panel for leaders, a quiet sign-in line for everyone else.
struct LeaderAccountRow: View {
    @State private var open = false
    @State private var signIn = false
    var body: some View {
        Group {
            if Leader.shared.isLeader {
                Button { open = true } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "key.fill").font(.system(size: 14, weight: .black))
                        Text("LEADER PANEL").font(blockFont(20))
                    }
                    .foregroundStyle(Brand.ink)
                    .frame(maxWidth: .infinity).frame(height: 48)
                    .background(Brand.orange)
                }
                .buttonStyle(PressStyle())
            } else {
                Button { signIn = true } label: {
                    Text("Leader sign in").font(.footnote.weight(.semibold)).foregroundStyle(.white.opacity(0.45))
                        .frame(minHeight: 44)
                }
            }
        }
        .sheet(isPresented: $signIn) { LeaderSignIn { open = true } }
        .fullScreenCover(isPresented: $open) { LeaderPanel() }
    }
}

private struct LeaderSignIn: View {
    let done: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var code = ""
    @State private var busy = false
    @State private var problem: String?
    @FocusState private var typing: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("LEADER SIGN IN").font(blockFont(30)).foregroundStyle(.white)
            Text("For Rabbi Zevy and the leaders he chose. If he made your account a leader, the panel shows up by itself; you don't need the passcode.")
                .font(.footnote).foregroundStyle(.white.opacity(0.6)).fixedSize(horizontal: false, vertical: true)
            SecureField("Leader passcode", text: $code)
                .textContentType(.password)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
                .focused($typing)
                .padding(.horizontal, 14).frame(height: 50)
                .background(Brand.panel)
                .foregroundStyle(.white)
            if let problem {
                Text(problem).font(.footnote.weight(.semibold)).foregroundStyle(Brand.orange).fixedSize(horizontal: false, vertical: true)
            }
            LSend(title: busy ? "Checking" : "Unlock", busy: busy, off: code.count < 4) {
                busy = true
                Task {
                    problem = await Leader.shared.signIn(code)
                    busy = false
                    code = ""
                    if problem == nil { dismiss(); done() }
                }
            }
            Text("The passcode is checked by the chapter server, which locks out a phone after six wrong tries. It is kept in this iPhone's Keychain and nowhere else.")
                .font(.caption).foregroundStyle(.white.opacity(0.4)).fixedSize(horizontal: false, vertical: true)
            Spacer()
        }
        .padding(20).padding(.top, 14)
        .overlay(alignment: .topTrailing) { CloseButton { dismiss() } }
        .presentationDetents([.medium, .large])
        .presentationBackground(Brand.night)
        .onAppear { typing = true }
    }
}

// MARK: - The panel

struct LeaderPanel: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @State private var locked = true
    @State private var problem: String?
    @State private var loaded = false
    private var leader: Leader { Leader.shared }

    var body: some View {
        NavigationStack {
            Group {
                if locked { lockScreen } else { home }
            }
            .background(Brand.night.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Close") { dismiss() }.foregroundStyle(.white)
                }
            }
            .navigationTitle("Leader panel")
            .navigationBarTitleDisplayMode(.inline)
        }
        .tint(Brand.aqua)
        .task { await open() }
        .onChange(of: phase) { _, p in if p == .background { locked = true } }
        .onChange(of: leader.isLeader) { _, on in if !on { dismiss() } }
    }

    private func open() async {
        guard locked else { return }
        if await leader.unlock() {
            locked = false
            problem = await leader.loadDoc()
            loaded = true
        }
    }

    private var lockScreen: some View {
        VStack(spacing: 18) {
            Image(systemName: "lock.fill").font(.system(size: 44, weight: .bold)).foregroundStyle(Brand.orange)
            Text("LOCKED").font(blockFont(30)).foregroundStyle(.white)
            Text("Unlock with Face ID or this phone's passcode.").font(.footnote).foregroundStyle(.white.opacity(0.6))
            Button { Task { await open() } } label: {
                Text("UNLOCK").font(blockFont(20)).foregroundStyle(Brand.ink)
                    .padding(.horizontal, 30).frame(height: 48).background(Brand.aqua)
            }
            .buttonStyle(PressStyle())
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var home: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(leader.owner ? "RABBI ZEVY" : store.me.name.uppercased()).font(blockFont(34)).foregroundStyle(.white)
                    Text(Leader.demo ? "Practice mode: nothing is sent." : leader.owner ? "Signed in with the leader passcode." : "Leader account.")
                        .font(.footnote).foregroundStyle(Leader.demo ? Brand.orange : .white.opacity(0.55))
                }
                if let f = leader.flash {
                    HStack(spacing: 10) {
                        Image(systemName: "checkmark").font(.system(size: 14, weight: .black))
                        Text(f).font(.subheadline.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                    .foregroundStyle(Brand.ink).padding(12).background(Brand.aqua)
                }
                if let problem {
                    Text(problem).font(.footnote.weight(.semibold)).foregroundStyle(Brand.orange)
                }

                group("Tell everyone") {
                    tile("Live banner", "megaphone.fill", bannerLine) { BannerEditor() }
                    tile("Notification", "bell.badge.fill", "A message on every phone, or one challenge's members") { PushEditor() }
                    tile("Pop-up", "rectangle.portrait.on.rectangle.portrait.fill", popupLine) { PopupEditor() }
                    tile("Personal invitations", "envelope.fill", "\(leader.list("invites").count) sent. Each teen answers yes or no") { InviteList() }
                }
                group("What's in the app") {
                    tile("Events and calendar", "calendar", eventsLine) { ItemList(kind: .events) }
                    tile("Feed", "newspaper.fill", "\(leader.list("posts").count) posts") { ItemList(kind: .posts) }
                    tile("Minyan times", "clock.fill", "On the Chapter tab. Paste a schedule to fill them in") { MinyanEditor() }
                    tile("Chapter info", "info.circle.fill", "\(leader.list("info").count) cards on the Chapter tab") { InfoList() }
                    tile("Challenges", "trophy.fill", challengeLine) { ChallengeList() }
                    tile("Challenge photos", "photo.on.rectangle.angled", "Check or hide this week's check-ins") { PhotoReview() }
                }
                group("People") {
                    tile("Sign-up lists", "list.bullet.clipboard.fill", "Who is coming to each event") { SignupsView() }
                    tile("Questions", "questionmark.bubble.fill", "What teens asked the rabbi") { InboxView() }
                    tile("Feed comments", "text.bubble.fill", "Read and remove comments on posts") { CommentReview() }
                    tile("Everyone in the app", "person.3.fill", leader.owner ? "And who is a leader" : "Who signed up") { PeopleView() }
                    CommentAlertsRow()
                }

                if leader.usesPasscode {
                    Button {
                        Task { await leader.signOut(store.me) }
                    } label: {
                        Text("SIGN OUT OF LEADER MODE").font(blockFont(16)).foregroundStyle(.white.opacity(0.7))
                            .padding(.horizontal, 16).frame(height: 40)
                            .overlay(Rectangle().strokeBorder(.white.opacity(0.3), lineWidth: 2))
                    }
                    .buttonStyle(PressStyle())
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollIndicators(.hidden)
        .refreshable { problem = await leader.loadDoc() }
    }

    private var bannerLine: String {
        let a = leader.doc["alert"] as? J ?? [:]
        if a["on"] as? Bool == true, let t = a["title"] as? String, !t.isEmpty { return "Up now: \(t)" }
        return "A strip at the top of Home, for right now"
    }

    private var eventsLine: String {
        let today = When.iso(Date())
        let all = leader.list("events")
        let coming = all.filter { ($0["end"] as? String ?? $0["start"] as? String ?? "") >= today }.count
        return all.isEmpty ? "None yet. Add one" : "\(coming) coming up, \(all.count) in all"
    }

    private var challengeLine: String {
        let all = leader.list("challenges")
        let on = all.filter { $0["active"] as? Bool != false }.count
        return all.isEmpty ? "None right now" : "\(on) on, \(all.count - on) off"
    }

    private var popupLine: String {
        let p = leader.doc["popup"] as? J ?? [:]
        if p["on"] as? Bool == true, let t = p["title"] as? String, !t.isEmpty { return "On: \(t)" }
        return "A card that opens once when the app is opened"
    }

    private func group<C: View>(_ title: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title.uppercased()).font(blockFont(16)).foregroundStyle(Brand.aqua).accessibilityAddTraits(.isHeader)
            content()
        }
    }

    private func tile<D: View>(_ title: String, _ icon: String, _ sub: String, @ViewBuilder to: @escaping () -> D) -> some View {
        NavigationLink {
            to()
        } label: {
            HStack(spacing: 14) {
                Image(systemName: icon).font(.system(size: 18, weight: .bold)).foregroundStyle(Brand.ink)
                    .frame(width: 42, height: 42).background(Brand.aqua)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title.uppercased()).font(blockFont(20)).foregroundStyle(.white)
                    Text(sub).font(.footnote).foregroundStyle(.white.opacity(0.55)).lineLimit(2).multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .black)).foregroundStyle(.white.opacity(0.35))
            }
            .padding(12)
            .background(Brand.panel)
            .clipShape(RoundedRectangle(cornerRadius: 6))
        }
        .buttonStyle(PressStyle())
        .simultaneousGesture(TapGesture().onEnded { leader.flash = nil })
    }
}

// MARK: - Shared pieces

/// A page inside the panel.
struct LPage<C: View>: View {
    let title: String
    @ViewBuilder let content: () -> C
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) { content() }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .background(Brand.night.ignoresSafeArea())
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct LField: View {
    let label: String
    @Binding var text: String
    var limit = 80
    var tall = false
    var hint = ""
    var keyboard: UIKeyboardType = .default
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(label.uppercased()).font(blockFont(14)).foregroundStyle(.white.opacity(0.6))
                Spacer()
                if text.count > limit * 3 / 4 {
                    Text("\(text.count)/\(limit)").font(.caption2.monospacedDigit()).foregroundStyle(.white.opacity(0.45))
                }
            }
            TextField(hint, text: $text, axis: tall ? .vertical : .horizontal)
                .lineLimit(tall ? 3...10 : 1...1)
                .keyboardType(keyboard)
                .textInputAutocapitalization(keyboard == .URL ? .never : .sentences)
                .autocorrectionDisabled(keyboard == .URL)
                .foregroundStyle(.white)
                .padding(.horizontal, 14).padding(.vertical, 13)
                .background(Brand.panel)
                .onChange(of: text) { _, v in if v.count > limit { text = String(v.prefix(limit)) } }
                .accessibilityLabel(label)
        }
    }
}

struct LToggle: View {
    let label: String
    var sub = ""
    @Binding var on: Bool
    var body: some View {
        Toggle(isOn: $on) {
            VStack(alignment: .leading, spacing: 2) {
                Text(label).font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                if !sub.isEmpty { Text(sub).font(.caption).foregroundStyle(.white.opacity(0.5)) }
            }
        }
        .tint(Brand.aqua)
        .padding(.horizontal, 14).padding(.vertical, 10)
        .background(Brand.panel)
    }
}

struct LChips: View {
    let label: String
    let options: [(title: String, value: String)]
    @Binding var value: String
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label.uppercased()).font(blockFont(14)).foregroundStyle(.white.opacity(0.6))
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(options, id: \.value) { o in
                        let on = o.value == value
                        Button { value = o.value } label: {
                            Text(o.title.uppercased()).font(blockFont(15))
                                .foregroundStyle(on ? Brand.ink : .white.opacity(0.7))
                                .padding(.horizontal, 13).frame(height: 38)
                                .background(on ? Brand.aqua : Brand.panel)
                        }
                        .buttonStyle(PressStyle())
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
            }
            .scrollIndicators(.hidden)
        }
    }
}

struct LSend: View {
    let title: String
    var busy = false
    var off = false
    var color = Brand.aqua
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if busy { ProgressView().tint(Brand.ink) }
                Text(title.uppercased()).font(blockFont(22))
            }
            .foregroundStyle(Brand.ink)
            .frame(maxWidth: .infinity).frame(height: 54)
            .background(color.opacity(off ? 0.35 : 1))
        }
        .buttonStyle(PressStyle())
        .disabled(busy || off)
    }
}

struct LProblem: View {
    let text: String?
    var body: some View {
        if let text {
            Text(text).font(.footnote.weight(.semibold)).foregroundStyle(Brand.orange).fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct LNote: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(.footnote).foregroundStyle(.white.opacity(0.55)).fixedSize(horizontal: false, vertical: true)
    }
}

/// "Tapping it opens": nothing, or one of the chapter's events.
struct TargetPicker: View {
    @Binding var eventId: String
    var label = "Tapping it opens"
    var body: some View {
        let events = Leader.shared.list("events")
        let title = events.first { $0["id"] as? String == eventId }?["title"] as? String
        VStack(alignment: .leading, spacing: 6) {
            Text(label.uppercased()).font(blockFont(14)).foregroundStyle(.white.opacity(0.6))
            Menu {
                Button("Nothing") { eventId = "" }
                ForEach(Array(events.enumerated()), id: \.offset) { _, e in
                    Button(e["title"] as? String ?? "Event") { eventId = e["id"] as? String ?? "" }
                }
            } label: {
                HStack {
                    Text(title ?? "Nothing").foregroundStyle(.white).lineLimit(1)
                    Spacer()
                    Image(systemName: "chevron.up.chevron.down").font(.footnote).foregroundStyle(.white.opacity(0.5))
                }
                .padding(.horizontal, 14).frame(height: 48)
                .background(Brand.panel)
            }
        }
    }

    static func target(_ id: String) -> Any { id.isEmpty ? NSNull() : ["type": "event", "id": id] }
}

/// One uploaded picture with a way to change or remove it.
struct PhotoField: View {
    let label: String
    @Binding var url: String
    @State private var pick: PhotosPickerItem?
    @State private var busy = false
    @State private var problem: String?
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label.uppercased()).font(blockFont(14)).foregroundStyle(.white.opacity(0.6))
            HStack(spacing: 12) {
                if let u = URL(string: url), !url.isEmpty {
                    AsyncImage(url: u) { img in img.resizable().scaledToFill() } placeholder: { Brand.panel }
                        .frame(width: 72, height: 72).clipShape(RoundedRectangle(cornerRadius: 4))
                }
                PhotosPicker(selection: $pick, matching: .images) {
                    HStack(spacing: 8) {
                        if busy { ProgressView().tint(.white) } else { Image(systemName: "photo") }
                        Text(url.isEmpty ? "CHOOSE A PHOTO" : "CHANGE").font(blockFont(16))
                    }
                    .foregroundStyle(.white).padding(.horizontal, 14).frame(height: 44).background(Brand.panel)
                }
                .disabled(busy)
                if !url.isEmpty {
                    Button { url = "" } label: {
                        Text("REMOVE").font(blockFont(16)).foregroundStyle(Color(hex: 0xFF6B5E)).frame(height: 44)
                    }
                }
            }
            LProblem(text: problem)
        }
        .onChange(of: pick) { _, item in
            guard let item else { return }
            busy = true; problem = nil
            Task {
                defer { busy = false; pick = nil }
                guard let data = try? await item.loadTransferable(type: Data.self), let img = UIImage(data: data) else {
                    problem = "That photo could not be read."; return
                }
                do { url = try await Leader.shared.upload(img) }
                catch let e as LeaderError { problem = e.message } catch { problem = "That photo did not come through." }
            }
        }
    }
}

// MARK: - Live banner

private struct BannerEditor: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var text = ""
    @State private var hours = "3"
    @State private var push = false
    @State private var eventId = ""
    @State private var busy = false
    @State private var ask = false
    @State private var problem: String?

    var body: some View {
        let now = Leader.shared.doc["alert"] as? J ?? [:]
        let up = now["on"] as? Bool == true
        LPage(title: "Live banner") {
            if up {
                VStack(alignment: .leading, spacing: 8) {
                    Text("UP NOW").font(blockFont(14)).foregroundStyle(Brand.orange)
                    Text(now["title"] as? String ?? "").font(blockFont(22)).foregroundStyle(.white)
                    if let t = now["text"] as? String, !t.isEmpty { Text(t).font(.subheadline).foregroundStyle(.white.opacity(0.7)) }
                    LSend(title: "Take it down", busy: busy, color: .white) { run(["clear": true], "The banner is down.") }
                }
                .padding(14).frame(maxWidth: .infinity, alignment: .leading).background(Brand.panel)
            }
            LNote("A strip at the top of Home for something happening right now, like \"Bus leaves at 5\". A new one replaces the one that is up.")
            LField(label: "Headline", text: $title, limit: 60)
            LField(label: "More (optional)", text: $text, limit: 160, tall: true)
            LChips(label: "Stays up for", options: [("1 hour", "1"), ("3 hours", "3"), ("6 hours", "6"), ("1 day", "24"), ("Until I take it down", "0")], value: $hours)
            TargetPicker(eventId: $eventId)
            LToggle(label: "Also send it as a notification", sub: "Every phone with notifications on", on: $push)
            LProblem(text: problem)
            LSend(title: "Put it up", busy: busy, off: title.trimmingCharacters(in: .whitespaces).count < 2) { ask = true }
        }
        .confirmationDialog("Put this banner up for everyone?", isPresented: $ask, titleVisibility: .visible) {
            Button(push ? "Put it up and notify everyone" : "Put it up") {
                run(["title": title, "text": text, "hours": Int(hours) ?? 0, "push": push, "target": TargetPicker.target(eventId)],
                    "The banner is up.")
            }
            Button("Cancel", role: .cancel) {}
        }
    }

    private func run(_ body: J, _ ok: String) {
        busy = true; problem = nil
        Task {
            do {
                let r = try await Leader.shared.call("POST", "admin/alert", body)
                if let c = r["content"] as? J, c["events"] != nil { Leader.shared.doc = c }
                var line = ok
                if let p = r["push"] as? J, let n = p["sent"] as? Int { line += " Sent to \(n) phones." }
                Leader.shared.flash = line
                if !Leader.demo { await store.load() }
                dismiss()
            } catch let e as LeaderError { problem = e.message } catch { problem = "Something went wrong. Try again." }
            busy = false
        }
    }
}

// MARK: - Notification

private struct PushEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var text = ""
    @State private var audience = "all"
    @State private var greeting = "hey"
    @State private var eventId = ""
    @State private var busy = false
    @State private var ask = false
    @State private var problem: String?

    /// What is sent: the greeting goes in front of the message; the server puts each teen's first name in for {name}.
    private var sentText: String {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        switch Leader.shared.names ? greeting : "none" {
        case "hey": return t.isEmpty ? "Hey {name}!" : "Hey {name}, " + lowerFirst(t)
        case "name": return t.isEmpty ? "{name}!" : "{name}, " + lowerFirst(t)
        default: return t
        }
    }

    /// "Come tonight" -> "come tonight" after the greeting, but "I", names and days keep their capital.
    private func lowerFirst(_ t: String) -> String {
        guard let f = t.first, f.isUppercase, t.count > 1 else { return t }
        let word = t.split(separator: " ").first.map(String.init) ?? t
        let keep = ["I", "Rabbi", "Shabbat", "CTeen", "Chabad", "Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]
        if keep.contains(word) || word.hasPrefix("I'") || word.allSatisfy({ $0.isUppercase }) { return t }
        return f.lowercased() + t.dropFirst()
    }

    var body: some View {
        let challenges = Leader.shared.list("challenges").filter { $0["active"] as? Bool != false }
        let who: [(title: String, value: String)] = [("Everyone", "all")] + challenges.map {
            (title: "\($0["title"] as? String ?? "Challenge") members", value: "challenge:\($0["id"] as? String ?? "")")
        }
        LPage(title: "Notification") {
            LNote("A message that lands on the lock screen. Sent to everyone, it is also kept in each phone's inbox. Sent to one challenge's members, it reaches only them.")
            LField(label: "Title", text: $title, limit: 60)
            LField(label: "Message", text: $text, limit: 140, tall: true)
            if Leader.shared.names {
                LChips(label: "Start with their name", options: [("Hey Maya,", "hey"), ("Maya,", "name"), ("No name", "none")], value: $greeting)
            }
            PushPreview(title: title, text: sentText.replacingOccurrences(of: "{name}", with: "Maya"), named: Leader.shared.names)
            LChips(label: "Who gets it", options: who, value: $audience)
            TargetPicker(eventId: $eventId)
            LProblem(text: problem)
            LSend(title: "Send", busy: busy, off: title.trimmingCharacters(in: .whitespaces).count < 2) { ask = true }
        }
        .confirmationDialog(audience == "all" ? "Send this to every phone?" : "Send this to that challenge's members?", isPresented: $ask, titleVisibility: .visible) {
            Button("Send now") { send() }
            Button("Cancel", role: .cancel) {}
        } message: { Text("A notification can't be taken back once it is sent.") }
    }

    private func send() {
        busy = true; problem = nil
        Task {
            do {
                var body: J = ["title": title, "text": sentText, "target": TargetPicker.target(eventId)]
                if audience != "all" { body["audience"] = audience }
                let r = try await Leader.shared.call("POST", "admin/push", body)
                let n = (r["push"] as? J)?["sent"] as? Int ?? 0
                Leader.shared.flash = "Sent to \(n) \(n == 1 ? "phone" : "phones")."
                dismiss()
            } catch let e as LeaderError { problem = e.message } catch { problem = "Something went wrong. Try again." }
            busy = false
        }
    }
}

/// How the notification will look on a teen's lock screen ("Maya" stands in for each teen's first name).
private struct PushPreview: View {
    let title: String
    let text: String
    var named = true
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("PREVIEW").font(blockFont(15)).foregroundStyle(Brand.aqua)
            HStack(alignment: .top, spacing: 10) {
                Group {
                    if let logo = bundledImage("logo-mark") { Image(uiImage: logo).resizable().scaledToFit().padding(4) } else { Brand.aqua }
                }
                .frame(width: 34, height: 34).background(Brand.night).clipShape(RoundedRectangle(cornerRadius: 8))
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text(title.isEmpty ? "Title" : title).font(.subheadline.weight(.semibold))
                            .foregroundStyle(title.isEmpty ? .white.opacity(0.4) : .white).lineLimit(1)
                        Spacer()
                        Text("now").font(.caption).foregroundStyle(.white.opacity(0.5))
                    }
                    Text(text.isEmpty ? "Message" : text).font(.subheadline)
                        .foregroundStyle(text.isEmpty ? .white.opacity(0.4) : .white.opacity(0.85)).lineLimit(4)
                }
            }
            .padding(12)
            .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 18))
            if named {
                Text("Each teen sees their own first name. Phones that haven't given a name get it without one.")
                    .font(.caption).foregroundStyle(.white.opacity(0.5)).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

// MARK: - Pop-up

private struct PopupEditor: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var p: J = [:]
    @State private var eventId = ""
    @State private var busy = false
    @State private var problem: String?

    var body: some View {
        LPage(title: "Pop-up") {
            LNote("A card that opens once on each phone the next time the app is opened. Saving a changed pop-up shows it to everyone again.")
            LToggle(label: "Pop-up is on", on: $p.flag("on"))
            LField(label: "Title", text: $p.str("title"), limit: 80)
            LField(label: "Message", text: $p.str("body"), limit: 600, tall: true)
            LField(label: "Button words (optional)", text: $p.str("button"), limit: 30, hint: "Got it")
            PhotoField(label: "Picture (optional)", url: $p.str("image"))
            TargetPicker(eventId: $eventId)
            LProblem(text: problem)
            LSend(title: "Save", busy: busy, off: p["on"] as? Bool == true && (p["title"] as? String ?? "").count < 2) { save() }
        }
        .onAppear {
            guard p.isEmpty else { return }
            p = Leader.shared.doc["popup"] as? J ?? ["on": false]
            eventId = (p["target"] as? J)?["id"] as? String ?? ""
        }
    }

    private func save() {
        busy = true; problem = nil
        var next = p
        next["target"] = TargetPicker.target(eventId)
        // A new id is what makes phones show it again.
        next["id"] = Leader.newId("p")
        Task {
            problem = await Leader.shared.set("popup", next)
            busy = false
            if problem == nil {
                Leader.shared.flash = next["on"] as? Bool == true ? "The pop-up is on." : "The pop-up is off."
                if !Leader.demo { await store.load() }
                dismiss()
            }
        }
    }
}

// MARK: - Events and Feed lists

private struct ItemList: View {
    enum Kind { case events, posts }
    let kind: Kind
    private var key: String { kind == .events ? "events" : "posts" }

    var body: some View {
        let today = When.iso(.now)
        let all = Leader.shared.list(key)
        let items: [J] = kind == .events
            ? all.sorted { ($0["start"] as? String ?? "") < ($1["start"] as? String ?? "") }
            : all.sorted { a, b in
                let pa = a["pinned"] as? Bool == true, pb = b["pinned"] as? Bool == true
                if pa != pb { return pa }
                return (a["at"] as? String ?? "") > (b["at"] as? String ?? "")
            }
        let live = kind == .events ? items.filter { isLive($0, today) } : items
        let past = kind == .events ? items.filter { !isLive($0, today) }.reversed() : []
        LPage(title: kind == .events ? "Events" : "Feed") {
            NavigationLink {
                if kind == .events { EventEditor(item: nil) } else { PostEditor(item: nil) }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "plus").font(.system(size: 15, weight: .black))
                    Text(kind == .events ? "NEW EVENT" : "NEW POST").font(blockFont(22))
                }
                .foregroundStyle(Brand.ink).frame(maxWidth: .infinity).frame(height: 54).background(Brand.aqua)
            }
            .buttonStyle(PressStyle())
            if let f = Leader.shared.flash {
                Text(f).font(.subheadline.weight(.semibold)).foregroundStyle(Brand.ink)
                    .padding(12).frame(maxWidth: .infinity, alignment: .leading).background(Brand.aqua)
            }
            if kind == .events {
                LNote("Events show in the Events tab, on the calendar and on Home. A new event sends a notification to every phone.")
            } else {
                LNote("A new post sends a notification to every phone. Pinned posts stay on top.")
            }
            ForEach(Array(live.enumerated()), id: \.offset) { _, it in row(it) }
            if !past.isEmpty {
                Text("PAST").font(blockFont(16)).foregroundStyle(.white.opacity(0.5)).padding(.top, 8)
                ForEach(Array(past.enumerated()), id: \.offset) { _, it in row(it).opacity(0.6) }
            }
        }
    }

    private func isLive(_ e: J, _ today: String) -> Bool {
        if e["repeat"] as? String == "weekly" {
            let until = e["repeatUntil"] as? String ?? ""
            return until.isEmpty || until >= today
        }
        return (e["end"] as? String ?? e["start"] as? String ?? "") >= today
    }

    private func row(_ it: J) -> some View {
        let managed = it["managed"] as? Bool == true
        let sub: String = {
            if kind == .events {
                var parts = [Self.nice(it["start"] as? String)]
                if it["repeat"] as? String == "weekly" { parts.append("Every week") }
                if let t = it["time"] as? String, !t.isEmpty { parts.append(t) }
                if it["priority"] as? Bool == true { parts.append("Featured") }
                if it["scope"] as? String == "intl" { parts.append("International") }
                if managed { parts.append("Set in code") }
                return parts.joined(separator: " · ")
            }
            var parts = [it["kind"] as? String ?? "News", Self.nice(it["at"] as? String)]
            if it["pinned"] as? Bool == true { parts.insert("Pinned", at: 0) }
            return parts.joined(separator: " · ")
        }()
        return NavigationLink {
            if kind == .events { EventEditor(item: it) } else { PostEditor(item: it) }
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text((it["title"] as? String ?? "").uppercased()).font(blockFont(19)).foregroundStyle(.white)
                        .lineLimit(2).multilineTextAlignment(.leading)
                    Text(sub).font(.footnote).foregroundStyle(.white.opacity(0.55)).lineLimit(2).multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
                Image(systemName: managed ? "lock.fill" : "pencil").font(.system(size: 14, weight: .bold)).foregroundStyle(.white.opacity(0.4))
            }
            .padding(12).background(Brand.panel).clipShape(RoundedRectangle(cornerRadius: 6))
        }
        .buttonStyle(PressStyle())
    }

    /// "2026-12-13" -> "Sun, Dec 13"
    static func nice(_ iso: String?) -> String {
        guard let d = When.day(iso) else { return "" }
        return "\(When.weekday(d).capitalized), \(When.month(d).capitalized) \(When.dayNumber(d))"
    }
}

// MARK: - One event

private struct EventEditor: View {
    let item: J?
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var e: J = [:]
    @State private var start = Date.now
    @State private var end = Date.now
    @State private var manyDays = false
    @State private var weekly = false
    @State private var hasUntil = false
    @State private var until = Date.now
    @State private var scope = "gn"
    @State private var signup = "app"
    @State private var busy = false
    @State private var askDelete = false
    @State private var problem: String?

    var body: some View {
        let isNew = item == nil
        let managed = e["managed"] as? Bool == true
        LPage(title: isNew ? "New event" : "Edit event") {
            if managed {
                LNote("This event is set in the app's code, so it can't be changed here. Ask Solomon.")
            }
            if isNew {
                AIHelper(kind: .event) { r in
                    for k in ["title", "time", "place", "about", "who", "price"] {
                        if let v = r[k] as? String, !v.isEmpty { e[k] = v }
                    }
                    if let d = When.day(r["date"] as? String) { start = d; end = d }
                }
            }
            LField(label: "Name", text: $e.str("title"), limit: 80)
            day("Date", $start)
            LToggle(label: "More than one day", on: $manyDays)
            if manyDays { day("Last day", $end, from: start) }
            LField(label: "Time", text: $e.str("time"), limit: 40, hint: "6:00 PM")
            LField(label: "Place", text: $e.str("place"), limit: 120)
            LField(label: "Price (optional)", text: $e.str("price"), limit: 40)
            LField(label: "About", text: $e.str("about"), limit: 1200, tall: true)
            LField(label: "Who it's for (optional)", text: $e.str("who"), limit: 300)
            LChips(label: "Kind", options: [("Great Neck", "gn"), ("International", "intl")], value: $scope)
            LChips(label: "Signing up", options: [("In the app", "app"), ("On a website", "link")], value: $signup)
            if signup == "link" {
                LField(label: "Website address", text: $e.str("url"), limit: 380, hint: "https://", keyboard: .URL)
            } else {
                LToggle(label: "Show how many are going", on: $e.flag("showGoing"))
            }
            LToggle(label: "Repeats every week", on: $weekly)
            if weekly {
                LToggle(label: "Has a last week", on: $hasUntil)
                if hasUntil { day("Last week", $until, from: start) }
            }
            LToggle(label: "Featured on Home", sub: "Shown first in the Home cards", on: $e.flag("priority"))
            PhotoField(label: "Photo or flyer (optional)", url: $e.str("cover"))
            if !(e["cover"] as? String ?? "").isEmpty {
                LToggle(label: "It's a flyer", sub: "Show the whole picture instead of cropping it", on: $e.flag("fullPoster"))
            }
            LProblem(text: problem)
            if !managed {
                LSend(title: isNew ? "Add event" : "Save", busy: busy, off: (e["title"] as? String ?? "").trimmingCharacters(in: .whitespaces).count < 2) { save() }
                if !isNew {
                    Button { askDelete = true } label: {
                        Text("DELETE EVENT").font(blockFont(18)).foregroundStyle(Color(hex: 0xFF6B5E)).frame(maxWidth: .infinity).frame(height: 44)
                    }
                }
            }
        }
        .onAppear(perform: fill)
        .confirmationDialog("Delete this event?", isPresented: $askDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) { finish("The event is deleted.") { await Leader.shared.remove("events", id: e["id"] as? String ?? "") } }
            Button("Cancel", role: .cancel) {}
        } message: { Text("It comes off every phone. Its sign-up list is not shown anymore.") }
    }

    private func day(_ label: String, _ date: Binding<Date>, from: Date? = nil) -> some View {
        DatePicker(selection: date, in: (from ?? .distantPast)..., displayedComponents: .date) {
            Text(label).font(.subheadline.weight(.semibold)).foregroundStyle(.white)
        }
        .environment(\.timeZone, When.ny)
        .padding(.horizontal, 14).padding(.vertical, 8)
        .background(Brand.panel)
    }

    private func fill() {
        guard e.isEmpty else { return }
        e = item ?? ["id": Leader.newId("e"), "signup": "app", "scope": "gn", "repeat": "none", "color": "blue"]
        start = When.day(e["start"] as? String) ?? When.startOfToday()
        end = When.day(e["end"] as? String) ?? start
        manyDays = end > start
        weekly = e["repeat"] as? String == "weekly"
        if let u = When.day(e["repeatUntil"] as? String) { hasUntil = true; until = u } else { until = start }
        scope = e["scope"] as? String == "intl" ? "intl" : "gn"
        signup = e["signup"] as? String == "link" ? "link" : "app"
    }

    private func save() {
        var next = e
        next["start"] = When.iso(start)
        next["end"] = When.iso(manyDays ? max(end, start) : start)
        next["repeat"] = weekly ? "weekly" : "none"
        next["repeatUntil"] = weekly && hasUntil ? When.iso(until) : ""
        next["scope"] = scope
        next["signup"] = signup
        if signup == "link" {
            let u = (next["url"] as? String ?? "").trimmingCharacters(in: .whitespaces)
            guard u.hasPrefix("https://") else { problem = "The website address has to start with https://"; return }
            next["url"] = u
        }
        next["managed"] = nil
        finish(item == nil ? "The event is added." : "The event is saved.") { await Leader.shared.put("events", next) }
    }

    private func finish(_ ok: String, _ work: @escaping () async -> String?) {
        busy = true; problem = nil
        Task {
            problem = await work()
            busy = false
            if problem == nil {
                Leader.shared.flash = ok
                if !Leader.demo { await store.load() }
                dismiss()
            }
        }
    }
}

// MARK: - One Feed post

private struct PostEditor: View {
    let item: J?
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var p: J = [:]
    @State private var kind = "News"
    @State private var eventId = ""
    @State private var photos: [String] = []
    @State private var newPhoto = ""
    @State private var busy = false
    @State private var askDelete = false
    @State private var problem: String?

    var body: some View {
        let isNew = item == nil
        LPage(title: isNew ? "New post" : "Edit post") {
            if isNew {
                AIHelper(kind: .post) { r in
                    if let t = r["title"] as? String { p["title"] = t }
                    if let b = r["body"] as? String { p["body"] = b }
                    if let k = r["kind"] as? String { kind = k }
                }
            }
            LField(label: "Headline", text: $p.str("title"), limit: 120)
            LField(label: "Words", text: $p.str("body"), limit: 1500, tall: true)
            LChips(label: "Kind", options: ["News", "Events", "Photos", "Rewards", "Food"].map { (title: $0, value: $0) }, value: $kind)
            LToggle(label: "Pin to the top", on: $p.flag("pinned"))
            VStack(alignment: .leading, spacing: 6) {
                Text("ABOUT AN EVENT (OPTIONAL)").font(blockFont(14)).foregroundStyle(.white.opacity(0.6))
                LNote("The post then opens that event.")
            }
            TargetPicker(eventId: $eventId)
            if !photos.isEmpty {
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(photos, id: \.self) { u in
                            AsyncImage(url: URL(string: u)) { img in img.resizable().scaledToFill() } placeholder: { Brand.panel }
                                .frame(width: 84, height: 84).clipShape(RoundedRectangle(cornerRadius: 4))
                                .overlay(alignment: .topTrailing) {
                                    Button { photos.removeAll { $0 == u } } label: {
                                        Image(systemName: "xmark").font(.system(size: 11, weight: .black)).foregroundStyle(.white)
                                            .frame(width: 26, height: 26).background(.black.opacity(0.7))
                                    }
                                    .accessibilityLabel("Remove photo")
                                }
                        }
                    }
                }
                .scrollIndicators(.hidden)
            }
            if photos.count < 10 {
                PhotoField(label: photos.isEmpty ? "Photos (optional)" : "Add another photo", url: $newPhoto)
            }
            LField(label: "Link words (optional)", text: $p.str("linkLabel"), limit: 60, hint: "Register here")
            LField(label: "Link address (optional)", text: $p.str("linkUrl"), limit: 380, hint: "https://", keyboard: .URL)
            LProblem(text: problem)
            LSend(title: isNew ? "Post it" : "Save", busy: busy, off: (p["title"] as? String ?? "").trimmingCharacters(in: .whitespaces).count < 2) { save() }
            if !isNew {
                Button { askDelete = true } label: {
                    Text("DELETE POST").font(blockFont(18)).foregroundStyle(Color(hex: 0xFF6B5E)).frame(maxWidth: .infinity).frame(height: 44)
                }
            }
        }
        .onAppear {
            guard p.isEmpty else { return }
            p = item ?? ["id": Leader.newId("n"), "at": When.iso(.now)]
            kind = p["kind"] as? String ?? "News"
            eventId = p["eventId"] as? String ?? ""
            photos = p["photos"] as? [String] ?? []
        }
        .onChange(of: newPhoto) { _, u in
            if !u.isEmpty { photos.append(u); newPhoto = "" }
        }
        .confirmationDialog("Delete this post?", isPresented: $askDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) { finish("The post is deleted.") { await Leader.shared.remove("posts", id: p["id"] as? String ?? "") } }
            Button("Cancel", role: .cancel) {}
        }
    }

    private func save() {
        var next = p
        next["kind"] = kind
        next["eventId"] = eventId
        next["photos"] = photos
        let link = (next["linkUrl"] as? String ?? "").trimmingCharacters(in: .whitespaces)
        if !link.isEmpty, !link.hasPrefix("https://") { problem = "The link address has to start with https://"; return }
        next["linkUrl"] = link
        finish(item == nil ? "The post is up." : "The post is saved.") { await Leader.shared.put("posts", next) }
    }

    private func finish(_ ok: String, _ work: @escaping () async -> String?) {
        busy = true; problem = nil
        Task {
            problem = await work()
            busy = false
            if problem == nil {
                Leader.shared.flash = ok
                if !Leader.demo { await store.load() }
                dismiss()
            }
        }
    }
}

// MARK: - Sign-up lists

private struct SignupsView: View {
    @State private var lists: [(title: String, rows: [J])] = []
    @State private var phones: Int?
    @State private var loading = true
    @State private var problem: String?

    var body: some View {
        LPage(title: "Sign-up lists") {
            if let phones { LNote("\(phones) \(phones == 1 ? "phone has" : "phones have") notifications on.") }
            if loading { ProgressView().tint(.white).frame(maxWidth: .infinity).padding(.top, 40) }
            LProblem(text: problem)
            if !loading, problem == nil, lists.isEmpty { LNote("Nobody has signed up for anything yet.") }
            ForEach(Array(lists.enumerated()), id: \.offset) { _, l in
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(l.title.uppercased()).font(blockFont(19)).foregroundStyle(.white)
                        Spacer()
                        Text("\(l.rows.count)").font(blockFont(19)).foregroundStyle(Brand.aqua)
                    }
                    ForEach(Array(l.rows.enumerated()), id: \.offset) { _, r in
                        HStack {
                            Text(r["name"] as? String ?? "").foregroundStyle(.white)
                            Spacer()
                            Text(PeopleView.about(r)).font(.footnote).foregroundStyle(.white.opacity(0.55))
                        }
                        .font(.subheadline)
                    }
                }
                .padding(14).frame(maxWidth: .infinity, alignment: .leading).background(Brand.panel).clipShape(RoundedRectangle(cornerRadius: 6))
            }
        }
        .task {
            do {
                let r = try await Leader.shared.call("GET", "admin/signups")
                phones = r["phones"] as? Int
                let events = Leader.shared.list("events")
                let all = r["signups"] as? [String: [J]] ?? [:]
                lists = all.filter { !$0.value.isEmpty }.sorted { $0.key > $1.key }.map { key, rows in
                    let parts = key.split(separator: "@", maxSplits: 1).map(String.init)
                    var title = events.first { $0["id"] as? String == parts[0] }?["title"] as? String ?? parts[0]
                    if parts.count > 1 { title += " · " + ItemList.nice(parts[1]) }
                    return (title: title, rows: rows)
                }
            } catch let e as LeaderError { problem = e.message } catch { problem = "Something went wrong. Try again." }
            loading = false
        }
    }
}

// MARK: - Questions

private struct InboxView: View {
    @State private var items: [J] = []
    @State private var loading = true
    @State private var problem: String?

    var body: some View {
        LPage(title: "Questions") {
            if loading { ProgressView().tint(.white).frame(maxWidth: .infinity).padding(.top, 40) }
            LProblem(text: problem)
            if !loading, problem == nil, items.isEmpty { LNote("No questions right now.") }
            ForEach(Array(items.enumerated()), id: \.offset) { _, q in
                VStack(alignment: .leading, spacing: 8) {
                    Text((q["name"] as? String ?? "").uppercased()).font(blockFont(16)).foregroundStyle(Brand.aqua)
                    Text(q["text"] as? String ?? "").font(.subheadline).foregroundStyle(.white).fixedSize(horizontal: false, vertical: true)
                    Button {
                        let id = q["id"] as? String ?? ""
                        Task {
                            do {
                                _ = try await Leader.shared.call("POST", "admin/inbox/remove", ["id": id])
                                items.removeAll { $0["id"] as? String == id }
                            } catch let e as LeaderError { problem = e.message } catch {}
                        }
                    } label: {
                        Text("DONE, REMOVE IT").font(blockFont(15)).foregroundStyle(.white.opacity(0.7)).frame(height: 36)
                    }
                }
                .padding(14).frame(maxWidth: .infinity, alignment: .leading).background(Brand.panel).clipShape(RoundedRectangle(cornerRadius: 6))
            }
        }
        .task {
            do { items = try await Leader.shared.call("GET", "admin/inbox")["inbox"] as? [J] ?? [] }
            catch let e as LeaderError { problem = e.message } catch { problem = "Something went wrong. Try again." }
            loading = false
        }
    }
}

// MARK: - People and leaders

private struct PeopleView: View {
    @State private var people: [J] = []
    @State private var loading = true
    @State private var problem: String?
    @State private var change: (id: String, name: String, on: Bool)?

    var body: some View {
        let owner = Leader.shared.owner
        LPage(title: "Everyone in the app") {
            if owner {
                LNote("Turn on Leader for someone and the leader panel shows up in their app. Only you can do this, and you can turn it off again any time.")
            }
            if loading { ProgressView().tint(.white).frame(maxWidth: .infinity).padding(.top, 40) }
            LProblem(text: problem)
            if !loading, problem == nil, people.isEmpty { LNote("Nobody has made an account yet.") }
            ForEach(Array(people.enumerated()), id: \.offset) { _, p in
                let isLeader = p["leader"] as? Bool == true
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(p["name"] as? String ?? "").font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                            if isLeader { Stamp(text: "Leader", color: Brand.orange, size: 12) }
                        }
                        Text(Self.about(p)).font(.footnote).foregroundStyle(.white.opacity(0.55))
                    }
                    Spacer(minLength: 0)
                    if owner {
                        Button {
                            change = (p["id"] as? String ?? "", p["name"] as? String ?? "", !isLeader)
                        } label: {
                            Text(isLeader ? "REMOVE" : "MAKE LEADER").font(blockFont(14))
                                .foregroundStyle(isLeader ? Color(hex: 0xFF6B5E) : Brand.aqua).frame(height: 40)
                        }
                    }
                }
                .padding(.horizontal, 14).padding(.vertical, 8).background(Brand.panel).clipShape(RoundedRectangle(cornerRadius: 6))
            }
        }
        .task { await load() }
        .confirmationDialog(change.map { $0.on ? "Make \($0.name) a leader?" : "Stop \($0.name) being a leader?" } ?? "",
                            isPresented: Binding(get: { change != nil }, set: { if !$0 { change = nil } }), titleVisibility: .visible) {
            if let c = change {
                Button(c.on ? "Make leader" : "Remove", role: c.on ? nil : .destructive) {
                    Task {
                        do { _ = try await Leader.shared.call("POST", "admin/leaders", ["id": c.id, "on": c.on]); await load() }
                        catch let e as LeaderError { problem = e.message } catch {}
                    }
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(change?.on == true ? "They will be able to post, edit events and send notifications to everyone." : "The leader panel disappears from their app.")
        }
    }

    private func load() async {
        do { people = try await Leader.shared.call("GET", "admin/people")["people"] as? [J] ?? [] }
        catch let e as LeaderError { problem = e.message } catch { problem = "Something went wrong. Try again." }
        loading = false
    }

    /// "9th grade · 15 · Boy"
    static func about(_ r: J) -> String {
        var parts: [String] = []
        if let g = r["grade"] as? String, !g.isEmpty { parts.append("\(g)th grade") }
        if let a = r["age"] as? Int { parts.append("\(a)") }
        if let g = r["gender"] as? String, !g.isEmpty { parts.append(g.capitalized) }
        return parts.joined(separator: " · ")
    }
}

// MARK: - Personal invitations

private struct InviteList: View {
    @State private var answers: [String: [J]] = [:]
    @State private var problem: String?

    var body: some View {
        let items = Leader.shared.list("invites")
        LPage(title: "Invitations") {
            NavigationLink { InviteEditor(item: nil) } label: {
                HStack(spacing: 8) {
                    Image(systemName: "plus").font(.system(size: 15, weight: .black))
                    Text("NEW INVITATION").font(blockFont(22))
                }
                .foregroundStyle(Brand.ink).frame(maxWidth: .infinity).frame(height: 54).background(Brand.aqua)
            }
            .buttonStyle(PressStyle())
            if let f = Leader.shared.flash {
                Text(f).font(.subheadline.weight(.semibold)).foregroundStyle(Brand.ink)
                    .padding(12).frame(maxWidth: .infinity, alignment: .leading).background(Brand.aqua)
            }
            LNote("An invitation shows at the top of Home with each teen's own first name, and waits for a yes or a no. A new one sends a notification to every phone.")
            LProblem(text: problem)
            if items.isEmpty { LNote("No invitations yet.") }
            ForEach(Array(items.enumerated()), id: \.offset) { _, v in
                let id = v["id"] as? String ?? ""
                let rows = answers[id] ?? []
                let yes = rows.filter { $0["answer"] as? String == "yes" }
                let no = rows.filter { $0["answer"] as? String == "no" }
                VStack(alignment: .leading, spacing: 8) {
                    NavigationLink { InviteEditor(item: v) } label: {
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text((v["title"] as? String ?? "").uppercased()).font(blockFont(19)).foregroundStyle(.white)
                                    .lineLimit(2).multilineTextAlignment(.leading)
                                Text(sub(v)).font(.footnote).foregroundStyle(.white.opacity(0.55)).multilineTextAlignment(.leading)
                            }
                            Spacer(minLength: 0)
                            Image(systemName: "pencil").font(.system(size: 14, weight: .bold)).foregroundStyle(.white.opacity(0.4))
                        }
                    }
                    .buttonStyle(PressStyle())
                    if !rows.isEmpty {
                        Rectangle().fill(.white.opacity(0.1)).frame(height: 1)
                        Text("YES · \(yes.count)").font(blockFont(14)).foregroundStyle(Brand.aqua)
                        if !yes.isEmpty { Text(names(yes)).font(.footnote).foregroundStyle(.white.opacity(0.8)).fixedSize(horizontal: false, vertical: true) }
                        Text("NO · \(no.count)").font(blockFont(14)).foregroundStyle(.white.opacity(0.5))
                        if !no.isEmpty { Text(names(no)).font(.footnote).foregroundStyle(.white.opacity(0.6)).fixedSize(horizontal: false, vertical: true) }
                    }
                }
                .padding(12).frame(maxWidth: .infinity, alignment: .leading).background(Brand.panel).clipShape(RoundedRectangle(cornerRadius: 6))
            }
        }
        .task {
            do { answers = try await Leader.shared.call("GET", "admin/invite-responses")["responses"] as? [String: [J]] ?? [:] }
            catch let e as LeaderError { problem = e.message } catch {}
        }
    }

    private func names(_ rows: [J]) -> String { rows.compactMap { $0["name"] as? String }.joined(separator: ", ") }

    private func sub(_ v: J) -> String {
        var parts = [v["on"] as? Bool == false ? "Off" : "On"]
        switch v["audience"] as? String { case "boys": parts.append("Boys"); case "girls": parts.append("Girls"); default: parts.append("Everyone") }
        if let u = v["until"] as? String, !u.isEmpty { parts.append("Until " + ItemList.nice(u)) }
        return parts.joined(separator: " · ")
    }
}

private struct InviteEditor: View {
    let item: J?
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var v: J = [:]
    @State private var on = true
    @State private var remind = true
    @State private var audience = "all"
    @State private var eventId = ""
    @State private var hasUntil = false
    @State private var until = Date.now
    @State private var busy = false
    @State private var ask = false
    @State private var askDelete = false
    @State private var problem: String?

    var body: some View {
        let isNew = item == nil
        LPage(title: isNew ? "New invitation" : "Edit invitation") {
            LField(label: "What it's for", text: $v.str("title"), limit: 80, hint: "Shabbaton")
            LField(label: "Your words", text: $v.str("message"), limit: 600, tall: true, hint: "{name}, I'd love to see you there.")
            LNote("Write {name} where the teen's first name should go.")
            LField(label: "Details (optional)", text: $v.str("details"), limit: 2000, tall: true)
            TargetPicker(eventId: $eventId, label: "The event it's for (optional)")
            LChips(label: "Who gets it", options: [("Everyone", "all"), ("Boys", "boys"), ("Girls", "girls")], value: $audience)
            PhotoField(label: "Picture (optional)", url: $v.str("image"))
            LToggle(label: "Has a last day", sub: "It stops showing after that day", on: $hasUntil)
            if hasUntil {
                DatePicker(selection: $until, in: When.startOfToday()..., displayedComponents: .date) {
                    Text("Last day").font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                }
                .environment(\.timeZone, When.ny)
                .padding(.horizontal, 14).padding(.vertical, 8).background(Brand.panel)
            }
            LToggle(label: "Remind until they answer", sub: "Twice a day, in the app teens use today", on: $remind)
            if !isNew { LToggle(label: "Invitation is on", sub: "Off hides it from everyone", on: $on) }
            LProblem(text: problem)
            LSend(title: isNew ? "Send invitation" : "Save", busy: busy, off: (v["title"] as? String ?? "").trimmingCharacters(in: .whitespaces).count < 2) {
                if isNew { ask = true } else { save() }
            }
            if !isNew {
                Button { askDelete = true } label: {
                    Text("DELETE INVITATION").font(blockFont(18)).foregroundStyle(Color(hex: 0xFF6B5E)).frame(maxWidth: .infinity).frame(height: 44)
                }
            }
        }
        .onAppear {
            guard v.isEmpty else { return }
            v = item ?? ["id": Leader.newId("v"), "at": ISO8601DateFormatter().string(from: .now)]
            on = v["on"] as? Bool ?? true
            remind = v["remind"] as? Bool ?? true
            audience = ["boys", "girls"].contains(v["audience"] as? String ?? "") ? v["audience"] as! String : "all"
            eventId = v["eventId"] as? String ?? ""
            if let u = When.day(v["until"] as? String) { hasUntil = true; until = u }
        }
        .confirmationDialog("Send this invitation?", isPresented: $ask, titleVisibility: .visible) {
            Button("Send and notify every phone") { save() }
            Button("Cancel", role: .cancel) {}
        } message: { Text("Every phone gets a notification that the rabbi sent a personal invitation.") }
        .confirmationDialog("Delete this invitation?", isPresented: $askDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) { finish("The invitation is deleted.") { await Leader.shared.remove("invites", id: v["id"] as? String ?? "") } }
            Button("Cancel", role: .cancel) {}
        }
    }

    private func save() {
        var next = v
        next["on"] = on
        next["remind"] = remind
        next["audience"] = audience
        next["eventId"] = eventId
        next["until"] = hasUntil ? When.iso(until) : ""
        finish(item == nil ? "The invitation is sent." : "The invitation is saved.") { await Leader.shared.put("invites", next) }
    }

    private func finish(_ ok: String, _ work: @escaping () async -> String?) {
        busy = true; problem = nil
        Task {
            problem = await work()
            busy = false
            if problem == nil {
                Leader.shared.flash = ok
                if !Leader.demo { await store.load() }
                dismiss()
            }
        }
    }
}
