import SwiftUI

// MARK: - iMessage bubble

/// The iMessage outline: a rounded body with a curled tail at the bottom corner.
struct BubbleShape: Shape {
    var out: Bool
    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        let p = UIBezierPath()
        p.move(to: CGPoint(x: 20, y: h))
        p.addLine(to: CGPoint(x: w - 15, y: h))
        p.addCurve(to: CGPoint(x: w, y: h - 15), controlPoint1: CGPoint(x: w - 8, y: h), controlPoint2: CGPoint(x: w, y: h - 8))
        p.addLine(to: CGPoint(x: w, y: 15))
        p.addCurve(to: CGPoint(x: w - 15, y: 0), controlPoint1: CGPoint(x: w, y: 8), controlPoint2: CGPoint(x: w - 8, y: 0))
        p.addLine(to: CGPoint(x: 20, y: 0))
        p.addCurve(to: CGPoint(x: 5, y: 15), controlPoint1: CGPoint(x: 12, y: 0), controlPoint2: CGPoint(x: 5, y: 8))
        p.addLine(to: CGPoint(x: 5, y: h - 10))
        p.addCurve(to: CGPoint(x: 0, y: h), controlPoint1: CGPoint(x: 5, y: h - 1), controlPoint2: CGPoint(x: 0, y: h))
        p.addLine(to: CGPoint(x: -1, y: h))
        p.addCurve(to: CGPoint(x: 12, y: h - 4), controlPoint1: CGPoint(x: 4, y: h + 1), controlPoint2: CGPoint(x: 8, y: h - 1))
        p.addCurve(to: CGPoint(x: 20, y: h), controlPoint1: CGPoint(x: 15, y: h), controlPoint2: CGPoint(x: 20, y: h))
        var path = Path(p.cgPath)
        if out { path = path.applying(CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: w, ty: 0)) }
        return path
    }
}

/// What a message's menu can do. Rows hold these instead of observing the whole app, so they stay cheap.
struct MessageActions {
    var reply: (Msg) -> Void = { _ in }
    var forward: (Msg) -> Void = { _ in }
    var react: (Msg, String) -> Void = { _, _ in }
    var recall: (Msg) -> Void = { _ in }
    var delete: (Msg) -> Void = { _ in }
    var save: (Msg) -> Void = { _ in }
    var copyText: (String) -> Void = { _ in }
    var openMedia: (Viewable) -> Void = { _ in }
    var translate: (String) -> Void = { _ in }
}

/// "Today 9:41 AM" with the day in bold, centred, like Messages.
struct StampLabel: View {
    let date: Date
    var body: some View {
        let cal = Calendar.current
        let day = cal.isDateInToday(date) ? "Today" : cal.isDateInYesterday(date) ? "Yesterday"
            : date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
        (Text(day).bold() + Text(" " + date.formatted(date: .omitted, time: .shortened)))
            .font(.caption2).foregroundStyle(.secondary)
            .frame(maxWidth: .infinity).padding(.top, 14).padding(.bottom, 4)
    }
}

struct TypingBubble: View {
    let names: [String]
    @State private var on = false
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            if !names.isEmpty {
                Text(names.count > 2 ? "\(names[0]) and \(names.count - 1) others are typing" :
                        names.count == 2 ? "\(names[0]) and \(names[1]) are typing" : "\(names[0]) is typing")
                    .font(.caption).foregroundStyle(.secondary).padding(.leading, 12)
            }
            HStack(spacing: 4) {
                ForEach(0..<3, id: \.self) { i in
                    Circle().fill(Theme.Palette.periwinkle).frame(width: 8, height: 8)
                        .opacity(on ? 1 : 0.3)
                        .animation(.easeInOut(duration: 0.6).repeatForever().delay(Double(i) * 0.2), value: on)
                }
            }
            .padding(.vertical, 12).padding(.leading, 20).padding(.trailing, 14)
            .background(BubbleShape(out: false).fill(Color(.systemGray5)))
        }
        .onAppear { on = true }
        .accessibilityLabel(names.isEmpty ? "Typing" : names.joined(separator: ", ") + " typing")
    }
}

struct VoiceBubble: View {
    let m: Msg
    let tail: Bool
    @ObservedObject var voice = VoicePlayer.shared
    var duration: String { let s = max(m.duration / 1000, 1); return "\(s / 60):" + String(format: "%02d", s % 60) }

    var body: some View {
        Button { if let u = m.url { voice.toggle(m.id, u) } } label: {
            HStack(spacing: 8) {
                Image(systemName: voice.playing == m.id ? "pause.fill" : "play.fill").font(.system(size: 15)).frame(width: 20)
                HStack(spacing: 2) {
                    ForEach(0..<20, id: \.self) { i in
                        Capsule().frame(width: 3, height: CGFloat(6 + (i * 7) % 16)).opacity(0.7)
                    }
                }
                Text(duration).font(.caption.monospacedDigit())
            }
            .foregroundStyle(m.out ? Color.white : Color.primary)
            .padding(.vertical, 9).padding(.leading, m.out ? 14 : 19).padding(.trailing, m.out ? 19 : 14)
            .background { if tail { BubbleShape(out: m.out).fill(m.out ? Color.accentColor : Color(.systemGray5)) }
                          else { RoundedRectangle(cornerRadius: 18, style: .continuous).fill(m.out ? Color.accentColor : Color(.systemGray5)) } }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Voice message, \(duration)")
    }
}

/// Zalo event messages are rendered as compact system cards, not ordinary chat bubbles.
struct SystemEventCard: View {
    let message: Msg
    private var lower: String { message.text.lowercased() }
    private var symbol: String {
        if lower.contains("pinned") || lower.contains("pin") || lower.contains("ghim") { return "pin" }
        if lower.contains("reminder") || lower.contains("nhắc") { return "calendar" }
        if lower.contains("friend") || lower.contains("bạn bè") { return "person.2" }
        if lower.contains("invited") || lower.contains("approved") || lower.contains("join") || lower.contains("tham gia") { return "person.badge.plus" }
        if lower.contains("group") || lower.contains("nhóm") { return "person.3" }
        return "info.circle"
    }
    /// Semantic pigment per event kind: honey for pins/reminders, raspberry for group identity,
    /// pine for friend activity, coral for anything else.
    private var pigment: Color {
        if lower.contains("pinned") || lower.contains("pin") || lower.contains("ghim") { return Theme.Palette.honey }
        if lower.contains("reminder") || lower.contains("nhắc") { return Theme.Palette.honey }
        if lower.contains("group") || lower.contains("nhóm") || lower.contains("invited") || lower.contains("approved") || lower.contains("join") || lower.contains("tham gia") { return Theme.Palette.raspberry }
        if lower.contains("friend") || lower.contains("bạn bè") { return Theme.Palette.pine }
        return Theme.Palette.coral
    }
    var body: some View {
        HStack(alignment: .top, spacing: 11) {
            Image(systemName: symbol)
                .font(.system(size: 19, weight: .medium))
                .foregroundStyle(pigment)
                .frame(width: 28, height: 30)
            VStack(alignment: .leading, spacing: 5) {
                Text(AttributedString(message.text))
                    .font(.subheadline)
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)
                if lower.contains("reminder") || lower.contains("nhắc") {
                    Label("Reminder", systemImage: "clock")
                        .font(.caption.weight(.medium)).foregroundStyle(.secondary)
                } else if lower.contains("pinned") || lower.contains("pin") || lower.contains("ghim") {
                    Text("Pinned message").font(.caption.weight(.medium)).foregroundStyle(.secondary)
                } else if lower.contains("invited") || lower.contains("approved") || lower.contains("join") || lower.contains("tham gia") {
                    Text("Group activity").font(.caption.weight(.medium)).foregroundStyle(.secondary)
                } else if lower.contains("friend") || lower.contains("bạn bè") {
                    Text("Friend activity").font(.caption.weight(.medium)).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 15).padding(.vertical, 12)
        .frame(maxWidth: 430, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 19, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 19, style: .continuous).strokeBorder(.white.opacity(0.10)))
        .accessibilityElement(children: .combine)
    }
}

/// Compiled once: the formatter runs for every visible bubble, so rebuilding the
/// patterns per row was a measurable scroll cost.
private enum MessagePatterns {
    static let url = try? NSRegularExpression(pattern: #"https?://[^\\s]+"#)
    static let mention = try? NSRegularExpression(pattern: #"@[\\p{L}\\p{N}_.-]+"#)
}

/// Adds readable emphasis to mentions and underlines URLs in regular message text.
private func styledMessage(_ source: String) -> AttributedString {
    var value = AttributedString(source)
    value.foregroundColor = .primary
    let ns = source as NSString
    let full = NSRange(location: 0, length: ns.length)
    if let regex = MessagePatterns.url {
        for match in regex.matches(in: source, range: full).reversed() {
            guard let r = Range(match.range, in: value) else { continue }
            value[r].underlineStyle = .single
            value[r].foregroundColor = .blue
        }
    }
    if let regex = MessagePatterns.mention {
        for match in regex.matches(in: source, range: full).reversed() {
            guard let r = Range(match.range, in: value) else { continue }
            value[r].font = .body.bold()
            value[r].foregroundColor = .blue
        }
    }
    return value
}

/// One message. It carries plain values and closures only, so SwiftUI can skip it whenever nothing about it changed.
struct MessageRow: View, Equatable {
    let m: Msg
    let tail: Bool
    let name: String?
    let group: Bool
    let showAvatar: Bool
    let avatarName: String
    let avatarURL: URL?
    let actions: MessageActions
    static func == (a: MessageRow, b: MessageRow) -> Bool {
        a.m == b.m && a.tail == b.tail && a.name == b.name && a.group == b.group
            && a.showAvatar == b.showAvatar && a.avatarName == b.avatarName && a.avatarURL == b.avatarURL
    }

    static let reactions: [(key: String, emoji: String)] =
        [("heart", "❤️"), ("like", "👍"), ("haha", "😆"), ("wow", "😮"), ("cry", "😭"), ("angry", "😡")]

    var fillColor: Color { m.recalled ? Color(.systemGray6) : (m.out ? Color.accentColor : Color(.systemGray5)) }
    var textColor: Color { m.recalled ? .secondary : (m.out ? .white : .primary) }
    var isImage: Bool { m.url != nil && ["photo", "image", "sticker", "gif"].contains(m.type) }
    var isSystemEvent: Bool {
        ["system", "event", "notification", "reminder"].contains(m.type.lowercased())
    }

    var body: some View {
        if isSystemEvent {
            SystemEventCard(message: m)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 5)
        } else {
        HStack(alignment: .bottom, spacing: 6) {
            if m.out { Spacer(minLength: 56) }
            else if group {
                if showAvatar { Portrait(id: m.fromID, name: avatarName, url: avatarURL, size: 28) }
                else { Color.clear.frame(width: 28, height: 28) }
            }
            VStack(alignment: m.out ? .trailing : .leading, spacing: 2) {
                if let name { Text(name).font(.caption).foregroundStyle(.secondary).padding(.horizontal, 12) }
                if let q = m.quote { quote(q) }
                bubble
                    .overlay(alignment: m.out ? .topLeading : .topTrailing) { reactionBadge }
                    .padding(.top, m.reactions.isEmpty ? 0 : 12)
                    .contextMenu { menu }
                if let code = m.otp {
                    Button { actions.copyText(code) } label: {
                        Label("Copy \(code)", systemImage: "doc.on.doc").font(.footnote.weight(.semibold))
                            .padding(.horizontal, 12).padding(.vertical, 7).background(Capsule().fill(Color(.systemGray5)))
                    }
                    .buttonStyle(.plain)
                }
            }
            if !m.out { Spacer(minLength: 56) }
        }
        .opacity(m.pending ? 0.6 : 1)
        }
    }

    // MARK: pieces

    @ViewBuilder var bubble: some View {
        if let u = m.url, isImage {
            Button { if m.type != "sticker" { actions.openMedia(Viewable(url: u, isVideo: false)) } } label: {
                CachedImage(url: u, maxPixel: 900)
                    .aspectRatio(m.aspect ?? 1.0, contentMode: .fit)
                    .frame(maxWidth: m.type == "sticker" ? 164 : 240)
                    // Stickers keep their source alpha channel: no bubble fill, clipping, or backdrop.
                    .background(m.type == "sticker" ? Color.clear : Color(.systemGray5))
                    .clipShape(RoundedRectangle(cornerRadius: m.type == "sticker" ? 0 : 18, style: .continuous))
            }
            .buttonStyle(.plain)
        } else if m.type == "video", let u = m.url {
            Button { actions.openMedia(Viewable(url: u, isVideo: true)) } label: {
                ZStack {
                    Color(.systemGray5)
                    CachedImage(url: m.thumb, maxPixel: 700)
                    Image(systemName: "play.fill").font(.system(size: 20)).foregroundStyle(.white)
                        .frame(width: 48, height: 48).background(.black.opacity(0.45), in: Circle())
                }
                .aspectRatio(m.aspect ?? 1.33, contentMode: .fit)
                .frame(maxWidth: 240)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Play video")
        } else if let pid = m.pollID {
            PollCard(id: pid, fallback: m.text)
        } else if m.type == "voice" {
            VoiceBubble(m: m, tail: tail)
        } else {
            textBubble
        }
    }

    @ViewBuilder var textBubble: some View {
        let label = Group {
            if let u = m.url, !m.recalled {
                VStack(alignment: .leading, spacing: 4) {
                    Link(destination: u) {
                        Text(m.text.isEmpty ? "Open link" : m.text)
                            .underline(true, color: m.out ? .white.opacity(0.9) : .blue)
                    }
                    Text(m.type == "file" ? "FILE" : "LINK")
                        .font(.caption2.weight(.semibold))
                        .tracking(0.8)
                        .foregroundStyle(m.out ? Color.white.opacity(0.72) : Color.secondary)
                }
                .tint(m.out ? Color.white : Color.blue)
            } else {
                Text(styledMessage(m.text)).italic(m.recalled)
            }
        }
        .font(.body).foregroundStyle(textColor)
        if tail && !m.recalled {
            label.padding(.vertical, 7).padding(.leading, m.out ? 12 : 17).padding(.trailing, m.out ? 17 : 12)
                .background(BubbleShape(out: m.out).fill(fillColor))
        } else {
            label.padding(.vertical, 7).padding(.horizontal, 12)
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(fillColor))
                .overlay { if m.recalled { RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Color(.systemGray4), lineWidth: 0.5) } }
                .padding(m.out ? .trailing : .leading, 5)
        }
    }

    func quote(_ q: Quote) -> some View {
        Text(q.text).font(.footnote).foregroundStyle(.secondary).lineLimit(2)
            .padding(.horizontal, 12).padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color(.systemGray6)))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color(.systemGray4), lineWidth: 0.5))
            .padding(m.out ? .trailing : .leading, 5)
    }

    /// Tapbacks sit on the bubble's top corner.
    @ViewBuilder var reactionBadge: some View {
        if !m.reactions.isEmpty {
            Text(m.reactions.map { $0.count > 1 ? "\($0.emoji)\($0.count)" : $0.emoji }.joined(separator: " "))
                .font(.footnote).padding(.horizontal, 8).padding(.vertical, 3)
                .background(Capsule().fill(Color(.systemBackground)))
                .overlay(Capsule().stroke(Color(.systemGray4), lineWidth: 0.5))
                .offset(x: m.out ? -8 : 8, y: -12)
        }
    }

    @ViewBuilder var menu: some View {
        if !m.pending && !m.recalled {
            Button("Reply", systemImage: "arrowshape.turn.up.left") { actions.reply(m) }
            Menu("React", systemImage: "face.smiling") {
                ForEach(Self.reactions, id: \.key) { r in
                    Button("\(r.emoji)  \(r.key.capitalized)") { actions.react(m, r.key) }
                }
            }
            if m.type == "text" && !m.text.isEmpty {
                Button("Copy", systemImage: "doc.on.doc") { actions.copyText(m.text) }
                Button("Translate", systemImage: "character.bubble") { actions.translate(m.text) }
            }
            Button("Forward", systemImage: "arrowshape.turn.up.right") { actions.forward(m) }
            Button("Save to My Documents", systemImage: "icloud") { actions.save(m) }
            if m.out { Button("Recall for everyone", systemImage: "arrow.uturn.backward", role: .destructive) { actions.recall(m) } }
            Button("Delete for me", systemImage: "trash", role: .destructive) { actions.delete(m) }
        }
    }
}

// MARK: - Composer (owns its text, so typing never re-renders the conversation)

final class ComposerModel: ObservableObject {
    @Published var text = ""
    @Published var replyTo: Msg?
    @Published var mentioned: [Person] = []
}

struct ComposerBar: View {
    @ObservedObject var model: ComposerModel
    let chat: Chat
    let title: String
    let members: [Person]
    let attach: () -> Void
    let sendLater: () -> Void
    let send: (String, Msg?, [[String: Any]]) -> Void
    let sendVoice: (URL) -> Void
    let micDenied: () -> Void
    let typing: () -> Void
    @StateObject private var rec = Recorder()
    @State private var lastTyping = Date.distantPast

    var trimmed: String { model.text.trimmingCharacters(in: .whitespacesAndNewlines) }

    var mentionQuery: String? {
        guard chat.isGroup, let r = model.text.range(of: "@", options: .backwards) else { return nil }
        let tail = String(model.text[r.upperBound...])
        return tail.contains(" ") || tail.contains("\n") ? nil : tail
    }
    var mentionChoices: [Person] {
        guard let q = mentionQuery else { return [] }
        return Array(members.filter { q.isEmpty || $0.name.localizedStandardContains(q) }.prefix(6))
    }
    func pickMention(_ p: Person) {
        if let r = model.text.range(of: "@", options: .backwards) { model.text = String(model.text[..<r.lowerBound]) + "@" + p.name + " " }
        model.mentioned.append(p)
    }
    func mentionPayload(_ t: String) -> [[String: Any]] {
        let ns = t as NSString
        return model.mentioned.compactMap { p in
            let r = ns.range(of: "@" + p.name)
            return r.location == NSNotFound ? nil : ["uid": p.id, "pos": r.location, "len": r.length]
        }
    }

    func submit() {
        let t = trimmed
        guard !t.isEmpty else { return }
        let q = model.replyTo, ms = mentionPayload(t)
        model.text = ""; model.replyTo = nil; model.mentioned = []
        send(t, q, ms)
    }

    func mmss(_ n: Int) -> String { "\(n / 60):" + String(format: "%02d", n % 60) }

    var body: some View {
        VStack(spacing: 6) {
            if !mentionChoices.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(mentionChoices) { p in
                            Button { pickMention(p) } label: {
                                Text("@" + p.name).font(.subheadline).padding(.horizontal, 12).padding(.vertical, 7)
                                    .background(Capsule().fill(Color(.systemGray5)))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            if let r = model.replyTo {
                HStack(spacing: 8) {
                    Rectangle().fill(Color(.systemGray3)).frame(width: 2)
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Replying to " + (r.out ? "yourself" : (r.from.isEmpty ? title : r.from))).font(.caption.weight(.semibold))
                        Text(r.text).font(.footnote).lineLimit(1)
                    }
                    .foregroundStyle(.secondary)
                    Spacer()
                    Button { model.replyTo = nil } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                        .buttonStyle(.plain).accessibilityLabel("Cancel reply")
                }
                .padding(.horizontal, 12).frame(height: 40)
            }
            GlassGroup { Group { if rec.active { recordingBar } else { field } } }
        }
        .padding(.horizontal, 12).padding(.vertical, 6)
        .onAppear { model.text = Local.shared.drafts[chat.id] ?? "" }
        .onChange(of: model.text) { _, v in
            Local.shared.setDraft(chat.id, v)
            if !v.isEmpty, Date().timeIntervalSince(lastTyping) > 4 { lastTyping = Date(); typing() }
        }
    }

    var field: some View {
        HStack(alignment: .bottom, spacing: 8) {
            Button(action: attach) {
                Image(systemName: "plus").font(.system(size: 19, weight: .semibold)).foregroundStyle(.secondary)
                    .frame(width: 40, height: 40).glassSurface(Circle())
            }
            .buttonStyle(PressStyle()).accessibilityLabel("Attach")
            HStack(alignment: .bottom, spacing: 4) {
                TextField("", text: $model.text, prompt: Text("Message").foregroundStyle(.secondary), axis: .vertical)
                    .lineLimit(1...5).padding(.vertical, 9)
                if !trimmed.isEmpty {
                    Button(action: submit) {
                        Image(systemName: "arrow.up").font(.system(size: 15, weight: .bold)).foregroundStyle(.white)
                            .frame(width: 30, height: 30).background(Color.accentColor, in: Circle())
                    }
                    .buttonStyle(PressStyle()).padding(.bottom, 5).accessibilityLabel("Send")
                    .contextMenu { Button("Send later…", systemImage: "clock", action: sendLater) }
                } else {
                    Button {
                        rec.start { ok in if !ok { micDenied() } }
                    } label: {
                        Image(systemName: "mic.fill").font(.system(size: 17)).foregroundStyle(.secondary).frame(width: 30, height: 40)
                    }
                    .buttonStyle(PressStyle()).accessibilityLabel("Record voice message")
                }
            }
            .padding(.leading, 14).padding(.trailing, 5)
            .glassSurface(RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
    }

    var recordingBar: some View {
        HStack(spacing: 8) {
            Button { rec.cancel() } label: {
                Image(systemName: "trash").font(.system(size: 17)).foregroundStyle(.secondary).frame(width: 40, height: 40).glassSurface(Circle())
            }
            .buttonStyle(PressStyle()).accessibilityLabel("Discard")
            HStack(spacing: 8) {
                Circle().fill(Color.red).frame(width: 8, height: 8)
                Text(mmss(rec.seconds)).font(.body.monospacedDigit())
                Spacer()
                Text("Recording").font(.footnote).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 14).frame(height: 40).glassSurface(Capsule())
            Button { if let u = rec.finish() { sendVoice(u) } } label: {
                Image(systemName: "arrow.up").font(.system(size: 15, weight: .bold)).foregroundStyle(.white)
                    .frame(width: 40, height: 40).background(Color.accentColor, in: Circle())
            }
            .buttonStyle(PressStyle()).accessibilityLabel("Send voice message")
        }
    }
}
