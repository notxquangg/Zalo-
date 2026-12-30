import SwiftUI

struct LocalPost: Identifiable, Codable, Hashable { var id = UUID(); var text: String; var date: Date; var hasImage = false }
struct ScheduledMsg: Identifiable, Codable, Hashable { var id = UUID(); var chatID: String; var kind: String; var chatName: String; var text: String; var date: Date }
struct BankAccount: Identifiable, Codable, Hashable { var id = UUID(); var bank: String; var number: String; var holder: String }

/// Everything that lives only on this iPhone: nicknames, private pictures, descriptions, banners,
/// posts, quick messages and saved bank accounts. Nothing here is ever sent to Zalo.
final class Local: ObservableObject {
    static let shared = Local()

    @Published var nicknames: [String: String] = Local.load("nicknames") ?? [:] { didSet { Local.save("nicknames", nicknames) } }
    @Published var notes: [String: String] = Local.load("notes") ?? [:] { didSet { Local.save("notes", notes) } }
    @Published var posts: [LocalPost] = Local.load("posts") ?? [] { didSet { Local.save("posts", posts) } }
    @Published var quick: [String] = Local.load("quick") ?? ["On my way", "Call you later", "Thank you!"] { didSet { Local.save("quick", quick) } }
    @Published var banks: [BankAccount] = Local.load("banks") ?? [] { didSet { Local.save("banks", banks) } }
    @Published var scheduled: [ScheduledMsg] = Local.load("scheduled") ?? [] { didSet { Local.save("scheduled", scheduled) } }
    /// Unsent text per chat. Deliberately not @Published: typing must never re-render the message list.
    var drafts: [String: String] = Local.load("drafts") ?? [:]
    private var draftSave: Task<Void, Never>?
    func setDraft(_ id: String, _ text: String) {
        if text.isEmpty { drafts[id] = nil } else { drafts[id] = text }
        draftSave?.cancel()
        draftSave = Task {
            try? await Task.sleep(for: .seconds(1))
            if !Task.isCancelled { Local.save("drafts", drafts) }
        }
    }
    @Published var rev = 0
    /// Per-chat appearance preferences. Photos are stored locally and never uploaded to Zalo.
    @Published var chatBackgrounds: [String: String] = Local.load("chatBackgrounds") ?? [:] {
        didSet { Local.save("chatBackgrounds", chatBackgrounds) }
    }
    /// One photo behind every chat that has no background of its own.
    @Published var generalBackground: Bool = UserDefaults.standard.bool(forKey: "local.generalBg") {
        didSet { UserDefaults.standard.set(generalBackground, forKey: "local.generalBg") }
    }

    private func chatBackgroundKey(_ id: String) -> String {
        "chat-bg-" + id.replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "\\", with: "_")
    }

    /// This chat's own photo, or the general one when it has no setting of its own.
    /// "plain" means this chat deliberately has no background.
    func chatBackground(_ id: String) -> UIImage? {
        if let key = chatBackgrounds[id] {
            return key == "plain" ? nil : image(chatBackgroundKey(id))
        }
        return generalBackground ? image("chat-bg-general") : nil
    }

    /// Drop this chat's own choice so it follows the general background again.
    func clearChatBackground(_ id: String) {
        setImage(chatBackgroundKey(id), nil)
        chatBackgrounds[id] = nil
    }

    func setGeneralBackground(_ data: Data?) {
        if let data { setImage("chat-bg-general", data); generalBackground = true }
        else { setImage("chat-bg-general", nil); generalBackground = false }
    }

    func setChatBackground(_ id: String, image data: Data?) {
        if let data {
            setImage(chatBackgroundKey(id), data)
            chatBackgrounds[id] = "photo"
        } else {
            setImage(chatBackgroundKey(id), nil)
            chatBackgrounds[id] = "plain"
        }
    }

    private var cache: [String: UIImage] = [:]
    private let dir: URL = {
        let d = URL.documentsDirectory.appending(path: "local", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }()

    private static func load<T: Decodable>(_ key: String) -> T? {
        UserDefaults.standard.data(forKey: "local." + key).flatMap { try? JSONDecoder().decode(T.self, from: $0) }
    }
    private static func save<T: Encodable>(_ key: String, _ value: T) {
        UserDefaults.standard.set(try? JSONEncoder().encode(value), forKey: "local." + key)
    }

    /// The nickname you gave someone, or their Zalo name.
    func name(_ id: String, _ fallback: String) -> String {
        let n = (nicknames[id] ?? "").trimmingCharacters(in: .whitespaces)
        return n.isEmpty ? fallback : n
    }

    func image(_ key: String) -> UIImage? {
        if let i = cache[key] { return i }
        guard let i = UIImage(contentsOfFile: dir.appending(path: key + ".jpg").path) else { return nil }
        cache[key] = i
        return i
    }
    func picture(_ id: String) -> UIImage? { image("pic-" + id) }
    func banner(_ id: String) -> UIImage? { image("banner-" + id) }

    /// Saves (or, with nil, removes) a private image. Re-encoded to stay small; never uploaded.
    func setImage(_ key: String, _ data: Data?) {
        let url = dir.appending(path: key + ".jpg")
        cache[key] = nil
        if let data, let small = Store.fit(data, maxBytes: 700_000) { try? small.write(to: url) }
        else { try? FileManager.default.removeItem(at: url) }
        rev += 1
    }

    func addPost(_ text: String, image: Data?) {
        var p = LocalPost(text: text, date: Date())
        if let image { setImage("post-" + p.id.uuidString, image); p.hasImage = true }
        posts.insert(p, at: 0)
    }
    func delete(_ p: LocalPost) {
        if p.hasImage { setImage("post-" + p.id.uuidString, nil) }
        posts.removeAll { $0.id == p.id }
    }
}

/// A private picture on top of Zalo's: your own photo > Zalo's picture > the initial.
struct Portrait: View {
    let id: String
    let name: String
    var url: URL? = nil
    var size: CGFloat = Theme.Size.avatar
    @ObservedObject var local = Local.shared

    var initial: some View {
        Text(String(name.prefix(1)).uppercased())
            .font(.system(size: size * 0.42, weight: .semibold))
            .foregroundStyle(Theme.Palette.ink2)
            .frame(width: size, height: size)
            .background(Theme.Palette.well, in: Circle())
    }

    var body: some View {
        let _ = local.rev
        Group {
            if let img = local.picture(id) {
                Image(uiImage: img).resizable().scaledToFill()
            } else if let url {
                ZStack { initial; CachedImage(url: url, maxPixel: size * 3, fill: true) }
            } else {
                initial
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay(Circle().strokeBorder(
            LinearGradient(colors: [Theme.Palette.periwinkle.opacity(0.55), Theme.Palette.seaGlass.opacity(0.45)],
                           startPoint: .topLeading, endPoint: .bottomTrailing),
            lineWidth: 1))
    }
}
