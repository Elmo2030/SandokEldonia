# SandokEldonia 1.3 experimental branch

Do not publish or replace the stable app until macOS CI and the Mac owner acceptance tests pass.

## Developer and tester notes

- Existing application bundle ID `io.github.goelir.IPTVMac`, executable `IPTVMac`, Application Support path `~/Library/Application Support/IPTVMac`, database migrations, and provider Keychain service are unchanged. New discovery secrets use a separate Keychain service.
- **Before testing against a real library:** quit the current app, make a private backup of the existing Application Support/IPTVMac folder and the corresponding preferences, and retain the old app bundle outside Applications. Existing Settings → Playlists → Export Backup also helps; it is not a replacement for the complete SQLite snapshot and Keychain. Never upload your backup. A new snapshot action is available in the preview, and the signed updater snapshots the database before replacing the app. Avoid running both versions at once.
- TMDB: Settings → Discover → API Read Access Token. Search a title from its details view; explicit matches only, no automatic replacement of provider information. TMDB attribution notice and website link are shown; approved logo/branding and terms review are required before distributing publicly.
- OpenSubtitles: use your own API key and account username/password. In MPV's subtitle menu, choose OpenSubtitles, set the episode/season for a series, select the correct release, then download. UTF-8 SRT only; the downloader refuses external redirect hosts and untrusted URLs. Actual account quota/downloads and timing need manual verification. No VLC subtitle integration in this preview.
- VLC: only the dual-engine build has VLC. Use the engine menu on a VOD stream. A successful forward-progress sequence remembers the engine for that source and media type. VLC is tried first on later VOD from a remembered source; close VLC and retry MPV to switch back. No additional simultaneous playback connection is requested. Test real subscription limits, recorded positions and fallback with both engines. Live TV stays MPV.
- Updater: now targets Elmo2030/SandokEldonia, requires a new project-specific Ed25519 SSH release key and signature namespace, and is off without the public key. Download and replacement are separate; no replacement on ordinary quit. The owner should create the key **locally**, e.g. `ssh-keygen -t ed25519 -f ~/.ssh/sandokeldonia_release`, protect the private key, and commit only its public half to `scripts/sandok-release-key.pub`, after verifying the fingerprint through an independent channel. The app's build injects the public key. `scripts/release.sh` requires that key and a clean published main commit. No private key, signing operation, release or Apple notarization was performed by this work. The inherited upstream install script is intentionally disabled. Do not use legacy upstream installers.
- Web: see [web README](../web/README.md). Direct browser-only MVP, not a hosted public service. HTTPS/CORS only; no arbitrary relay, no transcoding, no encrypted credential sync with the Mac.

## Acceptance checklist before merging

- [ ] GitHub build, dual-engine, modern-MPV and web jobs pass.
- [ ] Backup verified; install preview by replacing the app bundle only (no app cleaner), confirm existing sources, favorites, watch-later, playback history, profiles and radio preferences remain; a Keychain access prompt may occur with ad-hoc signing.
- [ ] Real provider playback and resume, VLC fallback (and switching back to MPV), confirmed engine preference, no parallel provider sessions; macOS UI and hardware pass.
- [ ] Search TMDB and compare real results; download and attach Arabic/English subtitles for a movie and episode.
- [ ] Test signing with an owner-controlled key and an actual staged fresh version, then verify successful rollback/relaunch and data continuity. Until then keep updater disabled.
- [ ] Test browser with an authorized HTTPS+CORS source. Real HLS/video/audio, playlists, series, radio and Cairo broadcast require live checks. Existing HTTP-only/MKV sources need a separately designed authenticated relay/transcoding service; not supported here.

## Open-source references

Original [IPTVMac](https://github.com/Goelir/IPTVMac) GPL-3.0 source; [mpv](https://github.com/mpv-player/mpv), [VideoLAN VLCKit](https://code.videolan.org/videolan/VLCKit), existing Radio Browser/Cairo integration. Browser player uses pinned [hls.js](https://github.com/video-dev/hls.js) Apache-2.0 with its license bundled in web output. [IPTVnator](https://github.com/4gray/iptvnator) was a reference for browser playlist workflow only; its source was not copied. Native API clients are independent implementations against TMDB/OpenSubtitles.
