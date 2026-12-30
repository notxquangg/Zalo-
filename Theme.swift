import SwiftUI
import UIKit

// ─────────────────────────────────────────────────────────────────────────────
// Theme.swift — the single source of truth for the merged style:
//   Ripe Tally base  : oat canvas, pine ink, citron spark, big radii, rounded numerals
//   Iris Rungs merge : iris-blue hero surface, acid-lime "now" accent
//   Afterglow Ridges : dusk gradient sky, cream capsule CTA
// Solid cards, no glass. Screens and components only reference these tokens.
// ─────────────────────────────────────────────────────────────────────────────

// MARK: - Colour helpers

extension Color {
    /// sRGB colour from 0xRRGGBB.
    init(hex: UInt32, alpha: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: alpha)
    }

    /// A colour that follows the light / dark appearance.
    init(light: Color, dark: Color) {
        self.init(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(dark) : UIColor(light) })
    }
}

// MARK: - Tokens

enum Theme {

    // MARK: Colour
    enum Palette {
        // Surfaces — solid, no glass
        static let canvas    = Color(light: Color(hex: 0xF2F1EB), dark: Color(hex: 0x0C1711))
        static let well      = Color(light: Color(hex: 0xE8E7DF), dark: Color(hex: 0x1D3226))
        static let hairline  = Color(light: Color(hex: 0xE4E3DB), dark: Color(hex: 0x243A2D))
        static let glass      = Color(light: Color(hex: 0xFFFFFF), dark: Color(hex: 0x14231B))
        static let glassClear = Color(light: Color(hex: 0xFFFFFF, alpha: 0.86), dark: Color(hex: 0x14231B, alpha: 0.86))
        static let rimTop    = Color(light: Color(hex: 0xFFFFFF, alpha: 0.95), dark: Color(hex: 0xFFFFFF, alpha: 0.14))
        static let rimBottom = Color(light: Color(hex: 0xFFFFFF, alpha: 0.25), dark: Color(hex: 0xFFFFFF, alpha: 0.04))
        static let shadow    = Color(light: Color(hex: 0x11261C, alpha: 0.06), dark: Color.clear)
        static let segmentShadow = Color.black.opacity(0.06)

        // Text
        static let ink  = Color(light: Color(hex: 0x11261C), dark: Color(hex: 0xF1F3EC))
        static let ink2 = Color(light: Color(hex: 0x5E6B63), dark: Color(hex: 0xA5B3AA))
        static let ink3 = Color(light: Color(hex: 0x98A19A), dark: Color(hex: 0x6C7B72))
        /// Label colour on a glow fill: pine ink in both appearances.
        static let onGlow = Color(hex: 0x11261C)

        // Tint: pine action in light, citron spark in dark
        static let tint = Color(light: Color(hex: 0x12281E), dark: Color(hex: 0xD8F45B))
        static let glow = Color(light: Color(hex: 0xD8F45B), dark: Color(hex: 0xD8F45B))

        // Atmosphere
        static let mist  = Color(light: Color(hex: 0xF2F1EB), dark: Color(hex: 0x0C1711))
        static let haze  = Color(light: Color(hex: 0xFFF1DC), dark: Color(hex: 0x1A2A20))
        static let dusk  = Color(light: Color(hex: 0xF4E2C8), dark: Color(hex: 0x2A1C14))

        // Semantic (text or an 18pt glyph only)
        static let error   = Color(hex: 0xC2452D)
        static let success = Color(hex: 0x3F7D58)

        // Cross-style semantic pigments — content meaning only.
        static let cerulean = Color(hex: 0x2F80C8)
        static let periwinkle = Color(hex: 0x7885E8)
        static let lilac = Color(hex: 0xB9A9D8)
        static let apricot = Color(hex: 0xF0B27A)
        static let coral = Color(hex: 0xE87562)
        static let pine = Color(hex: 0x12281E)
        static let raspberry = Color(hex: 0xC85A83)
        static let seaGlass = Color(hex: 0x9CCBC8)
        static let honey = Color(hex: 0xE8B85C)
        static let vermilion = Color(hex: 0xE4482F)
        static let iris = Color(hex: 0x5546FF)
        static let faience = Color(hex: 0xC9DEEC)
        static let frost = Color(hex: 0xF1F5F7)
        static let tangerine = Color(hex: 0xFF6A3D)
        static let afterglow = Color(hex: 0xFEF4E8)
        static let aubergine = Color(hex: 0x3A1838)
        static let ember = Color(hex: 0xFF754C)
        static let moss = Color(hex: 0x3F5D4A)
        static let chartbuff = Color(hex: 0xE8D9B5)

        // Merged accents
        static let citron = Color(hex: 0xD8F45B)
        static let citronDeep = Color(light: Color(hex: 0x5C7A0B), dark: Color(hex: 0xC2E04A))
        static let lime = Color(hex: 0xD4F53C)
        static let cream = Color(hex: 0xFFF1DC)
        static let creamInk = Color(hex: 0x3A1A0C)
        static let irisDeep = Color(hex: 0x3A2BD9)
        static let irisSoft = Color(light: Color(hex: 0xE9E7FF), dark: Color(hex: 0x25224D))
    }

    /// Light-mode pine, stored in @AppStorage("accent"). While the stored value
    /// equals this, the adaptive `Palette.tint` is used.
    static let defaultAccent = Color(hex: 0x12281E)
    static let defaultBackdropColor = Color(hex: 0xF2F1EB)
    /// The tint the whole UI uses: the user's accent override, or the default.
    static func resolveTint(_ stored: Color) -> Color {
        stored.rawValue == defaultAccent.rawValue ? Palette.tint : stored
    }

    /// Hairline rim used on solid surfaces.
    static var rim: LinearGradient {
        LinearGradient(colors: [Palette.rimTop, Palette.rimBottom], startPoint: .top, endPoint: .bottom)
    }

    // MARK: Shape — big radii, nothing between 8 and 24
    enum Radius {
        static let track: CGFloat = 4
        static let ribbon: CGFloat = 8
        static let tile: CGFloat = 26
        static let panel: CGFloat = 30
        static let heroPanel: CGFloat = 34
    }

    enum Rim { static let width: CGFloat = 0.5 }

    enum Shadow {
        static let radius: CGFloat = 20
        static let y: CGFloat = 8
    }

    // MARK: Spacing
    enum Space {
        static let pageHero: CGFloat = 20
        static let pageList: CGFloat = 16
        static let panelGap: CGFloat = 14
        static let panelPair: CGFloat = 12
        static let panelPad: CGFloat = 18
        static let listPanelPad: CGFloat = 4
        static let row: CGFloat = 54
        static let rowTwoLine: CGFloat = 66
        static let iconColumn: CGFloat = 30
        static let iconGap: CGFloat = 12
        static let separatorInset: CGFloat = 60
        static let labelInset: CGFloat = 18
        static let labelGap: CGFloat = 8
        static let titleTop: CGFloat = 12
        static let tabBarSide: CGFloat = 20
        static let tabBarBottom: CGFloat = 6
        static let scrollTail: CGFloat = 24
        static let bubbleGap: CGFloat = 2
        static let bubbleTurnGap: CGFloat = 6
        static let bubbleInset: CGFloat = 56
        static let bubbleH: CGFloat = 16
        static let bubbleV: CGFloat = 10
        static let rowTextGap: CGFloat = 2
        static let valueGap: CGFloat = 8
        static let chipPad: CGFloat = 12
        static let chipGap: CGFloat = 8
        static let pillPad: CGFloat = 14
        static let searchPad: CGFloat = 16
        static let composerGap: CGFloat = 10
        static let composerLead: CGFloat = 16
        static let sendInset: CGFloat = 5
        static let composerV: CGFloat = 11
        static let sheetTop: CGFloat = 8
    }

    // MARK: Component sizes
    enum Size {
        static let control: CGFloat = 44
        static let tabBar: CGFloat = 62
        static let tabItem: CGFloat = 54
        static let tabInset: CGFloat = 4
        static let primaryButton: CGFloat = 50
        static let chip: CGFloat = 28
        static let sendButton: CGFloat = 34
        static let avatar: CGFloat = 30
        static let avatarPill: CGFloat = 24
        static let glyphRow: CGFloat = 18
        static let glyphToolbar: CGFloat = 20
        static let glyphTab: CGFloat = 24
        static let glyphChevron: CGFloat = 13
        static let glyphMenu: CGFloat = 12
        static let glyphSearch: CGFloat = 16
        static let glyphButton: CGFloat = 17
        static let glyphSend: CGFloat = 17
        static let mediaPlaceholder: CGFloat = 120
        static let grabber = CGSize(width: 36, height: 5)
        static let mediaMax: CGFloat = 240
        static let sliderWidth: CGFloat = 150
    }

    // MARK: Type — SF Rounded headlines and numerals (Iris Rungs), body stays SF.
    enum Typo {
        static let largeTitle  = Font.system(size: 34, weight: .heavy, design: .rounded)
        static let statement   = Font.system(size: 20, weight: .bold, design: .rounded)
        static let body        = Font.body
        static let bodyStrong  = Font.body.weight(.semibold)
        static let value       = Font.system(.body, design: .rounded).monospacedDigit()
        static let label       = Font.subheadline.weight(.semibold)
        static let note        = Font.subheadline
        static let stampLabel  = Font.footnote
        static let stampValue  = Font.system(size: 17, weight: .semibold, design: .rounded).monospacedDigit()
        static let chip        = Font.footnote.weight(.medium)
        static let caption     = Font.caption
        static let captionTabular = Font.caption.monospacedDigit()
        static let pill        = Font.system(size: 16, weight: .semibold)
        static let tab         = Font.system(size: 10, weight: .semibold)
        static func figure(_ size: CGFloat) -> Font { .system(size: size, weight: .semibold, design: .rounded) }
        static let figureHero: CGFloat = 96
        static let figurePanel: CGFloat = 64
        static let figureTile: CGFloat = 36
    }

    // MARK: Atmosphere — warm paper with a citron glow; dark is a dusk sky.
    enum Atmosphere {
        static let mistHeight: CGFloat = 330
        static let mistAlpha: Double = 0.9
        static let glowRadius: CGFloat = 250
        static let glowX: CGFloat = 0.92
        static let glowY: CGFloat = 85
        /// Citron glow at 30% (dark: about half).
        static let glow = Color(light: Color(hex: 0xD8F45B, alpha: 0.30), dark: Color(hex: 0xD8F45B, alpha: 0.14))
        struct Preset { let top: Color; let glow: Color }
        static let photoScrim: Double = 0.5
        static let presets: [String: Preset] = [
            "ocean": Preset(top: Color(light: Color(hex: 0xCFDDEA), dark: Color(hex: 0x16202B)),
                            glow: Color(light: Color(hex: 0xB9CFEA, alpha: 0.40), dark: Color(hex: 0x6F8FC0, alpha: 0.18))),
            "sunset": Preset(top: Palette.dusk,
                             glow: Color(light: Color(hex: 0xF2C97A, alpha: 0.45), dark: Color(hex: 0xE9B45C, alpha: 0.20))),
            "mint": Preset(top: Color(light: Color(hex: 0xD6E6DE), dark: Color(hex: 0x13201B)),
                           glow: Color(light: Color(hex: 0xBFE0CF, alpha: 0.40), dark: Color(hex: 0x6FB296, alpha: 0.18))),
            "graphite": Preset(top: Color(light: Color(hex: 0xD9D9DD), dark: Color(hex: 0x1C1C20)),
                               glow: Color(light: Color(hex: 0xC9C9CF, alpha: 0.40), dark: Color(hex: 0x7A7A82, alpha: 0.16))),
            "lilac": Preset(top: Color(light: Color(hex: 0xE7E3F0), dark: Color(hex: 0x211C2A)),
                            glow: Color(light: Color(hex: 0xB9A9D8, alpha: 0.25), dark: Color(hex: 0x8975B5, alpha: 0.15))),
            "seaGlass": Preset(top: Color(light: Color(hex: 0xDCEBED), dark: Color(hex: 0x14252A)),
                               glow: Color(light: Color(hex: 0x9CCBC8, alpha: 0.28), dark: Color(hex: 0x4D9694, alpha: 0.16))),
            "dusk": Preset(top: Color(light: Color(hex: 0xEAD9CC), dark: Color(hex: 0x241A1A)),
                           glow: Color(light: Color(hex: 0xF0B27A, alpha: 0.30), dark: Color(hex: 0xC87853, alpha: 0.17)))
        ]
        static let native = Preset(top: Palette.mist, glow: glow)
        static let fused = Preset(top: Palette.mist, glow: glow)
    }

    // MARK: Motion
    enum Motion {
        static let tabSlide = Animation.smooth(duration: 0.25)
        static let panelRise = Animation.easeOut(duration: 0.30)
        static let press = Animation.easeOut(duration: 0.12)
        static let pressedOpacity: Double = 0.7
        static let pressedScale: CGFloat = 0.97
    }
}

// MARK: - Tint in the environment

private struct ThemeTintKey: EnvironmentKey { static let defaultValue: Color = Theme.Palette.tint }

extension EnvironmentValues {
    /// The resolved accent (or the user's override). Set once in Root.
    var themeTint: Color {
        get { self[ThemeTintKey.self] }
        set { self[ThemeTintKey.self] = newValue }
    }
}

// MARK: - Solid surface

extension View {
    /// Hairline stroke + the one soft shadow, for surfaces that bring their own fill.
    func litEdge<S: InsettableShape>(_ shape: S) -> some View {
        self.overlay(shape.strokeBorder(Theme.Palette.hairline, lineWidth: Theme.Rim.width))
            .shadow(color: Theme.Palette.shadow, radius: Theme.Shadow.radius, x: 0, y: Theme.Shadow.y)
    }

    /// The app's one card surface: solid fill, hairline stroke, soft shadow.
    @ViewBuilder
    func glassSurface<S: InsettableShape>(_ shape: S, clear: Bool = false, interactive: Bool = false) -> some View {
        self.background {
            shape.fill(clear ? Theme.Palette.glassClear : Theme.Palette.glass)
        }
        .overlay(shape.strokeBorder(Theme.Palette.hairline, lineWidth: Theme.Rim.width))
        .shadow(color: Theme.Palette.shadow, radius: Theme.Shadow.radius, x: 0, y: Theme.Shadow.y)
    }
}

// MARK: - Profile, list and attach metrics

extension Theme.Size {
    static let avatarRow: CGFloat = 46
    static let avatarHero: CGFloat = 92
    static let banner: CGFloat = 150
    static let attachTile: CGFloat = 58
    static let voiceBars: CGFloat = 26
}

extension Theme.Space {
    static let attachGrid: CGFloat = 18
}

/// Kept for source compatibility; surfaces are solid now, so this is a passthrough.
struct GlassGroup<Content: View>: View {
    var spacing: CGFloat = Theme.Space.composerGap
    @ViewBuilder let content: () -> Content
    var body: some View { content() }
}
