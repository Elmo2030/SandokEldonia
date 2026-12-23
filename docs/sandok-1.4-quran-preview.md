# SandokEldonia 1.4 – Quran Corner (experimental)

This independently implemented native SwiftUI corner is inspired by **[أصل التلاوة / Asl Al-Tilawa](https://github.com/moamendaif/Asl-Al-Tilawa)** by Moamen Daif. No source, imagery, application binary, private endpoint, or interface was copied. Its public repository is a download/documentation repository, not an open-source code dependency.

## Features in this branch

- Keep the existing dedicated Cairo broadcast shortcut; open Quran Corner separately from the Wonder Box home, navigation bar, native toolbar or Quran menu, even without an IPTV login.
- Public MP3Quran v3 reciter, edition and surah catalogue, Arabic/English search, cached metadata, reciter radio directory and the documented Makkah Quran TV and Madinah Sunnah TV audio feeds. Madinah is a **Sunnah channel**, not mislabeled as Quran radio. Availability is not guaranteed.
- Use the existing MPV audio-only engine; play an individual recording or explicitly play a mushaf in order. No second provider connection for the Quran feature; starting video, general radio, Cairo or Quran media stops the other audio source. A mini player remains after the corner closes.
- Seek, pause, skip, 1×/1.25×/1.5×, volume and explicit sleep timer. End-of-surah sleep is for recordings only. The app must remain running for background listening.
- Profile-local favorites and latest listening position. Download one selected recording at a time (size limit 160 MiB), cancel, play an offline copy, remove with confirmation. No bulk downloads or account required.
- A separate directory under the existing Application Support folder: `IPTVMac/QuranCorner/profile-<id>/`. No new SQL migrations, no changes to IPTV credentials or existing watch history, and no embedded recordings. Downloads use locally generated numeric filenames, not external names.
- Metadata/download networking is ephemeral, HTTPS-only and limited to documented service hosts. Redirects are validated. Audio is sent to the existing playback engine only after checking its source URL. No app analytics.

## Data sources

- [MP3Quran developer documentation](https://www.mp3quran.net/ar/api): v3 reciters, suwar, radios, live-tv.
- [MP3Quran terms/privacy](https://apiquran.mp3quran.net/eng/privacy/): permits developers to use its material/links. Quran recordings are obtained from the provider at the user's request, not redistributed in the app.
- Cairo broadcast and the user-selected fallback continue to use the existing radio integration.
- Credits: independent feature inspiration from Asl Al-Tilawa (Daif Studio).

## Validation before merging

No merger or published release is authorized by this preview. Swift unit tests use fixtures (not live streams) and exercise valid/invalid URLs, sparse editions, station decoding, profile isolation, cached metadata, offline file bookkeeping and basic MP3 signatures.

Run on Apple Silicon macOS, in a disposable checkout of this branch (never over the installed app):

```sh
bash scripts/test-local-quran.sh
# Optional separately packaged modern MPV and VLC tests:
bash scripts/test-local-quran.sh --all-engines
```

The script records the exact commit and all output under `build/local-quran-tests/`, runs the full suite and packaging checks, and exercises audio-only playback of a generated silent local WAV (duration, clock, pause, seek, speed setting and resume). Diagnostics exit before preference migration or the real database. The script never installs or opens the app. Modern MPV requires the existing `dylibbundler` tool.

Manual: preferably use a separate macOS user account for isolation (a separate source checkout does not isolate existing app data); open Quran Corner with and without IPTV; browse Arabic and English reciters and distinct editions; try Cairo, Makkah, Madinah and reciter radio; play a surah, seek, pause, sleep, close the sheet, open it again, and verify the mini player. Test queue end, audio exclusivity with IPTV and radio, a cancelled download, offline playback with network disconnected, delete, relaunch/resume and profile isolation. Confirm all previously existing app and 1.3 tests still pass. A successful Swift build does not establish real broadcaster availability.

Not implemented in this preview: a sourced Cairo programme schedule, full-mushaf bulk downloads, verse-level text sync, and web Quran Corner. The web preview from 1.3 is unchanged.
