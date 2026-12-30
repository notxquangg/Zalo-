import SwiftUI

// ─────────────────────────────────────────────────────────────────────────────
// FusionRoot.swift — the new app shell: a floating glass tab bar over the
// aurora backdrop, one screen per tab.
// ─────────────────────────────────────────────────────────────────────────────

enum FusionTab: Int, CaseIterable, Identifiable {
    case chats, contacts, discover, me

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .chats:    return "Chats"
        case .contacts: return "Danh bạ"
        case .discover: return "Khám phá"
        case .me:       return "Tôi"
        }
    }

    var symbol: String {
        switch self {
        case .chats:    return "bubble.left.and.bubble.right.fill"
        case .contacts: return "person.2.fill"
        case .discover: return "square.grid.2x2.fill"
        case .me:       return "person.crop.circle.fill"
        }
    }

    var pigment: Color {
        switch self {
        case .chats:    return Fx.amber
        case .contacts: return Fx.mint
        case .discover: return Fx.violet
        case .me:       return Fx.rose
        }
    }
}

// MARK: - Floating tab bar

struct FusionTabBar: View {
    @Binding var selection: FusionTab
    @Namespace private var ns
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack(spacing: 4) {
            ForEach(FusionTab.allCases) { tab in
                let active = tab == selection
                Button {
                    withAnimation(FxMotion.snap) { selection = tab }
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: tab.symbol)
                            .font(.system(size: 17, weight: .semibold))
                        Text(tab.title)
                            .font(FxType.micro)
                    }
                    .foregroundStyle(active ? .white : Fx.muted(scheme))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .background {
                        if active {
                            Capsule()
                                .fill(tab.pigment)
                                .matchedGeometryEffect(id: "tab", in: ns)
                                .shadow(color: tab.pigment.opacity(0.45), radius: 10, x: 0, y: 5)
                        }
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(Fx.hairline(scheme), lineWidth: 1))
        .shadow(color: .black.opacity(scheme == .dark ? 0.5 : 0.12), radius: 20, x: 0, y: 10)
        .padding(.horizontal, 22)
        .padding(.bottom, 6)
    }
}

// MARK: - Root

struct FusionRootView: View {
    @State private var tab: FusionTab = .chats

    var body: some View {
        ZStack(alignment: .bottom) {
            AuroraBackdrop()

            Group {
                switch tab {
                case .chats:    FusionChatsScreen()
                case .contacts: FusionContactsScreen()
                case .discover: FusionDiscoverScreen()
                case .me:       FusionMeScreen()
                }
            }
            .safeAreaInset(edge: .bottom) {
                Color.clear.frame(height: FxMetric.tabBarHeight + 14)
            }

            FusionTabBar(selection: $tab)
        }
        .preferredColorScheme(nil)
    }
}

#Preview {
    FusionRootView()
}
