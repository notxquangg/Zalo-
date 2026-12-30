---
version: fusion-1
name: Zalo Fusion
description: "One design language folded out of 25 references: an aurora-lit canvas, pigment glass bento cards, a floating capsule tab bar and a rounded editorial type scale. Warm, luminous, tactile — never a rainbow."
colors:
  light:
    canvas: "#F4F1EA"
    surface: "#FFFFFF"
    ink: "#14161A"
    muted: "#6B7280"
    hairline: "rgba(0,0,0,0.08)"
  dark:
    canvas: "#07080B"
    surface: "#12141A"
    ink: "#F2F3F5"
    muted: "#9AA0AC"
    hairline: "rgba(255,255,255,0.10)"
pigments:
  amber: "#FF8A00"
  honey: "#FFC65C"
  violet: "#6C5CE7"
  mint: "#00C2A8"
  rose: "#FF4D6D"
  sky: "#3BA9FF"
gradients:
  aurora: "violet → sky → mint → honey (top-leading → bottom-trailing)"
  ember: "#FF9A2E → #FF5F3D (outgoing messages, primary actions)"
metrics:
  gutter: 18
  gap: 12
  radiusTile: 22
  radiusCard: 28
  radiusHero: 34
  radiusPill: 999
  tabBarHeight: 62
type:
  hero: "34 heavy rounded"
  title: "24 bold rounded"
  headline: "17 bold rounded"
  body: "16 regular"
  callout: "15 medium"
  caption: "12 semibold rounded"
  micro: "10 bold rounded"
motion:
  snap: "spring(response 0.34, damping 0.78)"
  soft: "spring(response 0.5, damping 0.86)"
  drift: "easeInOut 9s repeatForever(autoreverses)"
---

# Zalo Fusion — one system from 25 styles

## 1. The idea

Twenty-five references were read as a vocabulary, not as twenty-five themes. Each one donates
one motif to a single shared system; nothing is shown "as its own theme". The result is an
app that has one voice: a warm canvas lit by a slow aurora, content on frosted bento cards,
and a floating capsule tab bar that carries a pigment per tab.

## 2. Who owns what

| Style | Owns in the fusion |
|---|---|
| Native | warm canvas, system typography, large continuous corners, amber action |
| Moulted Vane | unframed, true-size media presentation |
| Aubergine Mobile | soft lilac atmosphere, shape-led status cues |
| Apricot Voronoi | calm cartographic grouping, value-led colour |
| Lilac Windowseat | lilac ambient tint, oval media crops, restrained highlight |
| Maple Icehouse | surface-aware dividers, quiet geometry |
| Cerulean Taxiway | sky-to-white depth, blue wayfinding semantics |
| Garnet Whorl | dark garnet depth, warm cream contrast in dark mode |
| Porcelain Squall | fine contour texture, ultramarine info accents |
| Chartbuff Skerry | nautical linework, buff/sea-glass neutrals, route semantics |
| Fathom Veil | translucent sea-glass layers, dusk-blue atmosphere |
| Periwinkle Oval | rounded progress forms, periwinkle data accents |
| Tangerine Daybars | compact colour blocks for meaningful status |
| Iris Rungs | rounded type, clear progress hierarchy, lime for immediate state |
| Ripe Tally | oat-white / pine contrast, photo-first media hierarchy |
| Stacked Faience | soft blue surfaces, layered circular/stacked geometry |
| Raspberry Bulkhead | seat-like avatar/group cells, raspberry contextual accent |
| Airglow Almucantar | low-light atmosphere, ember highlight, subtle radial light |
| Afterglow Ridges | dusk gradients, warm horizon tones behind glass |
| Lastlight Towpath | deep-pine dark palette, warm cream text |
| Horizon Sliver | night-sky gradient, tapered highlight language |
| Moss Rollerblind | moss dark surfaces, soft ribbed/tonal layering |
| Honeyglass Rings | luminous honey/sea-glass nodes, hairline orbital geometry |
| Frost Contour | frost-blue map depth, stitched-route red, frosted sheets |
| Skerry Relief | shaded-relief layering, sea-glass neutrals, vermilion route semantics |

## 3. Colour — the pigment system (`Fx`)

Six pigments are the entire accent vocabulary; every accent in the app comes from `Fx`:

- **amber `#FF8A00`** — the global action tint (primary buttons, selected states)
- **honey `#FFC65C`** — light: glows, fills, the warm end of the aurora
- **violet `#6C5CE7`** — the aurora's cold end, discover surfaces
- **mint `#00C2A8`** — contacts / presence
- **rose `#FF4D6D`** — profile / alerts
- **sky `#3BA9FF`** — wayfinding / info

Two gradients carry the signature surfaces:

- **aurora** — `violet → sky → mint → honey`, top-leading to bottom-trailing (hero surfaces)
- **ember** — `#FF9A2E → #FF5F3D` (outgoing messages, primary actions)

Adaptive tokens (`Fx.canvas/surface/ink/muted/hairline`) switch on `ColorScheme`:

| Token | Light | Dark |
|---|---|---|
| canvas | `#F4F1EA` | `#07080B` |
| surface | `#FFFFFF` | `#12141A` |
| ink | `#14161A` | `#F2F3F5` |
| muted | `#6B7280` | `#9AA0AC` |
| hairline | black 8% | white 10% |

## 4. The aurora backdrop

`AuroraBackdrop` paints the canvas and three blurred pigment blobs (violet, mint, honey) that
drift slowly (`FxMotion.drift`). It sits behind every screen. Blur is only on the blobs —
content never pays for it. Dark mode raises blob opacity so the aurora still reads on `#07080B`.

## 5. Surfaces & components

- **FxCard** — the glass bento card: `surface` fill, `radiusCard` 28, hairline border, soft shadow, optional pigment wash
- **BentoGrid** — the bento layout container (gutter 18, gap 12)
- **SquircleTile** — the tactile squircle tile (radiusTile 22) for icons and glyphs
- **PigmentChip** — a compact pigment pill for status (Tangerine Daybars motif)
- **FxSectionHeader** — section label + optional trailing action
- **AuroraSheen** — the slow sheen sweep over hero surfaces
- **FxPressStyle** — the press feedback (scale + opacity) on every tappable tile

Event cards (`FusionCards.swift`): `EventCardShell`, `EventGlyphTile`, `ReminderCard`,
`PinnedCard`, `FriendCard`, `GroupCard`, `PlainEventCard`.

## 6. Navigation

`FusionTabBar` is a floating capsule of `.ultraThinMaterial` with a hairline rim and a wide
soft shadow. The active tab is a pigment capsule that slides between tabs with
`matchedGeometryEffect` under `FxMotion.snap`; each tab has its own pigment:

| Tab | Title | Pigment |
|---|---|---|
| chats | Chats | amber |
| contacts | Danh bạ | mint |
| discover | Khám phá | violet |
| me | Tôi | rose |

`FusionRootView` stacks the tab bar over the aurora and swaps one screen per tab:
`FusionChatsScreen`, `FusionContactsScreen`, `FusionDiscoverScreen`, `FusionMeScreen`, plus
`FusionChatScreen` / `FusionBubble` for the conversation.

## 7. Type scale (`FxType`)

| Role | Spec |
|---|---|
| hero | 34 heavy rounded |
| title | 24 bold rounded |
| headline | 17 bold rounded |
| body | 16 regular |
| callout | 15 medium |
| caption | 12 semibold rounded |
| micro | 10 bold rounded |

Rounded design on display sizes, system default for body — the Iris Rungs / Native blend.

## 8. Motion (`FxMotion`)

- **snap** — `spring(response: 0.34, dampingFraction: 0.78)` for tab switches, presses, chips
- **soft** — `spring(response: 0.5, dampingFraction: 0.86)` for card expansion and sheets
- **drift** — `easeInOut(duration: 9).repeatForever(autoreverses: true)` for the aurora only

No other continuous animation; the aurora is the one living thing.

## 9. Rules that keep it one system

- Amber stays the single global action tint; the other pigments are semantic tokens for
  content, status and tab identity — never simultaneous button colours.
- Atmosphere is painted behind materials at low opacity; small text never sits on a raw gradient.
- Chat, login, media, contacts, profile and group flows keep their behaviour — the fusion
  replaces the shell (root, tab bar, cards, type, colour), not the features.
- Dynamic Type, Reduce Motion, contrast and accessibility labels are preserved.
- Light and dark are both first-class; every token has a dark value.

## 10. Source references

All 25 DESIGN.md references were opened from Stringers:
- Native · https://stringers.io/styles/cards/native.md
- Moulted Vane · https://stringers.io/styles/cards/moulted-vane.md
- Aubergine Mobile · https://stringers.io/styles/cards/aubergine-mobile.md
- Apricot Voronoi · https://stringers.io/styles/cards/apricot-voronoi.md
- Lilac Windowseat · https://stringers.io/styles/cards/lilac-windowseat.md
- Maple Icehouse · https://stringers.io/styles/cards/maple-icehouse.md
- Cerulean Taxiway · https://stringers.io/styles/cards/cerulean-taxiway.md
- Garnet Whorl · https://stringers.io/styles/cards/garnet-whorl.md
- Porcelain Squall · https://stringers.io/styles/cards/porcelain-squall.md
- Chartbuff Skerry · https://stringers.io/styles/cards/chartbuff-skerry.md
- Fathom Veil · https://stringers.io/styles/cards/fathom-veil.md
- Periwinkle Oval · https://stringers.io/styles/cards/periwinkle-oval.md
- Tangerine Daybars · https://stringers.io/styles/cards/tangerine-daybars.md
- Iris Rungs · https://stringers.io/styles/cards/iris-rungs.md
- Ripe Tally · https://stringers.io/styles/cards/ripe-tally.md
- Stacked Faience · https://stringers.io/styles/cards/stacked-faience.md
- Raspberry Bulkhead · https://stringers.io/styles/cards/raspberry-bulkhead.md
- Airglow Almucantar · https://stringers.io/styles/cards/airglow-almucantar.md
- Afterglow Ridges · https://stringers.io/styles/cards/afterglow-ridges.md
- Lastlight Towpath · https://stringers.io/styles/cards/lastlight-towpath.md
- Horizon Sliver · https://stringers.io/styles/cards/horizon-sliver.md
- Moss Rollerblind · https://stringers.io/styles/cards/moss-rollerblind.md
- Honeyglass Rings · https://stringers.io/styles/cards/honeyglass-rings.md
- Frost Contour · https://stringers.io/styles/cards/frost-contour.md
- Skerry Relief · https://stringers.io/styles/cards/skerry-relief.md
