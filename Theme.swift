import SwiftUI
import UIKit

// ─────────────────────────────────────────────────────────────────────────────
// Theme.swift — the single source of truth for the "Native" style (see DESIGN.md).
// Colours, corner radii, fonts and the layout metrics that make up the style all live
// here; screens and components only reference them. To restyle the app, change a token.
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

    // MARK: Colour (DESIGN.md §2)
    enum Palette {
        // Surfaces
        static let canvas    = Color(light: Color(hex: 0xF3F1EA), dark: Color(hex: 0x0C1A1F))   // Ripe Tally oat + Lastlight Towpath pine
        static let well      = Color(light: Color(hex: 0xE6E3D8), dark: Color(hex: 0x16292F))
        static let hairline  = Color(light: Color(hex: 0xE4E3DB), dark: Color(hex: 0x1E3238))
        static let glass      = Color(light: Color(hex: 0xFFFFFF, alpha: 0.72), dark: Color(hex: 0x16292F, alpha: 0.60))
        static let glassClear = Color(light: Color(hex: 0xFFFFFF, alpha: 0.50), dark: Color(hex: 0x16292F, alpha: 0.40))
        static let rimTop    = Color(light: Color(hex: 0xFFFFFF, alpha: 0.95), dark: Color(hex: 0xFFFFFF, alpha: 0.18))
        static let rimBottom = Color(light: Color(hex: 0xFFFFFF, alpha: 0.25), dark: Color(hex: 0xFFFFFF, alpha: 0.04))
        static let shadow    = Color(light: Color(hex: 0x111113, alpha: 0.07), dark: Color.clear)
        static let segmentShadow = Color.black.opacity(0.08)

        // Text
        static let ink  = Color(light: Color(hex: 0x11261C), dark: Color(hex: 0xF6F0E1))   // Ripe Tally pine ink / Lastlight cream
        static let ink2 = Color(light: Color(hex: 0x5E6B63), dark: Color(hex: 0xA9BFBE))
        static let ink3 = Color(light: Color(hex: 0x98A19A), dark: Color(hex: 0x5A6E6E))
        /// Label colour on a glow fill: ink in both appearances.
        static let onGlow = Color(hex: 0x111113)

        // Tint: one hue, small doses
        static let tint = Color(light: Color(hex: 0xB45309), dark: Color(hex: 0xFFB020))
        static let glow = Color(light: Color(hex: 0xFFC65C), dark: Color(hex: 0xFFC65C))

        // Atmosphere (only ever behind glass)
        static let mist  = Color(light: Color(hex: 0xDCE5EB), dark: Color(hex: 0x12242A))
        static let haze  = Color(light: Color(hex: 0xF7EAD7), dark: Color(hex: 0x1F1912))
        static let dusk  = Color(light: Color(hex: 0xF4E2C8), dark: Color(hex: 0x241B12))

        // Semantic (text or an 18pt glyph only)
        static let error   = Color(hex: 0xC2452D)
        static let success = Color(hex: 0x3F7D58)

        // Cross-style semantic pigments. Native amber remains the only global UI tint;
        // these hues are reserved for content meaning (media, status, routes, and group identity).
        static let cerulean = Color(hex: 0x2F80C8)       // Cerulean Taxiway / Frost Contour
        static let periwinkle = Color(hex: 0x7885E8)    // Periwinkle Oval / Aubergine Mobile
        static let lilac = Color(hex: 0xB9A9D8)         // Lilac Windowseat
        static let apricot = Color(hex: 0xF0B27A)       // Afterglow Ridges / Lastlight Towpath
        static let coral = Color(hex: 0xE87562)         // Tangerine Daybars / Garnet Whorl
        static let pine = Color(hex: 0x397B68)          // Ripe Tally / Skerry Relief
        static let raspberry = Color(hex: 0xC85A83)     // Raspberry Bulkhead
        static let seaGlass = Color(hex: 0x9CCBC8)      // Fathom Veil / Stacked Faience
        static let honey = Color(hex: 0xE8B85C)         // Honeyglass Rings
        static let vermilion = Color(hex: 0xE4482F)     // Stacked Faience / Skerry Relief route
        static let iris = Color(hex: 0x5546FF)          // Iris Rungs
        static let faience = Color(hex: 0xC9DEEC)       // Stacked Faience canvas
        static let frost = Color(hex: 0xF1F5F7)         // Porcelain Squall / Frost Contour
        static let tangerine = Color(hex: 0xFF6A3D)     // Tangerine Daybars
        static let afterglow = Color(hex: 0xFEF4E8)     // Afterglow Ridges canvas
        static let aubergine = Color(hex: 0x3A1838)     // Aubergine Mobile
        static let ember = Color(hex: 0xFF754C)         // Airglow Almucantar
        static let moss = Color(hex: 0x3F5D4A)          // Moss Rollerblind
        static let chartbuff = Color(hex: 0xE8D9B5)     // Chartbuff Skerry
    }

    /// Light-mode amber, stored in @AppStorage("accent"). While the stored value
    /// equals this, the adaptive `Palette.tint` is used (amber in dark mode too).
    static let defaultAccent = Color(hex: 0xB4791F)
    static let defaultBackdropColor = Color(hex: 0xDCE5EB)
    /// The tint the whole UI uses: the user's accent override, or Native amber.
    static func resolveTint(_ stored: Color) -> Color {
        stored.rawValue == defaultAccent.rawValue ? Palette.tint : stored
    }

    /// 0.5pt lit rim: white, bright at the top, faint at the bottom.
    static var rim: LinearGradient {
        LinearGradient(colors: [Palette.rimTop, Palette.rimBottom], startPoint: .top, endPoint: .bottom)
    }

    // MARK: Shape (DESIGN.md §5) — nothing between 8 and 24
    enum Radius {
        static let track: CGFloat = 4
        static let ribbon: CGFloat = 8       // picture in a row, bubble tail corner
        static let tile: CGFloat = 26        // tiles, single-row panels, bubbles, composer
        static let panel: CGFloat = 30       // list panels
        static let heroPanel: CGFloat = 34   // hero / chart panels, sheets
    }

    enum Rim { static let width: CGFloat = 0.5 }

    enum Shadow {                            // the only shadow in the system
        static let radius: CGFloat = 36
        static let y: CGFloat = 14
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
        static let bubbleInset: CGFloat = 56   // opposite-side margin of a bubble
        static let bubbleH: CGFloat = 16
        static let bubbleV: CGFloat = 10
        static let rowTextGap: CGFloat = 2
        static let valueGap: CGFloat = 8       // value → chevron, glyph → label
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
        static let control: CGFloat = 44       // toolbar circle, pill, search field
        static let tabBar: CGFloat = 62
        static let tabItem: CGFloat = 54
        static let tabInset: CGFloat = 4
        static let primaryButton: CGFloat = 50
        static let chip: CGFloat = 28
        static let sendButton: CGFloat = 34
        static let avatar: CGFloat = 30        // lives in the 30pt icon column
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

    // MARK: Type (DESIGN.md §3) — system font only; text styles so Dynamic Type works.
    // Figures, tab labels and stamps stay fixed, exactly as the spec says.
    enum Typo {
        static let largeTitle  = Font.largeTitle.weight(.heavy)                 // 34 / 700
        static let statement   = Font.title3.weight(.bold)                 // 20 / 600
        static let body        = Font.body                                     // 17 / 400
        static let bodyStrong  = Font.body.weight(.semibold)                   // 17 / 600
        static let value       = Font.body.monospacedDigit()                   // 17 / 400 tabular
        static let label       = Font.subheadline.weight(.semibold)            // 15 / 600
        static let note        = Font.subheadline                              // 15 / 400
        static let stampLabel  = Font.footnote                                 // 13 / 400
        static let stampValue  = Font.body.weight(.semibold).monospacedDigit() // 17 / 600
        static let chip        = Font.footnote.weight(.medium)                 // 13 / 500
        static let caption     = Font.caption                                  // 12 / 400
        static let captionTabular = Font.caption.monospacedDigit()
        static let pill        = Font.system(size: 16, weight: .semibold)      // toolbar pill label
        static let tab         = Font.system(size: 10, weight: .semibold)      // fixed
        static func figure(_ size: CGFloat) -> Font { .system(size: size, weight: .medium) }
        static let figureHero: CGFloat = 96
        static let figurePanel: CGFloat = 64
        static let figureTile: CGFloat = 36
    }

    // MARK: Atmosphere (DESIGN.md §4 "Quiet" backdrop)
    enum Atmosphere {
        static let mistHeight: CGFloat = 330
        static let mistAlpha: Double = 0.9
        static let glowRadius: CGFloat = 250
        static let glowX: CGFloat = 0.92       // fraction of width
        static let glowY: CGFloat = 85
        /// Native glow: #F2C97A at 34% (dark: about half).
        static let glow = Color(light: Color(hex: 0xF2C97A, alpha: 0.34), dark: Color(hex: 0xF3CB84, alpha: 0.17))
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
        /// Fused atmosphere: Native mist on top, Afterglow Ridges warm floor, Airglow ember at the
        /// top right, Cerulean Taxiway sky at the left, Stacked Faience wash at the bottom.
        static let fused = Preset(top: Palette.mist, glow: glow)
    }

    // MARK: Motion (DESIGN.md §6)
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
    /// The resolved amber (or the user's accent override). Set once in Root.
    var themeTint: Color {
        get { self[ThemeTintKey.self] }
        set { self[ThemeTintKey.self] = newValue }
    }
}

// MARK: - Glass surface

extension View {
    /// Rim + the one soft shadow, for surfaces that bring their own fill (e.g. a web view).
    func litEdge<S: InsettableShape>(_ shape: S) -> some View {
        self.overlay(shape.strokeBorder(Theme.rim, lineWidth: Theme.Rim.width))
            .shadow(color: Theme.Palette.shadow, radius: Theme.Shadow.radius, x: 0, y: Theme.Shadow.y)
    }

    /// Frosted glass: system Liquid Glass on iOS 26, translucent white + blur before that.
    /// Always with the lit rim and the one soft shadow.
    @ViewBuilder
    func glassSurface<S: InsettableShape>(_ shape: S, clear: Bool = false, interactive: Bool = false) -> some View {
        if #available(iOS 26, *) {
            let g: Glass = interactive ? .regular.interactive() : .regular
            self.glassEffect(g, in: shape)   // the system draws its own highlight and refraction
        } else {
            self.background {
                ZStack {
                    shape.fill(.ultraThinMaterial)
                    shape.fill(clear ? Theme.Palette.glassClear : Theme.Palette.glass)
                }
            }
            .litEdge(shape)
        }
    }
}

// MARK: - Profile, list and attach metrics

extension Theme.Size {
    static let avatarRow: CGFloat = 46        // chat list and contact rows
    static let avatarHero: CGFloat = 92       // profile picture
    static let banner: CGFloat = 150          // profile banner height
    static let attachTile: CGFloat = 58       // attach grid circle
    static let voiceBars: CGFloat = 26        // voice bubble waveform height
}

extension Theme.Space {
    static let attachGrid: CGFloat = 18
}

/// Lets neighbouring glass shapes blend and morph like one piece of liquid (iOS 26).
struct GlassGroup<Content: View>: View {
    var spacing: CGFloat = Theme.Space.composerGap
    @ViewBuilder let content: () -> Content
    var body: some View {
        if #available(iOS 26, *) { GlassEffectContainer(spacing: spacing) { content() } } else { content() }
    }
}
