import SwiftUI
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

// MARK: - Bubble

struct Bubble: View {
    let m: Msg
    let tail: Bool
    var showName = false
    var reply: (Msg) -> Void = { _ in }
    var forward: (Msg) -> Void = { _ in }
    @ObservedObject var local = Local.shared
    @ObservedObject var voice = VoicePlayer.shared
    @EnvironmentObject var s: Store
    @State var viewer: Viewable?

    static let quickReactions: [(key: String, emoji: String)] =
        [("heart", "❤️"), ("like", "👍"), ("haha", "😆"), ("wow", "😮"), ("cry", "😭"), ("angry", "😡")]

    var shape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(topLeadingRadius: Theme.Radius.tile,
                               bottomLeadingRadius: !m.out && tail ? Theme.Radius.ribbon : Theme.Radius.tile,
                               bottomTrailingRadius: m.out && tail ? Theme.Radius.ribbon : Theme.Radius.tile,
                               topTrailingRadius: Theme.Radius.tile, style: .continuous)
    }
    var isImage: Bool { m.url != nil && ["photo", "image", "sticker", "gif"].contains(m.type) }
    var duration: String { let s = max(m.duration / 1000, 1); return "\(s / 60):" + String(format: "%02d", s % 60) }

    /// Incoming: white glass with the lit rim. Outgoing: a recessed well. No second hue.
    @ViewBuilder var fill: some View {
        if m.out {
            shape.fill(Theme.Palette.well)
        } else {
            shape.fill(Theme.Palette.glass).overlay(shape.stroke(Theme.rim, lineWidth: Theme.Rim.width))
        }
    }

    func toggle(_ key: String) {
        let mine = m.reactions.contains { $0.mine && $0.key == key }
        Task { await s.react(m, mine ? nil : key) }
    }

    var body: some View {
        VStack(alignment: m.out ? .trailing : .leading, spacing: Theme.Space.rowTextGap) {
            if showName {
                Text(local.name(m.fromID, m.from)).font(Theme.Typo.caption).foregroundStyle(Theme.Palette.ink2)
                    .padding(.horizontal, Theme.Space.bubbleH)
            }
            Group {
                if let u = m.url, isImage {
                    Button { if m.type != "sticker" { viewer = Viewable(url: u, isVideo: false) } } label: {
                        AsyncImage(url: u) { $0.resizable().scaledToFit() } placeholder: {
                            ProgressView().tint(Theme.Palette.ink2)
                                .frame(width: Theme.Size.mediaPlaceholder, height: Theme.Size.mediaPlaceholder)
                        }
                        .frame(maxWidth: Theme.Size.mediaMax)
                        .clipShape(m.type == "sticker" ? AnyShape(Rectangle()) : AnyShape(RoundedRectangle(cornerRadius: Theme.Radius.tile, style: .continuous)))
                    }
                    .buttonStyle(.plain)
                } else if m.type == "video", let u = m.url {
                    Button { viewer = Viewable(url: u, isVideo: true) } label: {
                        ZStack {
                            AsyncImage(url: m.thumb) { $0.resizable().scaledToFit() } placeholder: {
                                Theme.Palette.well.frame(width: Theme.Size.mediaPlaceholder * 1.5, height: Theme.Size.mediaPlaceholder)
                            }
                            Image(systemName: "play.fill").font(.system(size: Theme.Size.glyphTab)).foregroundStyle(.white)
                                .frame(width: Theme.Size.control, height: Theme.Size.control).background(.black.opacity(0.45), in: Circle())
                        }
                        .frame(maxWidth: Theme.Size.mediaMax)
                        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.tile, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Play video")
                } else if m.type == "voice" {
                    Button { if let u = m.url { voice.toggle(m.id, u) } } label: {
                        HStack(spacing: Theme.Space.valueGap) {
                            Image(systemName: voice.playing == m.id ? "pause.fill" : "play.fill")
                                .font(.system(size: Theme.Size.glyphRow)).frame(width: Theme.Space.iconColumn - 8)
                            HStack(spacing: 2) {
                                ForEach(0..<18, id: \.self) { i in
                                    Capsule().fill(Theme.Palette.ink2).frame(width: 3, height: CGFloat(6 + (i * 7) % 16))
                                }
                            }
                            .frame(height: Theme.Size.voiceBars)
                            Text(duration).font(Theme.Typo.captionTabular).foregroundStyle(Theme.Palette.ink2)
                        }
                        .foregroundStyle(Theme.Palette.ink)
                        .padding(.horizontal, Theme.Space.bubbleH).padding(.vertical, Theme.Space.bubbleV)
                        .background { fill }
                    }
                    .buttonStyle(PressStyle())
                    .accessibilityLabel("Voice message, \(duration)")
                } else {
                    VStack(alignment: .leading, spacing: Theme.Space.rowTextGap) {
                        if let q = m.quote {
                            HStack(spacing: Theme.Space.valueGap) {
                                Rectangle().fill(Theme.Palette.ink3).frame(width: 2)
                                VStack(alignment: .leading, spacing: 0) {
                                    Text(q.from).font(Theme.Typo.caption.weight(.semibold))
                                    Text(q.text).font(Theme.Typo.note).lineLimit(2)
                                }
                                .foregroundStyle(Theme.Palette.ink2)
                            }
                            .fixedSize(horizontal: false, vertical: true)
                        }
                        content
                    }
                    .font(Theme.Typo.body)
                    .foregroundStyle(m.recalled ? Theme.Palette.ink2 : Theme.Palette.ink)
                    .padding(.horizontal, Theme.Space.bubbleH).padding(.vertical, Theme.Space.bubbleV)
                    .background { fill }
                }
            }
            .opacity(m.pending ? 0.55 : 1)
            .contextMenu { menu }

            if !m.reactions.isEmpty {
                HStack(spacing: Theme.Space.rowTextGap * 2) {
                    ForEach(m.reactions, id: \.key) { r in
                        Button { toggle(r.key) } label: {
                            Text("\(r.emoji) \(r.count)").font(Theme.Typo.caption).foregroundStyle(Theme.Palette.ink)
                                .padding(.horizontal, Theme.Space.valueGap).padding(.vertical, 3)
                                .background(r.mine ? Theme.Palette.well : Theme.Palette.glass, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            if let code = m.otp {
                Button { UIPasteboard.general.string = code; s.toast = "Code copied" } label: {
                    Label("Copy \(code)", systemImage: "doc.on.doc").font(Theme.Typo.label).foregroundStyle(Theme.Palette.ink)
                        .padding(.horizontal, Theme.Space.pillPad).frame(height: Theme.Size.chip + 8)
                        .glassSurface(Capsule())
                }
                .buttonStyle(PressStyle())
            }
        }
        .frame(maxWidth: .infinity, alignment: m.out ? .trailing : .leading)
        .padding(m.out ? .leading : .trailing, Theme.Space.bubbleInset)
        .fullScreenCover(item: $viewer) { MediaViewer(item: $0) }
    }

    @ViewBuilder var content: some View {
        if let u = m.url, !m.recalled {
            Link(destination: u) { Label(m.text.isEmpty ? "File" : m.text, systemImage: m.type == "file" ? "doc" : "link") }.tint(Theme.Palette.ink)
        } else { Text(m.text) }
    }

    @ViewBuilder var menu: some View {
        if !m.pending && !m.recalled {
            Button("Reply", systemImage: "arrowshape.turn.up.left") { reply(m) }
            Menu("React", systemImage: "face.smiling") {
                ForEach(Self.quickReactions, id: \.key) { r in
                    Button("\(r.emoji)  \(r.key.capitalized)") { toggle(r.key) }
                }
            }
            if m.type == "text" && !m.text.isEmpty {
                Button("Copy", systemImage: "doc.on.doc") { UIPasteboard.general.string = m.text }
            }
            Button("Forward", systemImage: "arrowshape.turn.up.right") { forward(m) }
            Button("Save to My Documents", systemImage: "icloud") { Task { await s.saveToDocuments(m) } }
            if m.out { Button("Recall for everyone", systemImage: "arrow.uturn.backward", role: .destructive) { Task { await s.recall(m) } } }
            Button("Delete for me", systemImage: "trash", role: .destructive) { Task { await s.deleteForMe(m) } }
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
    static let inks: [UIColor] = [.black, .systemRed, .systemBlue, .systemGreen, .systemOrange]

    var body: some View {
        VStack(spacing: Theme.Space.panelPair) {
            Grabber()
            DoodleCanvas(canvas: canvas)
                .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.tile, style: .continuous))
            HStack(spacing: Theme.Space.panelPair) {
                ForEach(Array(Self.inks.enumerated()), id: \.offset) { _, c in
                    Button { canvas.tool = PKInkingTool(.pen, color: c, width: 6) } label: {
                        Circle().fill(Color(c)).frame(width: Theme.Size.chip, height: Theme.Size.chip)
                    }
                    .buttonStyle(PressStyle())
                }
                Spacer()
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
            Grabber()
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
    case attach, stickers, doodle, quick, bank, card, reminder, font, info, docs, forward, camera
    var id: String { rawValue }
}
enum ImportKind { case document, gif }

struct ChatView: View {
    let chat: Chat
    @EnvironmentObject var s: Store
    @ObservedObject var local = Local.shared
    @StateObject var rec = Recorder()
    @AppStorage("compress") var compress = true
    @State var text = ""
    @State var sheet: ChatSheet?
    @State var pick: PhotosPickerItem?
    @State var cutPick: PhotosPickerItem?
    @State var photos = false
    @State var cutouts = false
    @State var importing = false
    @State var importKind = ImportKind.document
    @State var replyTo: Msg?
    @State var forwarding: Msg?
    @State var members: [Person] = []
    @State var mentioned: [Person] = []
    @State var confirmDelete = false
    @Environment(\.dismiss) var dismiss

    var live: Chat { s.chats.first { $0.id == chat.id } ?? chat }
    var title: String { local.name(chat.id, chat.name) }
    var hasText: Bool { !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        let ms = s.msgs
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: Theme.Space.bubbleGap) {
                    ForEach(Array(ms.enumerated()), id: \.element.id) { i, m in
                        let prev = i > 0 ? ms[i - 1] : nil
                        let first = prev == nil || prev!.out != m.out || prev!.fromID != m.fromID
                        if m.t.timeIntervalSince1970 > 0, prev == nil || m.t.timeIntervalSince(prev!.t) > 3600 {
                            Text(m.t.formatted(date: .abbreviated, time: .shortened))
                                .font(Theme.Typo.captionTabular).foregroundStyle(Theme.Palette.ink2)
                                .padding(.vertical, Theme.Space.labelGap)
                        }
                        Bubble(m: m, tail: i == ms.count - 1 || ms[i + 1].out != m.out || ms[i + 1].fromID != m.fromID,
                               showName: chat.isGroup && !m.out && first,
                               reply: { replyTo = $0 }, forward: { forwarding = $0; sheet = .forward })
                            .padding(.top, first ? Theme.Space.bubbleTurnGap : 0)
                            .id(m.id)
                    }
                    if s.sending > 0 {
                        Text("Sending…").font(Theme.Typo.caption).foregroundStyle(Theme.Palette.ink2)
                            .frame(maxWidth: .infinity, alignment: .trailing).padding(.trailing, Theme.Space.sendInset)
                    } else if let l = ms.last, l.out, !l.pending {
                        Text(l.status == "seen" ? "Seen" : l.status == "delivered" ? "Delivered" : "Sent")
                            .font(Theme.Typo.caption).foregroundStyle(Theme.Palette.ink2)
                            .frame(maxWidth: .infinity, alignment: .trailing).padding(.trailing, Theme.Space.sendInset)
                    }
                }
                .padding(.horizontal, Theme.Space.pageList)
                .padding(.vertical, Theme.Space.labelGap)
            }
            .defaultScrollAnchor(.bottom)
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: ms.last?.id) { _, id in
                if let id { withAnimation(Theme.Motion.panelRise) { proxy.scrollTo(id, anchor: .bottom) } }
            }
        }
        .background(Backdrop())
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) { titleButton }
            ToolbarItem(placement: .topBarTrailing) { moreMenu }
        }
        .toolbar(.hidden, for: .tabBar)
        .safeAreaInset(edge: .bottom, spacing: 0) { bar }
        .task { s.msgs = []; await s.open(chat) }
        .task { if chat.isGroup { members = await s.groupMembers(chat.id) } }
        .onAppear { text = local.drafts[chat.id] ?? "" }
        .onChange(of: text) { _, v in
            local.drafts[chat.id] = v.isEmpty ? nil : v
            if !v.isEmpty { Task { await s.sendTyping(chat.id) } }
        }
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
                case .attach: AttachGrid(items: attachItems()).presentationDetents([.medium, .large])
                case .stickers: Stickers(chatID: chat.id)
                case .doodle: DoodleView { d in Task { await s.sendFile(chat.id, d, name: "doodle.png") } }
                    .presentationDetents([.large])
                case .quick: QuickSheet { text = $0 }.presentationDetents([.medium, .large])
                case .bank: BankSheet { t in Task { await s.text(chat.id, t) } }.presentationDetents([.medium, .large])
                case .card: PersonPicker { p in Task { await s.sendCard(chat.id, p.id) } }
                case .reminder: ReminderSheet(chatName: title).presentationDetents([.medium])
                case .font: FontSheet(text: $text).presentationDetents([.medium, .large])
                case .docs: DocsSheet(target: chat).presentationDetents([.medium, .large])
                case .forward:
                    TargetPicker(title: "Forward to", includeFriends: true) { target in
                        if let m = forwarding { Task { await s.forward(m, fromID: chat.id, fromKind: chat.kind, to: target); s.toast = "Forwarded" } }
                    }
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
            .presentationBackground(.regularMaterial)
        }
    }

    // MARK: Pieces

    func send() {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        let mentions = mentionPayload(t)
        let quote = replyTo
        text = ""; replyTo = nil; mentioned = []
        Task { await s.text(chat.id, t, quote: quote, mentions: mentions) }
    }

    /// @mentions as Zalo wants them: who, where in the text, and how long.
    func mentionPayload(_ t: String) -> [[String: Any]] {
        let ns = t as NSString
        return mentioned.compactMap { p in
            let r = ns.range(of: "@" + p.name)
            return r.location == NSNotFound ? nil : ["uid": p.id, "pos": r.location, "len": r.length]
        }
    }

    /// The word being typed after an @, when this is a group.
    var mentionQuery: String? {
        guard chat.isGroup, let r = text.range(of: "@", options: .backwards) else { return nil }
        let tail = String(text[r.upperBound...])
        return tail.contains(" ") || tail.contains("\n") ? nil : tail
    }
    var mentionChoices: [Person] {
        guard let q = mentionQuery else { return [] }
        return Array(members.filter { q.isEmpty || $0.name.localizedStandardContains(q) }.prefix(6))
    }

    func pickMention(_ p: Person) {
        if let r = text.range(of: "@", options: .backwards) { text = String(text[..<r.lowerBound]) + "@" + p.name + " " }
        mentioned.append(p)
    }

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
        add("alarm", "Reminder") { sheet = .reminder }
        add("bolt.bubble", "Quick messages") { sheet = .quick }
        add("person.text.rectangle", "Name card") { sheet = .card }
        add("creditcard", "Bank account") { sheet = .bank }
        add("photo.on.rectangle", "GIF") { importKind = .gif; importing = true }
        add("scribble", "Doodle") { sheet = .doodle }
        add("textformat", "Font style") { sheet = .font }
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

    func finishVoice() {
        if let u = rec.finish() { Task { await s.sendVoice(chat.id, u) } }
    }

    func mmss(_ n: Int) -> String { "\(n / 60):" + String(format: "%02d", n % 60) }

    /// The name pill in the system navigation bar. Tapping it opens the profile or group info.
    var titleButton: some View {
        Button { sheet = .info } label: {
            HStack(spacing: Theme.Space.valueGap) {
                Portrait(id: chat.id, name: chat.name, url: chat.avatar, size: Theme.Size.avatarPill)
                VStack(alignment: .leading, spacing: 0) {
                    Text(title).font(Theme.Typo.pill).foregroundStyle(Theme.Palette.ink).lineLimit(1)
                    if s.isTyping(chat.id) { Text("typing…").font(Theme.Typo.caption).foregroundStyle(Theme.Palette.ink2) }
                }
            }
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
            ShareLink("Export chat", item: exportText)
            Button("Info", systemImage: "info.circle") { sheet = .info }
            Button("Delete conversation", systemImage: "trash", role: .destructive) { confirmDelete = true }
        } label: { Image(systemName: "ellipsis") }
    }

    var bar: some View {
        VStack(spacing: Theme.Space.labelGap) {
            if !mentionChoices.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Theme.Space.chipGap) {
                        ForEach(mentionChoices) { p in
                            Button { pickMention(p) } label: {
                                Text("@" + p.name).font(Theme.Typo.label).foregroundStyle(Theme.Palette.ink)
                                    .padding(.horizontal, Theme.Space.pillPad).frame(height: Theme.Size.chip + 8)
                                    .glassSurface(Capsule())
                            }
                            .buttonStyle(PressStyle())
                        }
                    }
                }
            }
            if let r = replyTo {
                HStack(spacing: Theme.Space.valueGap) {
                    Rectangle().fill(Theme.Palette.ink3).frame(width: 2)
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Replying to " + (r.out ? "yourself" : (r.from.isEmpty ? title : r.from))).font(Theme.Typo.caption.weight(.semibold))
                        Text(r.text).font(Theme.Typo.note).lineLimit(1)
                    }
                    .foregroundStyle(Theme.Palette.ink2)
                    Spacer()
                    Button { replyTo = nil } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.Palette.ink3) }
                        .buttonStyle(.plain).accessibilityLabel("Cancel reply")
                }
                .padding(.horizontal, Theme.Space.labelInset)
                .frame(height: Theme.Size.control)
            }
            GlassGroup { Group { if rec.active { recordingBar } else { composer } } }
        }
            .padding(.horizontal, Theme.Space.pageList)
            .padding(.top, Theme.Space.labelGap)
            .padding(.bottom, Theme.Space.labelGap)
    }

    /// Attach circle + glass field; the send circle is the screen's one glow-filled control.
    var composer: some View {
        HStack(alignment: .bottom, spacing: Theme.Space.composerGap) {
            Button { sheet = .attach } label: { GlassCircleLabel(symbol: "plus") }
                .buttonStyle(PressStyle()).accessibilityLabel("Attach")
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
                } else {
                    Button {
                        rec.start { ok in if !ok { s.error = "Allow microphone access for this app in Settings to record voice messages." } }
                    } label: {
                        Image(systemName: "mic")
                            .font(.system(size: Theme.Size.glyphSend, weight: .medium))
                            .foregroundStyle(Theme.Palette.ink2)
                            .frame(width: Theme.Size.sendButton, height: Theme.Size.sendButton)
                    }
                    .buttonStyle(PressStyle())
                    .padding(.bottom, Theme.Space.sendInset)
                    .accessibilityLabel("Record voice message")
                }
            }
            .padding(.leading, Theme.Space.composerLead)
            .padding(.trailing, Theme.Space.sendInset)
            .glassSurface(RoundedRectangle(cornerRadius: Theme.Radius.tile, style: .continuous))
        }
    }

    var recordingBar: some View {
        HStack(spacing: Theme.Space.composerGap) {
            Button { rec.cancel() } label: { GlassCircleLabel(symbol: "trash") }
                .buttonStyle(PressStyle()).accessibilityLabel("Discard")
            HStack(spacing: Theme.Space.valueGap) {
                Circle().fill(Theme.Palette.error).frame(width: 8, height: 8)
                Text(mmss(rec.seconds)).font(Theme.Typo.value).foregroundStyle(Theme.Palette.ink)
                Spacer()
                Text("Recording").font(Theme.Typo.note).foregroundStyle(Theme.Palette.ink2)
            }
            .padding(.horizontal, Theme.Space.pillPad)
            .frame(height: Theme.Size.control)
            .glassSurface(Capsule())
            Button(action: finishVoice) {
                Image(systemName: "arrow.up")
                    .font(.system(size: Theme.Size.glyphSend, weight: .semibold))
                    .foregroundStyle(Theme.Palette.onGlow)
                    .frame(width: Theme.Size.control, height: Theme.Size.control)
                    .background(Theme.Palette.glow, in: Circle())
            }
            .buttonStyle(PressStyle()).accessibilityLabel("Send voice message")
        }
    }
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
