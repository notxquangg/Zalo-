import SwiftUI

struct Root: View {
    @StateObject var s = Store()
    @State var sel = 0
    @State var openChat: Chat?
    @AppStorage("base") var base = ""
    @AppStorage("fontDesign") var design = "default"
    @AppStorage("fontScale") var fontScale = 3
    @AppStorage("accent") var accent = Theme.defaultAccent
    var fd: Font.Design? { ["rounded": Font.Design.rounded, "serif": .serif, "mono": .monospaced][design] }
    var tint: Color { Theme.resolveTint(accent) }

    var body: some View {
        let _ = base   // re-evaluate when the server URL changes
        ZStack {
            Group {
                if s.needsLogin {
                    LoginView()
                } else {
                    switch sel {
                    case 0: ChatsTab(open: open)
                    case 1: FeedView()
                    case 2: ContactsView(open: open)
                    default: ProfileView()
                    }
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) { if !s.needsLogin { NativeTabBar(sel: $sel) } }

            if let c = openChat, !s.needsLogin {
                ChatView(chat: c, back: close)
                    .id(c.id)
                    .transition(.move(edge: .trailing))
                    .zIndex(1)
            }
        }
        .environmentObject(s).tint(tint).environment(\.themeTint, tint)
        .fontDesign(fd).dynamicTypeSize(DynamicTypeSize.allCases[fontScale])
        .alert("Something went wrong", isPresented: Binding(get: { s.error != nil }, set: { _ in s.error = nil })) {
        } message: { Text(s.error ?? "") }
        .onChange(of: sel) { _, v in
            if v == 0 { Task { await s.loadChats() } }
            if v == 2 { Task { await s.loadContacts() } }
        }
        .onChange(of: s.session.state) { _, st in
            if st == "ready" { Task { await s.loadChats(); await Notifier.shared.ask() } }
        }
        .task { await s.boot() }
        .task { KeepAlive.shared.set(UserDefaults.standard.bool(forKey: "keepAlive")) }
        .task { await s.live() }
    }

    func open(_ c: Chat) {
        withAnimation(Theme.Motion.tabSlide) { openChat = c }
    }

    func close() {
        s.current = nil
        withAnimation(Theme.Motion.tabSlide) { openChat = nil }
        Task { await s.loadChats() }
    }
}

// MARK: - Chats tab

struct ChatsTab: View {
    let open: (Chat) -> Void
    @EnvironmentObject var s: Store
    @ObservedObject var local = Local.shared
    @State var q = ""
    var shown: [Chat] {
        q.isEmpty ? s.chats : s.chats.filter { local.name($0.id, $0.name).localizedCaseInsensitiveContains(q) || $0.name.localizedCaseInsensitiveContains(q) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.panelGap) {
                ScreenTitle("Messages")
                SearchField(text: $q)
                if shown.isEmpty {
                    Text(q.isEmpty ? "No conversations yet. Messages from Zalo appear here." : "No matches.")
                        .font(Theme.Typo.note).foregroundStyle(Theme.Palette.ink2)
                        .padding(.horizontal, Theme.Space.labelInset)
                } else {
                    ListPanel {
                        ForEach(shown) { c in
                            Button { open(c) } label: { ChatRow(chat: c) }
                                .buttonStyle(PressStyle(scale: 1))
                                .contextMenu {
                                    Button(c.pinned ? "Unpin" : "Pin", systemImage: c.pinned ? "pin.slash" : "pin") { Task { await s.pin(c) } }
                                    Button(c.muted ? "Unmute" : "Mute", systemImage: c.muted ? "bell" : "bell.slash") { Task { await s.mute(c) } }
                                }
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
    }
}

/// A history list has no "current" row: every row is normal weight. Unread shows as bold text and a tint count.
struct ChatRow: View {
    let chat: Chat
    @ObservedObject var local = Local.shared
    @Environment(\.themeTint) var tint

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
                Text((chat.isGroup && !chat.lastFrom.isEmpty && !chat.lastOut ? chat.lastFrom + ": " : "") + chat.last)
                    .font(Theme.Typo.note).foregroundStyle(Theme.Palette.ink2).lineLimit(2)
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
