import SwiftUI
import UIKit

// ─────────────────────────────────────────────────────────────────────────────
// Components.swift — Native building blocks (DESIGN.md §4). Every metric, colour
// and font comes from Theme.swift; screens in App.swift only compose these.
// ─────────────────────────────────────────────────────────────────────────────

// MARK: - Press feedback

/// Pressed state: opacity 0.7 and scale 0.97 (pass scale: 1 for rows inside a panel).
struct PressStyle: ButtonStyle {
    var scale: CGFloat = Theme.Motion.pressedScale
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? Theme.Motion.pressedOpacity : 1)
            .scaleEffect(configuration.isPressed ? scale : 1)
            .animation(Theme.Motion.press, value: configuration.isPressed)
    }
}

// MARK: - Titles and labels

/// 34pt bold large title, left-aligned on the page margin.
struct ScreenTitle: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text)
            .font(Theme.Typo.largeTitle)
            .foregroundStyle(Theme.Palette.ink)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, Theme.Space.titleTop)
            .accessibilityAddTraits(.isHeader)
    }
}

/// 15pt semibold grey label above a panel.
struct SectionLabel: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text)
            .font(Theme.Typo.label)
            .foregroundStyle(Theme.Palette.ink2)
            .padding(.leading, Theme.Space.labelInset)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Panels

/// The container for everything: frosted glass, 0.5pt lit rim, one soft shadow.
struct GlassPanel<Content: View>: View {
    let radius: CGFloat
    let clear: Bool
    let content: Content
    init(radius: CGFloat = Theme.Radius.panel, clear: Bool = false, @ViewBuilder content: () -> Content) {
        self.radius = radius
        self.clear = clear
        self.content = content()
    }
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            // Content panels use a standard material. Liquid Glass stays on the
            // functional layer (navigation, toolbars and interactive controls).
            .background(clear ? AnyShapeStyle(.ultraThinMaterial) : AnyShapeStyle(.regularMaterial), in: shape)
            .overlay(shape.strokeBorder(Theme.rim, lineWidth: Theme.Rim.width))
            .shadow(color: Theme.Palette.shadow, radius: Theme.Shadow.radius, x: 0, y: Theme.Shadow.y)
    }
}

/// A list panel: rows supply their own height, the panel adds 4pt top and bottom.
struct ListPanel<Content: View>: View {
    let content: Content
    init(@ViewBuilder content: () -> Content) { self.content = content() }
    var body: some View {
        GlassPanel(radius: Theme.Radius.panel) {
            VStack(spacing: 0) { content }
                .padding(.vertical, Theme.Space.listPanelPad)
        }
    }
}

/// 0.5pt hairline inset 60pt from the panel's left edge, flush right.
struct RowSeparator: View {
    var body: some View {
        Rectangle()
            .fill(Theme.Palette.hairline)
            .frame(height: Theme.Rim.width)
            .padding(.leading, Theme.Space.separatorInset)
    }
}

// MARK: - Rows

/// Bare glyph in the 30pt icon column. Ink 2 by default; amber only on the one current row.
struct RowGlyph: View {
    let symbol: String
    var color: Color = Theme.Palette.ink2
    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: Theme.Size.glyphRow, weight: .medium))
            .foregroundStyle(color)
            .frame(width: Theme.Space.iconColumn)
    }
}

struct ChevronGlyph: View {
    var body: some View {
        Image(systemName: "chevron.right")
            .font(.system(size: Theme.Size.glyphChevron, weight: .semibold))
            .foregroundStyle(Theme.Palette.ink3)
    }
}

/// 54pt single-line / 66pt two-line row. Grows rather than truncating when type is large.
struct Row<Leading: View, Trailing: View>: View {
    let title: String
    let sub: String?
    let emphasized: Bool
    let titleLines: Int
    let leading: Leading
    let trailing: Trailing

    init(title: String, sub: String? = nil, emphasized: Bool = false, titleLines: Int = 1,
         @ViewBuilder leading: () -> Leading, @ViewBuilder trailing: () -> Trailing) {
        self.title = title
        self.sub = sub
        self.emphasized = emphasized
        self.titleLines = titleLines
        self.leading = leading()
        self.trailing = trailing()
    }

    var body: some View {
        HStack(spacing: Theme.Space.iconGap) {
            leading.frame(width: Theme.Space.iconColumn)
            VStack(alignment: .leading, spacing: Theme.Space.rowTextGap) {
                Text(title)
                    .font(emphasized ? Theme.Typo.bodyStrong : Theme.Typo.body)
                    .foregroundStyle(Theme.Palette.ink)
                    .lineLimit(titleLines)
                if let sub {
                    Text(sub)
                        .font(Theme.Typo.note)
                        .foregroundStyle(Theme.Palette.ink2)
                        .lineLimit(2)
                }
            }
            Spacer(minLength: Theme.Space.valueGap)
            trailing
        }
        .padding(.horizontal, Theme.Space.panelPad)
        .frame(minHeight: sub == nil ? Theme.Space.row : Theme.Space.rowTwoLine)
        .contentShape(Rectangle())
    }
}

extension Row where Trailing == EmptyView {
    init(title: String, sub: String? = nil, emphasized: Bool = false, titleLines: Int = 1,
         @ViewBuilder leading: () -> Leading) {
        self.init(title: title, sub: sub, emphasized: emphasized, titleLines: titleLines,
                  leading: leading, trailing: { EmptyView() })
    }
}

/// Form field row: title at left, the value or placeholder right-aligned. No boxed inputs.
struct FieldRow<Field: View>: View {
    let symbol: String
    let title: String
    let field: Field
    init(symbol: String, title: String, @ViewBuilder field: () -> Field) {
        self.symbol = symbol
        self.title = title
        self.field = field()
    }
    var body: some View {
        HStack(spacing: Theme.Space.iconGap) {
            RowGlyph(symbol: symbol)
            Text(title)
                .font(Theme.Typo.body)
                .foregroundStyle(Theme.Palette.ink)
                .fixedSize()
            field.frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(.horizontal, Theme.Space.panelPad)
        .frame(minHeight: Theme.Space.row)
    }
}

/// Trailing value of a menu row: Ink 2 value + a small Ink 3 chevron.
struct MenuValue: View {
    let text: String
    var body: some View {
        HStack(spacing: Theme.Space.valueGap) {
            Text(text)
                .font(Theme.Typo.value)
                .foregroundStyle(Theme.Palette.ink2)
            Image(systemName: "chevron.up.chevron.down")
                .font(.system(size: Theme.Size.glyphMenu, weight: .semibold))
                .foregroundStyle(Theme.Palette.ink3)
        }
    }
}

// MARK: - Buttons and chips

/// Glyph only: a 44pt glass circle. Use as a Menu label; GlassCircleButton wraps it for taps.
struct GlassCircleLabel: View {
    let symbol: String
    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: Theme.Size.glyphToolbar, weight: .medium))
            .foregroundStyle(Theme.Palette.ink)
            .frame(width: Theme.Size.control, height: Theme.Size.control)
            .glassSurface(Circle(), interactive: true)
    }
}

/// Toolbar circle: 44pt glass, 20pt ink glyph.
struct GlassCircleButton: View {
    let symbol: String
    let label: String
    let action: () -> Void
    var body: some View {
        Button(action: action) { GlassCircleLabel(symbol: symbol) }
            .buttonStyle(PressStyle())
            .accessibilityLabel(label)
    }
}

/// The one primary button per screen: full-width 50pt capsule, glow fill, ink label.
struct PrimaryCapsuleButton: View {
    let title: String
    var symbol: String? = nil
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: Theme.Space.valueGap) {
                if let symbol { Image(systemName: symbol).font(.system(size: Theme.Size.glyphButton, weight: .semibold)) }
                Text(title).font(Theme.Typo.bodyStrong)
            }
            .foregroundStyle(Theme.Palette.onGlow)
            .frame(maxWidth: .infinity)
            .frame(height: Theme.Size.primaryButton)
            .background(Theme.Palette.glow, in: Capsule())
            .overlay(Capsule().strokeBorder(Theme.rim, lineWidth: Theme.Rim.width))
        }
        .buttonStyle(PressStyle())
    }
}

/// Well-filled capsule, 28pt tall, 13pt medium Ink 2.
struct Chip: View {
    let text: String
    var body: some View {
        Text(text)
            .font(Theme.Typo.chip)
            .foregroundStyle(Theme.Palette.ink2)
            .padding(.horizontal, Theme.Space.chipPad)
            .frame(height: Theme.Size.chip)
            .background(Theme.Palette.well, in: Capsule())
    }
}

/// Glass capsule, 44pt tall, magnifier in Ink 2, placeholder in Ink 3.
struct SearchField: View {
    @Binding var text: String
    var prompt = "Search"
    var body: some View {
        HStack(spacing: Theme.Space.valueGap) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: Theme.Size.glyphSearch, weight: .medium))
                .foregroundStyle(Theme.Palette.ink2)
            TextField("", text: $text, prompt: Text(prompt).foregroundStyle(Theme.Palette.ink3))
                .font(Theme.Typo.body)
                .foregroundStyle(Theme.Palette.ink)
                .submitLabel(.search)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            if !text.isEmpty {
                Button { text = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.Palette.ink3)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, Theme.Space.searchPad)
        .frame(height: Theme.Size.control)
        .glassSurface(Capsule())
    }
}

// MARK: - Avatar

/// Greyscale initial on a well circle: no tinted backgrounds, system font.
struct Avatar: View {
    let name: String
    var size: CGFloat = Theme.Size.avatar
    var body: some View {
        Text(String(name.prefix(1)).uppercased())
            .font(.system(size: size * 0.42, weight: .semibold))
            .foregroundStyle(Theme.Palette.ink2)
            .frame(width: size, height: size)
            .background(Theme.Palette.well, in: Circle())
    }
}

// MARK: - Atmosphere

/// Painted once behind a whole screen: warm-white canvas, cool mist fading from the top,
/// one warm glow at the top right. The Background setting swaps the mist/glow colours,
/// tints them with a picked colour, or lays a photo under a canvas scrim.
struct Backdrop: View {
    @AppStorage("bgKind") var kind = "system"
    @AppStorage("bgColor") var color = Theme.defaultBackdropColor
    @AppStorage("bgRev") var rev = 0
    static var url: URL { URL.documentsDirectory.appending(path: "bg.jpg") }

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .top) {
                Theme.Palette.canvas
                layers(geo.size)
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
        }
        .ignoresSafeArea()
        .id(rev)
    }

    @ViewBuilder
    func layers(_ size: CGSize) -> some View {
        if kind == "photo", let i = UIImage(contentsOfFile: Backdrop.url.path) {
            Image(uiImage: i).resizable().scaledToFill()
                .frame(width: size.width, height: size.height).clipped()
            Theme.Palette.canvas.opacity(Theme.Atmosphere.photoScrim)
        } else if kind == "color" {
            atmosphere(Theme.Atmosphere.Preset(top: color.opacity(0.6), glow: color.opacity(0.35)), size)
        } else {
            atmosphere(Theme.Atmosphere.presets[kind] ?? Theme.Atmosphere.native, size)
        }
    }

    func atmosphere(_ p: Theme.Atmosphere.Preset, _ size: CGSize) -> some View {
        let r = Theme.Atmosphere.glowRadius
        return ZStack(alignment: .topLeading) {
            LinearGradient(colors: [p.top.opacity(Theme.Atmosphere.mistAlpha), p.top.opacity(0)],
                           startPoint: .top, endPoint: .bottom)
                .frame(width: size.width, height: Theme.Atmosphere.mistHeight)
            // A restrained multi-reference atmosphere: sky blue, lilac and warm horizon
            // sit behind the material only. The glass remains the foreground material.
            RadialGradient(colors: [p.glow, p.glow.opacity(0)], center: .center, startRadius: 0, endRadius: r)
                .frame(width: r * 2, height: r * 2)
                .position(x: size.width * Theme.Atmosphere.glowX, y: Theme.Atmosphere.glowY)
            RadialGradient(colors: [Theme.Palette.cerulean.opacity(0.055), .clear],
                           center: .center, startRadius: 0, endRadius: r * 0.95)
                .frame(width: r * 1.9, height: r * 1.9)
                .position(x: size.width * 0.10, y: size.height * 0.34)
            RadialGradient(colors: [Theme.Palette.lilac.opacity(0.045), .clear],
                           center: .center, startRadius: 0, endRadius: r * 0.85)
                .frame(width: r * 1.7, height: r * 1.7)
                .position(x: size.width * 0.88, y: size.height * 0.64)
            LinearGradient(colors: [Theme.Palette.apricot.opacity(0.035), .clear],
                           startPoint: .bottom, endPoint: .center)
            LinearGradient(colors: [Theme.Palette.afterglow.opacity(0.55), .clear],
                           startPoint: .bottom, endPoint: .center)
            RadialGradient(colors: [Theme.Palette.ember.opacity(0.06), .clear],
                           center: .center, startRadius: 0, endRadius: r * 0.8)
                .frame(width: r * 1.6, height: r * 1.6)
                .position(x: size.width * 0.16, y: size.height * 0.86)
            RadialGradient(colors: [Theme.Palette.faience.opacity(0.30), .clear],
                           center: .center, startRadius: 0, endRadius: r * 1.1)
                .frame(width: r * 2.2, height: r * 2.2)
                .position(x: size.width * 0.62, y: size.height * 0.98)
            RadialGradient(colors: [Theme.Palette.honey.opacity(0.10), .clear],
                           center: .center, startRadius: 0, endRadius: r * 0.45)
                .frame(width: r * 0.9, height: r * 0.9)
                .position(x: size.width * 0.82, y: size.height * 0.10)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }
}

// MARK: - Tab bar

/// Floating glass capsule with a well-coloured selection pill that slides between tabs.
/// "Docked" (Settings → Tab bar) spans the screen edge to edge, still translucent and with no hairline.
struct NativeTabBar: View {
    @Binding var sel: Int
    @AppStorage("tabStyle") var style = "float"
    @AppStorage("tabLabels") var labels = true
    @Environment(\.themeTint) var tint
    @Namespace var pill

    static let items: [(symbol: String, title: String)] = [
        ("bubble.left.and.bubble.right", "Chats"),
        ("newspaper", "Newsfeed"),
        ("person.2", "Contacts"),
        ("person.crop.circle", "Profile")
    ]

    var row: some View {
        HStack(spacing: 0) {
            ForEach(Array(Self.items.enumerated()), id: \.offset) { i, t in
                Button {
                    withAnimation(Theme.Motion.tabSlide) { sel = i }
                } label: {
                    VStack(spacing: Theme.Space.rowTextGap) {
                        Image(systemName: t.symbol).font(.system(size: Theme.Size.glyphTab))
                        if labels { Text(t.title).font(Theme.Typo.tab) }
                    }
                    .foregroundStyle(sel == i ? tint : Theme.Palette.ink)
                    .frame(maxWidth: .infinity)
                    .frame(height: Theme.Size.tabItem)
                    .background {
                        if sel == i { Capsule().fill(Theme.Palette.well).matchedGeometryEffect(id: "pill", in: pill) }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(t.title)
            }
        }
        .padding(Theme.Size.tabInset)
        .frame(height: Theme.Size.tabBar)
    }

    var body: some View {
        if style == "float" {
            row
                .glassSurface(Capsule())
                .padding(.horizontal, Theme.Space.tabBarSide)
                .padding(.bottom, Theme.Space.tabBarBottom)
        } else {
            row
                .frame(maxWidth: .infinity)
                .background {
                    ZStack {
                        Rectangle().fill(.ultraThinMaterial)
                        Rectangle().fill(Theme.Palette.glass)
                    }
                    .ignoresSafeArea(edges: .bottom)
                }
        }
    }
}

/// Like ListPanel, but rows are only built as they scroll into view (long chat lists).
struct LazyListPanel<Content: View>: View {
    let content: Content
    init(@ViewBuilder content: () -> Content) { self.content = content() }
    var body: some View {
        GlassPanel(radius: Theme.Radius.panel) {
            LazyVStack(spacing: 0) { content }
                .padding(.vertical, Theme.Space.listPanelPad)
        }
    }
}
