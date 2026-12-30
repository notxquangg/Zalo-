# Zalo+ merged project

This archive combines `Zalo--main-fusion-v6-flat.zip` with `zalo-plus-refined.zip`.

## Merge policy
- The refined Store/API/Root runtime is retained for coalesced event refresh, stale-request protection, launch/reconnect hydration, and foreground incoming-message banners.
- The uploaded project's complete local-only feature set is retained, including general chat backgrounds, per-chat backgrounds, local profile details, server/core files, and build workflows.
- The uploaded 25-style palette and atmospheric motifs are retained, with the refined background presets added.
- Existing system event cards, underlined links, bold @mentions, and attachment labels are retained. URL and mention regexes are compiled once and reused.
- Both app icon source files and the active asset-catalogue icon are included.
- Both GitHub workflow filenames are retained and point to a dynamic Xcode scheme resolver.

## Important
The merged source has not been built with Xcode in this environment. Run the included Codemagic or GitHub workflow to verify the full iOS/Rust build and device behavior.
