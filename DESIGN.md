# Zalo iOS — Design System

**Status:** target design, Liquid Glass. It replaces the earlier solid-card rule. The Swift code still draws solid surfaces until it is migrated (see §11).

## 1. What this is

A ground-up rebuild of the Zalo iOS client: one cohesive layout replacing the 25 stringers.io mobile styles. The old UI is discarded, not restyled. Every screen is built from the same tokens, so the app reads as one product.

## 2. Lineage

- **Ripe Tally** — the base. Warm oat canvas, pine ink, citron spark, big radii.
- **Iris Rungs** — structure and rhythm: clear vertical stacking, generous spacing, confident section headers.
- **Liquid Glass** — material: Apple's glass for the controls and navigation that float above content.

## 3. Palette

All colour lives in `Theme.swift` → `Theme.Palette`. Screens never hard-code colours and never use `.secondary` / `.tertiary`; use `ink2` / `ink3`.

| Token | Role |
|---|---|
| `canvas` | page background (oat) |
| `ink` | primary text |
| `ink2` | secondary text |
| `ink3` | tertiary text, hints |
| `pine` | primary action, sent bubbles |
| `citron` | spark, accent, highlights |
| `hairline` | 0.5pt card borders and separators |
| `shadow` | soft shadow under solid content surfaces |

The accent is user-chosen in Settings and drives the spark colour across the app. Light and dark mode both resolve through the same tokens, so no screen needs its own dark branch.

## 4. Material, shape and elevation

Two layers, never mixed:

- **Controls and navigation (glass)** — tab bar, toolbar buttons, composer, search field, floating buttons, side drawer, sheets, incoming banner, toasts.
- **Content (solid)** — list panels, cards, rows, message bubbles, system event cards.

Glass rules:

- iOS 26+: `.glassEffect(.regular, in: shape)`. Add `.interactive()` only on things you can touch.
- Put neighbouring glass shapes in one `GlassEffectContainer`; use `glassEffectID` when one shape morphs into another. Glass cannot sample other glass, so never stack it.
- `.clear` glass only over photos or video, with a dimming layer behind it.
- Tint glass only for the primary action or selected state.
- No hairline or custom shadow on glass; the system draws its own edge and depth.
- iOS 17.4–25: fall back to `.ultraThinMaterial` with a `hairline` border.
- Check Reduce Transparency, Increase Contrast and Reduce Motion. The system adapts native glass; custom fallbacks and animations must handle them.

Shape: big radii everywhere (`Theme.Radius`), concentric with the screen and parent container. Solid content keeps the hairline border and one soft shadow.

## 5. Typography

System font (SF), hierarchy carried by weight and the ink ramp: `ink` for titles and message text, `ink2` for metadata, `ink3` for timestamps and hints. No custom fonts.

## 6. Components

- **Tabs** — the system `TabView` bar (Liquid Glass on iOS 26); active state uses the accent.
- **Toolbars** — system toolbar items, so they get glass automatically.
- **Composer, search, send** — glass; send uses a prominent accent tint with a legible arrow glyph.
- **Side drawer** — one glass surface; rows inside it are plain, not glass.
- **Incoming banner** (`IncomingBannerView`) — glass, theme text colours, `Radius.tile`.
- **Cards and list panels** — solid, hairline border, shadow.
- **Chat bubbles** — sent: pine with `canvas` text; received: solid card with `ink` text.
- **Row separators** — hairline, only between rows, never after the last.
- **Scroll edges** — the system scroll edge effect on iOS 26; the canvas-to-clear top fade on earlier versions.

## 7. Theming and backgrounds

- Light / dark mode, plus a user-chosen accent colour.
- Per-chat and global custom chat backgrounds (`Local.chatBackground`), drawn behind the message list with a light canvas scrim and the top fade for legibility.
- When no background is set, the chat uses `canvas`.

## 8. Screens

`Root` (session, routing, appearance) · `Tabs` (main navigation) · `ChatScreen` (conversation, composer, backgrounds) · `Messages` (message rows, bubbles, send) · `Components` (shared cards, headers, separators) · `IncomingBannerView` (in-app notification banner) · `Notify` (push/local notifications) · `Media` (images, attachments, link previews) · `Local` (local store, backgrounds) · `API` (Zalo core bridge) · `Core` (app core) · `App` (entry point).

## 9. Motion

Fluid and purposeful. Glass may morph, stretch and settle with a light spring (`.smooth` / `.snappy`) when it responds to touch or changes shape. Gesture-driven motion follows the finger and can be interrupted. Content stays calm: no bouncing rows, and no animated scroll-to-bottom on every new message. With Reduce Motion on, replace morphs and slides with a cross-fade. Keep timing tokens in `Theme.Motion`.

## 10. Rules

1. Colours, radii and motion come from `Theme` only.
2. No `.secondary` / `.tertiary` — use `Palette.ink2` / `Palette.ink3`.
3. Glass for controls and navigation, solid for content. No glass on glass.
4. The Zalo username is set explicitly by the user; it is never pulled from contacts.
5. The deliverable is a flat zip (no wrapper folder) for uploading to GitHub from a phone.

## 11. Migration still to do

- `Theme.swift`: `glassSurface` draws a solid fill; `GlassGroup` is a passthrough; header comments say "no glass".
- `Components.swift`: `GlassPanel` (content) uses `glassSurface`, so give it a separate solid card modifier first, or lists will turn to glass.
- Native glass needs Xcode 26 or later. The GitHub workflows already run on `macos-26`, and Codemagic is set to the latest Xcode.
