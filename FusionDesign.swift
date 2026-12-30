import SwiftUI

// ─────────────────────────────────────────────────────────────────────────────
// FusionDesign.swift — the new design system. Written from scratch.
// 25 style languages folded into one: aurora gradients, glassmorphism, bento
// grids, neo-brutalist edges, editorial type, soft neumorphic depth, material
// you pigment, swiss spacing, kinetic motion, tactile squircle tiles.
// ─────────────────────────────────────────────────────────────────────────────

// MARK: - Colour

extension Color {
    /// Hex literal → Color. Named `fusionHex` so it can never collide with an
    /// older helper left in the project.
    init(fusionHex hex: UInt32, alpha: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: alpha)
    }
}

/// The pigment system. Every accent in the app comes from here.
enum Fx {
    static let amber   = Color(fusionHex: 0xFF8A00)
    static let honey   = Color(fusionHex: 0xFFC65C)
    static let violet  = Color(fusionHex: 0x6C5CE7)
    static let mint    = Color(fusionHex: 0x00C2A8)
    static let rose    = Color(fusionHex: 0xFF4D6D)
    static let sky     = Color(fusionHex: 0x3BA9FF)

    /// The signature aurora sweep used on hero surfaces.
    static let aurora = LinearGradient(
        colors: [violet, sky, mint, honey],
        startPoint: .topLeading, endPoint: .bottomTrailing
    )

    /// Warm pigment for outgoing messages and primary actions.
    static let ember = LinearGradient(
        colors: [Color(fusionHex: 0xFF9A2E), Color(fusionHex: 0xFF5F3D)],
        startPoint: .topLeading, endPoint: .bottomTrailing
    )
}

// MARK: - Adaptive surface tokens

extension Fx {
    static func canvas(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(fusionHex: 0x07080B) : Color(fusionHex: 0xF4F1EA)
    }
    static func surface(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(fusionHex: 0x12141A) : Color(fusionHex: 0xFFFFFF)
    }
    static func ink(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(fusionHex: 0xF2F3F5) : Color(fusionHex: 0x14161A)
    }
    static func muted(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(fusionHex: 0x9AA0AC) : Color(fusionHex: 0x6B7280)
    }
    static func hairline(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color.white.opacity(0.10) : Color.black.opacity(0.08)
    }
}

// MARK: - Metrics

enum FxMetric {
    static let gutter: CGFloat = 18
    static let gap: CGFloat = 12
    static let radiusTile: CGFloat = 22
    static let radiusCard: CGFloat = 28
    static let radiusHero: CGFloat = 34
    static let radiusPill: CGFloat = 999
    static let tabBarHeight: CGFloat = 62
}

// MARK: - Type scale

enum FxType {
    static let hero      = Font.system(size: 34, weight: .heavy, design: .rounded)
    static let title     = Font.system(size: 24, weight: .bold, design: .rounded)
    static let headline  = Font.system(size: 17, weight: .bold, design: .rounded)
    static let body      = Font.system(size: 16, weight: .regular)
    static let callout   = Font.system(size: 15, weight: .medium)
    static let caption   = Font.system(size: 12, weight: .semibold, design: .rounded)
    static let micro     = Font.system(size: 10, weight: .bold, design: .rounded)
}

// MARK: - Motion

enum FxMotion {
    static let snap = Animation.spring(response: 0.34, dampingFraction: 0.78)
    static let soft = Animation.spring(response: 0.5, dampingFraction: 0.86)
    static let drift = Animation.easeInOut(duration: 9).repeatForever(autoreverses: true)
}

// MARK: - Aurora backdrop

/// The living background: three blurred pigment blobs drifting over the canvas.
/// Sits behind every screen; cheap (no blur on content, only on the blobs).
struct AuroraBackdrop: View {
    @Environment(\.colorScheme) private var scheme
    @State private var drift = false

    var body: some View {
        ZStack {
            Fx.canvas(scheme).ignoresSafeArea()

            Circle()
                .fill(Fx.violet.opacity(scheme == .dark ? 0.55 : 0.30))
                .frame(width: 320, height: 320)
                .blur(radius: 90)
                .offset(x: drift ? -110 : -60, y: drift ? -260 : -200)

            Circle()
                .fill(Fx.mint.opacity(scheme == .dark ? 0.42 : 0.26))
                .frame(width: 300, height: 300)
                .blur(radius: 95)
                .offset(x: drift ? 130 : 90, y: drift ? -90 : -150)

            Circle()
                .fill(Fx.amber.opacity(scheme == .dark ? 0.34 : 0.22))
                .frame(width: 280, height: 280)
                .blur(radius: 100)
                .offset(x: drift ? -40 : 20, y: drift ? 330 : 400)
        }
        .ignoresSafeArea()
        .onAppear {
            withAnimation(FxMotion.drift) { drift = true }
        }
    }
}

// MARK: - Glass card

/// The one card primitive. Material, lit rim, optional pigment edge, soft shadow.
struct FxCard<Content: View>: View {
    @Environment(\.colorScheme) private var scheme
    var pigment: Color = Fx.amber
    var radius: CGFloat = FxMetric.radiusCard
    var padding: CGFloat = 16
    @ViewBuilder var content: () -> Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content()
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.ultraThinMaterial, in: shape)
            .overlay(shape.strokeBorder(
                LinearGradient(colors: [.white.opacity(scheme == .dark ? 0.22 : 0.7),
                                        .white.opacity(0.04)],
                               startPoint: .topLeading, endPoint: .bottomTrailing),
                lineWidth: 1))
            .shadow(color: pigment.opacity(scheme == .dark ? 0.22 : 0.14),
                    radius: 18, x: 0, y: 10)
    }
}

// MARK: - Squircle tile

/// Pigment tile with a glyph — the atom of the new UI (avatars, tabs, tiles).
struct SquircleTile: View {
    var symbol: String? = nil
    var text: String? = nil
    var pigment: Color = Fx.amber
    var size: CGFloat = 44

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.34, style: .continuous)
        ZStack {
            shape.fill(
                LinearGradient(colors: [pigment.opacity(0.95), pigment.opacity(0.58)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
            )
            if let symbol {
                Image(systemName: symbol)
                    .font(.system(size: size * 0.42, weight: .semibold))
                    .foregroundStyle(.white)
            } else if let text {
                Text(text)
                    .font(.system(size: size * 0.40, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
            }
        }
        .frame(width: size, height: size)
        .overlay(shape.strokeBorder(.white.opacity(0.30), lineWidth: 0.8))
        .shadow(color: pigment.opacity(0.30), radius: 8, x: 0, y: 4)
    }
}

// MARK: - Pigment chip

/// Small capsule label with a dot.
struct PigmentChip: View {
    var text: String
    var pigment: Color = Fx.amber

    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(pigment).frame(width: 6, height: 6)
            Text(text)
                .font(FxType.caption)
                .foregroundStyle(.primary)
        }
        .padding(.horizontal, 10).padding(.vertical, 5)
        .background(pigment.opacity(0.14), in: Capsule())
        .overlay(Capsule().strokeBorder(pigment.opacity(0.28), lineWidth: 1))
    }
}

// MARK: - Section header

struct FxSectionHeader: View {
    var title: String
    var action: String? = nil
    var onAction: (() -> Void)? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(FxType.headline)
                .foregroundStyle(.primary)
            Spacer()
            if let action, let onAction {
                Button(action: onAction) {
                    Text(action)
                        .font(FxType.caption)
                        .foregroundStyle(Fx.amber)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

// MARK: - Bento grid

/// Two-column bento. Each child declares its own span via `.bento(span:)`.
struct BentoGrid<Content: View>: View {
    var columns: Int = 2
    @ViewBuilder var content: () -> Content

    var body: some View {
        let cols = Array(repeating: GridItem(.flexible(), spacing: FxMetric.gap),
                         count: columns)
        LazyVGrid(columns: cols, spacing: FxMetric.gap) {
            content()
        }
    }
}

// MARK: - Press feedback

/// Tactile press: scale + opacity, no haptics dependency.
struct FxPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(FxMotion.snap, value: configuration.isPressed)
    }
}

// MARK: - Shimmer

/// A slow aurora sheen for hero surfaces and loading states.
struct AuroraSheen: View {
    @State private var phase: CGFloat = -1

    var body: some View {
        GeometryReader { geo in
            LinearGradient(
                colors: [.clear, .white.opacity(0.22), .clear],
                startPoint: .leading, endPoint: .trailing
            )
            .frame(width: geo.size.width * 0.6)
            .offset(x: phase * geo.size.width * 1.6)
            .blur(radius: 12)
            .onAppear {
                withAnimation(.easeInOut(duration: 3.2).repeatForever(autoreverses: false)) {
                    phase = 1
                }
            }
        }
        .allowsHitTesting(false)
    }
}
