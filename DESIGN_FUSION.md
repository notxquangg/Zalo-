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
| Lilac Windowseat | Oval window frames whose pull-down blind works as a progress gauge; marigold reserved for the one action |
| Maple Icehouse | Data painted onto a true-proportion top-down surface; expanded heavy numerals only on that surface; markings as dividers |
| Cerulean Taxiway | Sign-yellow plates with black condensed text for "you are here / go here"; solid = done, dotted = ahead; hour-coloured bands |
| Garnet Whorl | Dark garnet depth; one glowing line whose width and brightness are the data; cream capsule as the single action |
| Porcelain Squall | Fine contour texture language and ultramarine information accents |
| Chartbuff Skerry | Magenta reserved for the user's own layer, always cased in white; serif only inside the map |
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
| Moss Rollerblind | Blind hem as time left over a dusk sky; apricot only for deadlines and lateness; huge medium rounded numbers |
| Honeyglass Rings | Honey/mint/ember blobs glowing only as light, hairline rings and node chips; lowercase mono for codes |
| Frost Contour | Five-step steepness ramp slicing bars and profiles; stitched red track; frosted sheet over the map |
| Skerry Relief | Shaded relief with stepped water bands and strata blocks; serif for names, sans for facts; vermilion only for route/now; one height field feeds every view |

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
- [Native](https://stringers.io/styles/cards/native.md) · [reference image](https://stringers.io/styles/refs/native.jpg)
- [Moulted Vane](https://stringers.io/styles/cards/moulted-vane.md) · [reference image](https://stringers.io/styles/refs/moulted-vane.jpg)
- [Aubergine Mobile](https://stringers.io/styles/cards/aubergine-mobile.md) · [reference image](https://stringers.io/styles/refs/aubergine-mobile.jpg)
- [Apricot Voronoi](https://stringers.io/styles/cards/apricot-voronoi.md) · [reference image](https://stringers.io/styles/refs/apricot-voronoi.jpg)
- [Lilac Windowseat](https://stringers.io/styles/cards/lilac-windowseat.md) · [reference image](https://stringers.io/styles/refs/lilac-windowseat.jpg)
- [Maple Icehouse](https://stringers.io/styles/cards/maple-icehouse.md) · [reference image](https://stringers.io/styles/refs/maple-icehouse.jpg)
- [Cerulean Taxiway](https://stringers.io/styles/cards/cerulean-taxiway.md) · [reference image](https://stringers.io/styles/refs/cerulean-taxiway.jpg)
- [Garnet Whorl](https://stringers.io/styles/cards/garnet-whorl.md) · [reference image](https://stringers.io/styles/refs/garnet-whorl.jpg)
- [Porcelain Squall](https://stringers.io/styles/cards/porcelain-squall.md) · [reference image](https://stringers.io/styles/refs/porcelain-squall.jpg)
- [Chartbuff Skerry](https://stringers.io/styles/cards/chartbuff-skerry.md) · [reference image](https://stringers.io/styles/refs/chartbuff-skerry.jpg)
- [Fathom Veil](https://stringers.io/styles/cards/fathom-veil.md) · [reference image](https://stringers.io/styles/refs/fathom-veil.jpg)
- [Periwinkle Oval](https://stringers.io/styles/cards/periwinkle-oval.md) · [reference image](https://stringers.io/styles/refs/periwinkle-oval.jpg)
- [Tangerine Daybars](https://stringers.io/styles/cards/tangerine-daybars.md) · [reference image](https://stringers.io/styles/refs/tangerine-daybars.jpg)
- [Iris Rungs](https://stringers.io/styles/cards/iris-rungs.md) · [reference image](https://stringers.io/styles/refs/iris-rungs.jpg)
- [Ripe Tally](https://stringers.io/styles/cards/ripe-tally.md) · [reference image](https://stringers.io/styles/refs/ripe-tally.jpg)
- [Stacked Faience](https://stringers.io/styles/cards/stacked-faience.md) · [reference image](https://stringers.io/styles/refs/stacked-faience.jpg)
- [Raspberry Bulkhead](https://stringers.io/styles/cards/raspberry-bulkhead.md) · [reference image](https://stringers.io/styles/refs/raspberry-bulkhead.jpg)
- [Airglow Almucantar](https://stringers.io/styles/cards/airglow-almucantar.md) · [reference image](https://stringers.io/styles/refs/airglow-almucantar.jpg)
- [Afterglow Ridges](https://stringers.io/styles/cards/afterglow-ridges.md) · [reference image](https://stringers.io/styles/refs/afterglow-ridges.jpg)
- [Lastlight Towpath](https://stringers.io/styles/cards/lastlight-towpath.md) · [reference image](https://stringers.io/styles/refs/lastlight-towpath.jpg)
- [Horizon Sliver](https://stringers.io/styles/cards/horizon-sliver.md) · [reference image](https://stringers.io/styles/refs/horizon-sliver.jpg)
- [Moss Rollerblind](https://stringers.io/styles/cards/moss-rollerblind.md) · [reference image](https://stringers.io/styles/refs/moss-rollerblind.jpg)
- [Honeyglass Rings](https://stringers.io/styles/cards/honeyglass-rings.md) · [reference image](https://stringers.io/styles/refs/honeyglass-rings.jpg)
- [Frost Contour](https://stringers.io/styles/cards/frost-contour.md) · [reference image](https://stringers.io/styles/refs/frost-contour.jpg)
- [Skerry Relief](https://stringers.io/styles/cards/skerry-relief.md) · [reference image](https://stringers.io/styles/refs/skerry-relief.jpg)

## Reference-image retrieval note

The browser could render a subset of the supplied reference JPGs (Native, Fathom Veil,
Iris Rungs, Ripe Tally, Afterglow Ridges, Horizon Sliver, Honeyglass Rings, and Frost Contour).
The remaining supplied image URLs returned an access error in this environment.

The source DESIGN.md pages were retrieved for 16 of the 25 styles. The other nine
(Lilac Windowseat, Maple Icehouse, Cerulean Taxiway, Garnet Whorl, Chartbuff Skerry,
Moss Rollerblind, Honeyglass Rings, Frost Contour, Skerry Relief) returned an error page
on first fetch and were re-supplied by the user; their rows above were rewritten from
those full documents on 2026-12-30. The inaccessible JPGs are linked above rather than
being represented as inspected assets.

