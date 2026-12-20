import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

@main struct ZaloGlassApp: App { var body: some Scene { WindowGroup { Root() } } }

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

// Screens hide the system navigation bar (we draw glass circles instead);
// this keeps the edge-swipe-back gesture working.
extension UINavigationController: UIGestureRecognizerDelegate {
    override open func viewDidLoad() {
        super.viewDidLoad()
        interactivePopGestureRecognizer?.delegate = self
    }
    public func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        viewControllers.count > 1
    }
}

func stamp(_ d: Date) -> String {
    let c = Calendar.current
    if c.isDateInToday(d) { return d.formatted(date: .omitted, time: .shortened) }
    if c.isDateInYesterday(d) { return "Yesterday" }
    return d.formatted(date: .numeric, time: .omitted)
}

// MARK: - Root

struct Root: View {
    @StateObject var s = Store()
    @State var sel = 0
    @State var path = NavigationPath()
    @State var q = ""
    @AppStorage("base") var base = ""
    @AppStorage("fontDesign") var design = "default"
    @AppStorage("fontScale") var fontScale = 3
    @AppStorage("accent") var accent = Theme.defaultAccent
    var fd: Font.Design? { ["rounded": Font.Design.rounded, "serif": .serif, "mono": .monospaced][design] }
    var tint: Color { Theme.resolveTint(accent) }
    var shown: [Chat] { q.isEmpty ? s.chats : s.chats.filter { $0.name.localizedCaseInsensitiveContains(q) } }

    var body: some View {
        let _ = base   // re-evaluate when the server URL changes
        Group {
            if s.needsLogin {
                LoginView()
            } else {
                switch sel {
                case 0: chats
                case 1: Stickers(chatID: nil)
                default: Settings()
                }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { if !s.needsLogin, sel != 0 || path.isEmpty { NativeTabBar(sel: $sel) } }
        .environmentObject(s).tint(tint).environment(\.themeTint, tint)
        .fontDesign(fd).dynamicTypeSize(DynamicTypeSize.allCases[fontScale])
        .alert("Something went wrong", isPresented: Binding(get: { s.error != nil }, set: { _ in s.error = nil })) {
        } message: { Text(s.error ?? "") }
        .onChange(of: sel) { _, v in if v == 0 { Task { await s.loadChats() } } }
        .task { await s.boot() }
        .onChange(of: s.session.state) { _, st in if st == "ready" { Task { await s.loadChats() } } }
        .task { await s.live() }
    }

    var chats: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Space.panelGap) {
                    ScreenTitle("Messages")
                    SearchField(text: $q)
                    if !shown.isEmpty {
                        ListPanel {
                            ForEach(shown) { c in
                                NavigationLink(value: c) { ChatRow(chat: c) }
                                    .buttonStyle(PressStyle(scale: 1))
                                if c.id != shown.last?.id { RowSeparator() }
                            }
                        }
                    }
                }
                .padding(.horizontal, Theme.Space.pageList)
                .padding(.bottom, Theme.Space.scrollTail)
            }
            .scrollDismissesKeyboard(.interactively)
            .refreshable { await s.loadChats() }
            .background(Backdrop())
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Chat.self) { ChatView(chat: $0) }
        }
    }
}

/// A history list has no "current" row: every row is normal weight with a greyscale avatar.
struct ChatRow: View {
    let chat: Chat
    var body: some View {
        Row(title: chat.name, sub: chat.last) {
            Avatar(name: chat.name)
        } trailing: {
            Text(stamp(chat.t))
                .font(Theme.Typo.value)
                .foregroundStyle(Theme.Palette.ink2)
                .fixedSize()
        }
    }
}

// MARK: - Settings

struct Settings: View {
    enum Focus { case url, key }
    @AppStorage("base") var base = ""
    @AppStorage("key") var key = ""
    @AppStorage("bgKind") var kind = "system"
    @AppStorage("bgColor") var bgColor = Theme.defaultBackdropColor
    @AppStorage("bgRev") var rev = 0
    @AppStorage("fontDesign") var design = "default"
    @AppStorage("fontScale") var fontScale = 3
    @AppStorage("tabStyle") var tabStyle = "float"
    @AppStorage("tabLabels") var tabLabels = true
    @AppStorage("accent") var accent = Theme.defaultAccent
    @AppStorage("compress") var compress = true
    @State var bgPick: PhotosPickerItem?
    @FocusState var focus: Focus?
    @EnvironmentObject var s: Store

    static let backgrounds = ["system", "ocean", "sunset", "mint", "graphite", "color", "photo"]
    static let designs = ["default", "rounded", "serif", "mono"]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.panelGap) {
                ScreenTitle("Settings")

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
                    AsyncImage(url: URL(string: st.url)) { $0.resizable().scaledToFit() } placeholder: {
                        ProgressView().tint(Theme.Palette.ink2)
                    }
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

// MARK: - Chat

struct ChatView: View {
    let chat: Chat
    @EnvironmentObject var s: Store
    @Environment(\.dismiss) var dismiss
    @AppStorage("compress") var compress = true
    @State var text = ""
    @State var pick: PhotosPickerItem?
    @State var photos = false
    @State var importing = false
    @State var stickers = false
    var hasText: Bool { !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        let ms = s.msgs
        ScrollView {
            LazyVStack(spacing: Theme.Space.bubbleGap) {
                ForEach(Array(ms.enumerated()), id: \.element.id) { i, m in
                    let prev = i > 0 ? ms[i - 1] : nil
                    if m.t.timeIntervalSince1970 > 0, prev == nil || m.t.timeIntervalSince(prev!.t) > 3600 {
                        Text(m.t.formatted(date: .abbreviated, time: .shortened))
                            .font(Theme.Typo.captionTabular).foregroundStyle(Theme.Palette.ink2)
                            .padding(.vertical, Theme.Space.labelGap)
                    }
                    Bubble(m: m, tail: i == ms.count - 1 || ms[i + 1].out != m.out)
                        .padding(.top, prev != nil && prev!.out != m.out ? Theme.Space.bubbleTurnGap : 0)
                }
                if ms.last?.out == true {
                    Text("Sent").font(Theme.Typo.caption).foregroundStyle(Theme.Palette.ink2)
                        .frame(maxWidth: .infinity, alignment: .trailing).padding(.trailing, Theme.Space.sendInset)
                }
            }
            .padding(.horizontal, Theme.Space.pageList)
            .padding(.vertical, Theme.Space.labelGap)
        }
        .defaultScrollAnchor(.bottom)
        .scrollDismissesKeyboard(.interactively)
        .background(Backdrop())
        .safeAreaInset(edge: .top, spacing: 0) { topBar }
        .safeAreaInset(edge: .bottom, spacing: 0) { bar }
        .toolbar(.hidden, for: .navigationBar)
        .task { s.msgs = []; await s.open(chat) }
        .photosPicker(isPresented: $photos, selection: $pick, matching: .images)
        .onChange(of: pick) { _, p in
            guard let p else { return }
            Task {
                if let d = try? await p.loadTransferable(type: Data.self) {
                    let ext = p.supportedContentTypes.first?.preferredFilenameExtension ?? "bin"
                    await s.sendFile(chat.id, d, name: "photo." + ext, compress: compress)
                }
                pick = nil
            }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.item]) { r in
            guard case .success(let u) = r, u.startAccessingSecurityScopedResource() else { return }
            let d = try? Data(contentsOf: u)
            u.stopAccessingSecurityScopedResource()
            if let d { Task { await s.sendFile(chat.id, d, name: u.lastPathComponent, compress: compress) } }
        }
        .sheet(isPresented: $stickers) {
            Stickers(chatID: chat.id)
                .presentationCornerRadius(Theme.Radius.heroPanel)
                .presentationDragIndicator(.hidden)
                .presentationBackground(.regularMaterial)
        }
    }

    func send() {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        text = ""
        Task { await s.text(chat.id, t) }
    }

    /// Floating chrome: a glass back circle and a glass name pill, no bar background.
    var topBar: some View {
        HStack(spacing: Theme.Space.panelPair) {
            GlassCircleButton(symbol: "chevron.left", label: "Back") { dismiss() }
            Spacer(minLength: 0)
            HStack(spacing: Theme.Space.valueGap) {
                Avatar(name: chat.name, size: Theme.Size.avatarPill)
                Text(chat.name).font(Theme.Typo.pill).foregroundStyle(Theme.Palette.ink).lineLimit(1)
            }
            .padding(.horizontal, Theme.Space.pillPad)
            .frame(height: Theme.Size.control)
            .glassSurface(Capsule())
            Spacer(minLength: 0)
            Color.clear.frame(width: Theme.Size.control, height: Theme.Size.control)
        }
        .padding(.horizontal, Theme.Space.pageList)
        .padding(.top, Theme.Space.sheetTop)
    }

    /// Composer: attach circle + glass field; the send circle is the screen's one glow-filled control.
    var bar: some View {
        HStack(alignment: .bottom, spacing: Theme.Space.composerGap) {
            Menu {
                Button("Photo", systemImage: "photo") { photos = true }
                Button("File", systemImage: "paperclip") { importing = true }
                Button("Sticker", systemImage: "face.smiling") { stickers = true }
            } label: {
                GlassCircleLabel(symbol: "plus")
            }
            HStack(alignment: .bottom, spacing: Theme.Space.chipGap) {
                TextField("", text: $text, prompt: Text("Message").foregroundStyle(Theme.Palette.ink3), axis: .vertical)
                    .font(Theme.Typo.body)
                    .foregroundStyle(Theme.Palette.ink)
                    .lineLimit(1...5)
                    .padding(.vertical, Theme.Space.composerV)
                if hasText {
                    Button(action: send) {
                        Image(systemName: "arrow.up")
                            .font(.system(size: Theme.Size.glyphSend, weight: .semibold))
                            .foregroundStyle(Theme.Palette.onGlow)
                            .frame(width: Theme.Size.sendButton, height: Theme.Size.sendButton)
                            .background(Theme.Palette.glow, in: Circle())
                    }
                    .buttonStyle(PressStyle())
                    .padding(.bottom, Theme.Space.sendInset)
                    .accessibilityLabel("Send")
                    .transition(.scale.combined(with: .opacity))
                }
            }
            .padding(.leading, Theme.Space.composerLead)
            .padding(.trailing, Theme.Space.sendInset)
            .frame(minHeight: Theme.Size.control)
            .glassSurface(RoundedRectangle(cornerRadius: Theme.Radius.tile, style: .continuous))
            .animation(Theme.Motion.tabSlide, value: hasText)
        }
        .padding(.horizontal, Theme.Space.pageList)
        .padding(.bottom, Theme.Space.tabBarBottom)
    }
}

struct Bubble: View {
    let m: Msg
    let tail: Bool
    var shape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(topLeadingRadius: Theme.Radius.tile,
                               bottomLeadingRadius: !m.out && tail ? Theme.Radius.ribbon : Theme.Radius.tile,
                               bottomTrailingRadius: m.out && tail ? Theme.Radius.ribbon : Theme.Radius.tile,
                               topTrailingRadius: Theme.Radius.tile, style: .continuous)
    }
    var isMedia: Bool { m.url != nil && ["photo", "image", "sticker", "gif"].contains(m.type) }

    /// Incoming: white glass with the lit rim. Outgoing: a recessed well. No second hue.
    @ViewBuilder var fill: some View {
        if m.out {
            shape.fill(Theme.Palette.well)
        } else {
            shape.fill(Theme.Palette.glass)
                .overlay(shape.stroke(Theme.rim, lineWidth: Theme.Rim.width))
        }
    }

    var body: some View {
        Group {
            if let u = m.url, isMedia {
                AsyncImage(url: u) { $0.resizable().scaledToFit() } placeholder: {
                    ProgressView().tint(Theme.Palette.ink2)
                        .frame(width: Theme.Size.mediaPlaceholder, height: Theme.Size.mediaPlaceholder)
                }
                .frame(maxWidth: Theme.Size.mediaMax)
                .clipShape(m.type == "sticker" ? AnyShape(Rectangle()) : AnyShape(RoundedRectangle(cornerRadius: Theme.Radius.tile, style: .continuous)))
            } else {
                content
                    .font(Theme.Typo.body)
                    .foregroundStyle(Theme.Palette.ink)
                    .padding(.horizontal, Theme.Space.bubbleH).padding(.vertical, Theme.Space.bubbleV)
                    .background { fill }
            }
        }
        .frame(maxWidth: .infinity, alignment: m.out ? .trailing : .leading)
        .padding(m.out ? .leading : .trailing, Theme.Space.bubbleInset)
    }

    @ViewBuilder var content: some View {
        if let u = m.url {
            Link(destination: u) { Label(m.text.isEmpty ? "File" : m.text, systemImage: "doc") }
                .tint(Theme.Palette.ink)
        } else { Text(m.text) }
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
