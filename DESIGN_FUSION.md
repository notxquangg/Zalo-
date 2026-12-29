# Zalo Glass — 25-style Liquid Glass fusion

This project keeps **Native** as its structural baseline and Apple's system Liquid Glass as
the foreground material. The 25 references are treated as a design vocabulary, not 25
competing themes shown at once. This avoids a rainbow UI, preserves message readability,
and keeps the original app features and navigation intact.

## How the references are combined

| Reference | Motif retained in the shared system |
|---|---|
| Native | System typography, warm neutral canvas, large continuous corners, floating frosted panels, amber action |
| Moulted Vane | Unframed media and true-size image presentation; specimen-like media detail |
| Aubergine Mobile | Soft lilac atmosphere and shape-led status cues |
| Apricot Voronoi | Calm cartographic grouping and value-led colour |
| Lilac Windowseat | Lilac ambient tint, oval media crops, restrained marigold highlight |
| Maple Icehouse | Surface-aware dividers and strong but quiet geometry |
| Cerulean Taxiway | Sky-to-white depth, navy legibility, blue wayfinding/status semantics |
| Garnet Whorl | Dark garnet depth and warm cream contrast in dark appearance |
| Porcelain Squall | Fine contour texture language and ultramarine information accents |
| Chartbuff Skerry | Nautical linework, buff/sea-glass neutral detail, route semantics |
| Fathom Veil | Translucent sea-glass layers and dusk-blue atmosphere |
| Periwinkle Oval | Rounded progress forms and periwinkle data accents |
| Tangerine Daybars | Compact colour blocks for meaningful status, never decorative noise |
| Iris Rungs | Rounded typography, clear progress hierarchy, lime only for immediate state |
| Ripe Tally | Oat-white / pine contrast and photo-first media hierarchy |
| Stacked Faience | Soft blue surfaces and layered circular/stacked geometry |
| Raspberry Bulkhead | Seat-like avatar/group cells and raspberry as a contextual accent |
| Airglow Almucantar | Low-light atmosphere, ember highlight and subtle radial light |
| Afterglow Ridges | Dusk gradients and warm horizon tones behind glass |
| Lastlight Towpath | Deep-pine dark palette and warm cream text |
| Horizon Sliver | Night-sky gradient and tapered highlight language |
| Moss Rollerblind | Moss dark surfaces and soft ribbed/tonal layering |
| Honeyglass Rings | Luminous honey/sea-glass nodes and hairline orbital geometry |
| Frost Contour | Frost-blue map depth, stitched-route red and frosted sheets |
| Skerry Relief | Shaded-relief layering, sea-glass neutrals and vermilion route semantics |

## Rules that preserve cohesion

- Native amber remains the single global action tint. The added cerulean, periwinkle, lilac,
  apricot, coral, pine, raspberry, sea-glass and honey pigments are semantic tokens for
  content/status illustrations, not simultaneous navigation or button colours.
- Atmosphere is painted behind materials at low opacity. Navigation, toolbars and functional
  controls retain the iOS 26 `.glassEffect` / system Liquid Glass behavior. Content panels use
  standard system materials, following Apple's guidance to keep Liquid Glass in the functional
  layer rather than applying it to every content card.
- Existing chat, login, media, contacts, profile, and group flows are not replaced by mockups.
- Motion continues to use short SwiftUI animations and system-native interaction. Avoid
  continuous decorative animation that competes with incoming messages or accessibility.
- Keep text contrast and Dynamic Type. Decorative gradients never sit directly behind small
  message text without a material or scrim.

## Apple platform alignment

The implementation keeps system SF typography, semantic system surfaces, safe-area handling,
Dynamic Type, accessibility labels already present in the app, native tab navigation, and the
iOS 26 Liquid Glass API with a material fallback for earlier iOS versions. Prefer system
controls over custom replicas, maintain readable contrast, and respect Reduce Motion when
adding future animated decoration.

## Source references

All 25 DESIGN.md references were opened from Stringers:
- [Native](https://stringers.io/styles/cards/native.md) · [reference image](https://stringers.io/styles/refs/native.jpg)\n- [Moulted Vane](https://stringers.io/styles/cards/moulted-vane.md) · [reference image](https://stringers.io/styles/refs/moulted-vane.jpg)\n- [Aubergine Mobile](https://stringers.io/styles/cards/aubergine-mobile.md) · [reference image](https://stringers.io/styles/refs/aubergine-mobile.jpg)\n- [Apricot Voronoi](https://stringers.io/styles/cards/apricot-voronoi.md) · [reference image](https://stringers.io/styles/refs/apricot-voronoi.jpg)\n- [Lilac Windowseat](https://stringers.io/styles/cards/lilac-windowseat.md) · [reference image](https://stringers.io/styles/refs/lilac-windowseat.jpg)\n- [Maple Icehouse](https://stringers.io/styles/cards/maple-icehouse.md) · [reference image](https://stringers.io/styles/refs/maple-icehouse.jpg)\n- [Cerulean Taxiway](https://stringers.io/styles/cards/cerulean-taxiway.md) · [reference image](https://stringers.io/styles/refs/cerulean-taxiway.jpg)\n- [Garnet Whorl](https://stringers.io/styles/cards/garnet-whorl.md) · [reference image](https://stringers.io/styles/refs/garnet-whorl.jpg)\n- [Porcelain Squall](https://stringers.io/styles/cards/porcelain-squall.md) · [reference image](https://stringers.io/styles/refs/porcelain-squall.jpg)\n- [Chartbuff Skerry](https://stringers.io/styles/cards/chartbuff-skerry.md) · [reference image](https://stringers.io/styles/refs/chartbuff-skerry.jpg)\n- [Fathom Veil](https://stringers.io/styles/cards/fathom-veil.md) · [reference image](https://stringers.io/styles/refs/fathom-veil.jpg)\n- [Periwinkle Oval](https://stringers.io/styles/cards/periwinkle-oval.md) · [reference image](https://stringers.io/styles/refs/periwinkle-oval.jpg)\n- [Tangerine Daybars](https://stringers.io/styles/cards/tangerine-daybars.md) · [reference image](https://stringers.io/styles/refs/tangerine-daybars.jpg)\n- [Iris Rungs](https://stringers.io/styles/cards/iris-rungs.md) · [reference image](https://stringers.io/styles/refs/iris-rungs.jpg)\n- [Ripe Tally](https://stringers.io/styles/cards/ripe-tally.md) · [reference image](https://stringers.io/styles/refs/ripe-tally.jpg)\n- [Stacked Faience](https://stringers.io/styles/cards/stacked-faience.md) · [reference image](https://stringers.io/styles/refs/stacked-faience.jpg)\n- [Raspberry Bulkhead](https://stringers.io/styles/cards/raspberry-bulkhead.md) · [reference image](https://stringers.io/styles/refs/raspberry-bulkhead.jpg)\n- [Airglow Almucantar](https://stringers.io/styles/cards/airglow-almucantar.md) · [reference image](https://stringers.io/styles/refs/airglow-almucantar.jpg)\n- [Afterglow Ridges](https://stringers.io/styles/cards/afterglow-ridges.md) · [reference image](https://stringers.io/styles/refs/afterglow-ridges.jpg)\n- [Lastlight Towpath](https://stringers.io/styles/cards/lastlight-towpath.md) · [reference image](https://stringers.io/styles/refs/lastlight-towpath.jpg)\n- [Horizon Sliver](https://stringers.io/styles/cards/horizon-sliver.md) · [reference image](https://stringers.io/styles/refs/horizon-sliver.jpg)\n- [Moss Rollerblind](https://stringers.io/styles/cards/moss-rollerblind.md) · [reference image](https://stringers.io/styles/refs/moss-rollerblind.jpg)\n- [Honeyglass Rings](https://stringers.io/styles/cards/honeyglass-rings.md) · [reference image](https://stringers.io/styles/refs/honeyglass-rings.jpg)\n- [Frost Contour](https://stringers.io/styles/cards/frost-contour.md) · [reference image](https://stringers.io/styles/refs/frost-contour.jpg)\n- [Skerry Relief](https://stringers.io/styles/cards/skerry-relief.md) · [reference image](https://stringers.io/styles/refs/skerry-relief.jpg)\n
## Reference-image retrieval note

The browser could render a subset of the supplied reference JPGs (Native, Fathom Veil,
Iris Rungs, Ripe Tally, Afterglow Ridges, Horizon Sliver, Honeyglass Rings, and Frost Contour).
The remaining supplied image URLs returned an access error in this environment. The source
DESIGN.md pages were retrieved for all 25 styles; the inaccessible JPGs are linked above
rather than being represented as inspected assets.
