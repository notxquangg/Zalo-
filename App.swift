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

extension View {
    @ViewBuilder func glass(_ r: CGFloat = 28) -> some View {
        if #available(iOS 26, *) { self.glassEffect(.regular.interactive(), in: .rect(cornerRadius: r)) }
        else { self.background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: r)) }
    }
}

func stamp(_ d: Date) -> String {
    if d.timeIntervalSince1970 <= 0 { return "" }
    let c = Calendar.current
    if c.isDateInToday(d) { return d.formatted(date: .omitted, time: .shortened) }
    if c.isDateInYesterday(d) { return "Yesterday" }
    return d.formatted(date: .numeric, time: .omitted)
}

struct Avatar: View {
    let name: String
    let size: CGFloat
    var body: some View {
        Text(String(name.prefix(1)).uppercased())
            .font(.system(size: size * 0.42, weight: .semibold, design: .rounded)).foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(LinearGradient(colors: [Color(.systemGray3), Color(.systemGray)], startPoint: .top, endPoint: .bottom), in: Circle())
    }
}

struct Backdrop: View {
    @AppStorage("bgKind") var kind = "system"
    @AppStorage("bgColor") var color = Color.blue
    @AppStorage("bgRev") var rev = 0
    static var url: URL { URL.documentsDirectory.appending(path: "bg.jpg") }
    static let presets: [String: [Color]] = [
        "ocean": [.blue.opacity(0.45), .purple.opacity(0.3), .cyan.opacity(0.4)],
        "sunset": [.orange.opacity(0.5), .pink.opacity(0.4), .purple.opacity(0.35)],
        "mint": [.mint.opacity(0.5), .teal.opacity(0.35), .green.opacity(0.3)],
        "graphite": [.gray.opacity(0.5), .black.opacity(0.4), .indigo.opacity(0.3)]]
    var body: some View {
        ZStack {
            Color(.systemBackground)
            if kind == "photo", let i = UIImage(contentsOfFile: Backdrop.url.path) {
                Image(uiImage: i).resizable().scaledToFill()
            } else if kind == "color" { color.opacity(0.55) }
            else if let g = Backdrop.presets[kind] { LinearGradient(colors: g, startPoint: .topLeading, endPoint: .bottomTrailing) }
        }.clipped().ignoresSafeArea().id(rev)
    }
}

struct Root: View {
    @StateObject var s = Store()
    @State var sel = 0
    @State var path = NavigationPath()
    @State var q = ""
    @AppStorage("fontDesign") var design = "default"
    @AppStorage("fontScale") var fontScale = 3
    @AppStorage("accent") var accent = Color.blue
    var fd: Font.Design? { ["rounded": Font.Design.rounded, "serif": .serif, "mono": .monospaced][design] }
    var shown: [Chat] { q.isEmpty ? s.chats : s.chats.filter { $0.name.localizedCaseInsensitiveContains(q) } }

    var body: some View {
        Group {
            switch sel {
            case 0: chats
            case 1: Stickers(chatID: nil)
            default: Settings()
            }
        }
        .safeAreaInset(edge: .bottom) { if sel != 0 || path.isEmpty { TabBar(sel: $sel) } }
        .environmentObject(s).tint(accent)
        .fontDesign(fd).dynamicTypeSize(DynamicTypeSize.allCases[fontScale])
        .alert("Something went wrong", isPresented: Binding(get: { s.error != nil }, set: { _ in s.error = nil })) {
        } message: { Text(s.error ?? "") }
        .onChange(of: sel) { _, v in if v == 0 { Task { await s.loadChats() } } }
        .task { await s.loadChats() }
        .task { await s.live() }
    }

    var chats: some View {
        NavigationStack(path: $path) {
            List(shown) { c in
                NavigationLink(value: c) {
                    HStack(alignment: .top, spacing: 12) {
                        Avatar(name: c.name, size: 50)
                        VStack(alignment: .leading, spacing: 2) {
                            HStack {
                                Text(c.name).font(.headline).lineLimit(1)
                                Spacer()
                                Text(stamp(c.t)).font(.subheadline).foregroundStyle(.secondary)
                            }
                            Text(c.last).font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
                        }
                    }.padding(.vertical, 4)
                }.listRowBackground(Color.clear)
            }
            .listStyle(.plain).scrollContentBackground(.hidden).background(Backdrop())
            .navigationTitle("Messages")
            .searchable(text: $q)
            .navigationDestination(for: Chat.self) { ChatView(chat: $0) }
            .refreshable { await s.loadChats() }
        }
    }
}

struct TabBar: View {
    @Binding var sel: Int
    @AppStorage("tabStyle") var style = "float"
    @AppStorage("tabLabels") var labels = true
    @AppStorage("accent") var accent = Color.blue
    static let items = [("bubble.left.and.bubble.right.fill", "Chats"), ("face.smiling.inverse", "Stickers"), ("slider.horizontal.3", "Settings")]
    var row: some View {
        HStack {
            ForEach(Array(Self.items.enumerated()), id: \.offset) { i, t in
                Button { sel = i } label: {
                    VStack(spacing: 2) {
                        Image(systemName: t.0).font(.title3)
                        if labels { Text(t.1).font(.caption2) }
                    }
                    .foregroundStyle(sel == i ? accent : Color.secondary).frame(maxWidth: .infinity)
                }.buttonStyle(.plain)
            }
        }.padding(.vertical, 10).padding(.horizontal, 8)
    }
    var body: some View {
        if style == "float" { row.glass(32).padding(.horizontal, 20) }
        else { row.background(.bar) }
    }
}

struct Settings: View {
    @AppStorage("base") var base = ""
    @AppStorage("key") var key = ""
    @AppStorage("bgKind") var kind = "system"
    @AppStorage("bgColor") var bgColor = Color.blue
    @AppStorage("bgRev") var rev = 0
    @AppStorage("fontDesign") var design = "default"
    @AppStorage("fontScale") var fontScale = 3
    @AppStorage("tabStyle") var tabStyle = "float"
    @AppStorage("tabLabels") var tabLabels = true
    @AppStorage("accent") var accent = Color.blue
    @AppStorage("compress") var compress = true
    @State var bgPick: PhotosPickerItem?

    var body: some View {
        NavigationStack {
            Form {
                Section("Background") {
                    Picker("Style", selection: $kind) {
                        ForEach(["system", "ocean", "sunset", "mint", "graphite", "color", "photo"], id: \.self) {
                            Text($0 == "system" ? "Plain" : $0.capitalized).tag($0)
                        }
                    }
                    if kind == "color" { ColorPicker("Color", selection: $bgColor) }
                    if kind == "photo" { PhotosPicker("Choose photo", selection: $bgPick, matching: .images) }
                }
                Section("Font") {
                    Picker("Design", selection: $design) {
                        ForEach(["default", "rounded", "serif", "mono"], id: \.self) { Text($0.capitalized).tag($0) }
                    }
                    HStack { Text("Size"); Slider(value: Binding(get: { Double(fontScale) }, set: { fontScale = Int($0) }), in: 0...6, step: 1) }
                }
                Section("Tab bar") {
                    Picker("Style", selection: $tabStyle) { Text("Floating").tag("float"); Text("Docked").tag("dock") }
                        .pickerStyle(.segmented)
                    Toggle("Show labels", isOn: $tabLabels)
                    ColorPicker("Accent color", selection: $accent)
                }
                Section("Photos") { Toggle("Compress images Zalo would reject", isOn: $compress) }
                Section("Server") {
                    TextField("Server URL (https://…)", text: $base)
                        .textInputAutocapitalization(.never).keyboardType(.URL).autocorrectionDisabled()
                    SecureField("App key", text: $key)
                }
            }
            .scrollContentBackground(.hidden).background(Backdrop()).navigationTitle("Settings")
            .onChange(of: bgPick) { _, p in
                Task {
                    if let d = try? await p?.loadTransferable(type: Data.self), let small = Store.fit(d, maxBytes: 400_000) {
                        try? small.write(to: Backdrop.url); kind = "photo"; rev += 1
                    }
                    bgPick = nil
                }
            }
        }
    }
}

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
    var body: some View {
        VStack(spacing: 0) {
            Web(url: URL(string: "https://stickers.zaloapp.com/")!)
            VStack(alignment: .leading, spacing: 8) {
                Button("Save copied sticker ID", systemImage: "doc.on.clipboard") {
                    let t = (UIPasteboard.general.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                    if t.range(of: "^[A-Za-z0-9_-]{8,}$", options: .regularExpression) == nil { s.error = "Copy a sticker ID on the website first." }
                    else if !ids.contains(t) { saved = (ids + [t]).joined(separator: ",") }
                }
                ScrollView(.horizontal) {
                    HStack {
                        ForEach(ids, id: \.self) { id in
                            Button(String(id.prefix(6)) + "…") {
                                if let c = chatID { Task { await s.sticker(c, id); dismiss() } }
                            }
                            .buttonStyle(.bordered)
                            .contextMenu { Button("Remove", role: .destructive) { saved = ids.filter { $0 != id }.joined(separator: ",") } }
                        }
                    }
                }
            }.padding().glass(24).padding(8)
        }
    }
}

struct ChatView: View {
    let chat: Chat
    @EnvironmentObject var s: Store
    @AppStorage("compress") var compress = true
    @State var text = ""
    @State var pick: PhotosPickerItem?
    @State var photos = false
    @State var importing = false
    @State var stickers = false

    var body: some View {
        let ms = s.msgs
        ScrollView {
            LazyVStack(spacing: 2) {
                ForEach(Array(ms.enumerated()), id: \.element.id) { i, m in
                    let prev = i > 0 ? ms[i - 1] : nil
                    if m.t.timeIntervalSince1970 > 0, prev == nil || m.t.timeIntervalSince(prev!.t) > 3600 {
                        Text(m.t.formatted(date: .abbreviated, time: .shortened))
                            .font(.caption).foregroundStyle(.secondary).padding(.vertical, 8)
                    }
                    Bubble(m: m, tail: i == ms.count - 1 || ms[i + 1].out != m.out)
                        .padding(.top, prev != nil && prev!.out != m.out ? 6 : 0)
                }
                if ms.last?.out == true {
                    Text("Sent").font(.caption2).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .trailing).padding(.trailing, 4)
                }
            }.padding(.horizontal, 12)
        }
        .defaultScrollAnchor(.bottom)
        .background(Backdrop())
        .safeAreaInset(edge: .bottom) { bar }
        .navigationTitle(chat.name).navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                VStack(spacing: 1) { Avatar(name: chat.name, size: 28); Text(chat.name).font(.caption2) }
            }
        }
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
        .sheet(isPresented: $stickers) { Stickers(chatID: chat.id) }
    }

    func send() {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        text = ""
        Task { await s.text(chat.id, t) }
    }

    var bar: some View {
        HStack(alignment: .bottom, spacing: 8) {
            Menu {
                Button("Photo", systemImage: "photo") { photos = true }
                Button("File", systemImage: "paperclip") { importing = true }
                Button("Sticker", systemImage: "face.smiling") { stickers = true }
            } label: {
                Image(systemName: "plus").font(.title3.weight(.semibold)).foregroundStyle(Color.secondary)
                    .frame(width: 40, height: 40).glass(20)
            }
            HStack(alignment: .bottom) {
                TextField("Message", text: $text, axis: .vertical).lineLimit(1...5).padding(.vertical, 9)
                if !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Button(action: send) { Image(systemName: "arrow.up.circle.fill").font(.title).foregroundStyle(.tint) }
                        .padding(.bottom, 2)
                }
            }.padding(.leading, 14).padding(.trailing, 4).glass(20)
        }.padding(.horizontal, 12).padding(.vertical, 6)
    }
}

struct Bubble: View {
    let m: Msg
    let tail: Bool
    var shape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(topLeadingRadius: 18, bottomLeadingRadius: !m.out && tail ? 4 : 18,
                               bottomTrailingRadius: m.out && tail ? 4 : 18, topTrailingRadius: 18)
    }
    var isMedia: Bool { m.url != nil && ["photo", "image", "sticker", "gif"].contains(m.type) }
    var body: some View {
        Group {
            if let u = m.url, isMedia {
                AsyncImage(url: u) { $0.resizable().scaledToFit() } placeholder: { ProgressView().frame(width: 120, height: 120) }
                    .frame(maxWidth: 240)
                    .clipShape(m.type == "sticker" ? AnyShape(Rectangle()) : AnyShape(RoundedRectangle(cornerRadius: 18)))
            } else {
                content.padding(.horizontal, 14).padding(.vertical, 8)
                    .foregroundStyle(m.out ? Color.white : Color.primary)
                    .background(m.out ? Color.accentColor : Color(.systemGray5), in: shape)
            }
        }
        .frame(maxWidth: .infinity, alignment: m.out ? .trailing : .leading)
        .padding(m.out ? .leading : .trailing, 56)
    }
    @ViewBuilder var content: some View {
        if let u = m.url {
            Link(destination: u) { Label(m.text.isEmpty ? "File" : m.text, systemImage: "doc.fill") }
                .tint(m.out ? Color.white : Color.accentColor)
        } else { Text(m.text) }
    }
}
