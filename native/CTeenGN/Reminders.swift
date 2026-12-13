import SwiftUI
import UserNotifications

// Phone notifications the app sets up by itself, on the phone: a reminder before events you signed up for,
// and a morning reminder for a challenge you joined. No server needed.
// (Instant notifications from the rabbi, like a new post, need the server to send them; not built here yet.)

/// Lets a reminder show as a banner even while the app is open.
final class NotifyDelegate: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotifyDelegate()
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async
        -> UNNotificationPresentationOptions { [.banner, .list, .sound] }
}

extension Store {
    /// Reminders are really going out: iPhone allows them and they haven't been turned off in the app.
    var remindersOn: Bool { notifyAllowed == true && me.remindersOff != true }

    /// Reads what iPhone Settings says. nil = never asked.
    func checkNotify() async {
        let s = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        notifyAllowed = s == .notDetermined ? nil : (s == .authorized || s == .provisional || s == .ephemeral)
    }

    /// Shows Apple's "Allow notifications?" question (once), then sets the reminders up.
    @discardableResult func askNotify() async -> Bool {
        let ok = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        notifyAllowed = ok
        if ok { me.remindersOff = nil }
        await scheduleReminders()
        return ok
    }

    /// Throws away the old reminders and sets up fresh ones from what you signed up for.
    func scheduleReminders() async {
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()
        guard remindersOn else { return }
        let now = Date.now
        var requests: [UNNotificationRequest] = []

        func at(_ date: Date, _ id: String, _ title: String, _ body: String) {
            guard date > now else { return }
            let c = UNMutableNotificationContent()
            c.title = title; c.body = body; c.sound = .default
            let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
            requests.append(UNNotificationRequest(identifier: id, content: c,
                                                  trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)))
        }

        for o in mySignups.prefix(20) {
            let place = (o.event.place ?? "").isEmpty ? "" : " at \(o.event.place!)"
            if let start = o.startsAt, let c = o.clock {
                let p = When.clockParts(c)
                at(start.addingTimeInterval(-3600), "event.\(o.rsvpKey).soon", o.event.title, "Starts at \(p.time) \(p.ampm)\(place).")
                if let eve = When.cal.date(bySettingHour: 20, minute: 0, second: 0,
                                           of: When.cal.date(byAdding: .day, value: -1, to: o.start)!) {
                    at(eve, "event.\(o.rsvpKey).eve", o.event.title, "Tomorrow at \(p.time) \(p.ampm)\(place). You're in.")
                }
            } else if let morning = When.cal.date(bySettingHour: 9, minute: 0, second: 0, of: o.start) {
                at(morning, "event.\(o.rsvpKey).day", o.event.title, "Today\(place). You're in.")
            }
        }

        // A challenge you joined: every morning except Shabbat.
        for c in content.challenges where c.active == true && isJoined(c.id) {
            for weekday in 1...6 {
                let n = UNMutableNotificationContent()
                n.title = c.title; n.body = "Time for today's photo."; n.sound = .default
                var when = DateComponents(); when.weekday = weekday; when.hour = 8; when.minute = 0
                requests.append(UNNotificationRequest(identifier: "challenge.\(c.id).\(weekday)", content: n,
                                                      trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: true)))
            }
        }
        // An invitation you haven't answered: 10 AM and 6 PM for the next week, until you say yes or no
        // (answering redoes the reminders, which drops these) or it passes its last day.
        let first = me.name.trimmingCharacters(in: .whitespaces).split(separator: " ").first.map(String.init) ?? ""
        var nudges = 0
        for v in invitesToRemind.prefix(3) {
            for d in 0..<7 {
                guard let day = When.cal.date(byAdding: .day, value: d, to: When.startOfToday(now)) else { continue }
                if let u = v.until, !u.isEmpty, When.iso(day) > u { continue }
                for hour in [10, 18] {
                    guard nudges < 28, let t = When.cal.date(bySettingHour: hour, minute: 0, second: 0, of: day), t > now else { continue }
                    at(t, "invite.\(v.id).\(d).\(hour)", first.isEmpty ? "Are you coming?" : "\(first), are you coming?",
                       "Rabbi Zevy invited you to \(v.title). Open CTeen GN to answer.")
                    nudges += 1
                }
            }
        }
        for r in requests.prefix(60) { try? await center.add(r) }
        #if DEBUG
        // For checking: what is waiting, written to a file; `-demoNotify` at launch also sends one in a few seconds.
        let waiting = await center.pendingNotificationRequests().map { "\($0.identifier) | \($0.content.title) | \($0.content.body) | \(String(describing: ($0.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate()))" }
        try? waiting.joined(separator: "\n").write(to: FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appending(path: "reminders.txt"), atomically: true, encoding: .utf8)
        if ProcessInfo.processInfo.arguments.contains("-demoNotify"), let o = mySignups.first {
            let c = UNMutableNotificationContent()
            c.title = o.event.title; c.body = "Starts at 10:00 AM at JCC."; c.sound = .default
            try? await center.add(UNNotificationRequest(identifier: "demo", content: c,
                                                        trigger: UNTimeIntervalNotificationTrigger(timeInterval: 4, repeats: false)))
        }
        #endif
    }

    /// Changes whenever the reminders need redoing (a sign-up, a challenge joined, an invitation answered, the switch).
    var remindersKey: String {
        (mySignups.map(\.rsvpKey) + (me.joined ?? []).sorted() + invitesToRemind.map { "inv." + $0.id + ($0.until ?? "") } + [remindersOn ? "on" : "off", me.name]).joined(separator: "|")
    }
}

/// The notifications switch, in words: turn on, turn off, or go to iPhone Settings if it was refused there.
struct NotifyCard: View {
    @Environment(Store.self) private var store
    @Environment(\.openURL) private var openURL
    var body: some View {
        let allowed = store.notifyAllowed
        let on = store.remindersOn
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: on ? "bell.fill" : "bell.slash.fill").font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Brand.ink).frame(width: 34, height: 34).background(on ? Brand.aqua : Color.white.opacity(0.6))
                Text(on ? "REMINDERS ARE ON" : "REMINDERS ARE OFF").font(blockFont(20)).foregroundStyle(.white)
            }
            Text(allowed == false
                 ? "Notifications are turned off for CTeen GN in iPhone Settings."
                 : "A reminder the night before and an hour before events you signed up for, a morning reminder for a challenge you joined, and a nudge twice a day for an invitation you haven't answered.")
                .font(.footnote).foregroundStyle(.white.opacity(0.65))
                .fixedSize(horizontal: false, vertical: true)
            Button {
                if allowed == false {
                    if let u = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(u) }
                } else if on {
                    store.me.remindersOff = true
                } else {
                    Task { await store.askNotify() }
                }
            } label: {
                Text(allowed == false ? "OPEN SETTINGS" : on ? "TURN OFF" : "TURN ON").font(blockFont(18))
                    .foregroundStyle(on ? .white : Brand.ink)
                    .padding(.horizontal, 18).frame(height: 40)
                    .background(on ? Color.clear : Brand.aqua)
                    .overlay { if on { Rectangle().strokeBorder(.white.opacity(0.7), lineWidth: 2) } }
            }
            .buttonStyle(PressStyle())
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Brand.panel, in: RoundedRectangle(cornerRadius: 6))
    }
}

/// The bell that sits in every tab's top bar.
struct BellButton: View {
    @Environment(Store.self) private var store
    var body: some View {
        let n = store.unseenNotes
        Button { store.showNotes = true } label: {
            Image(systemName: "bell.fill")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 36, height: 36)
                .background(Brand.panel, ignoresSafeAreaEdges: [])
                .overlay(alignment: .topTrailing) {
                    if n > 0 {
                        Text("\(min(n, 9))").font(blockFont(12)).foregroundStyle(Brand.ink)
                            .frame(width: 16, height: 16).background(Brand.orange, ignoresSafeAreaEdges: [])
                            .offset(x: 5, y: -5)
                    }
                }
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(n > 0 ? "Notifications, \(n) new" : "Notifications")
    }
}
