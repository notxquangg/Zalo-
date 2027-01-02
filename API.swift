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

struct Reaction: Hashable { let key: String; let emoji: String; let count: Int; let mine: Bool }
struct Quote: Hashable { let id: String; let from: String; let text: String }
struct SearchHit: Identifiable { let id: String; let chat: Chat; let message: Msg }
struct IncomingBanner: Identifiable, Equatable {
    let id: String
    let chat: Chat
    let title: String
    let preview: String
}
struct IncomingNotice: Identifiable {
    let id: String
    let chat: Chat
    let preview: String
}
struct FoundUser: Equatable { let id: String; let name: String; let avatar: URL?; let isFriend: Bool; let requested: Bool }

struct PollOption: Identifiable, Hashable { let id: Int; let text: String; let votes: Int; let voted: Bool }
struct Poll: Identifiable, Equatable {
    let id: Int
    var question: String
    var creator: String
    var closed: Bool
    var expired: Bool
    var allowMultiple: Bool
    var anonymous: Bool
    var totalVotes: Int
    var myVotes: [Int]
    var canVote: Bool
    var canAddOptions: Bool
    var canClose: Bool
    var options: [PollOption]
}
struct ChatLabel: Identifiable, Equatable { let id: Int; var text: String; var color: String; var emoji: String; var threads: Set<String> }   // threads are "kind:id"

struct Msg: Identifiable, Equatable {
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
    var quote: Quote? = nil
    var reactions: [Reaction] = []
    var status = ""           // your own messages: sent, delivered, seen
    var otp: String? = nil    // a one-time code Zalo spotted in the message
    var recalled = false
    var thumb: URL? = nil     // still frame for videos
    var pollID: Int? = nil
    var seenBy: [String] = []   // group: user ids that have seen your message
    var seenCount = 0
    var aspect: CGFloat? = nil  // width / height of a picture, so the row has the right size before it loads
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
    private var recalling: Set<String> = []   // recalls still in flight
    @Published var friends: [Person] = []
    @Published var requests: [FriendRequest] = []
    @Published var sentRequests: [FriendRequest] = []
    @Published var typing: [String: [String: Date]] = [:]   // chat → who is typing → when
    private var typistNames: [String: String] = [:]
    @Published var polls: [Int: Poll] = [:]
    @Published var labels: [ChatLabel] = []
    private var labelsRaw: [[String: Any]] = []
    private var labelsVersion: Int?
    @Published var session = Session()
    @Published var sync = SyncStatus()
    @Published var sending = 0
    @Published var profiles: [String: ProfileInfo] = [:]   // "me" or a user id
    @Published var toast: String?
    @Published var incomingNotice: IncomingNotice?
    @Published var error: String?
    var current: Chat?
    private var kinds: [String: String] = [:]
    private var seen: [String: String] = [:]   // thread id → last message id already notified
    private var primed = false
    private var refreshInFlight = false
    private var refreshAgain = false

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
        guard !needsLogin else { return }
        // Reconnect the app-owned Zalo core on every launch, then hydrate the latest
        // conversation list. This does not require opening the official Zalo app.
        _ = try? await call("/api/reconnect", method: "POST")
        await loadChats()
        await loadAliases()
    }

    /// Coming back to the app: restart the live connection so anything missed is delivered right away.
    func comeBack() async {
        guard !needsLogin else { return }
        _ = try? await call("/api/reconnect", method: "POST")
        try? await Task.sleep(for: .seconds(1))
        await refreshSoon()
    }

    // MARK: Zalo nicknames and My Documents

    /// The nicknames you set in Zalo. They replace the contact's own name everywhere in the app.
    func loadAliases() async {
        guard let j = (try? await call("/api/friends/aliases")) as? [String: String] else { return }
        if Local.shared.nicknames != j { Local.shared.nicknames = j }
    }

    func setAlias(_ id: String, _ text: String) async {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            if t.isEmpty { try await call("/api/friends/\(enc(id))/alias", method: "DELETE") }
            else { try await call("/api/friends/\(enc(id))/alias", method: "PUT", body: json(["alias": t])) }
            await loadAliases()
        } catch { fail(error) }
    }

    /// Pulls My Documents from Zalo's cloud into the app.
    func syncDocuments() async {
        guard session.ownID != nil else { return }
        do { try await call("/api/documents/sync", method: "POST") }
        catch { toast = "Couldn't sync My Documents: " + error.localizedDescription }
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
        let kind = a?["kind"] as? String ?? m["type"] as? String
        let url = ((a?["href"] as? String) ?? (a?["thumb"] as? String)).flatMap(URL.init(string:))
        let ts = (m["ts"] as? Double) ?? 0
        var text = m["text"] as? String ?? ""
        if text.isEmpty { text = (a?["title"] as? String) ?? "" }
        let visual = ["photo", "sticker", "gif"].contains(kind ?? "") && url != nil
        if text.isEmpty && !visual && kind != "voice" { text = "[\(kind ?? "message")]" }
        if kind == "voice" { text = "Voice message" }
        let pw = (a?["width"] as? NSNumber)?.doubleValue ?? 0, ph = (a?["height"] as? NSNumber)?.doubleValue ?? 0
        let aspect: CGFloat? = pw > 0 && ph > 0 ? CGFloat(pw / ph) : nil
        let recalled = m["recalled"] as? Bool ?? false
        if recalled { text = "This message was recalled" }
        let quote = (m["quote"] as? [String: Any]).map {
            Quote(id: $0["msgId"] as? String ?? "", from: $0["fromName"] as? String ?? "", text: $0["text"] as? String ?? "")
        }
        let reactions = (m["reactions"] as? [[String: Any]] ?? []).map {
            Reaction(key: $0["key"] as? String ?? "", emoji: $0["emoji"] as? String ?? "",
                     count: $0["count"] as? Int ?? 1, mine: $0["mine"] as? Bool ?? false)
        }
        let eventName = (m["event"] as? String ?? m["eventType"] as? String ?? "").lowercased()
        let eventFlag = (m["isSystem"] as? Bool ?? false) || (m["isEvent"] as? Bool ?? false)
            || !eventName.isEmpty || ["system", "event", "notification", "reminder", "chat_event"].contains((kind ?? "").lowercased())
        let messageType = eventFlag ? "system" : (kind ?? "text")
        return Msg(id: m["id"] as? String ?? UUID().uuidString, out: m["isSelf"] as? Bool ?? false, text: text,
                   type: messageType, url: url, t: Date(timeIntervalSince1970: ts / 1000),
                   from: m["fromName"] as? String ?? "", fromID: m["fromId"] as? String ?? "",
                   duration: Int((a?["duration"] as? Double) ?? 0), quote: quote, reactions: reactions,
                   status: m["status"] as? String ?? "", otp: m["otp"] as? String, recalled: recalled,
                   thumb: (a?["thumb"] as? String).flatMap(URL.init(string:)),
                   pollID: ((a?["poll"] as? [String: Any])?["pollId"] as? NSNumber)?.intValue,
                   seenBy: m["seenBy"] as? [String] ?? [], seenCount: m["seenCount"] as? Int ?? 0, aspect: aspect)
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
            if list != chats { chats = list }
        } catch { fail(error) }
    }

    /// Routes new incoming messages to an in-app banner while active, or a system
    /// notification while backgrounded. Never interrupts the conversation being viewed.
    private func notify(_ list: [Chat]) {
        let active = UIApplication.shared.applicationState == .active
        if primed {
            for c in list where !c.lastOut && !c.lastID.isEmpty && seen[c.id] != c.lastID && !c.muted {
                if active && current?.id == c.id { continue }
                let who = Local.shared.name(c.id, c.name)
                let body = c.isGroup && !c.lastFrom.isEmpty ? "\(c.lastFrom): \(c.last)" : c.last
                if active {
                    withAnimation(.snappy(duration: 0.25)) {
                        incomingNotice = IncomingNotice(id: c.lastID, chat: c, preview: body)
                    }
                } else {
                    Notifier.shared.post(title: who, body: body, thread: c.id, kind: c.kind)
                }
            }
        }
        for c in list { seen[c.id] = c.lastID }
        primed = true
        Notifier.shared.badge(list.filter { !$0.muted }.reduce(0) { $0 + $1.unread })
    }

    func dismissIncoming(_ id: String) {
        if incomingNotice?.id == id { incomingNotice = nil }
    }

    private var openGeneration = 0

    func open(_ c: Chat, markRead: Bool = true) async {
        openGeneration += 1
        let generation = openGeneration
        current = c; kinds[c.id] = c.kind
        do {
            let j = try await call(thread(c.id) + "/messages", query: [URLQueryItem(name: "limit", value: "200")]) as? [String: Any]
            guard generation == openGeneration, current?.id == c.id else { return }
            let fresh = (j?["messages"] as? [[String: Any]] ?? []).map(Self.message).sorted { $0.t < $1.t }
            // keep not-yet-confirmed messages visible until Zalo returns them
            let waiting = msgs.filter { m in m.pending && !fresh.contains { f in f.out && f.text == m.text && abs(f.t.timeIntervalSince(m.t)) < 120 } }
            var merged = fresh + waiting
            // A refresh that started before the recall finished must not bring the message back.
            for i in merged.indices where recalling.contains(merged[i].id) { merged[i].recalled = true }
            if merged != msgs { msgs = merged }   // don't re-render anything when nothing changed
            if markRead, c.id != session.ownID { try await call(thread(c.id) + "/read", method: "POST") }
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
            var duration: Any = "forever"
            if c.muted { duration = NSNull() }
            try await call(thread(c.id) + "/mute", method: "PUT", body: json(["duration": duration]))
            await loadChats()
        } catch { fail(error) }
    }

    // MARK: Sending

    /// Shows the message at once, then sends it. Nothing waits on the network.
    func text(_ id: String, _ t: String, quote: Msg? = nil, mentions: [[String: Any]] = []) async {
        let q = quote.map { Quote(id: $0.id, from: $0.out ? "You" : $0.from, text: $0.text) }
        let temp = Msg(id: "tmp-" + UUID().uuidString, out: true, text: t, type: "text", url: nil, t: Date(), pending: true, quote: q)
        if current?.id == id { msgs.append(temp) }
        var body: [String: Any] = ["text": t]
        if let quote { body["quoteId"] = quote.id }
        if !mentions.isEmpty { body["mentions"] = mentions }
        do { try await call(thread(id) + "/messages", method: "POST", body: json(body)) }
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
        // The core can't send GIFs: animated ones go as video, still ones as PNG.
        if ext == "gif" {
            if GIF.isAnimated(data) {
                sending += 1; defer { sending -= 1 }
                guard let url = await GIF.video(data) else { error = "Couldn't convert this GIF."; return }
                await sendVideo(id, url, compress: false)
                return
            }
            guard let png = UIImage(data: data)?.pngData() else { error = "Couldn't read this GIF."; return }
            data = png; name = (name as NSString).deletingPathExtension + ".png"; ext = "png"
        }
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
            let sent = try await call("/api/friend-requests/sent") as? [[String: Any]] ?? []
            sentRequests = sent.compactMap { r in
                guard let id = r["id"] as? String else { return nil }
                return FriendRequest(id: id, name: r["name"] as? String ?? id, note: r["message"] as? String ?? "",
                                     avatar: (r["avatar"] as? String).flatMap(URL.init(string:)))
            }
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

    func leaveGroup(_ id: String, silent: Bool = false) async {
        do { try await call("/api/groups/\(enc(id))/leave", method: "POST", body: json(["silent": silent])); await loadChats() } catch { fail(error) }
    }

    func createGroup(name: String, members: [String]) async -> Chat? {
        do {
            let j = try await call("/api/groups", method: "POST", body: json(["name": name, "members": members])) as? [String: Any]
            await loadChats()
            if let id = (j?["id"] as? String) ?? (j?["groupId"] as? String) { return chats.first { $0.id == id } }
            return nil
        } catch { fail(error); return nil }
    }

    func removeMember(_ group: String, _ user: String) async {
        do { try await call("/api/groups/\(enc(group))/members/\(enc(user))", method: "DELETE"); toast = "Removed from the group" } catch { fail(error) }
    }

    // MARK: Message actions, search, typing, friends

    func react(_ m: Msg, _ key: String?) async {
        guard let c = current else { return }
        do {
            var reaction: Any = NSNull()
            if let key { reaction = key }
            try await call(thread(c.id) + "/messages/\(enc(m.id))/reaction", method: "PUT", body: json(["reaction": reaction]))
            await open(c, markRead: false)
        } catch { fail(error) }
    }

    @discardableResult
    func recall(_ m: Msg) async -> Bool {
        guard let c = current else { return false }
        guard !recalling.contains(m.id) else { return true }
        recalling.insert(m.id)
        defer { recalling.remove(m.id) }
        setRecalled(m.id, true)   // show it at once
        do { try await call(thread(c.id) + "/messages/\(enc(m.id))/recall", method: "POST") }
        catch { recalling.remove(m.id); setRecalled(m.id, false); fail(error); return false }
        await open(c, markRead: false)
        return true
    }

    private func setRecalled(_ id: String, _ value: Bool) {
        guard let i = msgs.firstIndex(where: { $0.id == id }) else { return }
        withAnimation(.easeOut(duration: 0.15)) { msgs[i].recalled = value }
    }

    func deleteForMe(_ m: Msg) async {
        guard let c = current else { return }
        do { try await call(thread(c.id) + "/messages/\(enc(m.id))", method: "DELETE"); msgs.removeAll { $0.id == m.id } } catch { fail(error) }
    }

    func markUnread(_ c: Chat) async {
        kinds[c.id] = c.kind
        do { try await call(thread(c.id) + "/unread", method: "POST"); await loadChats() } catch { fail(error) }
    }

    func deleteChat(_ c: Chat) async {
        kinds[c.id] = c.kind
        do { try await call(thread(c.id), method: "DELETE"); chats.removeAll { $0.id == c.id } } catch { fail(error) }
    }

    func search(_ q: String) async -> [SearchHit] {
        let j = (try? await call("/api/search", query: [URLQueryItem(name: "q", value: q), URLQueryItem(name: "limit", value: "30")])) as? [String: Any]
        return (j?["results"] as? [[String: Any]] ?? []).compactMap { r in
            guard let tid = r["threadId"] as? String, let mj = r["message"] as? [String: Any] else { return nil }
            let chat = Chat(id: tid, kind: r["threadKind"] as? String ?? "user", name: r["threadName"] as? String ?? tid, last: "",
                            t: Date(timeIntervalSince1970: 0), avatar: (r["threadAvatar"] as? String).flatMap(URL.init(string:)))
            let m = Self.message(mj)
            return SearchHit(id: tid + "/" + m.id, chat: chat, message: m)
        }
    }

    func isTyping(_ id: String) -> Bool { !(typing[id] ?? [:]).isEmpty }
    /// Names of the people typing in a chat right now (your own nicknames for them, if you set any).
    func typists(_ id: String) -> [String] {
        (typing[id] ?? [:]).keys.map { Local.shared.name($0, typistNames[$0] ?? "Someone") }.sorted()
    }
    private func expireTyping(_ chat: String, _ uid: String) {
        guard let t = typing[chat]?[uid], Date().timeIntervalSince(t) > 5.5 else { return }
        typing[chat]?[uid] = nil
        if typing[chat]?.isEmpty == true { typing[chat] = nil }
    }
    private var lastTypingSent = Date.distantPast

    /// Tells the other person you're typing (at most every 4 seconds).
    func sendTyping(_ id: String) async {
        guard id != session.ownID, UserDefaults.standard.object(forKey: "sendTyping") as? Bool ?? true,
              Date().timeIntervalSince(lastTypingSent) > 4 else { return }
        lastTypingSent = Date()
        _ = try? await call(thread(id) + "/typing", method: "POST")
    }

    /// Handles one live event from the core.
    func handle(event json: String) async {
        guard let data = json.data(using: .utf8),
              let event = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            await refreshSoon()
            return
        }
        if (event["type"] as? String) == "typing" {
            if let tid = event["threadId"] as? String, let uid = event["uid"] as? String, uid != session.ownID {
                if let n = event["name"] as? String, !n.isEmpty { typistNames[uid] = n }
                typing[tid, default: [:]][uid] = Date()
                try? await Task.sleep(for: .seconds(6))
                expireTyping(tid, uid)
            }
            return
        }
        let threadID = (event["threadId"] as? String) ?? (event["chatId"] as? String)
        await refreshSoon(threadID: threadID)
    }

    func findUser(phone: String) async -> FoundUser? {
        guard let j = (try? await call("/api/users/find", query: [URLQueryItem(name: "phone", value: phone)])) as? [String: Any],
              let id = j["id"] as? String else { error = "No Zalo account found for that number."; return nil }
        return FoundUser(id: id, name: j["name"] as? String ?? id, avatar: (j["avatar"] as? String).flatMap(URL.init(string:)),
                         isFriend: j["isFriend"] as? Bool ?? false, requested: j["requested"] as? Bool ?? false)
    }

    func sendFriendRequest(_ id: String, message: String) async {
        do {
            try await call("/api/friend-requests", method: "POST", body: json(["userId": id, "message": message]))
            toast = "Friend request sent"
            await loadContacts()
        } catch { fail(error) }
    }

    func cancelRequest(_ r: FriendRequest) async {
        do { try await call("/api/friend-requests/\(enc(r.id))", method: "DELETE"); await loadContacts() } catch { fail(error) }
    }

    func sendVideo(_ id: String, _ file: URL, compress: Bool) async {
        sending += 1; defer { sending -= 1 }
        guard let v = await Video.prepare(file, compress: compress) else { error = "Couldn't read that video."; return }
        var body = v.thumb
        body.append(v.data)
        let q = [URLQueryItem(name: "name", value: "video.mp4"), URLQueryItem(name: "thumbSize", value: "\(v.thumb.count)"),
                 URLQueryItem(name: "durationMs", value: "\(v.durationMs)"), URLQueryItem(name: "width", value: "\(v.width)"),
                 URLQueryItem(name: "height", value: "\(v.height)")]
        do { try await call(thread(id) + "/attachments", query: q, method: "POST", body: body, type: "application/octet-stream"); await reload(id) }
        catch { fail(error) }
    }

    // MARK: Polls

    private static func poll(_ j: [String: Any]) -> Poll? {
        guard let id = (j["pollId"] as? NSNumber)?.intValue else { return nil }
        let options = (j["options"] as? [[String: Any]] ?? []).compactMap { o -> PollOption? in
            guard let oid = (o["id"] as? NSNumber)?.intValue else { return nil }
            return PollOption(id: oid, text: o["text"] as? String ?? "", votes: o["votes"] as? Int ?? 0, voted: o["voted"] as? Bool ?? false)
        }
        return Poll(id: id, question: j["question"] as? String ?? "", creator: j["creatorName"] as? String ?? "",
                    closed: j["closed"] as? Bool ?? false, expired: j["expired"] as? Bool ?? false,
                    allowMultiple: j["allowMultiple"] as? Bool ?? false, anonymous: j["anonymous"] as? Bool ?? false,
                    totalVotes: j["totalVotes"] as? Int ?? 0,
                    myVotes: (j["myVotes"] as? [NSNumber] ?? []).map(\.intValue),
                    canVote: j["canVote"] as? Bool ?? true, canAddOptions: j["canAddOptions"] as? Bool ?? false,
                    canClose: j["canClose"] as? Bool ?? false, options: options)
    }

    private func store(poll j: Any?) -> Bool {
        guard let j = j as? [String: Any], let p = Self.poll(j) else { return false }
        polls[p.id] = p
        return true
    }

    func loadPoll(_ id: Int) async { _ = store(poll: try? await call("/api/polls/\(id)")) }

    func vote(_ id: Int, _ options: [Int]) async {
        do {
            let r = try await call("/api/polls/\(id)/vote", method: "POST", body: json(["optionIds": options]))
            if !store(poll: r) { await loadPoll(id) }
        } catch { fail(error) }
    }

    func addPollOptions(_ id: Int, _ texts: [String]) async {
        do { let r = try await call("/api/polls/\(id)/options", method: "POST", body: json(["options": texts])); if !store(poll: r) { await loadPoll(id) } }
        catch { fail(error) }
    }

    func lockPoll(_ id: Int) async {
        do { let r = try await call("/api/polls/\(id)/lock", method: "POST"); if !store(poll: r) { await loadPoll(id) } } catch { fail(error) }
    }

    func createPoll(group: String, question: String, options: [String], multiple: Bool, addOptions: Bool,
                    anonymous: Bool, hideResults: Bool, expires: Date?) async -> Bool {
        var body: [String: Any] = ["question": question, "options": options, "allowMultiple": multiple,
                                   "allowAddOptions": addOptions, "anonymous": anonymous, "hideVotePreview": hideResults]
        if let expires { body["expiresAt"] = Int(expires.timeIntervalSince1970 * 1000) }
        do {
            _ = try await call("/api/groups/\(enc(group))/polls", method: "POST", body: json(body))
            await reload(group)
            return true
        } catch { fail(error); return false }
    }

    // MARK: Labels

    private func apply(labels j: [String: Any]?) {
        guard let j else { return }
        labelsVersion = (j["version"] as? NSNumber)?.intValue ?? labelsVersion
        labelsRaw = j["labels"] as? [[String: Any]] ?? []
        labels = labelsRaw.map { l in
            let keys = (l["threads"] as? [[String: Any]] ?? []).compactMap { t -> String? in
                guard let k = t["kind"] as? String, let i = t["id"] as? String else { return nil }
                return "\(k):\(i)"
            }
            return ChatLabel(id: (l["id"] as? NSNumber)?.intValue ?? 0, text: l["text"] as? String ?? "",
                             color: l["color"] as? String ?? "", emoji: l["emoji"] as? String ?? "", threads: Set(keys))
        }
    }

    func loadLabels() async { apply(labels: (try? await call("/api/labels")) as? [String: Any]) }

    private func saveLabels(_ raw: [[String: Any]]) async {
        var body: [String: Any] = ["labels": raw]
        if let v = labelsVersion { body["version"] = v }
        do { apply(labels: try await call("/api/labels", method: "PUT", body: json(body)) as? [String: Any]) } catch { fail(error); await loadLabels() }
    }

    func addLabel(_ text: String) async {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        await saveLabels(labelsRaw + [["id": 0, "text": t, "color": "#0068FF", "emoji": "", "threads": [[String: Any]]()]])
    }

    func deleteLabel(_ id: Int) async {
        await saveLabels(labelsRaw.filter { ($0["id"] as? NSNumber)?.intValue != id })
    }

    func toggleLabel(_ id: Int, on chat: Chat) async {
        var raw = labelsRaw
        guard let i = raw.firstIndex(where: { ($0["id"] as? NSNumber)?.intValue == id }) else { return }
        var threads = raw[i]["threads"] as? [[String: Any]] ?? []
        if let k = threads.firstIndex(where: { ($0["id"] as? String) == chat.id && ($0["kind"] as? String) == chat.kind }) {
            threads.remove(at: k)
        } else {
            threads.append(["kind": chat.kind, "id": chat.id])
        }
        raw[i]["threads"] = threads
        await saveLabels(raw)
    }

    // MARK: Scheduled messages

    /// Sends anything that has come due. Runs while the app is open (or kept alive in the background).
    func runScheduled() async {
        while !Task.isCancelled {
            if !needsLogin {
                for item in Local.shared.scheduled where item.date <= Date() {
                    kinds[item.chatID] = item.kind
                    Local.shared.scheduled.removeAll { $0.id == item.id }
                    Notifier.shared.cancel(item.id)
                    await text(item.chatID, item.text)
                }
            }
            try? await Task.sleep(for: .seconds(10))
        }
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
                let avatar = (r["avatar"] as? String).flatMap(URL.init(string:)) ?? known?.avatar
                return Person(id: uid, name: given ?? known?.name ?? uid, avatar: avatar)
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

    /// Coalesces bursts of core events. Status is not fetched for every message;
    /// only the thread that changed is reloaded, avoiding repeated full-screen updates.
    func refreshSoon(threadID: String? = nil) async {
        if refreshInFlight { refreshAgain = true; return }
        refreshInFlight = true
        defer { refreshInFlight = false }
        var changedThread = threadID
        repeat {
            refreshAgain = false
            try? await Task.sleep(for: .milliseconds(180))
            guard !needsLogin else { return }
            await loadChats()
            if let c = current, changedThread == nil || changedThread == c.id {
                await open(c, markRead: false)
            }
            changedThread = nil
        } while refreshAgain && !Task.isCancelled
    }

    func live() async {
        while !Task.isCancelled {
            if !remote {
                if !hooked {
                    hooked = true
                    Core.shared.subscribe { [weak self] json in Task { @MainActor in await self?.handle(event: json) } }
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
