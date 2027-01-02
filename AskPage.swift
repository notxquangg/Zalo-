import SwiftUI

// The + menu has two pages: the grid, and "Ask", where you type what you want.

typealias AttachItem = (symbol: String, title: String, action: () -> Void)

enum AskCommand {
    /// The message offered for each item, and other phrasings (English and Vietnamese without accents, split by "|").
    private static let phrases: [String: (message: String, words: String)] = [
        "Photo or video": ("Send a photo/video", "photo|video|picture|pic|image|gallery|camera roll|photo library|album|anh|hinh|hinh anh|buc anh|thu vien"),
        "Camera": ("Open the camera", "camera|selfie|take photo|take picture|take pic|snap|shoot|record video|chup|chup anh|chup hinh|may anh|quay video|quay phim"),
        "Document": ("Send a document", "document|file|pdf|attachment|spreadsheet|tai lieu|tep|van ban"),
        "My Documents": ("Open My Documents", "my documents|my files|cloud|saved files|saved messages|cloud cua toi|tai lieu cua toi"),
        "Sticker": ("Send a sticker", "sticker|stickers library|nhan dan|hinh dan"),
        "Cutout sticker": ("Make a cutout sticker", "cutout|cut out sticker|custom sticker|tach nen|cat hinh"),
        "Paste image": ("Paste an image", "paste|clipboard|dan anh|dan hinh"),
        "Location": ("Send my location", "location|where am i|where i am|my address|map|gps|vi tri|dia chi|toa do"),
        "Poll": ("Create a poll", "poll|vote|survey|binh chon|khao sat|bieu quyet"),
        "Reminder": ("Set a reminder", "reminder|remind|alarm|appointment|nhac hen|nhac nho|lich hen|nhac toi"),
        "Quick messages": ("Send a quick message", "quick|quick reply|canned|template|tin nhan nhanh|mau tin"),
        "Name card": ("Send a name card", "name card|contact|business card|share friend|danh thiep|lien he"),
        "Bank account": ("Send my bank account", "bank|account number|payment info|pay me|stk|so tai khoan|tai khoan|ngan hang|chuyen khoan"),
        "GIF": ("Send a GIF", "gif|animation|anh dong"),
        "Doodle": ("Send a doodle", "doodle|sketch|draw something|scribble|handwriting|ve tay|ve nguech ngoac"),
        "Font style": ("Change font style", "font|text style|bold|italic|kieu chu|phong chu"),
        "Voice message": ("Record a voice message", "voice|voice message|voice note|audio|record|microphone|mic|ghi am|thu am|tin nhan thoai"),
        "Send later": ("Send later", "later|schedule|send tomorrow|delay send|hen gio|gui sau|hen gui"),
        "Scheduled messages": ("Show scheduled messages", "scheduled|scheduled messages|pending messages|queue|tin da hen|lich gui"),
        "Chat info": ("Show chat info", "info|chat info|details|profile|chat settings|members|thong tin|thanh vien"),
        "Pin": ("Pin this chat", "pin|pin chat|keep on top|ghim"),
        "Unpin": ("Unpin this chat", "unpin|remove pin|bo ghim"),
        "Mute": ("Mute this chat", "mute|silence|stop notifications|notifications off|tat thong bao|tat tieng"),
        "Unmute": ("Unmute this chat", "unmute|notifications on|bat thong bao|bat tieng"),
        "Mark as unread": ("Mark as unread", "unread|mark unread|read later|chua doc"),
        "Export chat": ("Export this chat", "export|save chat|backup chat|download chat|xuat tin nhan|luu tro chuyen"),
        "Chat background": ("Change chat background", "background|wallpaper|theme|hinh nen|anh nen"),
        "Plain background": ("Use a plain background", "plain background|no wallpaper|remove background|xoa hinh nen"),
        "General background": ("Use the general background", "general background|default background|reset background|nen mac dinh"),
        "Delete conversation": ("Delete this conversation", "delete conversation|delete chat|remove chat|clear chat|xoa tro chuyen|xoa hoi thoai|xoa chat"),
    ]

    static func message(_ title: String) -> String { phrases[title]?.message ?? title }

    /// Lowercase words without accents: "Gửi ẢNH!" becomes ["gui", "anh"].
    private static func words(_ text: String) -> [String] {
        text.lowercased().replacingOccurrences(of: "đ", with: "d")
            .folding(options: .diacriticInsensitive, locale: Locale(identifier: "en_US"))
            .split { !$0.isLetter && !$0.isNumber }.map(String.init)
    }

    /// Same word, a plural, or one typo (wrong, missing, extra or swapped letter) in a word of 5+ letters.
    private static func same(_ typed: String, _ word: String) -> Bool {
        if typed == word || typed == word + "s" { return true }
        let a = Array(typed), b = Array(word)
        guard b.count >= 5, abs(a.count - b.count) <= 1 else { return false }
        var i = 0
        while i < min(a.count, b.count), a[i] == b[i] { i += 1 }
        if a.count == b.count {
            if a.dropFirst(i + 1) == b.dropFirst(i + 1) { return true }
            return i + 1 < a.count && a[i] == b[i + 1] && a[i + 1] == b[i] && a.dropFirst(i + 2) == b.dropFirst(i + 2)
        }
        return a.count > b.count ? a.dropFirst(i + 1) == b.dropFirst(i) : a.dropFirst(i) == b.dropFirst(i + 1)
    }

    /// The item whose phrase fits best. Word order and extra words ("can you…", "please") don't matter.
    static func match(_ text: String, in items: [AttachItem]) -> AttachItem? {
        let typed = words(text)
        guard !typed.isEmpty, typed.count <= 10 else { return nil }
        if let exact = items.first(where: { words(message($0.title)) == typed }) { return exact }
        // Card requests ("draw a fox", "how far is…", "500k, 4 people") are not commands.
        let line = typed.joined(separator: " ")
        let starts = ["plot ", "graph ", "how far", "what time", "distance ", "khoang cach", "may gio"]
        if starts.contains(where: { line.hasPrefix($0) }) { return nil }
        if let c = text.trimmingCharacters(in: .whitespaces).first, c.isNumber || "$€£¥#".contains(c) { return nil }
        if typed[0] == "draw" || typed[0] == "ve", !["draw something", "ve tay", "ve nguech ngoac"].contains(line) { return nil }
        var best: (item: AttachItem, count: Int, length: Int)?
        for item in items {
            for phrase in (phrases[item.title]?.words ?? "").split(separator: "|") {
                let need = phrase.split(separator: " ").map(String.init)
                guard need.allSatisfy({ w in typed.contains { same($0, w) } }) else { continue }
                // More words beat fewer ("cutout sticker" over "sticker"), then longer ones.
                if best == nil || (need.count, phrase.count) > (best!.count, best!.length) {
                    best = (item, need.count, phrase.count)
                }
            }
        }
        return best?.item
    }
}

struct AttachMenu: View {
    let items: [AttachItem]
    /// Chat features that are only on the Ask page.
    let extras: [AttachItem]
    let sendPhoto: (Data) -> Void
    let sendVideo: (URL) -> Void
    @State private var asking = false
    @State private var detent = PresentationDetent.medium

    var body: some View {
        VStack(spacing: Theme.Space.panelGap) {
            Grabber()
            Picker("Page", selection: $asking) { Text("Menu").tag(false); Text("Ask").tag(true) }
                .pickerStyle(.segmented)
                .padding(.horizontal, Theme.Space.pageList)
            if asking {
                SmartCardPage(commands: items + extras, sendPhoto: sendPhoto, sendVideo: sendVideo)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            } else {
                AttachGrid(items: items)
                    .transition(.move(edge: .leading).combined(with: .opacity))
                    // Swipe left on the grid for the Ask page.
                    .simultaneousGesture(DragGesture(minimumDistance: 40).onEnded { g in
                        if g.translation.width < -60, abs(g.translation.height) < 40 { asking = true }
                    })
            }
        }
        .animation(.snappy, value: asking)
        .onChange(of: asking) { _, on in detent = on ? .large : .medium }
        .presentationDetents([.medium, .large], selection: $detent)
    }
}
