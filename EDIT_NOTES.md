# Zalo Glass update notes

## Implemented
- Chat appearance now has per-chat **Chat background** (choose an image from Photos) and **Plain background** controls in the chat overflow menu. The selection and image are stored locally on this device.
- Sticker rendering is smaller (up to 164 pt), keeps the source image's alpha channel, and does not paint a gray bubble behind the sticker. PNG pasted from the clipboard remains PNG when passed to the existing send-file flow.
- Group details show a compact member-avatar strip, and member rows use avatar URLs returned by the group-members API when available.
- Existing live Zalo core calls are retained: QR login/status/reconnect, message send/load, group rename, friend alias, etc. Group rename uses `PUT /api/groups/{id}/name` and reloads chats after success.
- Profile banner can be selected as a local override and reverted to the Zalo-provided banner. The existing profile description save still calls the Zalo profile endpoint.
- Existing adaptive Liquid Glass implementation remains in place (native `.glassEffect` on iOS 26, material fallback on iOS 17.4+).

## Important integration limits
- The supplied embedded core/API surface exposes group-name changes and profile bio updates, but no supported endpoint for changing the account's Zalo display name or uploading a profile cover/banner. Therefore banner and profile-photo overrides remain local; this update does not pretend they sync to Zalo. Friend aliases and group names continue to sync through their existing Zalo-backed endpoints.
- There is no documented endpoint in this project for fetching/applying Zalo's chat-wallpaper catalogue. The chat background selector currently supports Plain and a user-selected photo; it cannot import a wallpaper directly from the official Zalo app.
- The iOS app stores its embedded-core session under this app's own Application Support directory, separate from the official Zalo app's storage. It does not edit the official app's local data. Zalo's server-side device/session policy is outside this app's control, so simultaneous-session behavior cannot be guaranteed by the client.
- This repository is an iOS SwiftUI project. It does not contain a PC/Windows/macOS app target to modify.

- System/event notifications render as centered native-material cards rather than chat bubbles, with contextual SF Symbols and labels for pin/unpin, reminders, friend activity, and group membership activity when the backend supplies system/event message types.
- Regular message text highlights @mentions in bold blue and underlines detected HTTP(S) URLs. Attachment links show a small LINK/FILE descriptor and an underlined title.
- App display name changed to Zalo+; no replacement app icon asset was supplied in this update.


## Merge additions (Zalo+ main fusion + refined build)
- Kept the uploaded local-only profile, scheduled message, bank account, notes, posts, quick replies, per-chat background, and general chat-background storage features.
- Kept both global app backdrop presets/photo/color controls and the chat-specific background controls.
- Kept the refined coalesced event refresh, stale conversation response guard, app launch reconnect/hydration, and active in-app incoming-message banner.
- Active chat suppression now follows the visible Chats tab; incoming messages can still show while the user is on another tab.
- Restored manual Light/Dark/System appearance selection.
- Preserved both source design guides and all core/server/build files from the uploaded project.
