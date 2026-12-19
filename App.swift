import SwiftUI
import PhotosUI
import WebKit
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
    @AppStorage("fontDesign") var design = "default"
    @AppStorage("fontScale") var fontScale = 3
    @AppStorage("accent") var accent = Theme.defaultAccent
    var fd: Font.Design? { ["rounded": Font.Design.rounded, "serif": .serif, "mono": .monospaced][design] }
    var tint: Color { Theme.resolveTint(accent) }
    var shown: [Chat] { q.isEmpty ? s.chats : s.chats.filter { $0.name.localizedCaseInsensitiveContains(q) } }

    var body: some View {
        Group {
            switch sel {
            case 0: chats
            case 1: Stickers(chatID: nil)
            default: Settings()
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { if sel != 0 || path.isEmpty { NativeTabBar(sel: $sel) } }
        .environmentObject(s).tint(tint).environment(\.themeTint, tint)
        .fontDesign(fd).dynamicTypeSize(DynamicTypeSize.allCases[fontScale])
        .alert("Something went wrong", isPresented: Binding(get: { s.error != nil }, set: { _ in s.error = nil })) {
        } message: { Text(s.error ?? "") }
        .onChange(of: sel) { _, v in if v == 0 { Task { await s.loadChats() } } }
        .task { await s.loadChats() }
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
                    toggleRow("photo.badge.arrow.down", "Compress images Zalo would reject", isOn: $compress)
                }

                group("Server") {
                    FieldRow(symbol: "link", title: "Server URL") {
                        TextField("", text: $base, prompt: Text("https://…").foregroundStyle(Theme.Palette.ink3))
                            .multilineTextAlignment(.trailing)
                            .font(Theme.Typo.body)
                            .foregroundStyle(focus == .url ? Theme.Palette.ink : Theme.Palette.ink2)
                            .focused($focus, equals: .url)
                            .textInputAutocapitalization(.never).keyboardType(.URL).autocorrectionDisabled()
                    }
                    RowSeparator()
                    FieldRow(symbol: "key", title: "App key") {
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

struct Web: UIViewRepresentable {
    let url: URL
    func makeUIView(context: Context) -> WKWebView { let w = WKWebView(); w.load(URLRequest(url: url)); return w }
    func updateUIView(_ v: WKWebView, context: Context) {}
}

/// Browse stickers.zaloapp.com, copy a sticker ID there, tap "Save copied ID", then tap a saved sticker to send it.
struct Stickers: View {
    var chatID: String?
    @EnvironmentObject var s: Store
    @AppStorage("stickers") var saved = ""
    @Environment(\.dismiss) var dismiss
    var ids: [String] { saved.split(separator: ",").map(String.init) }
    var inSheet: Bool { chatID != nil }
    var webShape: RoundedRectangle { RoundedRectangle(cornerRadius: Theme.Radius.panel, style: .continuous) }

    var body: some View {
        VStack(spacing: Theme.Space.panelGap) {
            if inSheet {
                Capsule().fill(Theme.Palette.ink3)
                    .frame(width: Theme.Size.grabber.width, height: Theme.Size.grabber.height)
                    .padding(.top, Theme.Space.sheetTop)
            } else {
                ScreenTitle("Stickers")
            }
            Web(url: URL(string: "https://stickers.zaloapp.com/")!)
                .clipShape(webShape)
                .litEdge(webShape)
            VStack(alignment: .leading, spacing: Theme.Space.labelGap) {
                SectionLabel("Saved stickers")
                savedPanel
            }
        }
        .padding(.horizontal, Theme.Space.pageList)
        .padding(.bottom, inSheet ? Theme.Space.pageList : Theme.Space.panelGap)
        .background { if !inSheet { Backdrop() } }
    }

    var savedPanel: some View {
        VStack(alignment: .leading, spacing: Theme.Space.panelPair) {
            if ids.isEmpty {
                Text("Copy a sticker ID on the website, then save it here.")
                    .font(Theme.Typo.note).foregroundStyle(Theme.Palette.ink2)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Theme.Space.chipGap) {
                        ForEach(ids, id: \.self) { id in
                            Button {
                                if let c = chatID { Task { await s.sticker(c, id); dismiss() } }
                            } label: { Chip(text: String(id.prefix(6)) + "…") }
                            .buttonStyle(PressStyle())
                            .contextMenu { Button("Remove", role: .destructive) { saved = ids.filter { $0 != id }.joined(separator: ",") } }
                        }
                    }
                }
            }
            PrimaryCapsuleButton(title: "Save copied sticker ID", symbol: "doc.on.clipboard", action: saveCopied)
        }
        .padding(Theme.Space.panelPad)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassSurface(RoundedRectangle(cornerRadius: Theme.Radius.panel, style: .continuous))
    }

    func saveCopied() {
        let t = (UIPasteboard.general.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if t.range(of: "^[A-Za-z0-9_-]{8,}$", options: .regularExpression) == nil { s.error = "Copy a sticker ID on the website first." }
        else if !ids.contains(t) { saved = (ids + [t]).joined(separator: ",") }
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
