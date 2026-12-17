import SwiftUI

struct Chat: Identifiable, Hashable { let id: String; var name: String; var last: String; var t: Date }
struct Msg: Identifiable { let id = UUID(); let out: Bool; let text: String; let type: String; let url: URL?; let t: Date }
struct Fail: LocalizedError { let errorDescription: String?; init(_ s: String) { errorDescription = s } }

@MainActor final class Store: ObservableObject {
    @Published var chats: [Chat] = []
    @Published var msgs: [Msg] = []
    @Published var error: String?
    var current: Chat?

    private func url(_ path: String) throws -> URL {
        let d = UserDefaults.standard
        let base = (d.string(forKey: "base") ?? "").trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
        guard var c = URLComponents(string: base + path), c.host != nil else { throw Fail("Set your server URL in Settings.") }
        c.queryItems = (c.queryItems ?? []) + [URLQueryItem(name: "k", value: d.string(forKey: "key") ?? "")]
        guard let u = c.url else { throw Fail("Bad server URL") }
        return u
    }

    private func call(_ path: String, body: Data? = nil, type: String = "application/json") async throws -> [String: Any] {
        var r = URLRequest(url: try url(path))
        if let body { r.httpMethod = "POST"; r.httpBody = body; r.setValue(type, forHTTPHeaderField: "content-type") }
        let (data, _) = try await URLSession.shared.data(for: r)
        let j = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        if let e = j["error"] as? Int, e != 0 { throw Fail(j["message"] as? String ?? "Zalo error \(e)") }
        return j
    }

    func loadChats() async {
        do {
            let rows = try await call("/api/chats")["data"] as? [[String: Any]] ?? []
            var seen = Set<String>(), list: [Chat] = []
            for m in rows {
                let mine = (m["src"] as? Int) == 0
                let id = String(describing: m[mine ? "to_id" : "from_id"] ?? "")
                guard !id.isEmpty, seen.insert(id).inserted else { continue }
                let name = m[mine ? "to_display_name" : "from_display_name"] as? String ?? "Zalo …\(id.suffix(4))"
                list.append(Chat(id: id, name: name, last: m["message"] as? String ?? "[\(m["type"] as? String ?? "media")]", t: Date(timeIntervalSince1970: ((m["time"] as? Double) ?? 0) / 1000)))
            }
            chats = list
        } catch { self.error = error.localizedDescription }
    }

    func open(_ c: Chat) async {
        current = c
        do {
            let rows = try await call("/api/messages?user=" + c.id)["data"] as? [[String: Any]] ?? []
            msgs = rows.reversed().map { m in
                Msg(out: (m["src"] as? Int) == 0, text: m["message"] as? String ?? "",
                    type: m["type"] as? String ?? "text", url: (m["url"] as? String).flatMap(URL.init(string:)),
                    t: Date(timeIntervalSince1970: ((m["time"] as? Double) ?? 0) / 1000))
            }
        } catch { self.error = error.localizedDescription }
    }

    private func send(_ id: String, text: String? = nil, attachment: [String: Any]? = nil) async throws {
        var b: [String: Any] = ["user_id": id]
        if let text { b["text"] = text }
        if let attachment { b["attachment"] = attachment }
        _ = try await call("/api/send", body: try JSONSerialization.data(withJSONObject: b))
        if let c = current { await open(c) }
    }

    private static func media(_ el: [String: Any]) -> [String: Any] {
        ["type": "template", "payload": ["template_type": "media", "elements": [el]]]
    }

    func text(_ id: String, _ t: String) async {
        do { try await send(id, text: t) } catch { self.error = error.localizedDescription }
    }

    func sticker(_ id: String, _ sid: String) async {
        do { try await send(id, attachment: Self.media(["media_type": "sticker", "attachment_id": sid])) }
        catch { self.error = error.localizedDescription }
    }

    /// Sends the file's original bytes. Zalo OA limits: JPG/PNG 1 MB, GIF 5 MB, PDF/DOC/DOCX 5 MB.
    /// Anything outside those limits is refused with a message, never re-encoded.
    func sendFile(_ id: String, _ input: Data, name inName: String, compress: Bool = false) async {
        var data = input, name = inName
        var ext = (name as NSString).pathExtension.lowercased()
        let fits = ["jpg", "jpeg", "png"].contains(ext) && data.count <= 1 << 20
        // Only images that Zalo would reject get re-encoded (oversize, HEIC, etc.); compliant ones go untouched.
        if compress, !fits, ["jpg", "jpeg", "png", "heic", "heif", "tiff", "bmp", "webp"].contains(ext) {
            let src = data
            guard let d = await Task.detached(priority: .userInitiated, operation: { Store.fit(src) }).value else {
                error = "Couldn't compress this image."; return
            }
            data = d; name = "photo.jpg"; ext = "jpg"
        }
        let rules: [String: (String, Int)] = ["jpg": ("image", 1), "jpeg": ("image", 1), "png": ("image", 1),
                                              "gif": ("gif", 5), "pdf": ("file", 5), "doc": ("file", 5), "docx": ("file", 5)]
        guard let (kind, mb) = rules[ext] else {
            error = "Zalo OA accepts JPG, PNG, GIF, PDF, DOC and DOCX. Nothing was converted or sent."; return
        }
        guard data.count <= mb << 20 else {
            error = "\(name) is over Zalo's \(mb) MB limit. Nothing was compressed or sent."; return
        }
        do {
            let enc = name.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "file"
            let r = try await call("/api/upload?kind=\(kind)&name=\(enc)", body: data, type: "application/octet-stream")
            let d = r["data"] as? [String: Any] ?? [:]
            if kind == "file" {
                try await send(id, attachment: ["type": "file", "payload": ["token": d["token"] as? String ?? ""]])
            } else {
                var el: [String: Any] = ["media_type": kind, "attachment_id": d["attachment_id"] as? String ?? ""]
                if kind == "gif", let s = UIImage(data: data)?.size { el["width"] = Int(s.width); el["height"] = Int(s.height) }
                try await send(id, attachment: Self.media(el))
            }
        } catch { self.error = error.localizedDescription }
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

    /// Server-sent events from the proxy's webhook; refresh on any incoming event.
    func live() async {
        while !Task.isCancelled {
            do {
                let (bytes, _) = try await URLSession.shared.bytes(for: URLRequest(url: try url("/api/events")))
                for try await l in bytes.lines where l.hasPrefix("data:") {
                    await loadChats()
                    if let c = current { await open(c) }
                }
            } catch {}
            try? await Task.sleep(for: .seconds(3))
        }
    }
}
