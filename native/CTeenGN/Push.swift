import SwiftUI
import UIKit

// Notifications from the rabbi (a new post, a live banner, challenge photos), the same way the Expo app gets
// them: the phone's Apple push address is swapped for an Expo push token, and that token is handed to the
// chapter server's existing /push/register. The server then sends through Expo as it already does.

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        let hex = deviceToken.map { String(format: "%02x", $0) }.joined()
        NotificationCenter.default.post(name: .gotPushAddress, object: hex)
    }
    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        NotificationCenter.default.post(name: .gotPushAddress, object: nil)
    }
}

extension Notification.Name {
    static let gotPushAddress = Notification.Name("cteengn.gotPushAddress")
}

extension Store {
    /// The Expo project the chapter's notifications go through (same one as the Expo app, from app.json).
    static let expoProject = "8774da51-84c9-4f4e-aea6-c0a80b5ccaf0"
    /// Expo only holds Apple push credentials for the Expo app's ID. Under any other ID (today: ".native")
    /// Expo hands out a token but refuses to deliver to it, so the phone is not put on the chapter's list.
    static let expoAppId = "com.solyapps.cteengn"

    /// Asks Apple for this phone's push address, once notifications are allowed.
    func startPush() {
        guard notifyAllowed == true else { return }
        UIApplication.shared.registerForRemoteNotifications()
    }

    /// Swaps Apple's address for an Expo push token (what the server stores), then registers it.
    func registerPush(apns: String) async {
        let d = UserDefaults.standard
        let stamp = "\(apns)|\(me.device)"
        var dryRun = false
        #if DEBUG
        dryRun = ProcessInfo.processInfo.arguments.contains("-pushDryRun")
        #endif
        if d.string(forKey: "push.done") == stamp, !dryRun { return }
        if Bundle.main.bundleIdentifier != Self.expoAppId, !dryRun { return }
        #if targetEnvironment(simulator)
        // Like the Expo app, a simulator is never put on the chapter's list.
        if !dryRun { return }
        #endif
        var development = false
        #if DEBUG
        development = true
        #endif
        var installation = d.string(forKey: "push.installation") ?? ""
        if installation.isEmpty { installation = UUID().uuidString.lowercased(); d.set(installation, forKey: "push.installation") }
        let body: [String: Any] = [
            "type": "apns", "deviceId": installation, "development": development,
            "appId": Bundle.main.bundleIdentifier ?? "", "deviceToken": apns, "projectId": Self.expoProject,
        ]
        var req = URLRequest(url: URL(string: "https://exp.host/--/api/v2/push/getExpoPushToken")!)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try? JSONSerialization.data(withJSONObject: body)
        guard let (data, _) = try? await URLSession.shared.data(for: req) else { return }
        let token = ((try? JSONSerialization.jsonObject(with: data)) as? [String: Any])
            .flatMap { $0["data"] as? [String: Any] }.flatMap { $0["expoPushToken"] as? String }
        #if DEBUG
        if dryRun {
            let note = token.map { "ok \($0.prefix(18))…" } ?? "failed: \(String(data: data, encoding: .utf8) ?? "")"
            try? note.write(to: FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appending(path: "push.txt"),
                            atomically: true, encoding: .utf8)
            return
        }
        #endif
        guard let token else { return }
        var reg: [String: Any] = ["token": token, "device": me.device]
        if let id = me.accountId { reg["account"] = id }
        if (try? await post("push/register", reg)) != nil { d.set(stamp, forKey: "push.done") }
    }
}
