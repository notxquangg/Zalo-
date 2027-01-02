import SwiftUI
import Translation
import PhotosUI
import PencilKit
import Vision
import CoreImage
import AVFoundation
import UniformTypeIdentifiers

// MARK: - Voice

/// Records a Zalo voice message (AAC in an .m4a, the format the core sends natively).
final class Recorder: NSObject, ObservableObject {
    @Published var active = false
    @Published var seconds = 0
    private var rec: AVAudioRecorder?
    private var timer: Timer?
    private let file = FileManager.default.temporaryDirectory.appending(path: "voice.m4a")

    func start(_ done: @escaping (Bool) -> Void) {
        AVAudioApplication.requestRecordPermission { granted in
            DispatchQueue.main.async { done(granted && self.begin()) }
        }
    }

    private func begin() -> Bool {
        Audio.prepare()
        try? FileManager.default.removeItem(at: file)
        let settings: [String: Any] = [AVFormatIDKey: Int(kAudioFormatMPEG4AAC), AVSampleRateKey: 44100,
                                       AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: 64000]
        guard let r = try? AVAudioRecorder(url: file, settings: settings), r.record() else { return false }
        rec = r; seconds = 0; active = true
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.seconds += 1 }
        return true
    }

    /// Stops and returns the file, or nil if it was shorter than a second.
    func finish() -> URL? {
        timer?.invalidate(); rec?.stop(); active = false
        return seconds >= 1 ? file : nil
    }

    func cancel() {
        timer?.invalidate(); rec?.stop(); active = false
        try? FileManager.default.removeItem(at: file)
    }
}

/// Plays voice messages; one at a time.
final class VoicePlayer: ObservableObject {
    static let shared = VoicePlayer()
    @Published var playing: String?
    private var player: AVPlayer?
    private var observer: NSObjectProtocol?

    func toggle(_ id: String, _ url: URL) {
        if playing == id { player?.pause(); playing = nil; return }
        Audio.prepare()
        let item = AVPlayerItem(url: url)
        player = AVPlayer(playerItem: item)
        player?.play()
        playing = id
        if let o = observer { NotificationCenter.default.removeObserver(o) }
        observer = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main) { [weak self] _ in
            self?.playing = nil
        }
    }
}

// MARK: - Helpers: font styles, sticker cutouts, doodles

/// Unicode lookalike alphabets: styled text that shows the same in every chat app.
enum FontStyle: String, CaseIterable, Identifiable {
    case bold = "Bold", italic = "Italic", boldItalic = "Bold italic", script = "Script", mono = "Monospace", sans = "Sans bold"
    var id: String { rawValue }

    var bases: (UInt32, UInt32, UInt32?) {
        switch self {
        case .bold: return (0x1D400, 0x1D41A, 0x1D7CE)
        case .italic: return (0x1D434, 0x1D44E, nil)
        case .boldItalic: return (0x1D468, 0x1D482, nil)
        case .script: return (0x1D4D0, 0x1D4EA, nil)
        case .mono: return (0x1D670, 0x1D68A, 0x1D7F6)
        case .sans: return (0x1D5D4, 0x1D5EE, 0x1D7EC)
        }
    }

    func apply(_ s: String) -> String {
        let (up, low, dig) = bases
        var out = ""
        for u in s.unicodeScalars {
            let v = u.value
            if self == .italic && v == 104 { out += "\u{210E}"; continue }
            if (65...90).contains(v), let x = Unicode.Scalar(up + v - 65) { out.unicodeScalars.append(x); continue }
            if (97...122).contains(v), let x = Unicode.Scalar(low + v - 97) { out.unicodeScalars.append(x); continue }
            if (48...57).contains(v), let d = dig, let x = Unicode.Scalar(d + v - 48) { out.unicodeScalars.append(x); continue }
            out.unicodeScalars.append(u)
        }
        return out
    }
}

/// Lifts the main subject out of a photo (the same thing iOS does when you hold an image) as a transparent PNG.
enum Cutout {
    static func make(_ data: Data) -> Data? {
        guard let src = UIImage(data: data) else { return nil }
        let longest = max(src.size.width, src.size.height)
        let k = min(1, 1200 / longest)
        let size = CGSize(width: src.size.width * k, height: src.size.height * k)
        let f = UIGraphicsImageRendererFormat(); f.scale = 1
        let flat = UIGraphicsImageRenderer(size: size, format: f).image { _ in src.draw(in: CGRect(origin: .zero, size: size)) }
        guard let cg = flat.cgImage else { return nil }
        let request = VNGenerateForegroundInstanceMaskRequest()
        let handler = VNImageRequestHandler(cgImage: cg)
        try? handler.perform([request])
        guard let result = request.results?.first,
              let buffer = try? result.generateMaskedImage(ofInstances: result.allInstances, from: handler, croppedToInstancesExtent: true)
        else { return nil }
        let ci = CIImage(cvPixelBuffer: buffer)
        guard let out = CIContext().createCGImage(ci, from: ci.extent) else { return nil }
        return UIImage(cgImage: out).pngData()
    }
}

struct DoodleCanvas: UIViewRepresentable {
    let canvas: PKCanvasView
    func makeUIView(context: Context) -> PKCanvasView {
        canvas.drawingPolicy = .anyInput
        canvas.backgroundColor = .white
        canvas.overrideUserInterfaceStyle = .light
        canvas.tool = PKInkingTool(.pen, color: .black, width: 6)
        return canvas
    }
    func updateUIView(_ v: PKCanvasView, context: Context) {}
}

struct Grabber: View {
    var body: some View {
        Capsule().fill(Theme.Palette.ink3)
            .frame(width: Theme.Size.grabber.width, height: Theme.Size.grabber.height)
            .padding(.top, Theme.Space.sheetTop)
    }
}

struct DoodleView: View {
    let send: (Data) -> Void
    @Environment(\.dismiss) var dismiss
    @State var canvas = PKCanvasView()
    @State var color = Color.black
    @State var width: CGFloat = 6
    @State var erasing = false
    static let swatches: [Color] = [.black, .white, .gray, .red, .orange, .yellow, .green, .mint, .teal, .cyan, .blue, .indigo, .purple, .pink, .brown]

    func applyTool() {
        canvas.tool = erasing ? PKEraserTool(.bitmap) : PKInkingTool(.pen, color: UIColor(color), width: width)
    }

    var body: some View {
        VStack(spacing: Theme.Space.panelPair) {
            Grabber()
            DoodleCanvas(canvas: canvas)
                .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.tile, style: .continuous))
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Theme.Space.panelPair) {
                    ColorPicker("", selection: $color, supportsOpacity: false).labelsHidden()
                        .onChange(of: color) { _, _ in erasing = false; applyTool() }
                    ForEach(Array(Self.swatches.enumerated()), id: \.offset) { _, c in
                        Button { color = c; erasing = false; applyTool() } label: {
                            Circle().fill(c).frame(width: Theme.Size.chip, height: Theme.Size.chip)
                                .overlay(Circle().stroke(Color.primary.opacity(0.25), lineWidth: 1))
                        }
                        .buttonStyle(PressStyle())
                    }
                }
                .padding(.horizontal, 4)
            }
            HStack(spacing: Theme.Space.panelPair) {
                Image(systemName: "scribble.variable").foregroundStyle(Theme.Palette.ink2)
                Slider(value: $width, in: 2...30).onChange(of: width) { _, _ in applyTool() }
                Button { erasing.toggle(); applyTool() } label: {
                    Image(systemName: erasing ? "eraser.fill" : "eraser").font(.system(size: Theme.Size.glyphTab))
                        .foregroundStyle(erasing ? Theme.Palette.tint : Theme.Palette.ink2)
                }
                .buttonStyle(PressStyle()).accessibilityLabel("Eraser")
                Button { canvas.drawing = PKDrawing() } label: { GlassCircleLabel(symbol: "arrow.uturn.backward") }
                    .buttonStyle(PressStyle()).accessibilityLabel("Clear")
            }
            PrimaryCapsuleButton(title: "Send doodle", symbol: "arrow.up") {
                let img = canvas.drawing.image(from: canvas.bounds, scale: 2)
                let f = UIGraphicsImageRendererFormat(); f.scale = 2
                let flat = UIGraphicsImageRenderer(size: img.size, format: f).image { c in
                    UIColor.white.setFill(); c.fill(CGRect(origin: .zero, size: img.size)); img.draw(at: .zero)
                }
                if let d = flat.pngData() { send(d) }
                dismiss()
            }
        }
        .padding(.horizontal, Theme.Space.pageList)
        .padding(.bottom, Theme.Space.pageList)
    }
}

// MARK: - Small sheets: attach grid, quick messages, bank account, reminder, font style

struct AttachGrid: View {
    let items: [(symbol: String, title: String, action: () -> Void)]
    let cols = Array(repeating: GridItem(.flexible(), spacing: Theme.Space.attachGrid), count: 4)

    var body: some View {
        VStack(spacing: Theme.Space.panelGap) {
            ScrollView {
                LazyVGrid(columns: cols, spacing: Theme.Space.attachGrid) {
                    ForEach(Array(items.enumerated()), id: \.offset) { _, it in
                        Button(action: it.action) {
                            VStack(spacing: Theme.Space.labelGap) {
                                Image(systemName: it.symbol)
                                    .font(.system(size: Theme.Size.glyphTab))
                                    .foregroundStyle(Theme.Palette.ink)
                                    .frame(width: Theme.Size.attachTile, height: Theme.Size.attachTile)
                                    .glassSurface(Circle())
                                Text(it.title).font(Theme.Typo.caption).foregroundStyle(Theme.Palette.ink)
                                    .multilineTextAlignment(.center).lineLimit(2)
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(PressStyle())
                    }
                }
                .padding(.horizontal, Theme.Space.pageList)
                .padding(.bottom, Theme.Space.scrollTail)
            }
        }
    }
}

struct QuickSheet: View {
    let use: (String) -> Void
    @ObservedObject var local = Local.shared
    @Environment(\.dismiss) var dismiss
    @State var new = ""

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.panelGap) {
            Grabber()
            ScreenTitle("Quick messages")
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Space.panelGap) {
                    ListPanel {
                        ForEach(Array(local.quick.enumerated()), id: \.offset) { i, q in
                            Row(title: q) { RowGlyph(symbol: "bolt.bubble") } trailing: {
                                Button { local.quick.remove(at: i) } label: {
                                    Image(systemName: "minus.circle").foregroundStyle(Theme.Palette.ink3)
                                }
                                .buttonStyle(.plain).accessibilityLabel("Delete")
                            }
                            .onTapGesture { use(q); dismiss() }
                            if i < local.quick.count - 1 { RowSeparator() }
                        }
                        if !local.quick.isEmpty { RowSeparator() }
                        FieldRow(symbol: "plus", title: "New") {
                            TextField("", text: $new, prompt: Text("Add a reply").foregroundStyle(Theme.Palette.ink3))
                                .multilineTextAlignment(.trailing).font(Theme.Typo.body).foregroundStyle(Theme.Palette.ink)
                                .submitLabel(.done)
                                .onSubmit { add() }
                        }
                    }
                    Text("Saved on this iPhone. Tap one to put it in the message box.")
                        .font(Theme.Typo.note).foregroundStyle(Theme.Palette.ink2).padding(.horizontal, Theme.Space.labelInset)
                }
                .padding(.bottom, Theme.Space.scrollTail)
            }
        }
        .padding(.horizontal, Theme.Space.pageList)
    }

    func add() {
        let t = new.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        local.quick.append(t); new = ""
    }
}

struct BankSheet: View {
    let send: (String) -> Void
    @ObservedObject var local = Local.shared
    @Environment(\.dismiss) var dismiss
    @State var bank = ""
    @State var number = ""
    @State var holder = ""

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.panelGap) {
            Grabber()
            ScreenTitle("Bank account")
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Space.panelGap) {
                    if !local.banks.isEmpty {
                        ListPanel {
                            ForEach(local.banks) { b in
                                Row(title: b.bank, sub: b.number + " · " + b.holder) { RowGlyph(symbol: "creditcard") } trailing: {
                                    Button { local.banks.removeAll { $0.id == b.id } } label: {
                                        Image(systemName: "minus.circle").foregroundStyle(Theme.Palette.ink3)
                                    }
                                    .buttonStyle(.plain).accessibilityLabel("Delete")
                                }
                                .onTapGesture {
                                    send("🏦 \(b.bank)\nAccount number: \(b.number)\nAccount holder: \(b.holder)")
                                    dismiss()
                                }
                                if b.id != local.banks.last?.id { RowSeparator() }
                            }
                        }
                    }
                    SectionLabel("Add an account")
                    ListPanel {
                        FieldRow(symbol: "building.columns", title: "Bank") { field($bank, "Name") }
                        RowSeparator()
                        FieldRow(symbol: "number", title: "Number") { field($number, "Account number").keyboardType(.numberPad) }
                        RowSeparator()
                        FieldRow(symbol: "person", title: "Holder") { field($holder, "Full name") }
                    }
                    PrimaryCapsuleButton(title: "Save account", symbol: "plus") {
                        guard !bank.isEmpty, !number.isEmpty else { return }
                        local.banks.append(BankAccount(bank: bank, number: number, holder: holder))
                        bank = ""; number = ""; holder = ""
                    }
                    Text("Sent as a normal message. Zalo's own bank-transfer cards aren't available to other apps.")
                        .font(Theme.Typo.note).foregroundStyle(Theme.Palette.ink2).padding(.horizontal, Theme.Space.labelInset)
                }
                .padding(.bottom, Theme.Space.scrollTail)
            }
        }
        .padding(.horizontal, Theme.Space.pageList)
    }

    func field(_ b: Binding<String>, _ prompt: String) -> some View {
        TextField("", text: b, prompt: Text(prompt).foregroundStyle(Theme.Palette.ink3))
            .multilineTextAlignment(.trailing).font(Theme.Typo.body).foregroundStyle(Theme.Palette.ink)
    }
}

struct ReminderSheet: View {
    let chatName: String
    @Environment(\.dismiss) var dismiss
    @EnvironmentObject var s: Store
    @State var text = ""
    @State var date = Date().addingTimeInterval(3600)

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.panelGap) {
            Grabber()
            ScreenTitle("Reminder")
            ListPanel {
                FieldRow(symbol: "text.alignleft", title: "About") {
                    TextField("", text: $text, prompt: Text("Reply to \(chatName)").foregroundStyle(Theme.Palette.ink3))
                        .multilineTextAlignment(.trailing).font(Theme.Typo.body).foregroundStyle(Theme.Palette.ink)
                }
                RowSeparator()
                HStack {
                    Text("When").font(Theme.Typo.body).foregroundStyle(Theme.Palette.ink)
                    Spacer()
                    DatePicker("", selection: $date, in: Date()...).labelsHidden()
                }
                .padding(.horizontal, Theme.Space.panelPad).frame(minHeight: Theme.Space.row)
            }
            PrimaryCapsuleButton(title: "Set reminder", symbol: "alarm") {
                Task {
                    await Notifier.shared.ask()
                    Notifier.shared.remind(title: chatName, body: text.isEmpty ? "Reminder" : text, at: date)
                    dismiss()
                }
            }
            Text("This reminder lives on your iPhone only. It doesn't appear in Zalo.")
                .font(Theme.Typo.note).foregroundStyle(Theme.Palette.ink2).padding(.horizontal, Theme.Space.labelInset)
            Spacer()
        }
        .padding(.horizontal, Theme.Space.pageList)
    }
}

struct FontSheet: View {
    @Binding var text: String
    @Environment(\.dismiss) var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.panelGap) {
            Grabber()
            ScreenTitle("Font style")
            let sample = text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Hello" : text
            ListPanel {
                ForEach(FontStyle.allCases) { f in
                    Button { text = f.apply(text.isEmpty ? "Hello" : text); dismiss() } label: {
                        Row(title: f.apply(sample), sub: f.rawValue) { RowGlyph(symbol: "textformat") }
                    }
                    .buttonStyle(PressStyle(scale: 1))
                    if f != FontStyle.allCases.last { RowSeparator() }
                }
            }
            Text("Letters are swapped for matching symbols, so it shows the same on every phone. Accented letters stay plain.")
                .font(Theme.Typo.note).foregroundStyle(Theme.Palette.ink2).padding(.horizontal, Theme.Space.labelInset)
            Spacer()
        }
        .padding(.horizontal, Theme.Space.pageList)
    }
}

// MARK: - Chat

enum ChatSheet: String, Identifiable {
    case attach, export, stickers, doodle, quick, bank, card, reminder, font, info, docs, forward, camera, poll, schedule, scheduled
    var id: String { rawValue }
}
enum ImportKind { case document, gif }

struct RowModel: Identifiable {
    let id: String
    let m: Msg
    let tail: Bool      // last bubble of a run: gets the tail
    let first: Bool     // first bubble of a run: gets the sender name and more space above
    let stamp: Date?    // show a centred time above this message
}

struct ChatView: View {
    let chat: Chat
    @EnvironmentObject var s: Store
    @ObservedObject var local = Local.shared
    @AppStorage("compress") var compress = true
    @State var unsend = UnsendModel()        // also not observed here, so a drag doesn't redraw the list
    @State var composer = ComposerModel()   // a reference we never read here, so typing doesn't redraw the messages
    @State var sheet: ChatSheet?
    @State var pick: PhotosPickerItem?
    @State var backgroundPick: PhotosPickerItem?
    @State var backgroundPicker = false
    @State var cutPick: PhotosPickerItem?
    @State var photos = false
    @State var cutouts = false
    @State var importing = false
    @State var importKind = ImportKind.document
    @State var forwarding: Msg?
    @State var members: [Person] = []
    @State var confirmDelete = false
    @State var viewer: Viewable?
    @State var translateText: String?
    @Environment(\.dismiss) var dismiss

    var live: Chat { s.chats.first { $0.id == chat.id } ?? chat }
    var title: String { local.name(chat.id, chat.name) }
    var isDocs: Bool { chat.id == s.session.ownID }

    func rows(_ ms: [Msg]) -> [RowModel] {
        var out: [RowModel] = []
        out.reserveCapacity(ms.count)
        for (i, m) in ms.enumerated() {
            let prev = i > 0 ? ms[i - 1] : nil
            let next = i + 1 < ms.count ? ms[i + 1] : nil
            let gap = prev.map { m.t.timeIntervalSince($0.t) > 3600 } ?? true
            let first = prev == nil || prev!.out != m.out || prev!.fromID != m.fromID || gap
            let tail = next == nil || next!.out != m.out || next!.fromID != m.fromID || next!.t.timeIntervalSince(m.t) > 3600
            out.append(RowModel(id: m.id, m: m, tail: tail, first: first,
                                stamp: gap && m.t.timeIntervalSince1970 > 0 ? m.t : nil))
        }
        return out
    }

    func name(for id: String) -> String {
        let known = members.first(where: { $0.id == id })?.name ?? s.friends.first(where: { $0.id == id })?.name ?? "Someone"
        return local.name(id, known)
    }

    /// "Delivered" / "Read", and in groups who has seen it.
    func statusLine(_ ms: [Msg]) -> String? {
        guard let l = ms.last, l.out, !l.pending, !l.recalled else { return nil }
        if chat.isGroup, !l.seenBy.isEmpty || l.seenCount > 0 {
            let names = l.seenBy.map(name(for:))
            if names.isEmpty { return "Seen by \(l.seenCount)" }
            return names.count <= 3 ? "Seen by " + names.joined(separator: ", ") : "Seen by \(names.count) people"
        }
        switch l.status {
        case "seen": return "Read"
        case "delivered": return "Delivered"
        default: return "Sent"
        }
    }

    var actions: MessageActions {
        MessageActions(
            reply: { composer.replyTo = $0 },
            forward: { forwarding = $0; sheet = .forward },
            react: { m, key in
                let mine = m.reactions.contains { $0.mine && $0.key == key }
                Task { await s.react(m, mine ? nil : key) }
            },
            recall: { m in Task { await s.recall(m) } },
            delete: { m in Task { await s.deleteForMe(m) } },
            save: { m in Task { await s.saveToDocuments(m) } },
            copyText: { UIPasteboard.general.string = $0; s.toast = "Copied" },
            openMedia: { viewer = $0 },
            translate: { translateText = $0 },
            unsend: { m in
                let draft = composer.text
                let restored = draft.isEmpty ? m.text : m.text + "\n" + draft
                composer.text = restored
                Task {
                    // Zalo can refuse a recall; put the draft back if nothing was typed since.
                    if !(await s.recall(m)), composer.text == restored { composer.text = draft }
                }
            })
    }

    @ViewBuilder func footer(_ ms: [Msg]) -> some View {
        if s.sending > 0 {
            Text("Sending…").font(.caption2.weight(.semibold)).foregroundStyle(Theme.Palette.ink2)
                .frame(maxWidth: .infinity, alignment: .trailing).padding(.top, 2).padding(.trailing, 4)
        } else if let line = statusLine(ms) {
            Text(line).font(.caption2.weight(.semibold)).foregroundStyle(Theme.Palette.ink2)
                .frame(maxWidth: .infinity, alignment: .trailing).padding(.top, 2).padding(.trailing, 4)
        }
        let who = s.typists(chat.id)
        if !who.isEmpty {
            TypingBubble(names: chat.isGroup ? who : []).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 6)
        }
    }

    var body: some View {
        let ms = s.msgs
        let avatars = Dictionary(members.map { ($0.id, $0.avatar) }, uniquingKeysWith: { a, _ in a })
        let acts = actions
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(rows(ms)) { r in
                        if let t = r.stamp { StampLabel(date: t) }
                        MessageRow(m: r.m, tail: r.tail,
                                   name: chat.isGroup && !r.m.out && r.first ? local.name(r.m.fromID, r.m.from) : nil,
                                   group: chat.isGroup, showAvatar: chat.isGroup && !r.m.out && r.tail,
                                   avatarName: r.m.from, avatarURL: avatars[r.m.fromID] ?? nil, actions: acts,
                                   // The latest message still standing, so you can keep unsending upwards.
                                   pull: r.m.out && r.id == ms.last(where: { !$0.recalled })?.id ? unsend : nil)
                            .equatable()
                            .padding(.top, r.first ? 8 : 2)
                            .id(r.id)
                    }
                    footer(ms).modifier(HiddenWhilePulling(model: unsend))
                    Color.clear.frame(height: 1).id("bottom")
                }
                .padding(.horizontal, 12)
            }
            .defaultScrollAnchor(.bottom)
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: s.isTyping(chat.id)) { _, on in if on { withAnimation { proxy.scrollTo("bottom", anchor: .bottom) } } }
        }
        .background {
            if let image = local.chatBackground(chat.id) {
                Image(uiImage: image).resizable().scaledToFill().ignoresSafeArea()
                    .overlay(Theme.Palette.canvas.opacity(0.16))
                    .clipped()
            } else {
                Theme.Palette.canvas
            }
        }
        .overlay(alignment: .top) {
            LinearGradient(colors: [Theme.Palette.canvas, Theme.Palette.canvas.opacity(0)], startPoint: .top, endPoint: .bottom)
                .frame(height: 56)
                .ignoresSafeArea(edges: .top)
                .allowsHitTesting(false)
        }
        .photosPicker(isPresented: $backgroundPicker, selection: $backgroundPick, matching: .images)
        .onChange(of: backgroundPick) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self) {
                    local.setChatBackground(chat.id, image: data)
                }
                backgroundPick = nil
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            ComposerBar(model: composer, chat: chat, title: title, members: members,
                        attach: { sheet = .attach }, sendLater: { sheet = .schedule },
                        send: { t, q, mentions in Task { await s.text(chat.id, t, quote: q, mentions: mentions) } },
                        sendVoice: { url in Task { await s.sendVoice(chat.id, url) } },
                        micDenied: { s.error = "Allow microphone access for this app in Settings to record voice messages." },
                        typing: { if !isDocs { Task { await s.sendTyping(chat.id) } } },
                        pull: unsend)
        }
        .overlay { UnsendOverlay(model: unsend) }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) { titleButton }
            ToolbarItem(placement: .topBarTrailing) { moreMenu }
        }
        .toolbar(.hidden, for: .tabBar)
        .fullScreenCover(item: $viewer) { MediaViewer(item: $0) }
        .translationPresentation(isPresented: Binding(get: { translateText != nil }, set: { if !$0 { translateText = nil } }),
                                 text: translateText ?? "")
        .task {
            s.msgs = []
            if isDocs { await s.syncDocuments() }
            await s.open(chat, markRead: !isDocs)
        }
        .task { if chat.isGroup { members = await s.groupMembers(chat.id) } }
        .onDisappear {
            if s.current?.id == chat.id { s.current = nil }
            Task { await s.loadChats() }
        }
        .photosPicker(isPresented: $photos, selection: $pick, matching: .any(of: [.images, .videos]))
        .photosPicker(isPresented: $cutouts, selection: $cutPick, matching: .images)
        .onChange(of: pick) { _, p in
            guard let p else { return }
            Task {
                if p.supportedContentTypes.contains(where: { $0.conforms(to: .movie) }) {
                    if let v = try? await p.loadTransferable(type: VideoFile.self) {
                        await s.sendVideo(chat.id, v.url, compress: compress)
                    } else { s.error = "Couldn't read that video." }
                } else if let d = try? await p.loadTransferable(type: Data.self) {
                    let ext = p.supportedContentTypes.first?.preferredFilenameExtension ?? "bin"
                    await s.sendFile(chat.id, d, name: "photo." + ext, compress: compress)
                }
                pick = nil
            }
        }
        .onChange(of: cutPick) { _, p in
            guard let p else { return }
            Task {
                if let d = try? await p.loadTransferable(type: Data.self) {
                    if let png = await Task.detached(priority: .userInitiated, operation: { Cutout.make(d) }).value {
                        await s.sendFile(chat.id, png, name: "sticker.png")
                    } else { s.error = "Couldn't find a subject in that photo." }
                }
                cutPick = nil
            }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: importKind == .gif ? [.gif] : [.item]) { r in
            guard case .success(let u) = r, u.startAccessingSecurityScopedResource() else { return }
            let d = try? Data(contentsOf: u)
            u.stopAccessingSecurityScopedResource()
            if let d { Task { await s.sendFile(chat.id, d, name: u.lastPathComponent, compress: compress) } }
        }
        .confirmationDialog("Delete this conversation?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) { Task { await s.deleteChat(live); dismiss() } }
        }
        .sheet(item: $sheet) { which in
            Group {
                switch which {
                case .attach:
                    AttachMenu(items: attachItems(), extras: askExtras(),
                               sendPhoto: { d in Task { await s.sendFile(chat.id, d, name: "card.png") } },
                               sendVideo: { url in Task { await s.sendVideo(chat.id, url, compress: false) } })
                case .export: ShareSheet(items: [exportText]).presentationDetents([.medium, .large])
                case .stickers: Stickers(chatID: chat.id)
                case .doodle: DoodleView { d in Task { await s.sendFile(chat.id, d, name: "doodle.png") } }
                    .presentationDetents([.large])
                case .quick: QuickSheet { composer.text = $0 }.presentationDetents([.medium, .large])
                case .bank: BankSheet { t in Task { await s.text(chat.id, t) } }.presentationDetents([.medium, .large])
                case .card: PersonPicker { p in Task { await s.sendCard(chat.id, p.id) } }
                case .reminder: ReminderSheet(chatName: title).presentationDetents([.medium])
                case .font: FontSheet(text: Binding(get: { composer.text }, set: { composer.text = $0 })).presentationDetents([.medium, .large])
                case .docs: DocsSheet(target: chat).presentationDetents([.medium, .large])
                case .forward:
                    TargetPicker(title: "Forward to", includeFriends: true) { target in
                        if let m = forwarding { Task { await s.forward(m, fromID: chat.id, fromKind: chat.kind, to: target); s.toast = "Forwarded" } }
                    }
                case .poll: PollSheet(chat: chat).presentationDetents([.large])
                case .schedule: ScheduleSheet(chat: chat, text: composer.text) { composer.text = "" }.presentationDetents([.medium])
                case .scheduled: ScheduledSheet(chat: chat).presentationDetents([.medium, .large])
                case .camera:
                    CameraPicker { img in
                        if let d = img.jpegData(compressionQuality: 0.92) { Task { await s.sendFile(chat.id, d, name: "photo.jpg", compress: compress) } }
                    }
                case .info:
                    if chat.isGroup { GroupInfoSheet(chat: live) }
                    else { PersonSheet(person: Person(id: chat.id, name: chat.name, avatar: chat.avatar), isMe: false, onMessage: nil) }
                }
            }
            .presentationCornerRadius(Theme.Radius.heroPanel)
            .presentationDragIndicator(.hidden)
            .presentationBackground(Theme.Palette.canvas)
        }
    }

    // MARK: Pieces

    /// Closes the attach sheet first, then runs the action, so pickers can open.
    func go(_ f: @escaping () -> Void) {
        sheet = nil
        Task { try? await Task.sleep(for: .milliseconds(450)); f() }
    }

    func attachItems() -> [(symbol: String, title: String, action: () -> Void)] {
        var a: [(symbol: String, title: String, action: () -> Void)] = []
        func add(_ sym: String, _ title: String, _ f: @escaping () -> Void) { a.append((sym, title, { go(f) })) }
        add("photo", "Photo or video") { photos = true }
        add("camera", "Camera") { sheet = .camera }
        add("doc", "Document") { importKind = .document; importing = true }
        add("icloud", "My Documents") { sheet = .docs }
        add("face.smiling", "Sticker") { sheet = .stickers }
        add("person.crop.square", "Cutout sticker") { cutouts = true }
        add("doc.on.clipboard", "Paste image") { pasteImage() }
        add("mappin.and.ellipse", "Location") { shareLocation() }
        if chat.isGroup { add("chart.bar", "Poll") { sheet = .poll } }
        add("alarm", "Reminder") { sheet = .reminder }
        add("text.bubble", "Quick messages") { sheet = .quick }
        add("person.text.rectangle", "Name card") { sheet = .card }
        add("creditcard", "Bank account") { sheet = .bank }
        add("photo.on.rectangle", "GIF") { importKind = .gif; importing = true }
        add("scribble", "Doodle") { sheet = .doodle }
        add("textformat", "Font style") { sheet = .font }
        return a
    }

    /// The composer and header-menu features, for the Ask page.
    func askExtras() -> [AttachItem] {
        var a: [AttachItem] = []
        func add(_ sym: String, _ title: String, _ f: @escaping () -> Void) { a.append((sym, title, { go(f) })) }
        add("mic", "Voice message") { composer.recordRequest += 1 }
        add("calendar.badge.clock", "Send later") {
            if composer.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                s.error = "Type your message in the chat first, then choose Send later."
            } else { sheet = .schedule }
        }
        add("clock", "Scheduled messages") { sheet = .scheduled }
        add("info.circle", "Chat info") { sheet = .info }
        add(live.pinned ? "pin.slash" : "pin", live.pinned ? "Unpin" : "Pin") { Task { await s.pin(live) } }
        add(live.muted ? "bell" : "bell.slash", live.muted ? "Unmute" : "Mute") { Task { await s.mute(live) } }
        add("circle.fill", "Mark as unread") { Task { await s.markUnread(live); dismiss() } }
        add("square.and.arrow.up", "Export chat") { sheet = .export }
        add("photo", "Chat background") { backgroundPicker = true }
        add("rectangle", "Plain background") { local.setChatBackground(chat.id, image: nil) }
        if local.chatBackgrounds[chat.id] != nil {
            add("photo.on.rectangle", "General background") { local.clearChatBackground(chat.id) }
        }
        add("trash", "Delete conversation") { confirmDelete = true }   // still asks first
        return a
    }

    /// Touch and hold a picture, tap Copy (or Copy Subject), then paste it here as a sticker.
    func pasteImage() {
        guard UIPasteboard.general.hasImages, let img = UIPasteboard.general.image, let png = img.pngData() else {
            s.error = "Copy an image first: touch and hold a picture, then tap Copy."; return
        }
        Task { await s.sendFile(chat.id, png, name: "sticker.png") }
    }

    func shareLocation() {
        Task {
            guard let c = await Locator.shared.current() else {
                s.error = "Couldn't get your location. Allow location access for this app, then try again."; return
            }
            await s.text(chat.id, "📍 My location\nhttps://maps.apple.com/?ll=\(c.latitude),\(c.longitude)&q=My%20location")
        }
    }

    /// iMessage header: the picture on top, the name underneath with a chevron.
    var titleButton: some View {
        Button { sheet = .info } label: {
            VStack(spacing: 1) {
                Portrait(id: chat.id, name: chat.name, url: chat.avatar, size: 30)
                HStack(spacing: 2) {
                    Text(title).font(.caption2).lineLimit(1)
                    Image(systemName: "chevron.right").font(.system(size: 7, weight: .bold)).foregroundStyle(Theme.Palette.ink2)
                }
            }
            .foregroundStyle(.primary)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(chat.isGroup ? "Group info" : "Profile")
    }

    var exportText: String {
        s.msgs.map { m in
            "[\(m.t.formatted(date: .abbreviated, time: .shortened))] \(m.out ? "Me" : (m.from.isEmpty ? title : m.from)): \(m.text)"
        }.joined(separator: "\n")
    }

    var moreMenu: some View {
        Menu {
            Button(live.pinned ? "Unpin" : "Pin", systemImage: live.pinned ? "pin.slash" : "pin") { Task { await s.pin(live) } }
            Button(live.muted ? "Unmute" : "Mute", systemImage: live.muted ? "bell" : "bell.slash") { Task { await s.mute(live) } }
            Button("Mark as unread", systemImage: "circle.fill") { Task { await s.markUnread(live); dismiss() } }
            Button("Scheduled messages", systemImage: "clock") { sheet = .scheduled }
            ShareLink("Export chat", item: exportText)
            Button("Chat background", systemImage: "photo") { backgroundPicker = true }
            if local.chatBackgrounds[chat.id] != nil {
                Button("Use general background", systemImage: "photo.on.rectangle") { local.clearChatBackground(chat.id) }
            }
            Button("Plain background", systemImage: "rectangle") { local.setChatBackground(chat.id, image: nil) }
            Button("Info", systemImage: "info.circle") { sheet = .info }
            Button("Delete conversation", systemImage: "trash", role: .destructive) { confirmDelete = true }
        } label: { Image(systemName: "ellipsis") }
    }
}

/// The system share sheet.
struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}

/// Pick something from My Documents (your chat with yourself) to send in this chat.
struct DocsSheet: View {
    let target: Chat
    @EnvironmentObject var s: Store
    @Environment(\.dismiss) var dismiss
    @State var items: [Msg] = []
    @State var loaded = false

    func symbol(_ type: String) -> String {
        switch type {
        case "photo", "gif", "sticker": return "photo"
        case "file": return "doc"
        case "voice": return "waveform"
        case "link": return "link"
        default: return "text.alignleft"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.panelGap) {
            Grabber().frame(maxWidth: .infinity)
            ScreenTitle("My Documents")
            ScrollView {
                if items.isEmpty {
                    Text(loaded ? "Nothing here yet. Touch and hold a message in any chat and choose Save to My Documents."
                                : "Loading…")
                        .font(Theme.Typo.note).foregroundStyle(Theme.Palette.ink2)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, Theme.Space.labelInset)
                } else {
                    ListPanel {
                        ForEach(items) { m in
                            Button {
                                Task {
                                    if let me = s.session.ownID { await s.forward(m, fromID: me, fromKind: "user", to: target) }
                                    dismiss()
                                }
                            } label: {
                                Row(title: m.text.isEmpty ? m.type.capitalized : m.text,
                                    sub: m.t.formatted(date: .abbreviated, time: .shortened)) {
                                    RowGlyph(symbol: symbol(m.type))
                                }
                            }
                            .buttonStyle(PressStyle(scale: 1))
                            if m.id != items.last?.id { RowSeparator() }
                        }
                    }
                }
            }
        }
        .padding(.horizontal, Theme.Space.pageList)
        .task { items = await s.myDocuments(); loaded = true }
    }
}

// MARK: - Polls

struct ToggleLine: View {
    let symbol: String
    let title: String
    @Binding var isOn: Bool
    var body: some View {
        HStack(spacing: Theme.Space.iconGap) {
            RowGlyph(symbol: symbol).frame(width: Theme.Space.iconColumn)
            Text(title).font(Theme.Typo.body).foregroundStyle(Theme.Palette.ink)
            Spacer(minLength: Theme.Space.valueGap)
            Toggle("", isOn: $isOn).labelsHidden()
        }
        .padding(.horizontal, Theme.Space.panelPad)
        .frame(minHeight: Theme.Space.row)
    }
}

/// A group poll inside the chat: tap an option to vote, see live counts.
struct PollCard: View {
    let id: Int
    let fallback: String
    @EnvironmentObject var s: Store
    @State var adding = false
    @State var newOption = ""
    var poll: Poll? { s.polls[id] }

    func share(_ p: Poll, _ o: PollOption) -> CGFloat { p.totalVotes == 0 ? 0 : CGFloat(o.votes) / CGFloat(p.totalVotes) }

    func tap(_ p: Poll, _ o: PollOption) {
        guard p.canVote, !p.closed, !p.expired else { return }
        var mine = Set(p.myVotes)
        if p.allowMultiple {
            if mine.contains(o.id) { mine.remove(o.id) } else { mine.insert(o.id) }
        } else {
            mine = mine.contains(o.id) ? [] : [o.id]
        }
        Task { await s.vote(id, Array(mine)) }
    }

    func status(_ p: Poll) -> String {
        if p.closed { return "Closed · \(p.totalVotes) votes" }
        if p.expired { return "Ended · \(p.totalVotes) votes" }
        return "\(p.totalVotes) votes" + (p.anonymous ? " · anonymous" : "") + (p.allowMultiple ? " · pick several" : "")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.panelPair) {
            Label("Poll", systemImage: "chart.bar.fill").font(Theme.Typo.caption).foregroundStyle(Theme.Palette.ink2)
            Text(poll?.question ?? fallback).font(Theme.Typo.bodyStrong).foregroundStyle(Theme.Palette.ink)
            if let p = poll {
                ForEach(p.options) { o in
                    Button { tap(p, o) } label: {
                        HStack(spacing: Theme.Space.valueGap) {
                            Image(systemName: p.myVotes.contains(o.id) ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(p.myVotes.contains(o.id) ? Theme.Palette.tint : Theme.Palette.ink3)
                            Text(o.text).font(Theme.Typo.body).foregroundStyle(Theme.Palette.ink).multilineTextAlignment(.leading)
                            Spacer(minLength: Theme.Space.rowTextGap * 2)
                            Text("\(o.votes)").font(Theme.Typo.captionTabular).foregroundStyle(Theme.Palette.ink2)
                        }
                        .padding(.horizontal, Theme.Space.valueGap)
                        .frame(minHeight: Theme.Size.control - 4)
                        .background {
                            GeometryReader { g in
                                RoundedRectangle(cornerRadius: Theme.Radius.ribbon, style: .continuous)
                                    .fill(Theme.Palette.well).frame(width: g.size.width * share(p, o))
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                HStack(spacing: Theme.Space.panelPair) {
                    Text(status(p)).font(Theme.Typo.caption).foregroundStyle(Theme.Palette.ink2)
                    Spacer()
                    if p.canAddOptions && !p.closed && !p.expired {
                        Button("Add option") { adding = true }.font(Theme.Typo.label).foregroundStyle(Theme.Palette.ink)
                    }
                    if p.canClose && !p.closed && !p.expired {
                        Button("Close poll") { Task { await s.lockPoll(id) } }.font(Theme.Typo.label).foregroundStyle(Theme.Palette.ink)
                    }
                }
                .buttonStyle(.plain)
            } else {
                ProgressView().tint(Theme.Palette.ink2)
            }
        }
        .padding(Theme.Space.bubbleH)
        .frame(maxWidth: 300, alignment: .leading)
        .glassSurface(RoundedRectangle(cornerRadius: Theme.Radius.tile, style: .continuous))
        .task { await s.loadPoll(id) }
        .alert("Add option", isPresented: $adding) {
            TextField("Option", text: $newOption)
            Button("Add") {
                let t = newOption.trimmingCharacters(in: .whitespacesAndNewlines)
                newOption = ""
                if !t.isEmpty { Task { await s.addPollOptions(id, [t]) } }
            }
            Button("Cancel", role: .cancel) { newOption = "" }
        }
    }
}

struct PollSheet: View {
    let chat: Chat
    @EnvironmentObject var s: Store
    @Environment(\.dismiss) var dismiss
    @State var question = ""
    @State var options = ["", ""]
    @State var multiple = false
    @State var addOptions = false
    @State var anonymous = false
    @State var hideResults = false
    @State var hasExpiry = false
    @State var expiry = Date().addingTimeInterval(86400)
    @State var sending = false
    var cleaned: [String] { options.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty } }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.panelGap) {
            Grabber().frame(maxWidth: .infinity)
            ScreenTitle("New poll")
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Space.panelGap) {
                    ListPanel {
                        FieldRow(symbol: "questionmark.bubble", title: "Question") {
                            TextField("", text: $question, prompt: Text("Ask the group").foregroundStyle(Theme.Palette.ink3))
                                .multilineTextAlignment(.trailing).font(Theme.Typo.body).foregroundStyle(Theme.Palette.ink)
                        }
                    }
                    SectionLabel("Options")
                    ListPanel {
                        ForEach(options.indices, id: \.self) { i in
                            FieldRow(symbol: "circle", title: "\(i + 1)") {
                                TextField("", text: $options[i], prompt: Text("Option").foregroundStyle(Theme.Palette.ink3))
                                    .multilineTextAlignment(.trailing).font(Theme.Typo.body).foregroundStyle(Theme.Palette.ink)
                            }
                            RowSeparator()
                        }
                        Button { options.append("") } label: { Row(title: "Add option") { RowGlyph(symbol: "plus") } }
                            .buttonStyle(PressStyle(scale: 1))
                    }
                    ListPanel {
                        ToggleLine(symbol: "checklist", title: "Pick several answers", isOn: $multiple)
                        RowSeparator()
                        ToggleLine(symbol: "plus.circle", title: "Members can add options", isOn: $addOptions)
                        RowSeparator()
                        ToggleLine(symbol: "eye.slash", title: "Anonymous votes", isOn: $anonymous)
                        RowSeparator()
                        ToggleLine(symbol: "chart.bar", title: "Hide results until voting", isOn: $hideResults)
                        RowSeparator()
                        ToggleLine(symbol: "clock", title: "Ends automatically", isOn: $hasExpiry)
                        if hasExpiry {
                            RowSeparator()
                            HStack {
                                Text("Ends").font(Theme.Typo.body).foregroundStyle(Theme.Palette.ink)
                                Spacer()
                                DatePicker("", selection: $expiry, in: Date().addingTimeInterval(300)...).labelsHidden()
                            }
                            .padding(.horizontal, Theme.Space.panelPad).frame(minHeight: Theme.Space.row)
                        }
                    }
                    PrimaryCapsuleButton(title: sending ? "Creating…" : "Create poll", symbol: "chart.bar") {
                        let q = question.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !q.isEmpty, cleaned.count >= 2, !sending else { s.error = "A poll needs a question and at least two options."; return }
                        sending = true
                        Task {
                            let ok = await s.createPoll(group: chat.id, question: q, options: cleaned, multiple: multiple, addOptions: addOptions,
                                                        anonymous: anonymous, hideResults: hideResults, expires: hasExpiry ? expiry : nil)
                            sending = false
                            if ok { dismiss() }
                        }
                    }
                }
                .padding(.bottom, Theme.Space.scrollTail)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .padding(.horizontal, Theme.Space.pageList)
    }
}

// MARK: - Scheduled messages

struct ScheduleSheet: View {
    let chat: Chat
    let text: String
    let done: () -> Void
    @Environment(\.dismiss) var dismiss
    @State var date = Date().addingTimeInterval(3600)

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.panelGap) {
            Grabber().frame(maxWidth: .infinity)
            ScreenTitle("Send later")
            ListPanel {
                Text(text).font(Theme.Typo.note).foregroundStyle(Theme.Palette.ink2).lineLimit(3)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(Theme.Space.panelPad)
                RowSeparator()
                HStack {
                    Text("When").font(Theme.Typo.body).foregroundStyle(Theme.Palette.ink)
                    Spacer()
                    DatePicker("", selection: $date, in: Date().addingTimeInterval(60)...).labelsHidden()
                }
                .padding(.horizontal, Theme.Space.panelPad).frame(minHeight: Theme.Space.row)
            }
            PrimaryCapsuleButton(title: "Schedule", symbol: "clock") {
                let item = ScheduledMsg(chatID: chat.id, kind: chat.kind, chatName: chat.name, text: text, date: date)
                Local.shared.scheduled.append(item)
                Task {
                    await Notifier.shared.ask()
                    Notifier.shared.scheduleDue(id: item.id, chat: Local.shared.name(chat.id, chat.name), at: date)
                }
                done()
                dismiss()
            }
            Text("It sends by itself while the app is open or kept alive in the background. If the app is closed, you get a banner at that time. Open the app and it sends.")
                .font(Theme.Typo.note).foregroundStyle(Theme.Palette.ink2).padding(.horizontal, Theme.Space.labelInset)
            Spacer()
        }
        .padding(.horizontal, Theme.Space.pageList)
    }
}

struct ScheduledSheet: View {
    let chat: Chat
    @ObservedObject var local = Local.shared
    var items: [ScheduledMsg] { local.scheduled.filter { $0.chatID == chat.id }.sorted { $0.date < $1.date } }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.panelGap) {
            Grabber().frame(maxWidth: .infinity)
            ScreenTitle("Scheduled")
            if items.isEmpty {
                Text("Nothing scheduled in this chat. Touch and hold the send button to send a message later.")
                    .font(Theme.Typo.note).foregroundStyle(Theme.Palette.ink2).padding(.horizontal, Theme.Space.labelInset)
            } else {
                ListPanel {
                    ForEach(items) { m in
                        Row(title: m.text, sub: m.date.formatted(date: .abbreviated, time: .shortened)) { RowGlyph(symbol: "clock") } trailing: {
                            Button {
                                local.scheduled.removeAll { $0.id == m.id }
                                Notifier.shared.cancel(m.id)
                            } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.Palette.ink3) }
                                .buttonStyle(.plain).accessibilityLabel("Cancel")
                        }
                        if m.id != items.last?.id { RowSeparator() }
                    }
                }
            }
            Spacer()
        }
        .padding(.horizontal, Theme.Space.pageList)
    }
}
