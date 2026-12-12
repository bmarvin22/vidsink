# VidSink

A video and audio downloader for macOS, Windows and Linux. Paste a link, pick a quality, and
keep the file in the folder you choose.

VidSink runs on the `yt-dlp` and `ffmpeg` engines, so it works with about 1,800 sites and saves
the formats they offer. One product, three apps: a native SwiftUI app for macOS in `VidSink/`,
and one Electron app for Windows and Linux in `windows/` and `linux/`. They share the logo, the
engine and the main screens; the Mac app adds features of its own, such as the built-in browser
and the menu bar item.

## Status

The Mac app is the reference build and the one checked end to end. A 4K download from a real link
produces a 3840 × 2160 MP4 with AAC audio that opens in QuickTime; the queue shows live speed,
size and ETA; the library and history fill in; the settings write straight through.

A Release build sits at `build/VidSink.app` (169 MB, ad-hoc signed, engine included).

Checked end to end against the real app and real network:

- Probe and 4K download → `av01` video, `aac` audio, `mov_text` subtitles, `playable=true`.
- Pause holds the download at 0 files and a paused row.
- Cancel leaves no file in the destination and an empty temp folder.
- Quit at 89% and relaunch → one row, completes once, one file, no orphan processes.
- Subtitles as a sidecar file: `.en.srt` written next to the video, 2 KB.
- Audio only through `vidsink://add?quality=audio`: MP3 at 192 kbps with title and artist tags.
- Link from `vidsink://add` on the Release build: 720p completed, 100.7 MB, subtitles embedded.

Built from `SPEC.md` and `WIREFRAMES.md`; see `DECISIONS.md` for the choices that differ from
the spec and why, and `ARCHITECTURE.md` for the internal contracts.

## Windows and Linux

Two more folders hold the same app for the other systems:

- `windows/` — the Windows build, and the source for both ports.
- `linux/` — the Linux build, kept equal by `scripts/sync-port.sh`.

Both use Electron with a plain HTML, CSS and ES module front end, and the same `yt-dlp` +
`ffmpeg` engine. They use the Mac app's words and colours, and the screens the two systems
share.

```powershell
cd windows
npm install
npm start
```

```bash
cd linux
npm install
npm start
```

Needs `yt-dlp` and `ffmpeg` on the PATH, or their paths in Settings › Engine. Packages:
`windows\build.ps1` writes an NSIS installer and a portable exe; `linux/build.sh` writes an
AppImage and a deb. Build each on its own system. See `windows/README.md` and
`linux/README.md` for details, data folders and the limits.

## Build and run (macOS)

```sh
brew install xcodegen yt-dlp ffmpeg
xcodegen generate
xcodebuild -project VidSink.xcodeproj -scheme VidSink -configuration Debug build
open ~/Library/Developer/Xcode/DerivedData/VidSink-*/Build/Products/Debug/VidSink.app
```

`scripts/run.sh` does the same in one step. `xcodebuild … test` runs the logic tests
(selection, progress parsing, templates, canonical URLs, error mapping).

The engine is taken from, in order: the path in Settings, the app bundle
(`VidSink/Resources/bin`), the app support folder, Homebrew. `scripts/fetch-binaries.sh` fills
`VidSink/Resources/bin` for a self-contained build.

## What works (macOS)

- Paste, drag or drop a link (or a `.txt` of links); clipboard suggestion on activation.
- Probe with yt-dlp, real thumbnails, per-height quality pills, audio-only with format and bitrate.
- Concurrent queue with pause, resume, cancel, retry, priority and a byte-ruler progress bar.
- Remux or convert to MP4, audio extraction, subtitles (embed or sidecar), trim, SponsorBlock,
  chapters, metadata, playlist ranges, live recording.
- Downloads screen with a live strip of the running queue: progress, time left and total speed.
- Playlist picker: filter, select all or a few, video or audio, a height cap, an estimated size,
  and the folder they land in. Undo takes the whole batch back. Rename that folder later from the
  Library.
- Library grid and list, Quick Look, history with CSV export and a trash button, delete to Trash.
- Liquid glass on the sidebar, inspector, live strip, toast and picker on macOS 26 and later.
- Settings for engine paths, network limits, cookies, output templates, postprocessing.
- Menu bar extra, dock badge, notifications, `vidsink://` URL scheme, App Intents, Services.
- A small always-on-top drop panel, and a menu bar popover that takes a dropped link.
- Menu bar only mode (no Dock icon) and a working login item through `SMAppService`.
- Built-in extraction browser that sniffs media on a page and sends it to the queue.

## Not done yet (macOS)

- Localization: strings are English and inline, not yet in a `Localizable.xcstrings` catalog (F-97).
- Notarized DMG: needs a Developer ID; `scripts/release.sh` holds the steps.
- MCP server (F-85), CloudKit history sync (F-53), custom integration wizard (F-70…F-72),
  AppleScript dictionary (F-82), image tab of the browser (F-67).
- UI tests: the test bundle covers logic only (see `DECISIONS.md` #2).

## Limits

- No DRM content. Netflix, Disney+, Spotify and Audible cannot and will not work.
- App Store distribution (macOS) is impossible for this class of app; ship a signed DMG.
- Site support equals yt-dlp's extractor list. The app checks GitHub on every start and installs
  a newer yt-dlp by itself; no new package is needed. Settings › Advanced › Engine also has a
  manual Update engine button.

## Credits

yt-dlp (Unlicense), ffmpeg (LGPL/GPL — source available at ffmpeg.org). VidSink's own code is MIT.
The design review used the unslop method by Damir Sokolovsky ([@heydamir](https://x.com/heydamir)),
CC BY 4.0.
