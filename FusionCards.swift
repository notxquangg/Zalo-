import SwiftUI

// ─────────────────────────────────────────────────────────────────────────────
// FusionCards.swift — the "Zalo Glass" event cards.
// Every Zalo system event (reminder, pin, friend, group, notice) gets its own
// bold, layered card instead of one generic grey pill.
// ─────────────────────────────────────────────────────────────────────────────

/// Which card a system message should become.
enum EventKind {
    case reminder, pin, friend, group, plain

    init(_ text: String) {
        let l = text.lowercased()
        if l.contains("reminder") || l.contains("nhắc") { self = .reminder }
        else if l.contains("pinned") || l.contains("pin") || l.contains("ghim") { self = .pin }
        else if l.contains("friend") || l.contains("bạn bè") { self = .friend }
        else if l.contains("group") || l.contains("nhóm") || l.contains("invited")
                    || l.contains("approved") || l.contains("join") || l.contains("tham gia") { self = .group }
        else { self = .plain }
    }
}

/// Shared chrome: a squircle tile with a lit rim, a pigment wash and the event glyph.
struct EventGlyphTile: View {
    let symbol: String
    let pigment: Color
    var size: CGFloat = 38

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.34, style: .continuous)
        Image(systemName: symbol)
            .font(.system(size: size * 0.44, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(
                LinearGradient(colors: [pigment.opacity(0.95), pigment.opacity(0.62)],
                               startPoint: .topLeading, endPoint: .bottomTrailing),
                in: shape
            )
            .overlay(shape.strokeBorder(.white.opacity(0.28), lineWidth: 0.6))
            .shadow(color: pigment.opacity(0.28), radius: 8, x: 0, y: 4)
    }
}

/// The shell every event card shares: material, lit rim, pigment edge, soft shadow.
struct EventCardShell<Content: View>: View {
    let pigment: Color
    let content: Content

    init(pigment: Color, @ViewBuilder content: () -> Content) {
        self.pigment = pigment
        self.content = content()
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.tile, style: .continuous)
        content
            .padding(.horizontal, 14).padding(.vertical, 12)
            .frame(maxWidth: 430, alignment: .leading)
            .background(.regularMaterial, in: shape)
            .overlay(shape.strokeBorder(Theme.rim, lineWidth: Theme.Rim.width))
            .overlay(alignment: .leading) {
                Capsule().fill(pigment).frame(width: 3).padding(.vertical, 14)
            }
            .shadow(color: pigment.opacity(0.16), radius: 14, x: 0, y: 6)
    }
}

// MARK: - Reminder

/// A reminder gets a calendar block: big day number, month under it, honey gradient.
struct ReminderCard: View {
    let text: String

    private var parts: (day: String, month: String) {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "d"
        let day = f.string(from: Date())
        f.dateFormat = "MMM"
        return (day, f.string(from: Date()).uppercased())
    }

    var body: some View {
        EventCardShell(pigment: Theme.Palette.honey) {
            HStack(alignment: .top, spacing: 12) {
                VStack(spacing: 0) {
                    Text(parts.day)
                        .font(.system(size: 22, weight: .heavy))
                        .foregroundStyle(Theme.Palette.onGlow)
                    Text(parts.month)
                        .font(.system(size: 10, weight: .bold))
                        .tracking(1)
                        .foregroundStyle(Theme.Palette.onGlow.opacity(0.7))
                }
                .frame(width: 46, height: 50)
                .background(
                    LinearGradient(colors: [Theme.Palette.glow, Theme.Palette.honey],
                                   startPoint: .top, endPoint: .bottom),
                    in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                )
                VStack(alignment: .leading, spacing: 5) {
                    Text(text)
                        .font(.subheadline)
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                    Label("Reminder", systemImage: "bell.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.Palette.honey)
                }
                Spacer(minLength: 0)
            }
        }
    }
}

// MARK: - Pin

/// A pinned message: honey pin tile, the text, and a "Pinned message" tag.
struct PinnedCard: View {
    let text: String

    var body: some View {
        EventCardShell(pigment: Theme.Palette.honey) {
            HStack(alignment: .top, spacing: 12) {
                EventGlyphTile(symbol: "pin.fill", pigment: Theme.Palette.honey)
                VStack(alignment: .leading, spacing: 5) {
                    Text(text)
                        .font(.subheadline)
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Pinned message")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
        }
    }
}

// MARK: - Friend

/// Friend activity: two overlapping avatar dots with a pine ring.
struct FriendCard: View {
    let text: String

    var body: some View {
        EventCardShell(pigment: Theme.Palette.pine) {
            HStack(alignment: .top, spacing: 12) {
                ZStack {
                    Circle().fill(Theme.Palette.pine.opacity(0.22)).frame(width: 30, height: 30)
                        .overlay(Circle().strokeBorder(Theme.Palette.pine.opacity(0.5), lineWidth: 1))
                        .offset(x: -7, y: -4)
                    Circle().fill(Theme.Palette.pine).frame(width: 30, height: 30)
                        .overlay(Image(systemName: "person.fill").font(.system(size: 13, weight: .semibold)).foregroundStyle(.white))
                        .offset(x: 7, y: 4)
                }
                .frame(width: 46, height: 46)
                VStack(alignment: .leading, spacing: 5) {
                    Text(text)
                        .font(.subheadline)
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Friend activity")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.Palette.pine)
                }
                Spacer(minLength: 0)
            }
        }
    }
}

// MARK: - Group

/// Group activity: raspberry tile with a stacked-people glyph.
struct GroupCard: View {
    let text: String

    var body: some View {
        EventCardShell(pigment: Theme.Palette.raspberry) {
            HStack(alignment: .top, spacing: 12) {
                EventGlyphTile(symbol: "person.3.fill", pigment: Theme.Palette.raspberry)
                VStack(alignment: .leading, spacing: 5) {
                    Text(text)
                        .font(.subheadline)
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Group activity")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.Palette.raspberry)
                }
                Spacer(minLength: 0)
            }
        }
    }
}

// MARK: - Plain notice

/// Anything else: a coral info tile and the text.
struct PlainEventCard: View {
    let text: String

    var body: some View {
        EventCardShell(pigment: Theme.Palette.coral) {
            HStack(alignment: .top, spacing: 12) {
                EventGlyphTile(symbol: "info.circle.fill", pigment: Theme.Palette.coral)
                Text(text)
                    .font(.subheadline)
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
        }
    }
}
