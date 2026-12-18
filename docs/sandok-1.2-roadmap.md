# SandokEldonia 1.2 Mac development plan

Scope: macOS Apple Silicon first. No Windows/iOS/Android/TV ports and no Apple notarization, as requested. Experimental branch only; no main merge or public release until the owner tests and approves. Do not reuse upstream updater keys or credentials.

## Milestone 1: radio
- Native integrated radio sheet, Arabic/English labels, Radio Browser worldwide directory with country, name and genre search and per-profile favorites.
- Audio-only libmpv, station metadata when provided, volume, stop, reconnect; general radio closes when the sheet is dismissed. General radio is not offered in the kids profile.
- Independent Cairo Quran Radio button in the main toolbar and first-run screen, plus top macOS menu for start/stop and volume. App-owned audio-only player continues while browsing/minimized/hidden or after closing the window while the application remains running. Stops on video start, opening general radio, or quitting. Fixed public station is also available in kids profiles; never autoplays. HTTPS HLS URL documented by https://github.com/aabdelghani/quran-radio-cairo-webos; official station website https://misrquran.gov.eg/home. Actual stream availability is unverified; manual test on Mac: start, browse, minimize, close/reopen window, adjust volume via app menu, begin a film, reopen Quran and general radio, quit. No third-party substitution.
- Public directory data and API: https://www.radio-browser.info/ and https://docs.radio-browser.info/ (no API key). Inspiration: https://github.com/SokoloffA/radiola (MIT). Original Swift implementation, no third-party code copied. Directory search does not submit IPTV credentials or click statistics. Station availability depends on third-party streams; initial URL checks are not a DNS/redirect security boundary. HTTP audio streams are not encrypted.

## Milestone 2: series
- Adapted SkipMarks, SkipLogic, SeriesPrefs, SeriesPrefsKeeper and SkipControls from parent Goelir/IPTVMac v0.9.10 (GPL-3.0, https://github.com/Goelir/IPTVMac/tree/v0.9.10), retaining source attribution. App wiring and profile-scoped UserDefaults storage adapted for SandokEldonia. Added manual markers, skip button and S shortcut; remembers speed and language/off, not track number. Tests included. Pending macOS build/real visual check.

## Milestone 3: engine build experiments
- Two distinct macOS 15 preview jobs: Homebrew mpv 0.42+ dependency bundle audited for remaining build-machine libraries, and MPV 0.36 + official VLCKit 3.7.3 (SHA256 from CocoaPods Specs). Both require bundled self-tests, VLC also plays an actual local WAV. These are build experiments, not yet validated, and must not be merged/released as official builds. Dependency manifests, complete license and source distribution, minimum deployment version, real stream testing, VLC/MPV combination and engine preference still need review.

## Milestone 4: favorites and optional Keychain
- Favorites name sort option; profile-local hidden Continue watching titles without deleting saved progress (returns after playback), hashed IDs; macOS-only opt-in Keychain storage adapted from upstream v0.9.10. A separate Sandok service name, strict read/verified copy, keep old values on failure, record storage mode before deleting old values. Existing database storage remains the default; switching disabled during playback/sync. Fake-store migration tests; actual Keychain prompts need user verification. SQLite files/backups can retain old plaintext, and interruption can leave extra copies; not a secure erasure claim.

## Next milestones (not yet complete)
1. Playback: diagnose final provider response, package and self-test a modern libmpv with a reproducible dependency and license manifest; validate bundled arm64 VLCKit and fallback playback (no parallel provider sessions), add engine choice and local per-source preference only after real successful playback.
2. Series follow-up: visual/manual verification of profile preferences and Continue watching.
3. Security: actual Keychain migration manual pass; updater pinned to this repository with independently authenticated signing key (not Apple's notarization). Keep disabled until trustworthy signing material exists.
4. Discover: opt-in TMDB and OpenSubtitles API integrations (user-supplied credentials as required, no embedded secrets), add Trakt only with authorized OAuth flow. Improve EPG across channels.
5. Multiview 2–4 streams: explicit opt-in; check subscription connection limits, hardware and memory. Focus/audio switch; no silent extra streams.
6. Local-network phone remote: pairing, authentication and explicit binding/stop, never expose playlist credentials; initially disabled by default.

Build and test each milestone before layering more changes. Real IPTV playback, radio streaming, visual review and hardware behavior need a Mac user pass; automated tests do not prove provider availability.

## Wonder Box UI preview
- Retro red painted wood, brass trim, Cairo cinematic hero and five original (AI-generated) photographs shipped as bundled JPEGs. Interactive SwiftUI portals, real provider titles/artwork, horizontal shelves, actual saved progress bars, explicit home and media navigation, Arabic/English labels, dedicated persistent Cairo radio button, and opt-out toggle in General settings. Playback stays unornamented. No demo titles masquerade as library content.
- Kids portal uses only the existing kids-profile / PIN workflow; if none exists it opens profile management. Clear previous profile shelves and search while switching. General radio is hidden for kids. Artwork is generated and decorative, not a claim about the titles in the library.
- The legacy list/player/settings layout is retained for browsing and playback; this milestone is the home and navigation redesign, not every dialog. Manual visual review on Apple Silicon remains required. Verify narrow/wide window, light/dark appearance, Arabic/English, all portal actions, profiles including PIN, actual progress, audio in background, and that fullscreen contains no retro overlays.
- Corrected modern-MPV packaging: finish substituting XML localizations before calling PlistBuddy, validate final plist and assets. Modern still experimental until its actual self-test passes.

- Follow-up: motion-respecting quick hero curtain opening, analog radio dial tied to actual volume, and a paged three-hour programme-guide sheet for selected live channels. Guide availability is provider-dependent; no extra video sessions are opened. No generated schedule data.
- The public Cairo HLS URL has an optional non-blocking runner smoke test (manifest and four seconds of audio decode); a regional/CDN outage does not block a local app artifact. This does not verify reception in Libya or user hardware.

- Run 50290849939: baseline and dual-engine bundles built and passed 28 targeted tests / local self-tests; modern MPV reached signing but dyld rejected duplicated LC_RPATH. Added a fail-closed duplicate rpath cleanup before final signing; must re-test modern binary. Do not claim modern preview works until its self-test succeeds.
