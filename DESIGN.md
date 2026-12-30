# Zalo iOS — Design System

**Status:** current. This is the design the app ships. The Native and glass-fusion docs are retired — do not reintroduce them.

## 1. What this is

A ground-up rebuild of the Zalo iOS client: one cohesive layout replacing the 25 stringers.io mobile styles. The old UI is discarded, not restyled. Every screen is built from the same tokens, so the app reads as one product.

## 2. Lineage

- **Ripe Tally** — the base. Warm oat canvas, pine ink, citron spark, solid cards, big radii.
- **Iris Rungs** — structure and rhythm: clear vertical stacking, generous spacing, confident section headers.
- **Afterglow Ridges** — depth: soft theme shadows and a calm top fade instead of glass blur.
- **Native** — rejected. Do not reintroduce its look.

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
| `hairline` | 1px borders and separators |
| `shadow` | soft elevation shadow |

The accent is user-chosen in Settings and drives the spark colour across the app. Light and dark mode both resolve through the same tokens, so no screen needs its own dark branch.

## 4. Shape and elevation

- Big radii everywhere; cards and banners use `Theme.Radius.tile`.
- Cards are **solid** with a `hairline` border and a `shadow` — no blur, no glass.
- Elevation is one level: floating elements (banner, composer, sheets) sit on `shadow`; nothing stacks shadows.

## 5. Typography

System font (SF), hierarchy carried by weight and the ink ramp: `ink` for titles and message text, `ink2` for metadata, `ink3` for timestamps and hints. No custom fonts.

## 6. Components

- **Cards** — solid surface, `Radius.tile`, hairline border, shadow.
- **Incoming banner** (`IncomingBannerView`) — solid card, hairline border, theme shadow, theme text colours, `Radius.tile`.
- **Chat bubbles** — sent: pine with `canvas` text; received: solid card with `ink` text.
- **Send button** — arrow glyph in `canvas` on the pine/citron fill, readable in both modes.
- **Row separators** — hairline, only between rows, never after the last.
- **Top fade** — a canvas-to-clear gradient over the top of chat scroll views so the title stays legible over custom backgrounds.
- **Tabs** — same card language; active state uses the accent.

## 7. Theming and backgrounds

- Light / dark mode, plus a user-chosen accent colour.
- Per-chat and global custom chat backgrounds (`Local.chatBackground`), drawn behind the message list with a light canvas scrim and the top fade for legibility.
- When no background is set, the chat uses `canvas`.

## 8. Screens

`Root` (session, routing, appearance) · `Tabs` (main navigation) · `ChatScreen` (conversation, composer, backgrounds) · `Messages` (message rows, bubbles, send) · `Components` (shared cards, headers, separators) · `IncomingBannerView` (in-app notification banner) · `Notify` (push/local notifications) · `Media` (images, attachments, link previews) · `Local` (local store, backgrounds) · `API` (Zalo core bridge) · `Core` (app core) · `App` (entry point).

## 9. Motion

Calm and minimal. No animated scroll-to-bottom on every new message — the list follows new messages without jitter. Transitions are short ease-out; nothing bounces.

## 10. Rules

1. Colours and radii come from `Theme` only.
2. No `.secondary` / `.tertiary` — use `Palette.ink2` / `Palette.ink3`.
3. Solid cards, hairline borders, one shadow level. No glass.
4. The Zalo username is set explicitly by the user; it is never pulled from contacts.
5. The deliverable is a flat zip (no wrapper folder) for uploading to GitHub from a phone.
