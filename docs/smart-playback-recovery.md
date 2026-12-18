# SandokEldonia — experimental smart playback recovery

This draft branch targets macOS only. It does not bump VERSION, publish a release, or change the normal build's dependencies.

## What's changed

- **MPV compatibility retry:** for an initial format/decoder error, after the existing VOD retry, attempt once with software decoding and larger demuxer probe/analyze limits (if those MPV properties are available). No forced container, no relaxed TLS, no change to provider credentials. Restore normal settings on the next ordinary playback/retry. A manual compatibility button is available until that attempt is used.
- **Analyze stream:** after a terminal error, make an ephemeral bounded HTTP GET range probe (up to 512 bytes read by the code; server can ignore Range). Distinguish numeric HTTP status, redirect, empty data, recognizable media signature and text/HTML/JSON. Follow up to five same-origin redirects and require explicit consent before following another origin. Construct fresh range requests without forwarding the previous request headers, reject unsupported schemes, URL userinfo, HTTPS downgrade, and obvious cross-host local destinations (literal/name check only; not a DNS security boundary). Use normal certificate validation, and don't expose the URL, response body, raw header values or error descriptions. A media signature is NOT proof the file is playable. The probe may differ from MPV because providers can treat requests differently. It is never run automatically or alongside active playback.
- **Experimental VLC fallback:** if explicitly built with the macOS VLCKit framework, a separate in-app sheet uses VLC to play failed on-demand titles (play/pause, seek, resume, save progress). The MPV view and controls remain the default. Stop MPV and release seek previews before opening VLC. The auto-switch option is opt-in and limited to format/decoder errors after MPV recovery. Closing the sheet stops VLC; users can retry MPV. VLC-specific subtitles/audio selection, PiP and automatic next episode are not implemented; the primary MPV path keeps these features.

## Build and test on an Apple Silicon Mac

Standard (MPV-only):
```sh
git fetch origin
git switch --track origin/codex/smart-playback-recovery
./scripts/swift.sh test
./scripts/make-app.sh
```

Experimental VLC:
1. Obtain a **macOS** VLCKit.framework for arm64 from VideoLAN's official [VLCKit archives](https://download.videolan.org/cocoapods/prod/). A candidate is the 3.7.x series; independently verify the distributor's source, hash/signature, supported macOS version and associated LGPL license/source terms before trusting it. Do not use MobileVLCKit or TVVLCKit. This branch intentionally does not auto-download and execute unverified libraries.
2. Unpack the framework and pass its absolute path:
```sh
IPTVMAC_VLCKIT_FRAMEWORK=/path/to/VLCKit.framework ./scripts/make-app.sh
```
3. Run the newly built app from build/IPTVMac.app, not the installed release. Test a failed VOD, select Try VLC, and ensure the picture, sound, seeking, progress saving, and closing are correct. No external VLC app is required in a successfully built VLC-enabled bundle.

## Verification before any release

- Build and run MPV-only with normal macOS signing. Run the test suite and the new StreamProbeTests.
- Build the optional VLC variant with a vetted stable framework; verify linked paths with otool, architecture/minimum macOS with lipo/vtool and signatures with codesign --verify --strict --deep. Run on macOS 14 and the user's macOS version.
- Test legitimate sample MKV and MP4, HTTP 403/404, HTML with HTTP 200, same-origin redirect, cross-origin consent, redirect loop, a truncated file, unavailable provider and an account with max_connections=1. Confirm no persistent second connection and no URL/credential disclosure in diagnostics.
- Test switching between episodes, exiting the sheet, retried playback, resume and ordinary MPV playback, subtitles, track selection, PiP and auto-next. Confirm the error screen fits a narrow window.
- Review VLC security defaults and dependency/source redistribution obligations, and obtain a real user test before enabling automatic fallback more broadly.
- **MPV upgrade pending:** current make-app.sh pins media-kit/libmpv-darwin-build v0.7.3 (mpv 0.36/FFmpeg 6), which is the latest release from that specific feed checked on 2026-12-18. A newer tested and reproducible macOS 14+ arm64 bundle with pinned checksums is still needed. Do not silently replace it with Homebrew's host-specific dylibs.

The initial MPV-only preview built and self-tested successfully on macOS CI on 2026-12-18 (four targeted tests, artifact generated). User reported HTTP 302 with the original intentionally non-following probe; this revision adds bounded redirect handling and consent tests. Repeat CI and the real-provider user test before any merge or release. The VLC-enabled variant is still untested.
