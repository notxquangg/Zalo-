import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

@main struct ZaloPlusApp: App {
    init() { Notifier.shared.setup() }
    var body: some Scene { WindowGroup { Root() } }
}

// Lets Color live in @AppStorage
extension Color: RawRepresentable {
    public init?(rawValue: String) {
        let p = rawValue.split(separator: ",").compactMap { Double($0) }
        guard p.count == 3 else { return nil }
        self = Color(red: p[0], green: p[1], blue: p[2])
    }
    public var rawValue: String {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(self).getRed(&r, green: &g, blue: &b, alpha: &a)
        return "\(r),\(g),\(b)"
    }
}

func stamp(_ d: Date) -> String {
    if d.timeIntervalSince1970 <= 0 { return "" }
    let c = Calendar.current
    if c.isDateInToday(d) { return d.formatted(date: .omitted, time: .shortened) }
    if c.isDateInYesterday(d) { return "Yesterday" }
    return d.formatted(date: .numeric, time: .omitted)
}

// MARK: - Root

// MARK: - Settings

struct Settings: View {
    enum Focus { case url, key }
    @AppStorage("base") var base = ""
    @AppStorage("key") var key = ""
    @AppStorage("bgKind") var kind = "system"
    @AppStorage("bgColor") var bgColor = Theme.defaultBackdropColor
    @AppStorage("bgRev") var rev = 0
    @AppStorage("appearance") var appearance = "system"
    @ObservedObject var local = Local.shared
    @State var chatBgPick: PhotosPickerItem?
    @AppStorage("fontDesign") var design = "default"
    @AppStorage("fontScale") var fontScale = 3
    @AppStorage("tabStyle") var tabStyle = "float"
    @AppStorage("tabLabels") var tabLabels = true
    @AppStorage("accent") var accent = Theme.defaultAccent
    @AppStorage("compress") var compress = true
    @AppStorage("keepAlive") var keepAlive = false
    @AppStorage("readReceipts") var readReceipts = true
    @AppStorage("sendTyping") var sendTyping = true
    @State var bgPick: PhotosPickerItem?
    @FocusState var focus: Focus?
    @EnvironmentObject var s: Store

    var syncLine: String {
        if let e = s.sync.error { return e }
        if s.syncActive { return s.sync.detail.isEmpty ? "Syncing… \(s.sync.progress)%" : "\(s.sync.progress)% · \(s.sync.detail)" }
        return "Copy older messages from the Zalo app on your phone"
    }

    static let backgrounds = ["system", "ocean", "sunset", "mint", "graphite", "lilac", "seaGlass", "dusk", "color", "photo"]
    static let designs = ["default", "rounded", "serif", "mono"]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.panelGap) {
                ScreenTitle("Settings")

                group("Appearance") {
                    menuRow("circle.lefthalf.filled", "Mode", value: appearance.capitalized) {
                        Picker("Mode", selection: $appearance) {
                            Text("System").tag("system")
                            Text("Light").tag("light")
                            Text("Dark").tag("dark")
                        }
                    }
                }

                group("Background") {
                    menuRow("photo.on.rectangle", "Style", value: kind == "system" ? "Plain" : kind.capitalized) {
                        Picker("Style", selection: $kind) {
                            ForEach(Self.backgrounds, id: \.self) { Text($0 == "system" ? "Plain" : $0.capitalized).tag($0) }
                        }
                    }
                    if kind == "color" {
                        RowSeparator()
                        Row(title: "Color") { RowGlyph(symbol: "paintbrush") } trailing: {
                            ColorPicker("Color", selection: $bgColor).labelsHidden()
                        }
                    }
                    if kind == "photo" {
                        RowSeparator()
                        PhotosPicker(selection: $bgPick, matching: .images) {
                            Row(title: "Choose photo") { RowGlyph(symbol: "photo") } trailing: { ChevronGlyph() }
                        }
                        .buttonStyle(PressStyle(scale: 1))
                    }
                }

                group("Chat backgrounds") {
                    PhotosPicker(selection: $chatBgPick, matching: .images) {
                        Row(title: "General background",
                            sub: local.generalBackground ? "Behind chats without a custom background" : "One photo for chats without their own background") {
                            RowGlyph(symbol: "photo.on.rectangle")
                        } trailing: { ChevronGlyph() }
                    }
                    .buttonStyle(PressStyle(scale: 1))
                    if local.generalBackground {
                        RowSeparator()
                        Button { local.setGeneralBackground(nil) } label: {
                            Row(title: "Remove general background") { RowGlyph(symbol: "rectangle") } trailing: { ChevronGlyph() }
                        }
                        .buttonStyle(PressStyle(scale: 1))
                    }
                }

                group("Font") {
                    menuRow("textformat", "Design", value: design.capitalized) {
                        Picker("Design", selection: $design) {
                            ForEach(Self.designs, id: \.self) { Text($0.capitalized).tag($0) }
                        }
                    }
                    RowSeparator()
                    Row(title: "Size") { RowGlyph(symbol: "textformat.size") } trailing: {
                        Slider(value: Binding(get: { Double(fontScale) }, set: { fontScale = Int($0) }), in: 0...6, step: 1)
                            .frame(width: Theme.Size.sliderWidth)
                    }
                }

                group("Tab bar") {
                    menuRow("dock.rectangle", "Style", value: tabStyle == "float" ? "Floating" : "Docked") {
                        Picker("Style", selection: $tabStyle) {
                            Text("Floating").tag("float")
                            Text("Docked").tag("dock")
                        }
                    }
                    RowSeparator()
                    toggleRow("character.textbox", "Show labels", isOn: $tabLabels)
                    RowSeparator()
                    Row(title: "Accent color") { RowGlyph(symbol: "paintpalette") } trailing: {
                        ColorPicker("Accent color", selection: $accent).labelsHidden()
                    }
                }

                group("Photos") {
                    toggleRow("photo.badge.arrow.down", "Compress photos over 4 MB, convert HEIC", isOn: $compress)
                }

                group("Notifications") {
                    Button { Task { await Notifier.shared.ask() } } label: {
                        Row(title: "Allow notifications", sub: "A banner for each new message while the app is running") {
                            RowGlyph(symbol: "bell.badge")
                        } trailing: { ChevronGlyph() }
                    }
                    .buttonStyle(PressStyle(scale: 1))
                    RowSeparator()
                    toggleRow("antenna.radiowaves.left.and.right", "Stay connected in the background (uses more battery)", isOn: $keepAlive)
                }
                .onChange(of: keepAlive) { _, v in KeepAlive.shared.set(v) }

                group("Privacy") {
                    toggleRow("eye", "Let people see when I've read their messages (restart the app to apply)", isOn: $readReceipts)
                    RowSeparator()
                    toggleRow("ellipsis.bubble", "Let people see when I'm typing", isOn: $sendTyping)
                }

                group("Sync") {
                    Button { Task { await s.startSync() } } label: {
                        Row(title: "Sync messages", sub: syncLine) { RowGlyph(symbol: "arrow.triangle.2.circlepath") } trailing: { ChevronGlyph() }
                    }
                    .buttonStyle(PressStyle(scale: 1))
                }

                group("Account") {
                    Row(title: s.session.name ?? "Zalo account",
                        sub: s.session.state == "ready" ? "Connected" : s.session.state.replacingOccurrences(of: "_", with: " ").capitalized) {
                        RowGlyph(symbol: "person.crop.circle")
                    }
                    RowSeparator()
                    Button { Task { await s.logout() } } label: {
                        Row(title: "Log out of Zalo") { RowGlyph(symbol: "rectangle.portrait.and.arrow.right") } trailing: { ChevronGlyph() }
                    }
                    .buttonStyle(PressStyle(scale: 1))
                }

                group("Remote server (optional)") {
                    FieldRow(symbol: "link", title: "Server URL") {
                        TextField("", text: $base, prompt: Text("https://…").foregroundStyle(Theme.Palette.ink3))
                            .multilineTextAlignment(.trailing)
                            .font(Theme.Typo.body)
                            .foregroundStyle(focus == .url ? Theme.Palette.ink : Theme.Palette.ink2)
                            .focused($focus, equals: .url)
                            .textInputAutocapitalization(.never).keyboardType(.URL).autocorrectionDisabled()
                    }
                    RowSeparator()
                    FieldRow(symbol: "key", title: "Access token") {
                        SecureField("", text: $key, prompt: Text("Required").foregroundStyle(Theme.Palette.ink3))
                            .multilineTextAlignment(.trailing)
                            .font(Theme.Typo.body)
                            .foregroundStyle(focus == .key ? Theme.Palette.ink : Theme.Palette.ink2)
                            .focused($focus, equals: .key)
                    }
                }
            }
            .padding(.horizontal, Theme.Space.pageList)
            .padding(.bottom, Theme.Space.scrollTail)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Backdrop())
        .onChange(of: bgPick) { _, p in
            Task {
                if let d = try? await p?.loadTransferable(type: Data.self), let small = Store.fit(d, maxBytes: 400_000) {
                    try? small.write(to: Backdrop.url); kind = "photo"; rev += 1
                }
                bgPick = nil
            }
        }
        .onChange(of: chatBgPick) { _, p in
            Task {
                if let data = try? await p?.loadTransferable(type: Data.self) {
                    local.setGeneralBackground(data)
                }
                chatBgPick = nil
            }
        }
    }

    /// A 15pt grey label over a list panel.
    func group<C: View>(_ title: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.labelGap) {
            SectionLabel(title)
            ListPanel { content() }
        }
    }

    func menuRow<M: View>(_ symbol: String, _ title: String, value: String, @ViewBuilder options: () -> M) -> some View {
        Row(title: title) { RowGlyph(symbol: symbol) } trailing: {
            Menu { options() } label: { MenuValue(text: value) }
        }
    }

    /// Switches are ink, not amber: the single tint stays for selection.
    func toggleRow(_ symbol: String, _ title: String, isOn: Binding<Bool>) -> some View {
        Row(title: title, titleLines: 2) { RowGlyph(symbol: symbol) } trailing: {
            Toggle(title, isOn: isOn).labelsHidden().tint(Theme.Palette.ink)
        }
    }
}

// MARK: - Stickers

/// Searches Zalo's own sticker catalogue through the server. Tap one to send it (inside a chat).
struct Stickers: View {
    var chatID: String?
    @EnvironmentObject var s: Store
    @AppStorage("recentStickers") var recentRaw = ""
    @Environment(\.dismiss) var dismiss
    @State var q = ""
    @State var results: [StickerItem] = []
    @State var searched = false
    var inSheet: Bool { chatID != nil }
    var recent: [StickerItem] { (try? JSONDecoder().decode([StickerItem].self, from: Data(recentRaw.utf8))) ?? [] }
    let cols = [GridItem(.adaptive(minimum: 84), spacing: Theme.Space.panelPair)]

    var body: some View {
        VStack(spacing: Theme.Space.panelGap) {
            if inSheet {
                Capsule().fill(Theme.Palette.ink3)
                    .frame(width: Theme.Size.grabber.width, height: Theme.Size.grabber.height)
                    .padding(.top, Theme.Space.sheetTop)
            } else {
                ScreenTitle("Stickers")
            }
            SearchField(text: $q, prompt: "Search stickers")
                .submitLabel(.search)
                .onSubmit { Task { await search() } }
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Space.labelGap) {
                    if !results.isEmpty {
                        SectionLabel("Results")
                        grid(results)
                    } else if searched {
                        Text("No stickers found.").font(Theme.Typo.note).foregroundStyle(Theme.Palette.ink2)
                    } else if !recent.isEmpty {
                        SectionLabel("Recent")
                        grid(recent)
                    } else {
                        Text(inSheet ? "Type a word, like “hello” or “love”, and search."
                                     : "Search for stickers here. To send one, open a chat and tap + then Sticker.")
                            .font(Theme.Typo.note).foregroundStyle(Theme.Palette.ink2)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .padding(.horizontal, Theme.Space.pageList)
        .padding(.bottom, inSheet ? Theme.Space.pageList : Theme.Space.panelGap)
        .background { if !inSheet { Backdrop() } }
        .onChange(of: q) { _, v in if v.isEmpty { results = []; searched = false } }
    }

    func grid(_ items: [StickerItem]) -> some View {
        LazyVGrid(columns: cols, spacing: Theme.Space.panelPair) {
            ForEach(items) { st in
                Button { pick(st) } label: {
                    CachedImage(url: URL(string: st.url), maxPixel: 300)
                        .frame(height: 84)
                }
                .buttonStyle(PressStyle())
            }
        }
        .padding(Theme.Space.panelPad)
        .glassSurface(RoundedRectangle(cornerRadius: Theme.Radius.panel, style: .continuous))
    }

    func search() async {
        let t = q.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        results = await s.searchStickers(t)
        searched = true
    }

    func pick(_ st: StickerItem) {
        guard let c = chatID else { s.error = "Open a chat and tap + then Sticker to send one."; return }
        var r = recent.filter { $0.id != st.id }
        r.insert(st, at: 0)
        recentRaw = String(data: (try? JSONEncoder().encode(Array(r.prefix(18)))) ?? Data(), encoding: .utf8) ?? ""
        Task { await s.sticker(c, st); dismiss() }
    }
}

// MARK: - Login (QR, like chat.zalo.me)

func qrImage(_ dataURL: String?) -> UIImage? {
    guard let u = dataURL, let comma = u.firstIndex(of: ","),
          let d = Data(base64Encoded: String(u[u.index(after: comma)...])) else { return nil }
    return UIImage(data: d)
}

struct LoginView: View {
    @EnvironmentObject var s: Store
    @AppStorage("base") var base = ""
    @AppStorage("key") var key = ""
    @State var editing = false
    var showServer: Bool { editing || s.session.state == "unreachable" }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.panelGap) {
                ScreenTitle("Log in")
                qrPanel
                if showServer { serverPanel }
            }
            .padding(.horizontal, Theme.Space.pageList)
            .padding(.bottom, Theme.Space.scrollTail)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Backdrop())
        .task { await s.refreshStatus() }
    }

    var serverPanel: some View {
        VStack(alignment: .leading, spacing: Theme.Space.labelGap) {
            SectionLabel("Remote server (optional)")
            ListPanel {
                FieldRow(symbol: "link", title: "Server URL") {
                    TextField("", text: $base, prompt: Text("https://…").foregroundStyle(Theme.Palette.ink3))
                        .multilineTextAlignment(.trailing).font(Theme.Typo.body).foregroundStyle(Theme.Palette.ink)
                        .textInputAutocapitalization(.never).keyboardType(.URL).autocorrectionDisabled()
                }
                RowSeparator()
                FieldRow(symbol: "key", title: "Access token") {
                    SecureField("", text: $key, prompt: Text("Required").foregroundStyle(Theme.Palette.ink3))
                        .multilineTextAlignment(.trailing).font(Theme.Typo.body).foregroundStyle(Theme.Palette.ink)
                }
            }
            PrimaryCapsuleButton(title: "Use this server", symbol: "link") { Task { await s.refreshStatus() } }
        }
    }

    @ViewBuilder var qrPanel: some View {
        let st = s.session
        GlassPanel(radius: Theme.Radius.heroPanel) {
            VStack(alignment: .leading, spacing: Theme.Space.panelPair) {
                if let img = qrImage(st.qr), st.state == "awaiting_qr_scan" {
                    Image(uiImage: img).interpolation(.none).resizable().scaledToFit()
                        .padding(Theme.Space.panelPad)
                        .background(Color.white, in: RoundedRectangle(cornerRadius: Theme.Radius.tile, style: .continuous))
                        .frame(maxWidth: 300).frame(maxWidth: .infinity)
                    Text("Scan with Zalo").font(Theme.Typo.statement).foregroundStyle(Theme.Palette.ink)
                    Text("On another phone, open Zalo and tap the QR icon next to search. Zalo only accepts a live scan, not a saved picture.")
                        .font(Theme.Typo.note).foregroundStyle(Theme.Palette.ink2)
                    ShareLink(item: Image(uiImage: img), preview: SharePreview("Zalo login QR", image: Image(uiImage: img))) {
                        Label("Send code to another phone", systemImage: "square.and.arrow.up")
                            .font(Theme.Typo.body).foregroundStyle(Theme.Palette.ink)
                    }
                } else if st.state == "logging_in" {
                    ProgressView().tint(Theme.Palette.ink2)
                    Text("Logging in…").font(Theme.Typo.statement).foregroundStyle(Theme.Palette.ink)
                    Text("Confirm on your phone if Zalo asks.").font(Theme.Typo.note).foregroundStyle(Theme.Palette.ink2)
                } else if st.state == "unreachable" || st.state == "unknown" {
                    Text(st.state == "unknown" ? "Connecting…" : "Can't reach the server").font(Theme.Typo.statement).foregroundStyle(Theme.Palette.ink)
                    if let e = st.error { Text(e).font(Theme.Typo.note).foregroundStyle(Theme.Palette.error) }
                } else {
                    Text("Log in to Zalo").font(Theme.Typo.statement).foregroundStyle(Theme.Palette.ink)
                    Text(st.reason == "elsewhere" ? "Zalo logged you out because another device took over. Scan a new code to come back."
                         : st.reason == "expired" ? "Your saved session expired. Scan a new code."
                         : "You'll get a QR code to scan with the Zalo app, the same way you log in to chat.zalo.me.")
                        .font(Theme.Typo.note).foregroundStyle(Theme.Palette.ink2)
                    if let e = st.error { Text(e).font(Theme.Typo.note).foregroundStyle(Theme.Palette.error) }
                    PrimaryCapsuleButton(title: "Get QR code", symbol: "qrcode") { Task { await s.startLogin() } }
                }
                if !showServer {
                    Button("Use a remote server instead") { editing = true }
                        .font(Theme.Typo.note).foregroundStyle(Theme.Palette.ink2)
                }
            }
            .padding(Theme.Space.panelPad)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
