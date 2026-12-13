import SwiftUI

// What the leaders send to one phone at a time: the pop-up card, and personal invitations
// ("Solomon, come to the Shabbaton") answered with yes or no. Same behaviour as the Expo app.

extension Store {
    /// The pop-up to show now, if a leader has one on and this phone hasn't closed it yet.
    var popupToShow: Popup? {
        #if DEBUG
        // `-demoPopup` at launch shows a made-up one (for checking the look). Nothing is saved or sent.
        if ProcessInfo.processInfo.arguments.contains("-demoPopup"), !popupDemoDone {
            return Popup(on: true, id: "demo", title: "Sample pop-up", body: "This is what a leader's pop-up looks like.",
                         button: "", image: content.events.first { !($0.cover ?? "").isEmpty }?.cover, more: "Only shown with the demo switch.",
                         target: upcoming.first.map { Target(type: "event", id: $0.event.id) })
        }
        #endif
        guard let p = content.popup, p.live, (p.id ?? "") != (me.seenPopup ?? "") else { return nil }
        return p
    }

    func closePopup(_ p: Popup) {
        #if DEBUG
        if p.id == "demo" { popupDemoDone = true; return }
        #endif
        me.seenPopup = p.id ?? ""
    }

    /// Invitations for me: on, not past their last day, for my group, and not answered "no". Answered ones last.
    var myInvites: [Invite] {
        var all = content.invites
        #if DEBUG
        // `-demoInvite` at launch adds a made-up one. Answering it stays on this phone.
        if ProcessInfo.processInfo.arguments.contains("-demoInvite") {
            all.append(Invite(id: Invite.demoId, on: true, title: "Sample invitation", message: "{name}, this is what a personal invitation looks like.",
                              details: "Only shown with the demo switch.", eventId: upcoming.first?.event.id, image: nil, audience: "all", until: ""))
        }
        #endif
        let today = When.iso(.now)
        let answers = me.inviteAnswers ?? [:]
        return all
            .filter { $0.on != false && (($0.until ?? "").isEmpty || ($0.until ?? "") >= today) }
            .filter { v in
                switch v.audience {
                case "boys": return me.gender != "girl"
                case "girls": return me.gender == "girl"
                default: return true
                }
            }
            .filter { answers[$0.id] != "no" }
            .sorted { (answers[$0.id] == nil ? 0 : 1) < (answers[$1.id] == nil ? 0 : 1) }
    }

    /// Tells the rabbi yes or no. Nil when it worked.
    func answerInvite(_ v: Invite, _ answer: String) async -> String? {
        if v.id != Invite.demoId {
            guard me.hasProfile else { return "Add your first name and grade first (Account, top right)." }
            do {
                try await ensureAccount()
                _ = try await post("invites/\(v.id)/respond", ["id": me.accountId ?? "", "token": me.token ?? "", "answer": answer])
            } catch let e as ServerError {
                return e.message
            } catch {
                return Self.offline
            }
        }
        var a = me.inviteAnswers ?? [:]
        a[v.id] = answer
        me.inviteAnswers = a
        return nil
    }

    /// The invitations shown at the top of Home: the open ones not swiped away.
    var homeInvites: [Invite] {
        let hidden = me.invitesHidden ?? []
        return myInvites.filter { !hidden.contains($0.id) }
    }

    func hideInvite(_ id: String) {
        var h = me.invitesHidden ?? []
        h.insert(id)
        me.invitesHidden = h
    }

    /// Invitations still waiting for an answer that the rabbi wants reminders for.
    var invitesToRemind: [Invite] {
        let answers = me.inviteAnswers ?? [:]
        return myInvites.filter { $0.remind != false && answers[$0.id] == nil }
    }

    /// "{name}, come along" -> "Solomon, come along"
    /// Puts the teen's first name in for {name}. With no name yet it is left out cleanly, the same way the server
    /// does it for notifications ("Hey {name}, come" -> "Hey, come"; "{name}, are you coming?" -> "Are you coming?").
    func personal(_ text: String) -> String {
        guard text.range(of: "{name}", options: .caseInsensitive) != nil else { return text }
        let first = me.name.trimmingCharacters(in: .whitespaces).split(separator: " ").first.map(String.init) ?? ""
        if !first.isEmpty { return text.replacingOccurrences(of: "{name}", with: first, options: .caseInsensitive) }
        var t = text.replacingOccurrences(of: #"\s*\{name\}\s*"#, with: " ", options: [.regularExpression, .caseInsensitive])
        t = t.replacingOccurrences(of: #"\s+([,!?.])"#, with: "$1", options: .regularExpression)
        t = t.replacingOccurrences(of: #"^[\s,!?.]+"#, with: "", options: .regularExpression)
        t = t.trimmingCharacters(in: .whitespaces)
        return t.prefix(1).uppercased() + t.dropFirst()
    }
}

// MARK: - Pop-up

/// Sits over the tabs. Shows the leaders' pop-up once, a moment after the app opens.
struct PopupLayer: View {
    /// Where the pop-up's button leads.
    let open: (Target) -> Void
    @Environment(Store.self) private var store
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var shown: Popup?
    @State private var up = false

    var body: some View {
        ZStack {
            if let p = shown {
                Color.black.opacity(0.78).ignoresSafeArea()
                    .onTapGesture { close(p, go: false) }
                    .accessibilityLabel("Close").accessibilityAddTraits(.isButton)
                GeometryReader { geo in
                ScrollView {
                    VStack(spacing: 16) {
                        if let s = p.image, let u = URL(string: s) {
                            AsyncImage(url: u) { img in
                                img.resizable().scaledToFit()
                            } placeholder: {
                                Brand.panel.frame(height: 260)
                            }
                            .frame(maxHeight: 420)
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                            .rotationEffect(.degrees(up || still ? 0 : -6))
                            .offset(y: up || still ? 0 : 300)
                            .accessibilityLabel(p.title ?? "Poster")
                        }
                        VStack(spacing: 10) {
                            Stamp(text: "From Rabbi Zevy", color: Brand.orange, size: 14)
                            if let t = p.title, !t.isEmpty {
                                Text(store.personal(t).uppercased()).font(blockFont(30)).foregroundStyle(.white).multilineTextAlignment(.center)
                            }
                            if let b = p.body, !b.isEmpty {
                                Text(store.personal(b)).font(.body).foregroundStyle(.white.opacity(0.85)).multilineTextAlignment(.center)
                            }
                            if let m = p.more, !m.isEmpty {
                                Text(m).font(.footnote).foregroundStyle(.white.opacity(0.55)).multilineTextAlignment(.center)
                            }
                            SheetButton(title: (p.button ?? "").isEmpty ? (p.target?.id == nil ? "Got it" : "Take a look") : p.button!) {
                                close(p, go: true)
                            }
                            .padding(.top, 6)
                            if p.target?.id != nil {
                                Button { close(p, go: false) } label: {
                                    Text("Not now").font(.subheadline.weight(.semibold)).foregroundStyle(.white.opacity(0.6)).frame(minHeight: 44)
                                }
                            }
                        }
                        .padding(20)
                        .frame(maxWidth: 380)
                        .background(Brand.panel)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                    }
                    .padding(24).padding(.top, 50)
                    .frame(maxWidth: .infinity, minHeight: geo.size.height)
                }
                .scrollIndicators(.hidden)
                .scrollBounceBehavior(.basedOnSize)
                .overlay(alignment: .topTrailing) { CloseButton { close(p, go: false) } }
                }
                .transition(.opacity)
            }
        }
        .task(id: store.popupToShow?.id) {
            guard shown == nil, let p = store.popupToShow else { return }
            // Let Home settle first, and never open on top of a page that is already up.
            try? await Task.sleep(for: .seconds(1.2))
            guard !Task.isCancelled, !store.showAccount, !store.showNotes else { return }
            withAnimation(.easeOut(duration: 0.22)) { shown = p }
            withAnimation(.spring(response: 0.5, dampingFraction: 0.72).delay(0.1)) { up = true }
        }
    }

    private func close(_ p: Popup, go: Bool) {
        store.closePopup(p)
        withAnimation(.easeOut(duration: 0.18)) { shown = nil }
        up = false
        if go, let t = p.target, t.id != nil {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { open(t) }
        }
    }
}

// MARK: - Invitations

/// One band per invitation waiting for you, on Home and at the top of Events. Nothing when there are none.
struct InviteCards: View {
    /// On Home a card can be swiped away; on the Events tab every open invitation stays.
    var home = false
    @Environment(Store.self) private var store
    @State private var openInvite: Invite?
    var body: some View {
        let list = home ? store.homeInvites : store.myInvites
        if !list.isEmpty {
            VStack(spacing: 8) {
                ForEach(list) { v in
                    if home {
                        InviteBand(invite: v) { openInvite = v }
                            .modifier(SwipeAway { store.hideInvite(v.id) })
                            .transition(.asymmetric(insertion: .opacity, removal: .move(edge: .leading).combined(with: .opacity)))
                    } else {
                        InviteBand(invite: v) { openInvite = v }
                    }
                }
            }
            .sheet(item: $openInvite) { InviteSheet(invite: $0) }
        }
    }
}

/// Drag a card sideways past a third of its width and it slides off; let go sooner and it springs back.
struct SwipeAway: ViewModifier {
    let gone: () -> Void
    @State private var dx: CGFloat = 0
    @State private var width: CGFloat = 300
    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .offset(x: dx)
            .opacity(1 - min(abs(dx) / width, 1) * 0.6)
            .simultaneousGesture(
                DragGesture(minimumDistance: 18)
                    .onChanged { g in
                        // Only sideways drags; a mostly vertical one is the page scrolling.
                        if abs(g.translation.width) > abs(g.translation.height) { dx = g.translation.width }
                    }
                    .onEnded { g in
                        let far = abs(dx) > width / 3 || abs(g.predictedEndTranslation.width) > width * 0.8
                        if far, abs(g.translation.width) > abs(g.translation.height) {
                            withAnimation(.easeOut(duration: 0.2)) { dx = dx < 0 ? -width * 1.2 : width * 1.2 }
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { withAnimation(.snappy) { gone() } }
                        } else {
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { dx = 0 }
                        }
                    }
            )
            .accessibilityAction(named: "Hide from Home") { withAnimation(.snappy) { gone() } }
    }
}

private struct InviteBand: View {
    let invite: Invite
    let open: () -> Void
    @Environment(Store.self) private var store
    @State private var busy = false
    @State private var problem: String?

    var body: some View {
        let yes = store.me.inviteAnswers?[invite.id] == "yes"
        let occ = store.upcoming.first { $0.event.id == invite.eventId }
        let line: String = {
            if yes { return occ?.whenWhereLine ?? "Tap for the details" }
            if let m = invite.message, !m.isEmpty { return store.personal(m) }
            return occ?.whenWhereLine ?? ""
        }()
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 12) {
                Button(action: open) {
                    VStack(alignment: .leading, spacing: 5) {
                        Stamp(text: yes ? "You're going" : "You're invited", color: Brand.aqua, size: 13)
                        Text(invite.title.uppercased()).font(blockFont(22)).foregroundStyle(.white)
                            .lineLimit(2).multilineTextAlignment(.leading)
                        if !line.isEmpty {
                            Text(line).font(.footnote).foregroundStyle(.white.opacity(0.7))
                                .lineLimit(2).multilineTextAlignment(.leading)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(PressStyle())
                .accessibilityLabel("Invitation: \(invite.title)")
                if yes {
                    Button(action: open) {
                        Text("MORE INFO").font(blockFont(15)).foregroundStyle(Brand.aqua).frame(minHeight: 44)
                    }
                } else {
                    InviteAnswerButtons(invite: invite, busy: $busy, problem: $problem, small: true)
                }
            }
            if let problem {
                Text(problem).font(.footnote.weight(.semibold)).foregroundStyle(Brand.orange).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14)
        .background(Brand.panel)
        .overlay(alignment: .leading) { Brand.aqua.frame(width: 3) }
        .clipShape(RoundedRectangle(cornerRadius: 6))
    }
}

private struct InviteAnswerButtons: View {
    let invite: Invite
    @Binding var busy: Bool
    @Binding var problem: String?
    let small: Bool
    @Environment(Store.self) private var store
    var body: some View {
        HStack(spacing: 8) {
            button("Yes", "yes", filled: true)
            button("No", "no", filled: false)
        }
    }

    private func button(_ title: String, _ answer: String, filled: Bool) -> some View {
        Button {
            busy = true; problem = nil
            Task {
                problem = await store.answerInvite(invite, answer)
                busy = false
            }
        } label: {
            Text(title.uppercased()).font(blockFont(small ? 17 : 22))
                .foregroundStyle(filled ? Brand.ink : .white)
                .frame(maxWidth: small ? nil : .infinity)
                .padding(.horizontal, small ? 16 : 0)
                .frame(height: small ? 44 : 54)
                .background(filled ? Brand.aqua : Color.clear)
                .overlay { if !filled { Rectangle().strokeBorder(.white.opacity(0.5), lineWidth: 2) } }
        }
        .buttonStyle(PressStyle())
        .disabled(busy)
        .accessibilityLabel(answer == "yes" ? "Yes, I'm in: \(invite.title)" : "No, not this time: \(invite.title)")
    }
}

/// The invitation itself: the rabbi's words, the details, the event it is for, and yes / no.
private struct InviteSheet: View {
    let invite: Invite
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var busy = false
    @State private var problem: String?
    @State private var openEvent: Occurrence?

    var body: some View {
        let answer = store.me.inviteAnswers?[invite.id]
        let occ = store.upcoming.first { $0.event.id == invite.eventId }
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Stamp(text: answer == "yes" ? "You're going" : "You're invited", color: Brand.aqua, size: 15)
                Text(invite.title.uppercased()).font(blockFont(34)).foregroundStyle(.white)
                if let s = invite.image, let u = URL(string: s) {
                    AsyncImage(url: u) { img in img.resizable().scaledToFit() } placeholder: { Brand.panel.frame(height: 200) }
                        .frame(maxWidth: .infinity)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                        .accessibilityHidden(true)
                }
                if let m = invite.message, !m.isEmpty {
                    Text(store.personal(m)).font(.title3).foregroundStyle(.white).fixedSize(horizontal: false, vertical: true)
                    Text("RABBI ZEVY").font(blockFont(14)).foregroundStyle(Brand.orange)
                }
                if let d = invite.details, !d.isEmpty {
                    Text(d).font(.body).foregroundStyle(.white.opacity(0.75)).fixedSize(horizontal: false, vertical: true)
                }
                if let occ {
                    Button { openEvent = occ } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(occ.event.title.uppercased()).font(blockFont(19)).foregroundStyle(.white).multilineTextAlignment(.leading)
                                Text(occ.whenWhereLine).font(blockFont(14)).foregroundStyle(Brand.aqua).multilineTextAlignment(.leading)
                            }
                            Spacer(minLength: 8)
                            Image(systemName: "chevron.right").font(.system(size: 13, weight: .black)).foregroundStyle(.white.opacity(0.4))
                        }
                        .padding(14).background(Brand.panel).clipShape(RoundedRectangle(cornerRadius: 6))
                    }
                    .buttonStyle(PressStyle())
                }
                if let problem {
                    Text(problem).font(.footnote.weight(.semibold)).foregroundStyle(Brand.orange).fixedSize(horizontal: false, vertical: true)
                }
                if answer == "yes" {
                    Text("You said yes. The rabbi can see your answer.").font(.footnote).foregroundStyle(.white.opacity(0.6))
                    Button {
                        busy = true
                        Task { problem = await store.answerInvite(invite, "no"); busy = false; if problem == nil { dismiss() } }
                    } label: {
                        Text("I CAN'T MAKE IT ANYMORE").font(blockFont(16)).foregroundStyle(.white.opacity(0.7))
                            .padding(.horizontal, 16).frame(height: 44)
                            .overlay(Rectangle().strokeBorder(.white.opacity(0.3), lineWidth: 2))
                    }
                    .buttonStyle(PressStyle())
                    .disabled(busy)
                } else {
                    InviteAnswerButtons(invite: invite, busy: $busy, problem: $problem, small: false)
                }
            }
            .padding(20).padding(.top, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollIndicators(.hidden)
        .overlay(alignment: .topTrailing) { CloseButton { dismiss() } }
        .sheet(item: $openEvent) { EventSheet(occ: $0) }
        .onChange(of: answer) { _, a in if a == "no" { dismiss() } }
        .presentationDragIndicator(.visible)
        .presentationBackground(Brand.night)
    }
}
