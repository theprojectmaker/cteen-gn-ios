import SwiftUI
import LocalAuthentication
import Security

// The leader panel's engine. Nothing here decides who is a leader: the chapter server does, on every
// request. A leader is either the rabbi (the leader passcode, kept in the iPhone Keychain and never
// anywhere else) or an account the rabbi marked as a leader. The app holds no secret of its own.

typealias J = [String: Any]

/// The rabbi's passcode, in the Keychain: this phone only, never in backups, readable only while unlocked.
enum LeaderVault {
    private static var base: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "cteengn.leader",
         kSecAttrAccount as String: "passcode"]
    }

    static func read() -> String? {
        var q = base
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }

    static func save(_ code: String) {
        clear()
        var q = base
        q[kSecValueData as String] = Data(code.utf8)
        q[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        SecItemAdd(q as CFDictionary, nil)
    }

    static func clear() { SecItemDelete(base as CFDictionary) }
}

struct LeaderError: Error {
    let message: String
    let status: Int
}

@MainActor @Observable
final class Leader {
    static let shared = Leader()

    /// `-leaderDemo` (debug builds only): opens the panel without being a leader. Nothing is sent;
    /// what would have been sent is written to Caches/leader-out.txt.
    static let demo: Bool = {
        #if DEBUG
        return ProcessInfo.processInfo.arguments.contains("-leaderDemo")
        #else
        return false
        #endif
    }()

    /// The server said yes, this session. Never saved: it is asked again every launch.
    var isLeader = false
    /// The rabbi (signed in with the passcode), who can also choose the other leaders.
    var owner = false
    /// The deployed server fills in {name} per phone (it says so in admin/check). Until then the option stays hidden.
    var names = false
    /// The chapter's content exactly as the server holds it, so a save never drops a field this app doesn't know.
    var doc: J = [:]
    /// A line shown on the panel after something worked ("Sent to 42 phones").
    var flash: String?

    @ObservationIgnored private var account: String?
    @ObservationIgnored private let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.requestCachePolicy = .reloadIgnoringLocalCacheData
        c.httpCookieStorage = nil
        c.urlCache = nil
        return URLSession(configuration: c)
    }()

    var usesPasscode: Bool { LeaderVault.read() != nil }

    /// Asks the server whether this phone is a leader's. Called at launch and when the account changes.
    func check(_ me: Me) async {
        if let id = me.accountId, let token = me.token { account = "\(id):\(token)" } else { account = nil }
        if Self.demo { isLeader = true; owner = true; names = true; return }
        guard usesPasscode || account != nil else { isLeader = false; owner = false; return }
        do {
            let r = try await call("POST", "admin/check", [:])
            isLeader = true
            owner = r["owner"] as? Bool ?? false
            names = (r["features"] as? [String])?.contains("names") ?? false
        } catch let e as LeaderError where e.status == 401 && usesPasscode {
            // The passcode was changed: forget it, so it is never tried again, and fall back to the account.
            LeaderVault.clear()
            isLeader = false; owner = false
            if account != nil { await check(me) }
        } catch {
            isLeader = false; owner = false
        }
    }

    /// The rabbi types the passcode. It is kept only if the server accepts it. Returns what went wrong.
    func signIn(_ code: String) async -> String? {
        do {
            let r = try await send("POST", "admin/check", [:], [], code: code)
            LeaderVault.save(code)
            isLeader = true
            owner = r["owner"] as? Bool ?? true
            names = (r["features"] as? [String])?.contains("names") ?? false
            return nil
        } catch let e as LeaderError {
            return e.message
        } catch {
            return "Can't reach CTeen GN right now. Check your connection."
        }
    }

    func signOut(_ me: Me) async {
        LeaderVault.clear()
        isLeader = false; owner = false
        await check(me)
    }

    /// Face ID, Touch ID or the phone's passcode, each time the panel opens. A phone with no lock at all has nothing to ask.
    func unlock() async -> Bool {
        if Self.demo { return true }
        let ctx = LAContext()
        var err: NSError?
        guard ctx.canEvaluatePolicy(.deviceOwnerAuthentication, error: &err) else { return true }
        return (try? await ctx.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Open the leader panel")) ?? false
    }

    // MARK: talking to the server

    func call(_ method: String, _ path: String, _ body: J? = nil, query: [URLQueryItem] = []) async throws -> J {
        try await send(method, path, body, query, code: nil)
    }

    private func send(_ method: String, _ path: String, _ body: J?, _ query: [URLQueryItem], code: String?) async throws -> J {
        if Self.demo { return demoAnswer(method, path, body) }
        var c = URLComponents(url: Store.api.appending(path: path), resolvingAgainstBaseURL: false)!
        if !query.isEmpty { c.queryItems = query }
        var req = URLRequest(url: c.url!)
        req.httpMethod = method
        req.timeoutInterval = 60
        if let code = code ?? LeaderVault.read() { req.setValue("Bearer \(code)", forHTTPHeaderField: "Authorization") }
        else if let account { req.setValue(account, forHTTPHeaderField: "X-Account") }
        else { throw LeaderError(message: "Sign in as a leader first.", status: 401) }
        if let body {
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        let data: Data, res: URLResponse
        do { (data, res) = try await session.data(for: req) }
        catch { throw LeaderError(message: "Can't reach CTeen GN right now. Check your connection.", status: 0) }
        let obj = (try? JSONSerialization.jsonObject(with: data)) as? J ?? [:]
        let status = (res as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            if status == 401 || status == 403 { isLeader = code == nil ? false : isLeader }
            throw LeaderError(message: obj["error"] as? String ?? "Something went wrong. Try again.", status: status)
        }
        return obj
    }

    private func demoAnswer(_ method: String, _ path: String, _ body: J?) -> J {
        #if DEBUG
        if method != "GET", path != "admin/check",
           let dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first {
            let text = "\(method) \(path)\n" + ((body.flatMap { try? JSONSerialization.data(withJSONObject: $0, options: [.prettyPrinted, .sortedKeys]) }).flatMap { String(data: $0, encoding: .utf8) } ?? "") + "\n\n"
            let url = dir.appending(path: "leader-out.txt")
            let old = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
            try? (old + text).write(to: url, atomically: true, encoding: .utf8)
        }
        #endif
        switch path {
        case "admin/content": return body ?? [:]
        case "admin/media": return ["url": "https://cteen-gn.pages.dev/api/media/demo"]
        case "admin/push": return ["push": ["phones": 0, "sent": 0]]
        case "admin/alert": return ["content": doc]
        case "admin/photos": return ["photos": [] as [J]]
        case "admin/minyan-from-text": return ["minyan": doc["minyan"] ?? [:]]
        case "admin/ai-draft": return ["title": "Practice headline", "body": "Practice mode: the AI's words would appear here.", "kind": "News"]
        case "admin/ai-event": return ["title": "Practice event", "about": "Practice mode: the AI's plan would appear here."]
        default: return ["ok": true, "owner": true]
        }
    }

    /// The freshest copy of the chapter's content (the public copy can be ten seconds old, so it is asked for by a new address each time).
    func loadDoc() async -> String? {
        var c = URLComponents(url: Store.api.appending(path: "content"), resolvingAgainstBaseURL: false)!
        c.queryItems = [URLQueryItem(name: "t", value: String(Int(Date.now.timeIntervalSince1970)))]
        guard let (data, res) = try? await session.data(from: c.url!),
              (res as? HTTPURLResponse)?.statusCode == 200,
              let obj = (try? JSONSerialization.jsonObject(with: data)) as? J else {
            return "Can't reach CTeen GN right now. Check your connection."
        }
        doc = obj
        return nil
    }

    /// Saves the whole content. The server rebuilds it field by field and sends back what it kept.
    func saveDoc(_ next: J) async -> String? {
        do {
            let r = try await call("PUT", "admin/content", next)
            if r["events"] != nil { doc = r }
            return nil
        } catch let e as LeaderError { return e.message } catch { return "Something went wrong. Try again." }
    }

    func list(_ key: String) -> [J] { doc[key] as? [J] ?? [] }

    /// Adds an item to events / posts, or replaces the one with the same id. The newest copy is loaded first,
    /// so another leader's change made a minute ago is not undone.
    func put(_ key: String, _ item: J) async -> String? {
        if let p = await loadDoc() { return p }
        var next = doc
        var items = list(key)
        if let i = items.firstIndex(where: { $0["id"] as? String == item["id"] as? String }) { items[i] = item }
        else { items.insert(item, at: 0) }
        next[key] = items
        return await saveDoc(next)
    }

    func remove(_ key: String, id: String) async -> String? {
        if let p = await loadDoc() { return p }
        var next = doc
        next[key] = list(key).filter { $0["id"] as? String != id }
        return await saveDoc(next)
    }

    func set(_ key: String, _ value: Any) async -> String? {
        if let p = await loadDoc() { return p }
        var next = doc
        next[key] = value
        return await saveDoc(next)
    }

    /// Uploads a picture for a post or an event and returns its address.
    func upload(_ image: UIImage) async throws -> String {
        guard let b64 = Shot.shrink(image) else { throw LeaderError(message: "That photo could not be read.", status: 0) }
        let r = try await call("POST", "admin/media", ["photo": b64])
        guard let url = r["url"] as? String else { throw LeaderError(message: "That photo did not come through. Try again.", status: 0) }
        return url
    }

    /// Ids the server accepts: lowercase letters, digits and dashes.
    static func newId(_ prefix: String) -> String {
        prefix + "-" + String(Int(Date.now.timeIntervalSince1970 * 1000), radix: 36) + String(Int.random(in: 1296..<46656), radix: 36)
    }
}

extension Binding where Value == J {
    func str(_ key: String) -> Binding<String> {
        Binding<String>(get: { wrappedValue[key] as? String ?? "" }, set: { wrappedValue[key] = $0 })
    }
    func flag(_ key: String) -> Binding<Bool> {
        Binding<Bool>(get: { wrappedValue[key] as? Bool ?? false }, set: { wrappedValue[key] = $0 })
    }
}
