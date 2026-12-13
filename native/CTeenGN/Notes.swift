import SwiftUI

// The bell in Home's top bar: what's new for you inside the app. Built from what the app already knows
// (the rabbi's live banner, new Feed posts, events you signed up for, a challenge you joined).

struct Note: Identifiable {
    enum Go { case feed, event(Occurrence), challenge(Challenge), nothing }
    let id: String
    let icon: String
    let color: Color
    let label: String
    let title: String
    var detail: String = ""
    var go: Go = .nothing
}

extension Store {
    var notes: [Note] {
        var out: [Note] = []
        let now = Date.now
        if let a = liveAlert {
            let t = a.title ?? "", x = a.text ?? ""
            out.append(Note(id: "alert:\(a.id ?? t + x)", icon: "megaphone.fill", color: Brand.orange,
                            label: "From the rabbi", title: t.isEmpty ? x : t, detail: t.isEmpty ? "" : x))
        }
        for o in mySignups {
            let away = When.daysBetween(now, o.start)
            guard (0...1).contains(away) else { continue }
            var parts = [away == 0 ? "Today" : "Tomorrow"]
            if let c = o.clock { let p = When.clockParts(c); parts.append("\(p.time) \(p.ampm)") }
            if let p = o.event.place, !p.isEmpty { parts.append(p) }
            out.append(Note(id: "event:\(o.rsvpKey)", icon: "ticket.fill", color: Brand.aqua,
                            label: "You're in", title: o.event.title, detail: parts.joined(separator: " · "), go: .event(o)))
        }
        // Not on Shabbat: the challenge doesn't count that day.
        if When.cal.component(.weekday, from: now) != 7 {
            for c in content.challenges where c.active == true && isJoined(c.id) {
                out.append(Note(id: "challenge:\(c.id):\(When.iso(now))", icon: "camera.fill", color: Brand.aqua,
                                label: "Challenge", title: c.title, detail: "Check in for today if you haven't yet.",
                                go: .challenge(c)))
            }
        }
        if let seen = me.seenPosts {
            for p in content.posts where !seen.contains(p.id) {
                out.append(Note(id: "post:\(p.id)", icon: "newspaper.fill", color: Brand.orange,
                                label: "New in the Feed", title: p.title, detail: p.body ?? "", go: .feed))
            }
        }
        return out
    }

    /// How many of those haven't been looked at yet (the number on the bell).
    var unseenNotes: Int {
        let seen = me.seenNotes ?? []
        return notes.filter { !seen.contains($0.id) }.count
    }

    func markNotesSeen() {
        let ids = Set(notes.map(\.id))
        if me.seenNotes != ids { me.seenNotes = ids }
    }
}

/// The notifications page (a full page with Back, like the challenge).
struct NotesPage: View {
    let open: (Note.Go) -> Void
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    /// The ones that were new when the page opened, so they stay marked while you read.
    @State private var fresh: Set<String> = []

    var body: some View {
        let notes = store.notes
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("NOTIFICATIONS").font(blockFont(40)).foregroundStyle(.white)
                if !store.remindersOn { NotifyCard() }
                if notes.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("YOU'RE ALL CAUGHT UP").font(blockFont(22)).foregroundStyle(.white)
                        Text("New posts from the rabbi and reminders for events you signed up for show up here.")
                            .font(.subheadline).foregroundStyle(.white.opacity(0.6))
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Brand.panel)
                } else {
                    VStack(spacing: 10) {
                        ForEach(notes) { n in
                            Button { open(n.go) } label: { row(n) }
                                .buttonStyle(PressStyle())
                        }
                    }
                }
            }
            .padding(20)
            .padding(.top, 4)
        }
        .scrollIndicators(.hidden)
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
        .background(Brand.night.ignoresSafeArea())
        .onAppear {
            let seen = store.me.seenNotes ?? []
            fresh = Set(notes.map(\.id)).subtracting(seen)
            store.markNotesSeen()
        }
    }

    private func row(_ n: Note) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: n.icon).font(.system(size: 16, weight: .bold)).foregroundStyle(Brand.ink)
                .frame(width: 40, height: 40).background(n.color)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text(n.label.uppercased()).font(blockFont(13)).foregroundStyle(n.color)
                    if fresh.contains(n.id) {
                        Text("NEW").font(blockFont(12)).foregroundStyle(Brand.ink)
                            .padding(.horizontal, 5).background(Brand.orange)
                    }
                }
                Text(store.personal(n.title).uppercased()).font(blockFont(20)).foregroundStyle(.white)
                    .lineLimit(2).multilineTextAlignment(.leading)
                if !n.detail.isEmpty {
                    Text(store.personal(n.detail)).font(.footnote).foregroundStyle(.white.opacity(0.65))
                        .lineLimit(2).multilineTextAlignment(.leading)
                }
            }
            Spacer(minLength: 0)
            if case .nothing = n.go {} else {
                Image(systemName: "chevron.right").font(.subheadline.weight(.bold)).foregroundStyle(.white.opacity(0.35))
                    .padding(.top, 10)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Brand.panel)
        .accessibilityElement(children: .combine)
    }
}
