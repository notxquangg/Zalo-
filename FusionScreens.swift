import SwiftUI

// ─────────────────────────────────────────────────────────────────────────────
// FusionScreens.swift — the new screens. Every surface is built from
// FusionDesign primitives: aurora backdrop, glass cards, bento grids,
// squircle tiles, pigment chips.
// ─────────────────────────────────────────────────────────────────────────────

// MARK: - Event card (inside chat)

struct FusionEventCard: View {
    let event: FusionEvent
    let text: String

    private var symbol: String {
        switch event {
        case .reminder: return "bell.fill"
        case .pin:      return "pin.fill"
        case .friend:   return "person.fill.badge.plus"
        case .group:    return "person.3.fill"
        case .notice:   return "info.circle.fill"
        }
    }

    private var pigment: Color {
        switch event {
        case .reminder: return Fx.amber
        case .pin:      return Fx.honey
        case .friend:   return Fx.mint
        case .group:    return Fx.rose
        case .notice:   return Fx.sky
        }
    }

    var body: some View {
        HStack(spacing: 12) {
            SquircleTile(symbol: symbol, pigment: pigment, size: 38)
            Text(text)
                .font(FxType.callout)
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(maxWidth: 420, alignment: .leading)
        .background(.ultraThinMaterial,
                    in: RoundedRectangle(cornerRadius: FxMetric.radiusTile, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: FxMetric.radiusTile, style: .continuous)
                .strokeBorder(pigment.opacity(0.35), lineWidth: 1)
        )
        .overlay(alignment: .leading) {
            Capsule().fill(pigment).frame(width: 3).padding(.vertical, 12)
        }
    }
}

// MARK: - Bubble

struct FusionBubble: View {
    let message: FusionMessage
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        if let event = message.event {
            FusionEventCard(event: event, text: message.text)
                .frame(maxWidth: .infinity, alignment: message.isMe ? .trailing : .leading)
        } else {
            HStack {
                if message.isMe { Spacer(minLength: 48) }
                VStack(alignment: message.isMe ? .trailing : .leading, spacing: 4) {
                    Text(message.text)
                        .font(FxType.body)
                        .foregroundStyle(message.isMe ? .white : .primary)
                        .padding(.horizontal, 14).padding(.vertical, 10)
                        .background {
                            if message.isMe {
                                RoundedRectangle(cornerRadius: 20, style: .continuous)
                                    .fill(Fx.ember)
                            } else {
                                RoundedRectangle(cornerRadius: 20, style: .continuous)
                                    .fill(.ultraThinMaterial)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                                            .strokeBorder(Fx.hairline(scheme), lineWidth: 1)
                                    )
                            }
                        }
                    Text(message.time)
                        .font(FxType.micro)
                        .foregroundStyle(Fx.muted(scheme))
                }
                if !message.isMe { Spacer(minLength: 48) }
            }
        }
    }
}

// MARK: - Chat screen

struct FusionChatScreen: View {
    let thread: FusionThread
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dismiss) private var dismiss
    @State private var draft: String = ""
    @State private var messages: [FusionMessage] = []

    var body: some View {
        ZStack {
            AuroraBackdrop()

            VStack(spacing: 0) {
                header

                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 10) {
                            ForEach(messages) { message in
                                FusionBubble(message: message)
                                    .id(message.id)
                            }
                        }
                        .padding(.horizontal, FxMetric.gutter)
                        .padding(.vertical, 14)
                    }
                    .onAppear {
                        if let last = messages.last {
                            proxy.scrollTo(last.id, anchor: .bottom)
                        }
                    }
                    .onChange(of: messages.count) { _, _ in
                        if let last = messages.last {
                            withAnimation(FxMotion.soft) {
                                proxy.scrollTo(last.id, anchor: .bottom)
                            }
                        }
                    }
                }

                composer
            }
        }
        .navigationBarBackButtonHidden(true)
        .onAppear {
            if messages.isEmpty { messages = thread.messages }
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            Button { dismiss() } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(.primary)
                    .frame(width: 38, height: 38)
                    .background(.ultraThinMaterial, in: Circle())
            }
            .buttonStyle(FxPressStyle())

            SquircleTile(text: thread.initials, pigment: thread.pigment, size: 40)

            VStack(alignment: .leading, spacing: 2) {
                Text(thread.name)
                    .font(FxType.headline)
                    .foregroundStyle(.primary)
                Text("Đang hoạt động")
                    .font(FxType.caption)
                    .foregroundStyle(Fx.mint)
            }
            Spacer()

            Button { } label: {
                Image(systemName: "phone.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Fx.amber)
                    .frame(width: 38, height: 38)
                    .background(.ultraThinMaterial, in: Circle())
            }
            .buttonStyle(FxPressStyle())
        }
        .padding(.horizontal, FxMetric.gutter)
        .padding(.vertical, 10)
    }

    private var composer: some View {
        HStack(spacing: 10) {
            TextField("Nhắn tin…", text: $draft)
                .font(FxType.body)
                .padding(.horizontal, 16).padding(.vertical, 12)
                .background(.ultraThinMaterial, in: Capsule())
                .overlay(Capsule().strokeBorder(Fx.hairline(scheme), lineWidth: 1))

            Button {
                send()
            } label: {
                Image(systemName: "arrow.up")
                    .font(.system(size: 17, weight: .heavy))
                    .foregroundStyle(.white)
                    .frame(width: 46, height: 46)
                    .background(Fx.ember, in: Circle())
                    .shadow(color: Fx.amber.opacity(0.4), radius: 10, x: 0, y: 5)
            }
            .buttonStyle(FxPressStyle())
            .disabled(draft.trimmingCharacters(in: .whitespaces).isEmpty)
            .opacity(draft.trimmingCharacters(in: .whitespaces).isEmpty ? 0.5 : 1)
        }
        .padding(.horizontal, FxMetric.gutter)
        .padding(.top, 8)
        .padding(.bottom, 10)
        .background(.ultraThinMaterial)
    }

    private func send() {
        let text = draft.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return }
        let now = DateFormatter.localizedString(from: Date(), dateStyle: .none, timeStyle: .short)
        messages.append(FusionMessage(text: text, isMe: true, time: now))
        draft = ""
    }
}

// MARK: - Chats list

struct FusionChatsScreen: View {
    @Environment(\.colorScheme) private var scheme
    @State private var openThread: FusionThread? = nil

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                hero
                searchPill
                FxSectionHeader(title: "Bento", action: "Xem tất cả") {}
                BentoGrid {
                    ForEach(FusionStore.discover.prefix(4)) { tile in
                        FxCard(pigment: tile.pigment, radius: FxMetric.radiusTile, padding: 14) {
                            VStack(alignment: .leading, spacing: 10) {
                                SquircleTile(symbol: tile.symbol, pigment: tile.pigment, size: 36)
                                Text(tile.title)
                                    .font(FxType.callout)
                                    .foregroundStyle(.primary)
                                Text(tile.subtitle)
                                    .font(FxType.caption)
                                    .foregroundStyle(Fx.muted(scheme))
                            }
                        }
                    }
                }
                FxSectionHeader(title: "Tin nhắn") {}
                VStack(spacing: 10) {
                    ForEach(FusionStore.threads) { thread in
                        Button {
                            openThread = thread
                        } label: {
                            threadRow(thread)
                        }
                        .buttonStyle(FxPressStyle())
                    }
                }
            }
            .padding(.horizontal, FxMetric.gutter)
            .padding(.top, 8)
            .padding(.bottom, 120)
        }
        .fullScreenCover(item: $openThread) { thread in
            FusionChatScreen(thread: thread)
        }
    }

    private var hero: some View {
        FxCard(pigment: Fx.violet, radius: FxMetric.radiusHero, padding: 20) {
            ZStack(alignment: .topTrailing) {
                VStack(alignment: .leading, spacing: 8) {
                    PigmentChip(text: "Zalo Glass", pigment: Fx.violet)
                    Text("Chào buổi chiều,\nMinh 👋")
                        .font(FxType.hero)
                        .foregroundStyle(.primary)
                    Text("3 tin nhắn mới · 2 nhắc hẹn hôm nay")
                        .font(FxType.caption)
                        .foregroundStyle(Fx.muted(scheme))
                }
                AuroraSheen()
                    .frame(height: 120)
                    .clipShape(RoundedRectangle(cornerRadius: FxMetric.radiusHero, style: .continuous))
            }
        }
    }

    private var searchPill: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Fx.muted(scheme))
            Text("Tìm bạn bè, tin nhắn…")
                .font(FxType.callout)
                .foregroundStyle(Fx.muted(scheme))
            Spacer()
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(Fx.hairline(scheme), lineWidth: 1))
    }

    private func threadRow(_ thread: FusionThread) -> some View {
        HStack(spacing: 12) {
            SquircleTile(text: thread.initials, pigment: thread.pigment, size: 48)
            VStack(alignment: .leading, spacing: 3) {
                Text(thread.name)
                    .font(FxType.callout)
                    .foregroundStyle(.primary)
                Text(thread.lastMessage)
                    .font(FxType.caption)
                    .foregroundStyle(Fx.muted(scheme))
                    .lineLimit(1)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 6) {
                Text(thread.time)
                    .font(FxType.micro)
                    .foregroundStyle(Fx.muted(scheme))
                if thread.unread > 0 {
                    Text("\(thread.unread)")
                        .font(FxType.micro)
                        .foregroundStyle(.white)
                        .padding(.horizontal, 7).padding(.vertical, 3)
                        .background(Fx.amber, in: Capsule())
                }
            }
        }
        .padding(12)
        .background(.ultraThinMaterial,
                    in: RoundedRectangle(cornerRadius: FxMetric.radiusTile, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: FxMetric.radiusTile, style: .continuous)
                .strokeBorder(Fx.hairline(scheme), lineWidth: 1)
        )
    }
}

// MARK: - Contacts

struct FusionContactsScreen: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("Danh bạ")
                    .font(FxType.hero)
                    .foregroundStyle(.primary)
                    .padding(.top, 8)

                BentoGrid {
                    ForEach(FusionStore.contacts) { contact in
                        FxCard(pigment: contact.pigment, radius: FxMetric.radiusTile, padding: 14) {
                            VStack(alignment: .leading, spacing: 10) {
                                SquircleTile(text: contact.initials, pigment: contact.pigment, size: 46)
                                Text(contact.name)
                                    .font(FxType.callout)
                                    .foregroundStyle(.primary)
                                Text(contact.status)
                                    .font(FxType.caption)
                                    .foregroundStyle(Fx.muted(scheme))
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, FxMetric.gutter)
            .padding(.bottom, 120)
        }
    }
}

// MARK: - Discover

struct FusionDiscoverScreen: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("Khám phá")
                    .font(FxType.hero)
                    .foregroundStyle(.primary)
                    .padding(.top, 8)

                BentoGrid(columns: 1) {
                    ForEach(FusionStore.discover) { tile in
                        FxCard(pigment: tile.pigment, radius: FxMetric.radiusCard, padding: 16) {
                            HStack(spacing: 14) {
                                SquircleTile(symbol: tile.symbol, pigment: tile.pigment, size: 50)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(tile.title)
                                        .font(FxType.headline)
                                        .foregroundStyle(.primary)
                                    Text(tile.subtitle)
                                        .font(FxType.caption)
                                        .foregroundStyle(Fx.muted(scheme))
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundStyle(Fx.muted(scheme))
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, FxMetric.gutter)
            .padding(.bottom, 120)
        }
    }
}

// MARK: - Me

struct FusionMeScreen: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                FxCard(pigment: Fx.amber, radius: FxMetric.radiusHero, padding: 20) {
                    HStack(spacing: 14) {
                        SquircleTile(text: "M", pigment: Fx.amber, size: 64)
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Minh")
                                .font(FxType.title)
                                .foregroundStyle(.primary)
                            Text("Zalo ID · 0123456789")
                                .font(FxType.caption)
                                .foregroundStyle(Fx.muted(scheme))
                        }
                        Spacer()
                    }
                }

                BentoGrid {
                    statCard(title: "Tin nhắn", value: "128", pigment: Fx.violet)
                    statCard(title: "Bạn bè", value: "64", pigment: Fx.mint)
                    statCard(title: "Nhắc hẹn", value: "3", pigment: Fx.amber)
                    statCard(title: "Nhóm", value: "8", pigment: Fx.rose)
                }
            }
            .padding(.horizontal, FxMetric.gutter)
            .padding(.top, 8)
            .padding(.bottom, 120)
        }
    }

    private func statCard(title: String, value: String, pigment: Color) -> some View {
        FxCard(pigment: pigment, radius: FxMetric.radiusTile, padding: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text(value)
                    .font(.system(size: 28, weight: .heavy, design: .rounded))
                    .foregroundStyle(pigment)
                Text(title)
                    .font(FxType.caption)
                    .foregroundStyle(Fx.muted(scheme))
            }
        }
    }
}
