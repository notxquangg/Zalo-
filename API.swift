import SwiftUI
import ImageIO

// Talks to the Zalo core (github.com/ReptalicaReborn/zalom3ui). By default the core runs inside this
// app (see Core.swift), so there is nothing to host. A remote `zalom3ui-server` can still be used by
// setting a server URL. Login is the same as chat.zalo.me: a QR code you scan with the Zalo app.

struct Chat: Identifiable, Hashable { let id: String; var kind = "user"; var name: String; var last: String; var t: Date }
struct Msg: Identifiable { let id: String; let out: Bool; let text: String; let type: String; let url: URL?; let t: Date }
struct StickerItem: Identifiable, Hashable, Codable { let id: Int; let url: String }
struct Fail: LocalizedError { let errorDescription: String?; init(_ s: String) { errorDescription = s } }

struct Session: Equatable {
    var state = "unknown"          // logged_out · awaiting_qr_scan · logging_in · ready · disconnected · paused · unreachable
    var qr: String?                // data URL of the QR image while awaiting_qr_scan
    var name: String?
    var error: String?
    var resuming = false
    var reason: String?
}

@MainActor final class Store: ObservableObject {
    @Published var chats: [Chat] = []
    @Published var msgs: [Msg] = []
    @Published var session = Session()
    @Published var error: String?
    var current: Chat?
    private var kinds: [String: String] = [:]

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

    // MARK: Login (QR, like Zalo Web)

    private func apply(_ j: [String: Any]) {
        session = Session(state: j["state"] as? String ?? "unknown", qr: j["qrImage"] as? String, name: j["ownName"] as? String,
                          error: j["error"] as? String, resuming: j["resuming"] as? Bool ?? false,
                          reason: j["loggedOutReason"] as? String)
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
        do { apply(try await call("/api/login", method: "POST") as? [String: Any] ?? [:]) }
        catch { self.error = error.localizedDescription; return }
        for i in 0..<150 {
            try? await Task.sleep(for: .seconds(2))
            await refreshStatus()
            if session.state == "ready" { await loadChats(); return }
            if i > 2, ["logged_out", "unreachable"].contains(session.state) { return }
        }
    }

    func logout() async {
        do { try await call("/api/logout", method: "POST") } catch { self.error = error.localizedDescription }
        chats = []; msgs = []; current = nil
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
        let showsImage = ["photo", "sticker", "gif"].contains(kind ?? "") && url != nil
        if text.isEmpty && !showsImage { text = "[\(kind ?? "message")]" }
        return Msg(id: m["id"] as? String ?? UUID().uuidString, out: m["isSelf"] as? Bool ?? false, text: text,
                   type: kind ?? "text", url: url, t: Date(timeIntervalSince1970: ts / 1000))
    }

    func loadChats() async {
        do {
            let rows = try await call("/api/threads") as? [[String: Any]] ?? []
            chats = rows.compactMap { r in
                guard let id = r["id"] as? String else { return nil }
                let kind = r["kind"] as? String ?? "user"
                kinds[id] = kind
                let last = (r["lastMessage"] as? [String: Any]).map(Self.message)
                return Chat(id: id, kind: kind, name: r["name"] as? String ?? id, last: last?.text ?? "",
                            t: last?.t ?? Date(timeIntervalSince1970: 0))
            }
        } catch { self.error = error.localizedDescription }
    }

    func open(_ c: Chat, markRead: Bool = true) async {
        current = c; kinds[c.id] = c.kind
        do {
            let j = try await call(thread(c.id) + "/messages", query: [URLQueryItem(name: "limit", value: "200")]) as? [String: Any]
            msgs = (j?["messages"] as? [[String: Any]] ?? []).map(Self.message).sorted { $0.t < $1.t }
            if markRead { try await call(thread(c.id) + "/read", method: "POST") }
        } catch { self.error = error.localizedDescription }
    }

    private func reload(_ id: String) async {
        if let c = current, c.id == id { await open(c, markRead: false) }
        await loadChats()
    }

    // MARK: Sending

    func text(_ id: String, _ t: String) async {
        do { try await call(thread(id) + "/messages", method: "POST", body: json(["text": t])); await reload(id) }
        catch { self.error = error.localizedDescription }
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
        do {
            try await call(thread(id) + "/attachments", query: q, method: "POST", body: data, type: "application/octet-stream")
            await reload(id)
        } catch { self.error = error.localizedDescription }
    }

    func searchStickers(_ q: String) async -> [StickerItem] {
        do {
            let rows = try await call("/api/stickers", query: [URLQueryItem(name: "q", value: q)]) as? [[String: Any]] ?? []
            return rows.compactMap { r in
                guard let id = (r["id"] as? Int) ?? Int(r["id"] as? String ?? ""), let url = r["url"] as? String else { return nil }
                return StickerItem(id: id, url: url)
            }
        } catch { self.error = error.localizedDescription; return [] }
    }

    func sticker(_ chatID: String, _ s: StickerItem) async {
        do { try await call(thread(chatID) + "/stickers", method: "POST", body: json(["id": s.id])); await reload(chatID) }
        catch { self.error = error.localizedDescription }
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

    /// Runs on every change event from the core; refreshes at most every 0.4 s.
    func refreshSoon() async {
        guard !pending else { return }
        pending = true
        try? await Task.sleep(for: .milliseconds(400))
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
