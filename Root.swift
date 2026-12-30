import SwiftUI

struct Root: View {
    @StateObject var s = Store()
    @State var sel = 0
    @State var openChat: Chat?
    @State var leftAt = Date()
    @Environment(\.scenePhase) var phase
    @AppStorage("base") var base = ""
    @AppStorage("fontDesign") var design = "default"
    @AppStorage("fontScale") var fontScale = 3
    @AppStorage("accent") var accent = Theme.defaultAccent
    @AppStorage("appearance") var appearance = "system"
    var scheme: ColorScheme? { ["light": .light, "dark": .dark][appearance] }
    var fd: Font.Design? { ["rounded": Font.Design.rounded, "serif": .serif, "mono": .monospaced][design] }
    var tint: Color { Theme.resolveTint(accent) }

    var body: some View {
        let _ = base   // re-evaluate when the server URL changes
        Group {
            if s.needsLogin {
                LoginView()
            } else {
                // The system tab bar: on iOS 26 it is the floating Liquid Glass bar, and sliding a finger
                // across it gives the glass "drop" that follows your touch.
                TabView(selection: $sel) {
                    ChatsTab(openChat: $openChat)
                        .tabItem { Label("Chats", systemImage: "bubble.left.and.bubble.right") }.tag(0)
                    FeedView()
                        .tabItem { Label("Newsfeed", systemImage: "newspaper") }.tag(1)
                    ContactsView(open: open)
                        .tabItem { Label("Contacts", systemImage: "person.2") }.tag(2)
                    ProfileView()
                        .tabItem { Label("Profile", systemImage: "person.crop.circle") }.tag(3)
                }
            }
        }
        .environmentObject(s).tint(tint).environment(\.themeTint, tint)
        .fontDesign(fd).dynamicTypeSize(DynamicTypeSize.allCases[fontScale])
        .preferredColorScheme(scheme)
        .overlay(alignment: .top) { overlayNotice }
        .alert("Something went wrong", isPresented: Binding(get: { s.error != nil }, set: { _ in s.error = nil })) {
        } message: { Text(s.error ?? "") }
        .onChange(of: sel) { _, v in
            // A previously open chat is not "currently viewed" while another tab is visible.
            // Clear the active-thread marker so new messages can still surface as in-app notices.
            if v != 0 { s.current = nil }
            else if let c = openChat { s.current = c }
            else { s.current = nil }
            if v == 0 { Task { await s.loadChats() } }
            if v == 2 { Task { await s.loadContacts() } }
        }
        .onChange(of: openChat?.id) { _, id in
            if id == nil { s.current = nil }
        }
        .onChange(of: s.session.state) { _, st in
            if st == "ready" { Task { await s.loadChats(); await s.loadLabels(); await s.loadAliases(); await Notifier.shared.ask() } }
        }
        .onChange(of: phase) { _, p in
            if p == .background { leftAt = Date() }
            // Back from the background: restart the live connection so missed messages arrive straight away.
            if p == .active, Date().timeIntervalSince(leftAt) > 3 { Task { await s.comeBack() } }
        }
        .task { await s.boot() }
        .task { KeepAlive.shared.set(UserDefaults.standard.bool(forKey: "keepAlive")) }
        .task { await s.live() }
        .task { await s.runScheduled() }
    }

    /// Opens a chat from any tab.
    func open(_ c: Chat) {
        sel = 0
        openChat = c
    }

    @ViewBuilder var overlayNotice: some View {
        if let notice = s.incomingNotice {
            IncomingMessageBanner(notice: notice, onOpen: {
                s.dismissIncoming(notice.id)
                open(notice.chat)
            }, onDismiss: { s.dismissIncoming(notice.id) })
                .padding(.horizontal, 12)
                .padding(.top, 6)
                .transition(.move(edge: .top).combined(with: .opacity))
                .task(id: notice.id) {
                    try? await Task.sleep(for: .seconds(4))
                    withAnimation(.snappy(duration: 0.25)) { s.dismissIncoming(notice.id) }
                }
        } else {
            toastView
        }
    }

    @ViewBuilder var toastView: some View {
        if let t = s.toast {
            Text(t)
                .font(Theme.Typo.pill).foregroundStyle(Theme.Palette.ink)
                .padding(.horizontal, Theme.Space.pillPad)
                .frame(height: Theme.Size.control)
                .glassSurface(Capsule())
                .padding(.top, Theme.Space.labelGap)
                .transition(.move(edge: .top).combined(with: .opacity))
                .task(id: t) {
                    try? await Task.sleep(for: .seconds(2))
                    withAnimation { s.toast = nil }
                }
        }
    }
}

struct IncomingMessageBanner: View {
    let notice: IncomingNotice
    let onOpen: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        HStack(spacing: 11) {
            Button(action: onOpen) {
                HStack(spacing: 11) {
                    Portrait(id: notice.chat.id, name: notice.chat.name, url: notice.chat.avatar, size: 42)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(notice.chat.name)
                            .font(.subheadline.weight(.semibold)).lineLimit(1)
                        Text(notice.preview.isEmpty ? "New message" : notice.preview)
                            .font(.subheadline).foregroundStyle(Theme.Palette.ink2).lineLimit(2)
                    }
                    Spacer(minLength: 4)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Open conversation with \(notice.chat.name)")
            Button(action: onDismiss) {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 19)).foregroundStyle(Theme.Palette.ink2)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Dismiss notification")
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .background(Theme.Palette.glass, in: RoundedRectangle(cornerRadius: Theme.Radius.tile, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Theme.Radius.tile, style: .continuous).strokeBorder(Theme.Palette.hairline, lineWidth: Theme.Rim.width))
        .shadow(color: Theme.Palette.shadow, radius: Theme.Shadow.radius, x: 0, y: Theme.Shadow.y)
        .accessibilityElement(children: .contain)
    }
}

// MARK: - Chats tab

struct ChatsTab: View {
    @Binding var openChat: Chat?
    @EnvironmentObject var s: Store
    @ObservedObject var local = Local.shared
    @State var q = ""
    @State var newChat = false
    @State var labelFilter: Int?
    @State var newLabel = false
    @State var newLabelText = ""
    @State var manageLabels = false
    @State var hits: [SearchHit] = []
    var shown: [Chat] {
        var all = s.chats.filter { $0.id != s.session.ownID }   // your own chat is the My Documents row
        if let f = labelFilter, let l = s.labels.first(where: { $0.id == f }) { all = all.filter { l.threads.contains("\($0.kind):\($0.id)") } }
        return q.isEmpty ? all : all.filter { local.name($0.id, $0.name).localizedStandardContains(q) || $0.name.localizedStandardContains(q) }
    }

    func chip(_ title: String, on: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(Theme.Typo.label).foregroundStyle(on ? Theme.Palette.onGlow : Theme.Palette.ink)
                .padding(.horizontal, Theme.Space.pillPad).frame(height: Theme.Size.chip + 8)
                .background { Capsule().fill(on ? Theme.Palette.glow : Theme.Palette.glass) }
        }
        .buttonStyle(.plain)
    }

    func openDocuments() {
        guard let me = s.session.ownID else { s.error = "Still loading your account. Try again in a moment."; return }
        openChat = Chat(id: me, kind: "user", name: "My Documents", last: "", t: Date())
    }

    var documentsRow: some View {
        Button(action: openDocuments) {
            HStack(spacing: Theme.Space.iconGap) {
                Image(systemName: "icloud")
                    .font(.system(size: Theme.Size.glyphTab, weight: .regular))
                    .foregroundStyle(Theme.Palette.ink)
                    .frame(width: Theme.Size.avatarRow, height: Theme.Size.avatarRow)
                    .background(Theme.Palette.well, in: Circle())
                VStack(alignment: .leading, spacing: Theme.Space.rowTextGap) {
                    Text("My Documents").font(Theme.Typo.body).foregroundStyle(Theme.Palette.ink)
                    Text("Notes, files and photos only you can see")
                        .font(Theme.Typo.note).foregroundStyle(Theme.Palette.ink2).lineLimit(1)
                }
                Spacer(minLength: Theme.Space.valueGap)
            }
            .padding(.horizontal, Theme.Space.panelPad)
            .frame(minHeight: Theme.Space.rowTwoLine)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle(scale: 1))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Space.panelGap) {
                    if !s.labels.isEmpty && q.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: Theme.Space.chipGap) {
                                chip("All", on: labelFilter == nil) { labelFilter = nil }
                                ForEach(s.labels) { l in
                                    chip((l.emoji.isEmpty ? "" : l.emoji + " ") + l.text, on: labelFilter == l.id) { labelFilter = l.id }
                                }
                            }
                        }
                    }
                    LazyListPanel {
                        if q.isEmpty {
                            documentsRow
                            if !shown.isEmpty { RowSeparator() }
                        }
                        ForEach(shown) { c in
                            Button { openChat = c } label: { ChatRow(chat: c) }
                                .buttonStyle(PressStyle(scale: 1))
                                .contextMenu {
                                    Button(c.pinned ? "Unpin" : "Pin", systemImage: c.pinned ? "pin.slash" : "pin") { Task { await s.pin(c) } }
                                    Button(c.muted ? "Unmute" : "Mute", systemImage: c.muted ? "bell" : "bell.slash") { Task { await s.mute(c) } }
                                    Button("Mark as unread", systemImage: "circle.fill") { Task { await s.markUnread(c) } }
                                    if !s.labels.isEmpty {
                                        Menu("Labels", systemImage: "tag") {
                                            ForEach(s.labels) { l in
                                                Button((l.threads.contains("\(c.kind):\(c.id)") ? "✓ " : "") + l.text) { Task { await s.toggleLabel(l.id, on: c) } }
                                            }
                                        }
                                    }
                                    Button("Delete conversation", systemImage: "trash", role: .destructive) { Task { await s.deleteChat(c) } }
                                }
                            if c.id != shown.last?.id { RowSeparator() }
                        }
                    }
                    if !hits.isEmpty {
                        SectionLabel("Messages")
                        ListPanel {
                            ForEach(hits) { h in
                                Button { openChat = h.chat } label: {
                                    PersonRow(person: Person(id: h.chat.id, name: h.chat.name, avatar: h.chat.avatar), sub: h.message.text)
                                }
                                .buttonStyle(PressStyle(scale: 1))
                                if h.id != hits.last?.id { RowSeparator() }
                            }
                        }
                    }
                    if shown.isEmpty && hits.isEmpty && !q.isEmpty {
                        Text("No matches.").font(Theme.Typo.note).foregroundStyle(Theme.Palette.ink2)
                            .padding(.horizontal, Theme.Space.labelInset)
                    }
                }
                .padding(.horizontal, Theme.Space.pageList)
                .padding(.bottom, Theme.Space.labelGap)
            }
            .scrollDismissesKeyboard(.interactively)
            .refreshable { await s.loadChats() }
            .background(Backdrop())
            .navigationTitle("Messages")
            .searchable(text: $q)
            .task(id: q) {
                guard q.count >= 2 else { hits = []; return }
                try? await Task.sleep(for: .milliseconds(300))
                if !Task.isCancelled { hits = await s.search(q) }
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        Button("New label", systemImage: "tag") { newLabel = true }
                        if !s.labels.isEmpty { Button("Manage labels", systemImage: "slider.horizontal.3") { manageLabels = true } }
                    } label: { Image(systemName: "tag") }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { newChat = true } label: { Image(systemName: "square.and.pencil") }.accessibilityLabel("New chat")
                }
            }
            .sheet(isPresented: $newChat) {
                TargetPicker(title: "New chat", includeFriends: true) { c in openChat = c }.presentationBackground(Theme.Palette.canvas)
            }
            .navigationDestination(item: $openChat) { ChatView(chat: $0) }
            .task { await s.loadLabels() }
            .alert("New label", isPresented: $newLabel) {
                TextField("Name", text: $newLabelText)
                Button("Create") { let t = newLabelText; newLabelText = ""; Task { await s.addLabel(t) } }
                Button("Cancel", role: .cancel) { newLabelText = "" }
            }
        }
        .sheet(isPresented: $manageLabels) { LabelsSheet().presentationBackground(Theme.Palette.canvas) }
    }
}

/// Rename-free label manager: see your labels and delete the ones you don't want.
struct LabelsSheet: View {
    @EnvironmentObject var s: Store
    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.panelGap) {
            Grabber().frame(maxWidth: .infinity)
            ScreenTitle("Labels")
            ScrollView {
                ListPanel {
                    ForEach(s.labels) { l in
                        Row(title: (l.emoji.isEmpty ? "" : l.emoji + " ") + l.text, sub: "\(l.threads.count) chats") { RowGlyph(symbol: "tag") } trailing: {
                            Button { Task { await s.deleteLabel(l.id) } } label: {
                                Image(systemName: "minus.circle").foregroundStyle(Theme.Palette.ink3)
                            }
                            .buttonStyle(.plain).accessibilityLabel("Delete label")
                        }
                        if l.id != s.labels.last?.id { RowSeparator() }
                    }
                }
            }
        }
        .padding(.horizontal, Theme.Space.pageList)
    }
}

/// A history list has no "current" row: every row is normal weight. Unread shows as bold text and a tint count.
struct ChatRow: View {
    let chat: Chat
    @ObservedObject var local = Local.shared
    @EnvironmentObject var s: Store
    @Environment(\.themeTint) var tint

    /// What the second line shows, and whether it is a live status (typing, draft) rather than the last message.
    var preview: (text: String, live: Bool) {
        if s.isTyping(chat.id) { return ("typing…", true) }
        if let d = local.drafts[chat.id], !d.isEmpty { return ("Draft: " + d, true) }
        return ((chat.isGroup && !chat.lastFrom.isEmpty && !chat.lastOut ? chat.lastFrom + ": " : "") + chat.last, false)
    }

    var body: some View {
        HStack(spacing: Theme.Space.iconGap) {
            Portrait(id: chat.id, name: local.name(chat.id, chat.name), url: chat.avatar, size: Theme.Size.avatarRow)
            VStack(alignment: .leading, spacing: Theme.Space.rowTextGap) {
                HStack(spacing: Theme.Space.rowTextGap * 2) {
                    Text(local.name(chat.id, chat.name))
                        .font(chat.unread > 0 ? Theme.Typo.bodyStrong : Theme.Typo.body)
                        .foregroundStyle(Theme.Palette.ink).lineLimit(1)
                    if chat.pinned { Image(systemName: "pin.fill").font(.system(size: 11)).foregroundStyle(Theme.Palette.ink3) }
                    if chat.muted { Image(systemName: "bell.slash.fill").font(.system(size: 11)).foregroundStyle(Theme.Palette.ink3) }
                }
                Text(preview.text)
                    .font(Theme.Typo.note).foregroundStyle(preview.live ? tint : Theme.Palette.ink2).lineLimit(2)
            }
            Spacer(minLength: Theme.Space.valueGap)
            VStack(alignment: .trailing, spacing: Theme.Space.rowTextGap * 2) {
                Text(stamp(chat.t)).font(Theme.Typo.value).foregroundStyle(chat.unread > 0 ? tint : Theme.Palette.ink2).fixedSize()
                if chat.unread > 0 {
                    Text(chat.unread > 99 ? "99+" : "\(chat.unread)")
                        .font(Theme.Typo.captionTabular.weight(.semibold)).foregroundStyle(tint)
                }
            }
        }
        .padding(.horizontal, Theme.Space.panelPad)
        .frame(minHeight: Theme.Space.rowTwoLine)
        .contentShape(Rectangle())
    }
}
