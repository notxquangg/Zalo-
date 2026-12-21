import SwiftUI
import ImageIO

// Talks to the Zalo core (github.com/ReptalicaReborn/zalom3ui). By default the core runs inside this
// app (see Core.swift), so there is nothing to host. A remote `zalom3ui-server` can still be used by
// setting a server URL. Login is the same as chat.zalo.me: a QR code you scan with the Zalo app.

struct Chat: Identifiable, Hashable {
    let id: String
    var kind = "user"
    var name: String
    var last: String
    var t: Date
    var avatar: URL? = nil
    var unread = 0
    var pinned = false
    var muted = false
    var lastID = ""
    var lastOut = false
    var lastFrom = ""
    var isGroup: Bool { kind == "group" }
}

struct Msg: Identifiable {
    let id: String
    let out: Bool
    let text: String
    let type: String
    let url: URL?
    let t: Date
    var from = ""
    var fromID = ""
    var duration = 0          // voice length, ms
    var pending = false       // shown instantly, not yet confirmed by Zalo
}

struct Person: Identifiable, Hashable { let id: String; var name: String; var avatar: URL? }
struct FriendRequest: Identifiable, Hashable { let id: String; var name: String; var note: String; var avatar: URL? }
struct StickerItem: Identifiable, Hashable, Codable { let id: Int; let url: String }
struct ProfileInfo: Equatable { var name = ""; var avatar: URL?; var cover: URL?; var bio = ""; var birthday = "" }
struct SyncStatus: Equatable { var state = "idle"; var progress = 0; var detail = ""; var error: String? }
struct Fail: LocalizedError { let errorDescription: String?; init(_ s: String) { errorDescription = s } }

struct Session: Equatable {
    var state = "unknown"          // logged_out · awaiting_qr_scan · logging_in · ready · disconnected · paused · unreachable
    var qr: String?                // data URL of the QR image while awaiting_qr_scan
    var name: String?
    var avatar: String?
    var error: String?
    var resuming = false
    var reason: String?
    var ownID: String?
}

@MainActor final class Store: ObservableObject {
    @Published var chats: [Chat] = []
    @Published var msgs: [Msg] = []
    @Published var friends: [Person] = []
    @Published var requests: [FriendRequest] = []
    @Published var session = Session()
    @Published var sync = SyncStatus()
    @Published var sending = 0
    @Published var profiles: [String: ProfileInfo] = [:]   // "me" or a user id
    @Published var toast: String?
    @Published var error: String?
    var current: Chat?
    private var kinds: [String: String] = [:]
    private var seen: [String: String] = [:]   // thread id → last message id already notified
    private var primed = false

    /// True only when a remote server URL is set; otherwise the core runs inside the app.
    var remote: Bool { !(UserDefaults.standard.string(forKey: "base") ?? "").trimmingCharacters(in: .whitespaces).isEmpty }
    /// Show the login screen until there is a live Zalo session.
    var needsLogin: Bool {
        switch session.state {
        case "ready", "disconnected", "paused": return false
        case "logging_in": return !session.resuming
        default: return true
        }
    }
    var syncActive: Bool {
        !["idle", "done", "complete", "completed", "error", "failed", "cancelled", "canceled"].contains(sync.state.lowercased())
    }

    // MARK: Requests

    private func request(_ path: String, query: [URLQueryItem] = [], method: String = "GET", body: Data? = nil,
                         type: String = "application/json") throws -> URLRequest {
        let d = UserDefaults.standard
        let base = (d.string(forKey: "base") ?? "").trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
        guard var c = URLComponents(string: base + path), c.host != nil else { throw Fail("Set your server URL first.") }
        if !query.isEmpty {
            c.percentEncodedQueryItems = query.map {
                URLQueryItem(name: $0.name, value: $0.value?.addingPercentEncoding(withAllowedCharacters: .alphanumerics))
            }
        }
        guard let u = c.url else { throw Fail("Bad server URL") }
        var r = URLRequest(url: u)
        r.httpMethod = method
        if let key = d.string(forKey: "key"), !key.isEmpty { r.setValue("Bearer " + key, forHTTPHeaderField: "Authorization") }
        if let body { r.httpBody = body; r.setValue(type, forHTTPHeaderField: "Content-Type") }
        return r
    }

    @discardableResult
    private func call(_ path: String, query: [URLQueryItem] = [], method: String = "GET", body: Data? = nil,
                      type: String = "application/json") async throws -> Any {
        if !remote {   // in-process core
            let qs = query.isEmpty ? "" : "?" + query.map {
                "\($0.name)=\($0.value?.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "")"
            }.joined(separator: "&")
            let (code, data) = await Core.shared.request(method, path + qs, body: body, type: type)
            return try Self.parse(code, data)
        }
        let (data, resp) = try await URLSession.shared.data(for: try request(path, query: query, method: method, body: body, type: type))
        return try Self.parse((resp as? HTTPURLResponse)?.statusCode ?? 0, data)
    }

    private static func parse(_ code: Int, _ data: Data) throws -> Any {
        let json: Any = data.isEmpty ? NSNull() : ((try? JSONSerialization.jsonObject(with: data)) ?? NSNull())
        if !(200..<300).contains(code) {
            throw Fail(code == 401 ? "Wrong access token." : (json as? [String: Any])?["error"] as? String ?? "Error \(code)")
        }
        return json
    }

    private func json(_ o: Any) -> Data? { try? JSONSerialization.data(withJSONObject: o) }
    private func enc(_ s: String) -> String { s.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? s }
    private func thread(_ id: String) -> String { "/api/threads/\(kinds[id] ?? "user")/\(enc(id))" }
    private func fail(_ e: Error) { error = e.localizedDescription }

    // MARK: Login (QR, like Zalo Web)

    private func apply(_ j: [String: Any]) {
        session = Session(state: j["state"] as? String ?? "unknown", qr: j["qrImage"] as? String, name: j["ownName"] as? String,
                          avatar: j["ownAvatar"] as? String, error: j["error"] as? String,
                          resuming: j["resuming"] as? Bool ?? false, reason: j["loggedOutReason"] as? String, ownID: j["ownId"] as? String)
    }

    func refreshStatus() async {
        do { apply(try await call("/api/status") as? [String: Any] ?? [:]) }
        catch { session = Session(state: "unreachable", error: error.localizedDescription) }
    }

    func boot() async {
        await refreshStatus()
        if !needsLogin { await loadChats() }
    }

    /// Starts a QR login and follows it until Zalo confirms (about five minutes at most).
    func startLogin() async {
        do { apply(try await call("/api/login", method: "POST") as? [String: Any] ?? [:]) } catch { fail(error); return }
        for i in 0..<150 {
            try? await Task.sleep(for: .seconds(2))
            await refreshStatus()
            if session.state == "ready" { await loadChats(); return }
            if i > 2, ["logged_out", "unreachable"].contains(session.state) { return }
        }
    }

    func logout() async {
        do { try await call("/api/logout", method: "POST") } catch { fail(error) }
        chats = []; msgs = []; friends = []; requests = []; current = nil; primed = false; seen = [:]
        await refreshStatus()
    }

    // MARK: Chats

    static func message(_ m: [String: Any]) -> Msg {
        let a = m["attachment"] as? [String: Any]
        let kind = a?["kind"] as? String
        let url = ((a?["href"] as? String) ?? (a?["thumb"] as? String)).flatMap(URL.init(string:))
        let ts = (m["ts"] as? Double) ?? 0
        var text = m["text"] as? String ?? ""
        if text.isEmpty { text = (a?["title"] as? String) ?? "" }
        let visual = ["photo", "sticker", "gif"].contains(kind ?? "") && url != nil
        if text.isEmpty && !visual && kind != "voice" { text = "[\(kind ?? "message")]" }
        if kind == "voice" { text = "Voice message" }
        return Msg(id: m["id"] as? String ?? UUID().uuidString, out: m["isSelf"] as? Bool ?? false, text: text,
                   type: kind ?? "text", url: url, t: Date(timeIntervalSince1970: ts / 1000),
                   from: m["fromName"] as? String ?? "", fromID: m["fromId"] as? String ?? "",
                   duration: Int((a?["duration"] as? Double) ?? 0))
    }

    func loadChats() async {
        do {
            let rows = try await call("/api/threads") as? [[String: Any]] ?? []
            var list: [Chat] = rows.compactMap { r in
                guard let id = r["id"] as? String else { return nil }
                let kind = r["kind"] as? String ?? "user"
                kinds[id] = kind
                let lm = r["lastMessage"] as? [String: Any]
                let last = lm.map(Self.message)
                var preview = last?.text ?? ""
                if let l = last, ["photo", "sticker", "gif"].contains(l.type) { preview = l.type == "photo" ? "Photo" : l.type.capitalized }
                return Chat(id: id, kind: kind, name: r["name"] as? String ?? id, last: preview,
                            t: last?.t ?? Date(timeIntervalSince1970: 0), avatar: (r["avatar"] as? String).flatMap(URL.init(string:)),
                            unread: r["unread"] as? Int ?? 0, pinned: r["pinned"] as? Bool ?? false,
                            muted: r["mutedUntil"] != nil && !(r["mutedUntil"] is NSNull),
                            lastID: lm?["id"] as? String ?? "", lastOut: last?.out ?? false,
                            lastFrom: last?.from ?? "")
            }
            list.sort { ($0.pinned ? 1 : 0, $0.t) > ($1.pinned ? 1 : 0, $1.t) }
            notify(list)
            chats = list
        } catch { fail(error) }
    }

    /// A local notification for every new incoming message (except in the chat you're looking at).
    private func notify(_ list: [Chat]) {
        if primed {
            for c in list where !c.lastOut && !c.lastID.isEmpty && seen[c.id] != c.lastID && !c.muted {
                if current?.id == c.id && UIApplication.shared.applicationState == .active { continue }
                let who = Local.shared.name(c.id, c.name)
                let body = c.isGroup && !c.lastFrom.isEmpty ? "\(c.lastFrom): \(c.last)" : c.last
                Notifier.shared.post(title: who, body: body, thread: c.id)
            }
        }
        for c in list { seen[c.id] = c.lastID }
        primed = true
        Notifier.shared.badge(list.filter { !$0.muted }.reduce(0) { $0 + $1.unread })
    }

    func open(_ c: Chat, markRead: Bool = true) async {
        current = c; kinds[c.id] = c.kind
        do {
            let j = try await call(thread(c.id) + "/messages", query: [URLQueryItem(name: "limit", value: "200")]) as? [String: Any]
            let fresh = (j?["messages"] as? [[String: Any]] ?? []).map(Self.message).sorted { $0.t < $1.t }
            // keep not-yet-confirmed messages visible until Zalo returns them
            let waiting = msgs.filter { m in m.pending && !fresh.contains { f in f.out && f.text == m.text && abs(f.t.timeIntervalSince(m.t)) < 120 } }
            msgs = fresh + waiting
            if markRead { try await call(thread(c.id) + "/read", method: "POST") }
        } catch { fail(error) }
    }

    private func reload(_ id: String) async {
        if let c = current, c.id == id { await open(c, markRead: false) }
        await loadChats()
    }

    func pin(_ c: Chat) async {
        do { try await call(thread(c.id) + "/pin", method: "PUT", body: json(["pinned": !c.pinned])); await loadChats() } catch { fail(error) }
    }

    func mute(_ c: Chat) async {
        do {
            try await call(thread(c.id) + "/mute", method: "PUT", body: json(["duration": c.muted ? NSNull() : "forever"]))
            await loadChats()
        } catch { fail(error) }
    }

    // MARK: Sending

    /// Shows the message at once, then sends it. Nothing waits on the network.
    func text(_ id: String, _ t: String) async {
        let temp = Msg(id: "tmp-" + UUID().uuidString, out: true, text: t, type: "text", url: nil, t: Date(), pending: true)
        if current?.id == id { msgs.append(temp) }
        do { try await call(thread(id) + "/messages", method: "POST", body: json(["text": t])) }
        catch { msgs.removeAll { $0.id == temp.id }; fail(error); return }
        await reload(id)
    }

    func sendVoice(_ id: String, _ file: URL) async {
        guard let data = try? Data(contentsOf: file) else { return }
        sending += 1; defer { sending -= 1 }
        do {
            try await call(thread(id) + "/voice", query: [URLQueryItem(name: "name", value: "voice.m4a")], method: "POST", body: data, type: "audio/mp4")
            await reload(id)
        } catch { fail(error) }
    }

    func sendCard(_ id: String, _ userID: String) async {
        do { try await call(thread(id) + "/card", method: "POST", body: json(["userId": userID])); await reload(id) } catch { fail(error) }
    }

    /// Sends the file's original bytes. With `compress` on, HEIC and other formats Zalo can't show are
    /// converted to JPEG, and JPEG/PNG over 4 MB are re-encoded to fit. Everything else is untouched.
    func sendFile(_ id: String, _ input: Data, name inName: String, compress: Bool = false) async {
        var data = input, name = inName
        var ext = (name as NSString).pathExtension.lowercased()
        let images = ["jpg", "jpeg", "png", "gif", "heic", "heif", "tiff", "bmp", "webp"]
        if compress, images.contains(ext) {
            let plain = ["jpg", "jpeg", "png", "gif"].contains(ext)
            if !plain || (ext != "gif" && data.count > 4 << 20) {
                let src = data
                guard let d = await Task.detached(priority: .userInitiated, operation: { Store.fit(src, maxBytes: 4 << 20) }).value else {
                    error = "Couldn't compress this image."; return
                }
                data = d; name = (name as NSString).deletingPathExtension + ".jpg"; ext = "jpg"
            }
        }
        var q = [URLQueryItem(name: "name", value: name)]
        if images.contains(ext), let s = Self.pixelSize(data) {
            q += [URLQueryItem(name: "width", value: "\(s.0)"), URLQueryItem(name: "height", value: "\(s.1)")]
        }
        sending += 1; defer { sending -= 1 }
        do {
            try await call(thread(id) + "/attachments", query: q, method: "POST", body: data, type: "application/octet-stream")
            await reload(id)
        } catch { fail(error) }
    }

    func searchStickers(_ q: String) async -> [StickerItem] {
        do {
            let rows = try await call("/api/stickers", query: [URLQueryItem(name: "q", value: q)]) as? [[String: Any]] ?? []
            return rows.compactMap { r in
                guard let id = (r["id"] as? Int) ?? Int(r["id"] as? String ?? ""), let url = r["url"] as? String else { return nil }
                return StickerItem(id: id, url: url)
            }
        } catch { fail(error); return [] }
    }

    func sticker(_ chatID: String, _ s: StickerItem) async {
        do { try await call(thread(chatID) + "/stickers", method: "POST", body: json(["id": s.id])); await reload(chatID) } catch { fail(error) }
    }

    // MARK: Contacts and groups

    func loadContacts() async {
        do {
            let f = try await call("/api/friends") as? [[String: Any]] ?? []
            friends = f.compactMap { r in
                guard let id = r["id"] as? String else { return nil }
                return Person(id: id, name: r["name"] as? String ?? id, avatar: (r["avatar"] as? String).flatMap(URL.init(string:)))
            }
            let q = try await call("/api/friend-requests") as? [[String: Any]] ?? []
            requests = q.compactMap { r in
                guard let id = r["id"] as? String else { return nil }
                return FriendRequest(id: id, name: r["name"] as? String ?? id, note: r["message"] as? String ?? "",
                                     avatar: (r["avatar"] as? String).flatMap(URL.init(string:)))
            }
        } catch { fail(error) }
    }

    func answer(_ r: FriendRequest, accept: Bool) async {
        do { try await call("/api/friend-requests/\(enc(r.id))/" + (accept ? "accept" : "reject"), method: "POST"); await loadContacts() } catch { fail(error) }
    }

    func renameGroup(_ id: String, _ name: String) async {
        do { try await call("/api/groups/\(enc(id))/name", method: "PUT", body: json(["name": name])); await loadChats() } catch { fail(error) }
    }

    func addMembers(_ id: String, _ ids: [String]) async {
        do { try await call("/api/groups/\(enc(id))/members", method: "POST", body: json(["members": ids])) } catch { fail(error) }
    }

    func leaveGroup(_ id: String) async {
        do { try await call("/api/groups/\(enc(id))/leave", method: "POST", body: json(["silent": false])); await loadChats() } catch { fail(error) }
    }

    // MARK: Profiles, group members and My Documents

    /// Loads a profile from Zalo: description and cover picture. `nil` means yourself.
    func loadProfile(_ id: String?) async {
        let path = id.map { "/api/users/\(enc($0))/profile" } ?? "/api/me/profile"
        guard let j = (try? await call(path)) as? [String: Any] else { return }
        func link(_ k: String) -> URL? { (j[k] as? String).flatMap { $0.isEmpty ? nil : URL(string: $0) } }
        profiles[id ?? "me"] = ProfileInfo(name: j["name"] as? String ?? "", avatar: link("avatar"), cover: link("cover"),
                                           bio: j["bio"] as? String ?? "", birthday: j["birthday"] as? String ?? "")
    }

    /// Changes the description on your Zalo profile.
    func setBio(_ text: String) async {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            try await call("/api/me/profile", method: "PUT", body: json(["bio": t]))
            if var p = profiles["me"] { p.bio = t; profiles["me"] = p }
            toast = "Description saved to Zalo"
        } catch { fail(error) }
    }

    func groupMembers(_ id: String) async -> [Person] {
        do {
            let rows = try await call("/api/groups/\(enc(id))/members") as? [[String: Any]] ?? []
            return rows.compactMap { r in
                guard let uid = r["id"] as? String else { return nil }
                let known = friends.first(where: { $0.id == uid })
                let given = (r["name"] as? String).flatMap { $0.isEmpty ? nil : $0 }
                return Person(id: uid, name: given ?? known?.name ?? uid, avatar: known?.avatar)
            }
        } catch { fail(error); return [] }
    }

    /// "My Documents" is Zalo's chat with yourself: notes, files and photos only you can see.
    func myDocuments() async -> [Msg] {
        guard let me = session.ownID else { return [] }
        do {
            let j = try await call("/api/threads/user/\(enc(me))/messages", query: [URLQueryItem(name: "limit", value: "200")]) as? [String: Any]
            return (j?["messages"] as? [[String: Any]] ?? []).map(Self.message).sorted { $0.t > $1.t }
        } catch { fail(error); return [] }
    }

    func forward(_ m: Msg, fromID: String, fromKind: String, to target: Chat) async {
        do {
            let body = json(["to": [["id": target.id, "kind": target.kind]]])
            try await call("/api/threads/\(fromKind)/\(enc(fromID))/messages/\(enc(m.id))/forward", method: "POST", body: body)
            await reload(target.id)
        } catch { fail(error) }
    }

    func saveToDocuments(_ m: Msg) async {
        guard let me = session.ownID, let c = current else { error = "Still loading your account. Try again in a moment."; return }
        await forward(m, fromID: c.id, fromKind: c.kind, to: Chat(id: me, kind: "user", name: "My Documents", last: "", t: Date()))
        toast = "Saved to My Documents"
    }

    // MARK: Sync older messages from the phone

    func refreshSync() async {
        let j = (try? await call("/api/history-sync/status")) as? [String: Any]
        guard let j else { return }
        sync = SyncStatus(state: j["state"] as? String ?? "idle", progress: j["progress"] as? Int ?? 0,
                          detail: j["detail"] as? String ?? "", error: j["error"] as? String)
    }

    func startSync() async {
        do { try await call("/api/history-sync/start", method: "POST", body: json([String: String]())) } catch { fail(error); return }
        for i in 0..<300 {
            try? await Task.sleep(for: .seconds(1))
            await refreshSync()
            if i > 1, !syncActive { break }
        }
        await loadChats()
    }

    // MARK: Image helpers

    nonisolated static func pixelSize(_ d: Data) -> (Int, Int)? {
        guard let s = CGImageSourceCreateWithData(d as CFData, nil),
              let p = CGImageSourceCopyPropertiesAtIndex(s, 0, nil) as? [CFString: Any],
              let w = p[kCGImagePropertyPixelWidth] as? Int, let h = p[kCGImagePropertyPixelHeight] as? Int else { return nil }
        if let o = p[kCGImagePropertyOrientation] as? Int, o >= 5 { return (h, w) }   // rotated 90°
        return (w, h)
    }

    /// Re-encodes as JPEG: lowers quality first, then shrinks dimensions until it fits maxBytes.
    nonisolated static func fit(_ data: Data, maxBytes: Int = 1 << 20) -> Data? {
        guard var img = UIImage(data: data) else { return nil }
        var q: CGFloat = 0.9
        while img.size.width > 240 {
            if let d = img.jpegData(compressionQuality: q), d.count <= maxBytes { return d }
            if q > 0.45 { q -= 0.1; continue }
            let s = CGSize(width: img.size.width * 0.8, height: img.size.height * 0.8)
            let f = UIGraphicsImageRendererFormat(); f.scale = 1
            let big = img
            img = UIGraphicsImageRenderer(size: s, format: f).image { _ in big.draw(in: CGRect(origin: .zero, size: s)) }
            q = 0.8
        }
        return nil
    }

    // MARK: Live updates

    private var hooked = false
    private var pending = false

    /// Runs on every change event from the core; refreshes at most every 0.15 s.
    func refreshSoon() async {
        guard !pending else { return }
        pending = true
        try? await Task.sleep(for: .milliseconds(150))
        pending = false
        await refreshStatus()
        guard !needsLogin else { return }
        await loadChats()
        if let c = current { await open(c, markRead: false) }
    }

    func live() async {
        while !Task.isCancelled {
            if !remote {
                if !hooked {
                    hooked = true
                    Core.shared.subscribe { [weak self] in Task { @MainActor in await self?.refreshSoon() } }
                }
                try? await Task.sleep(for: .seconds(2))
                continue
            }
            guard !needsLogin else { try? await Task.sleep(for: .seconds(2)); continue }
            do {   // remote server: WebSocket
                var r = try request("/ws")
                if var c = r.url.flatMap({ URLComponents(url: $0, resolvingAgainstBaseURL: false) }) {
                    c.scheme = c.scheme == "https" ? "wss" : "ws"
                    r.url = c.url
                }
                let task = URLSession.shared.webSocketTask(with: r)
                task.resume()
                while true {
                    _ = try await task.receive()
                    await refreshSoon()
                }
            } catch {}
            try? await Task.sleep(for: .seconds(3))
        }
    }
}
