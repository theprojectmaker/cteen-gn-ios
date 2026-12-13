import Foundation
import CryptoKit

// Moving in from the first CTeen GN app (the Expo one), which this app replaces on the same phone.
// That app kept who you are in React Native's AsyncStorage, a small folder inside the app's own files.
// On the very first launch of this app we read it once, so nobody has to sign up again or loses a
// sign-up, a challenge or their account. The old files are left where they are.

enum OldApp {
    /// Where AsyncStorage keeps its files on iPhone.
    static var folders: [URL] {
        let fm = FileManager.default
        var out: [URL] = []
        if let support = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first, let id = Bundle.main.bundleIdentifier {
            out.append(support.appending(path: id).appending(path: "RCTAsyncLocalStorage_V1"))
        }
        if let docs = fm.urls(for: .documentDirectory, in: .userDomainMask).first {
            out.append(docs.appending(path: "RCTAsyncLocalStorage_V1"))
        }
        return out
    }

    /// One saved value. Short values sit inside manifest.json; long ones in a file named by the MD5 of their key.
    static func read(_ key: String, in folder: URL) -> String? {
        guard let data = try? Data(contentsOf: folder.appending(path: "manifest.json")),
              let manifest = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let entry = manifest[key] else { return nil }
        if let s = entry as? String { return s }
        let name = Insecure.MD5.hash(data: Data(key.utf8)).map { String(format: "%02x", $0) }.joined()
        return try? String(contentsOf: folder.appending(path: name), encoding: .utf8)
    }

    /// The old app's "who am I", turned into this app's. Nil when there is nothing to move.
    static func me(in folders: [URL] = folders) -> Me? {
        for f in folders {
            guard let raw = read("cteengn.v3", in: f),
                  let old = (try? JSONSerialization.jsonObject(with: Data(raw.utf8))) as? [String: Any],
                  let device = old["device"] as? String, !device.isEmpty else { continue }
            var me = Me(device: device)
            me.name = old["name"] as? String ?? ""
            me.grade = old["grade"] as? String ?? ""
            if let a = old["age"] as? Int { me.age = a }
            if let g = old["gender"] as? String, !g.isEmpty { me.gender = g }
            if let acc = old["account"] as? [String: Any], let id = acc["id"] as? String, let token = acc["token"] as? String {
                me.accountId = id
                me.token = token
            }
            me.going = Set(old["going"] as? [String] ?? [])
            let joined = old["joined"] as? [String] ?? []
            if !joined.isEmpty { me.joined = Set(joined) }
            if old["seenInit"] as? Bool == true { me.seenPosts = Set(old["seenPosts"] as? [String] ?? []) }
            if old["onboarded"] as? Bool == true { me.welcomed = true }
            if let inv = old["invites"] as? [String: String], !inv.isEmpty { me.inviteAnswers = inv }
            return me
        }
        return nil
    }
}

#if DEBUG
extension OldApp {
    /// `-migrateTest` at launch: builds a copy of what the first app saves (one long value in its own file,
    /// the way AsyncStorage does it), reads it back and writes the outcome to Caches/migrate.txt.
    static func selfTest() {
        guard ProcessInfo.processInfo.arguments.contains("-migrateTest") else { return }
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appending(path: "migrate-test/RCTAsyncLocalStorage_V1")
        try? fm.removeItem(at: dir)
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        let state: [String: Any] = [
            "device": "dtestphone1", "name": "Test Teen", "grade": "10", "age": 15, "gender": "boy", "school": "",
            "account": ["id": "acc-1", "token": "tok-1", "google": NSNull()], "onboarded": true, "seenInit": true,
            "seenPosts": ["p1", "p2"], "going": ["e1", "minyan@2026-12-13"], "joined": ["tefillin"],
            "invites": ["v1": "yes"], "filler": String(repeating: "x", count: 1500),
        ]
        let raw = String(data: try! JSONSerialization.data(withJSONObject: state), encoding: .utf8)!
        let name = Insecure.MD5.hash(data: Data("cteengn.v3".utf8)).map { String(format: "%02x", $0) }.joined()
        try? raw.write(to: dir.appending(path: name), atomically: true, encoding: .utf8)
        let manifest: [String: Any] = ["cteengn.v3": NSNull(), "cteengn.prefs": "{}"]
        try? JSONSerialization.data(withJSONObject: manifest).write(to: dir.appending(path: "manifest.json"))
        let m = me(in: [dir])
        let line = m.map { "ok device=\($0.device) name=\($0.name) grade=\($0.grade) age=\($0.age ?? -1) gender=\($0.gender ?? "") account=\($0.accountId ?? "")/\($0.token ?? "") going=\($0.going.sorted()) joined=\(($0.joined ?? []).sorted()) seen=\(($0.seenPosts ?? []).sorted()) welcomed=\($0.welcomed ?? false) invites=\($0.inviteAnswers ?? [:]) md5=\(name)" } ?? "FAILED"
        try? line.write(to: fm.urls(for: .cachesDirectory, in: .userDomainMask)[0].appending(path: "migrate.txt"), atomically: true, encoding: .utf8)
    }
}
#endif
