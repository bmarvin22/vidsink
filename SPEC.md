# VidSink — Agent Build Specification

**Version:** 1.0 · **Date:** 2026-12-10
**Status:** Authoritative build document. Supersedes `WIREFRAMES.md` where they conflict.
**Target:** a standalone AI coding agent must be able to build the app from this file alone, in order, without asking the user questions.

---

## 0. Agent contract — read this first

1. **Read this whole document before writing code.** Then read `WIREFRAMES.md` for visual tokens and `assets/*.png` for the intended look.
2. **Never ask the user for clarification.** Every ambiguity has a default in §13 (Decision log). If something is still undefined, choose the least surprising option, implement it, and append a line to `DECISIONS.md`.
3. **Build in milestone order (§12).** A milestone is not done until `xcodebuild build` and `xcodebuild test` both pass. Do not start milestone *n+1* with milestone *n* broken.
4. **Commit after every milestone** with message `M<n>: <summary>`.
5. **No new third-party dependencies** beyond §4.1 without a written justification in `DECISIONS.md`.
6. **Every user-visible string** goes through `Localizable.xcstrings` from the first commit. No hard-coded UI strings.
7. **Every feature ID** (`F-xx`) must be traceable to code and to a test or a documented manual QA step (Appendix G).
8. **Keep source files under ~450 lines.** Split views, engines, and parsers aggressively.
9. **Work feature-by-feature in fresh agent sessions** when the context grows large; always re-read this file plus only the files relevant to the current milestone. This is the cheapest way to build a ~5k-line app inside a limited context window.
10. **Definition of done for the whole project:** all P0+P1 features in §2 implemented, test suite green, app launches, a real download from a real URL succeeds end-to-end on macOS 26+, and a signed `.dmg` is produced by `scripts/release.sh`.

---

## 1. Product

### 1.1 What VidSink is

This document describes the macOS app. The Windows and Linux apps in `windows/` and `linux/`
are the same product on the same engines.

A native macOS video/audio downloader with feature parity to Downie 4 (Charlie Monroe Software) in spirit and scope, built on **yt-dlp + ffmpeg** instead of proprietary extractors. Paste a link, pick a quality, done — plus the deep features: playlists, subtitles, audio extraction, postprocessing, live-stream recording, a built-in extraction browser, cookie/login support, automation, history, iCloud sync, and an MCP server for AI agents.

### 1.2 Goals

- One window, keyboard-first, instant paste→probe→download.
- Handle every site yt-dlp supports (~1,800 extractors, 1,000+ sites in practice) and degrade gracefully where it can't.
- Never lose a file: resumable downloads, safe temp files, atomic moves, low-disk protection.
- Native macOS feel: translucency, SF Symbols, SF Pro, full keyboard/VoiceOver/menu-bar support.
- Automation-first: URL scheme, App Intents, AppleScript, MCP.

### 1.3 Non-goals and hard limits (be explicit in the UI)

| Limit | Reason | Product behavior |
|---|---|---|
| DRM content (Netflix, Disney+, Spotify, Audible) | Illegal to circumvent; technically blocked | Detect `DRM protected` in yt-dlp output → clear error, no retry loop |
| App Store distribution | Apple rejects downloader apps that do this | GitHub Releases + notarized DMG + Homebrew cask |
| Proprietary extractor updates | yt-dlp covers this | Ship yt-dlp updater ("Check for updates" + weekly background) |
| iOS/iPadOS app | Separate product | Not in scope |
| Permute/Vidarium integration | Third-party paid apps | Offer "Open in external app" + custom postprocessing script instead |
| License/DRM for VidSink itself | Open source | No license system; Sparkle auto-update only |

### 1.4 Platform

- macOS 15.0 minimum, optimized for macOS 26/27 (Liquid Glass materials in the mockups).
- Apple Silicon + Intel universal binary.
- Light and dark mode; Dynamic Type-equivalent via system text styles.

---

## 2. Feature parity matrix

Priorities: **P0** = must ship; **P1** = parity, ships in v1; **P2** = advanced/stretch, may ship in v1.1 but must be architected for.

### 2.1 Extraction & formats

| ID | Feature | Downie behavior | VidSink implementation | Pri | Mile |
|---|---|---|---|---|---|
| F-01 | 1,000+ sites | bundled extractors | yt-dlp `--extractor-descriptions`; generic fallback | P0 | M1 |
| F-02 | 4K/8K, HDR, 60 fps | highest available | read `formats[]`, rank by height/fps/hdr/dynamic_range | P0 | M2 |
| F-03 | AV1 / VP9 / HEVC / H.264 choice | per-format list | format table + "prefer codec" setting | P1 | M2 |
| F-04 | Dolby Atmos / multi-audio | audio track selection | `formats[]` audio entries + `--audio-multistreams` | P2 | M6 |
| F-05 | VR video | Android VR client | `--extractor-args "youtube:player_client=android_vr"` toggle in Sites settings | P2 | M10 |
| F-06 | HLS/DASH streams | native parser | yt-dlp handles; only expose when probe returns `hls`/`dash` | P0 | M1 |
| F-07 | Direct file / image download | yes | `--generic` + direct URL detection by extension/MIME | P1 | M8 |
| F-08 | Embedded player videos | yes | user-guided extraction collects iframe/player URLs | P1 | M8 |
| F-09 | YouTube PO token / SABR | native | yt-dlp + bundled Deno (`--js-runtimes deno`), player-client args | P1 | M1 |
| F-10 | Country/geo-restricted sites | yes | surface yt-dlp geo error; proxy setting | P2 | M7 |

### 2.2 Download engine

| ID | Feature | Requirement | Pri | Mile |
|---|---|---|---|---|
| F-20 | Concurrent queue | default 3, configurable 1–6, per-item priority High/Normal/Low | P0 | M3 |
| F-21 | Pause / resume / cancel | SIGSTOP/SIGCONT; resume with `--continue`; cancel deletes `.part` | P0 | M3 |
| F-22 | Retry | 3 automatic retries with backoff, then manual Retry | P0 | M3 |
| F-23 | Live progress | percent, bytes, speed, ETA, fragment count, phase (probe/merge/postprocess) | P0 | M3 |
| F-24 | Bandwidth throttle | global + per-download, KB/s–100 MB/s | P1 | M6 |
| F-25 | Delay between downloads | global, 0–60 s | P1 | M6 |
| F-26 | Low-disk protection | preflight + live check, abort at <2 GB, alert | P0 | M5 |
| F-27 | Resume after relaunch | persist queue; resume incomplete on launch if setting on | P0 | M4 |
| F-28 | Atomic destination move | write to `~/Library/Caches/VidSink/Temp/<uuid>`, move with `FileManager.replaceItem` | P0 | M3 |
| F-29 | Duplicate detection | normalized URL + extractor id; warn/skip/replace policy | P0 | M4 |
| F-30 | Per-download destination & filename | override dialog + inline edit; remember per launch | P1 | M5 |

### 2.3 Media processing

| ID | Feature | Requirement | Pri | Mile |
|---|---|---|---|---|
| F-40 | Remux/convert to MP4 | `--merge-output-format mp4` then ffmpeg remux `-c copy`, transcode only if needed | P0 | M5 |
| F-41 | Audio-only extraction | MP3 / M4A / FLAC / Opus, bitrate 64–320, metadata + cover art | P0 | M6 |
| F-42 | Subtitles | all langs, auto-captions, multi-select, convert to SRT, embed or sidecar, subtitles-only mode | P0 | M6 |
| F-43 | Embed thumbnail/metadata/chapters | ffmpeg/yt-dlp embed flags; chapters from probe | P1 | M5 |
| F-44 | Trim / download sections | start–end fields, `--download-sections`, keyframe-accurate option | P1 | M6 |
| F-45 | SponsorBlock | remove/mark categories; per-download toggle | P1 | M6 |
| F-46 | Custom postprocessing | user script (path + args) run after success; external app handoff | P2 | M9 |
| F-47 | Hardware-accelerated encode | VideoToolbox when transcoding (`-c:v h264_videotoolbox`) | P2 | M5 |
| F-48 | Cover art writing | `--embed-thumbnail`, also write sidecar jpg | P2 | M6 |

### 2.4 Library, history, sync

| ID | Feature | Requirement | Pri | Mile |
|---|---|---|---|---|
| F-50 | History window | every completed/failed download, search, filters, re-download, export | P0 | M4 |
| F-51 | Library grid/list | thumbnails, search, type filter, favorites, sort | P0 | M4 |
| F-52 | Quick Look | space to preview, ←/→ next/prev, drag file out | P1 | M7 |
| F-53 | iCloud history sync | CloudKit private DB, duplicate prevention across Macs | P2 | M10 |
| F-54 | CSV/XML import/export | import URLs with optional destination; export history | P2 | M9 |
| F-55 | "Show in Finder" / open with | reveal, open, copy path | P0 | M3 |

### 2.5 Extraction browser (user-guided)

| ID | Feature | Requirement | Pri | Mile |
|---|---|---|---|---|
| F-60 | Built-in browser | WKWebView, address bar, back/forward, reload, stop, search engine | P1 | M8 |
| F-61 | Media sniffing | JS hooks on fetch/XHR, MutationObserver, performance entries, JSON-LD | P1 | M8 |
| F-62 | Result list | HLS/DASH manifests collapsed, size/duration/type, multi-select → queue | P1 | M8 |
| F-63 | Headers & cookies | reuse page cookies and referer for yt-dlp; export cookie jar | P1 | M8 |
| F-64 | Login browser | persistent WKWebsiteDataStore profile for authenticated sites | P1 | M8 |
| F-65 | Bookmarks | saved URLs + JS bookmarklets, iCloud-syncable | P2 | M10 |
| F-66 | Site data manager | list domains, delete cookies/localStorage/cache selectively | P2 | M9 |
| F-67 | Images tab | collect image URLs, select and download | P2 | M10 |

### 2.6 Custom integrations

| ID | Feature | Requirement | Pri | Mile |
|---|---|---|---|---|
| F-70 | Code-less integrations | JSON rules: URL regex, resource match, headers, extraction JS | P2 | M11 |
| F-71 | Integration wizard | form to create/test rules against a live page | P2 | M11 |
| F-72 | Marketplace | import/export `.vidsinkintegration` JSON; local folder + URL install | P2 | M11 |

### 2.7 Automation & integrations

| ID | Feature | Requirement | Pri | Mile |
|---|---|---|---|---|
| F-80 | URL scheme | `vidsink://add?...` with url, quality, destination, title, playlist, postprocessing | P1 | M9 |
| F-81 | App Intents / Shortcuts | DownloadVideo, GetDownloads, PauseAll, ResumeAll | P1 | M9 |
| F-82 | AppleScript | `add download`, `get downloads`, `pause all` | P2 | M9 |
| F-83 | Services menu | select a URL in any app → VidSink | P1 | M9 |
| F-84 | Browser extensions | Safari Web Extension target; Chrome/Firefox MV3 in `extensions/` | P1 | M9 |
| F-85 | MCP server | local HTTP MCP endpoint, token-auth, tools for add/list/status/pause | P2 | M11 |
| F-86 | Clipboard auto-detect | on app activation, if clipboard holds a new URL, offer it pre-filled | P1 | M2 |

### 2.8 UX & system integration

| ID | Feature | Requirement | Pri | Mile |
|---|---|---|---|---|
| F-90 | Menu bar extra | progress ring, popover with active downloads | P1 | M7 |
| F-91 | Dock badge | number of finished downloads | P1 | M7 |
| F-92 | Notifications | completion/failure with actions (Reveal, Open, Retry) | P0 | M3 |
| F-93 | Sound alerts | success/failure sounds, configurable | P2 | M7 |
| F-94 | Automated mode | run without bringing window forward; list suppressed actions | P2 | M10 |
| F-95 | Onboarding | first-run: install/verify yt-dlp, pick folder, allow notifications | P1 | M2 |
| F-96 | Help window | embedded help book (markdown → SwiftUI), keyboard shortcuts | P2 | M11 |
| F-97 | Localization | English ship; strings externalized; JSON export for translators | P1 | M11 |
| F-98 | Accessibility | VoiceOver labels, full keyboard nav, Increase Contrast support | P1 | M11 |
| F-99 | Stats footer | active count, free space, engine version | P2 | M2 |

---

## 3. UX specification

Visual tokens, spacing, and the five rendered screens live in `WIREFRAMES.md` and `assets/01-main.png … 05-wireframe.png`. Those are normative for layout. This section is normative for behavior.

### 3.1 Window structure

- `NavigationSplitView` with sidebar (Downloads, Queue, Library, Settings) and detail.
- `.inspector` on the right of the Downloads screen (toggle ⌥⌘I), remembering visibility.
- Minimum 980×620; default 1180×740; restore last frame.
- Unified toolbar; `.searchable` on Queue/Library.
- One main window; reopening from Dock focuses it. Multiple windows not supported in v1.

### 3.2 Downloads (main screen)

State machine: `idle → probing → ready → queued → downloading → processing → finished | failed | canceled`.

- **URL field** accepts paste, drag-and-drop of URLs, `.txt`/`.csv` files, and dropped browser links. On change: debounce 350 ms then probe.
- **Clipboard auto-detect (F-86):** when the app becomes active and `NSPasteboard.general.changeCount` differs from last seen, if the string parses as an http(s) URL and settings allow, prefill the field and auto-probe (never auto-start without user action, unless "auto-download on paste" is enabled).
- **Drop zone** occupies the top; collapses to a compact bar once a valid video is probed.
- **Preview card:** 16:9 thumbnail (`thumbnail` / `thumbnails[]` best), title, extractor, uploader, duration, view count if present, chips for HDR/CC/60 fps/4K.
- **Quality pills:** built from probe formats, grouped:
  - Video: one pill per distinct height (2160, 1440, 1080, 720, 480, 360), label includes fps if >30 and HDR if present.
  - Audio: one "Audio" pill with format menu (MP3/M4A/FLAC/Opus + bitrate).
  - "Best" pill selected by default per settings.
  - Disabled pill style if a format is unavailable.
- **Options row:** Subtitles (opens language sheet), Playlist (range selector), Chapters toggle, Trim (reveals start/end), SponsorBlock (if segments available), Advanced (per-download overrides).
- **Download button** enqueues and focuses Queue. ⌘↩ also enqueues.
- **Inspector:** format, codec, resolution, fps, bitrate, audio codec/channels, estimated size, destination folder, free space, buttons "Open folder", "Advanced options…", "Copy command" (debug).
- **Errors** appear inline in the drop zone area with an action: Retry, Open in extraction browser, Copy log.

**Probe failure policy:** if yt-dlp fails with "Unsupported URL" or returns no formats, show: "This site isn't supported directly. Try the built-in browser." button → F-60 window prefilled.

### 3.3 Queue

- Sections **Active**, **Waiting**, **Completed** (session), **Failed**.
- Row: thumbnail, title (inline editable on double-click? no — rename happens in a dialog after completion), source domain, format badge, progress bar with percentage, speed, ETA, remaining size; buttons pause/resume, cancel, more menu (priority, reveal, copy URL, retry, remove).
- Reorder by drag (changes priority order); segmented control to filter Active/All.
- Footer: global throttle, concurrency stepper, "Pause all"/"Resume all", total speed.
- Progress is event-driven; no polling.
- A failed row shows the last meaningful engine line, truncated to 2 lines, with "Copy log".

### 3.4 Library / History

- Segmented: **Library** (files on disk) and **History** (all attempts).
- Library: grid/list toggle, search, filters (All/Videos/Audio/Favorites), sort (Newest/Oldest/Title/Size/Duration).
- Card: thumbnail, duration badge, title, size + format, relative date; hover reveals a menu (Play, Reveal, Copy source, Re-download, Favorite, Delete).
- Delete: confirmation; moves file to Trash; removes record; keeps history entry.
- History table: title, source, quality, size, status, date, destination; export CSV/XML; "Add to queue" for any row.

### 3.5 Settings

Tabs: **General · Output · Postprocessing · Subtitles & Audio · Cookies & Sites · Advanced**.

- **General:** launch at login, show menu bar icon, notifications, sounds, dock badge, auto-resume queue, auto-download on paste, language, appearance (system/light/dark), default concurrency.
- **Output:** destination (with security-scoped bookmark), filename template (with token help popover), create subfolder per playlist, confirm destination per download, duplicate policy (Ask/Skip/Replace/Number).
- **Postprocessing:** choose action per media type — None / Remux MP4 / Convert MP4 / Audio only; hardware acceleration; embed thumbnail/metadata/chapters; write sidecar cover; keep original file; run custom script (path, args, timeout).
- **Subtitles & Audio:** preferred subtitle languages (ordered list), include auto-captions, format (SRT/WebVTT/ASS), embed vs sidecar, subtitles-only default off; preferred audio language, audio format + bitrate, keep all audio tracks.
- **Cookies & Sites:** cookies source (None/Safari/Chrome/Firefox/Brave/Edge/Custom file), "Open Login Browser", site data manager table, per-site overrides (quality cap, extractor args, headers), YouTube player client.
- **Advanced:** engine binaries paths + version + update channel (stable/nightly), MCP server toggle + port + copy config, proxy, global throttle, delay between downloads, retries, fragment concurrency, chunk size, custom yt-dlp args, custom ffmpeg args, reset to defaults, export/import settings JSON, open logs folder.

Every setting writes immediately (no OK/Apply), uses `@AppStorage`-equivalent via a `SettingsStore` actor backed by UserDefaults with typed keys (see §8).

### 3.6 User-guided extraction window (F-60)

Separate `Window` scene, 1100×760, toolbar: back, forward, reload/stop, address field, "Open in Safari", bookmark button, results counter.
Layout: browser left (70%), results sidebar right (30%) with tabs Media / Images / Links.
- Media results show type (HLS, DASH, MP4, MP3), resolution/duration/size when probeable, and a checkbox; "Add N downloads" button.
- Detected manifests collapse into one row; expanding shows renditions.
- Download uses the page URL as `Referer`, page cookies, and the page's User-Agent.
- Empty state explains that playback may need to start.

### 3.7 Menu bar extra (F-90)

- Icon: arrow-down.circle; progress ring when active.
- Popover: aggregate percent, up to 5 rows with pause/cancel, "Open VidSink", "Pause all", quit.
- Left-click opens popover; right-click/⌃-click opens a menu.

### 3.8 Dialogs

- **Confirm destination (F-30):** when enabled and a download starts: folder picker + filename field pre-filled with the resolved template; "Remember for this session" checkbox.
- **Playlist selection:** sheet listing items (`--flat-playlist`), checkboxes, range input "1-5,8", select all/none, reverse order toggle, estimated count/size.
- **Subtitle languages:** searchable multi-select with "Auto-generated" section; remembers last choice.
- **Duplicate:** title, existing path, buttons Keep Both / Replace / Skip; "apply to all" checkbox.
- **Low disk:** blocks start, explains required vs available, "Choose another folder".
- **Rename on completion** (setting, default off): sheet with token-expanded name.

### 3.9 Menus & keyboard

| Shortcut | Action |
|---|---|
| ⌘V | Paste URL and probe (when window focused and field not editing) |
| ⌘N | Focus URL field |
| ⌘↩ | Start download |
| ⌘R | Retry selected / re-probe |
| ⌘⌫ | Remove selected (queue) |
| Space | Quick Look (Library) |
| ⌘. | Cancel selected |
| ⌘⇧P | Pause/resume all |
| ⌘L | Open Library |
| ⌘1…⌘4 | Sidebar sections |
| ⌥⌘I | Toggle inspector |
| ⌘, | Settings |
| ⌘/ | Help |

Menu bar: standard App/File/Edit/View/Window/Help plus **Download** menu (Paste Link, Download, Pause All, Resume All, Retry Failed, Clear Completed) and **Browser** menu when extraction window is key.

---

## 4. Technical architecture

### 4.1 Locked stack decisions

| Concern | Decision |
|---|---|
| Language/UI | Swift 6.4, SwiftUI, macOS 15+ |
| Project generation | **XcodeGen** (`brew install xcodegen`), `project.yml` is source of truth; `.xcodeproj` is generated and git-ignored |
| Persistence | **SwiftData** for queue/library/history; UserDefaults for settings; JSON for integrations |
| HTTP | `URLSession` (no third-party) |
| Web | WKWebView + `WKWebViewConfiguration` with persistent data store for login/extraction |
| Engine | `yt-dlp` + `ffmpeg` + `deno` binaries, bundled; spawned via `Process` |
| Auto-update | **Sparkle 2** via SPM |
| Tests | Swift Testing for unit/integration; XCTest for UI smoke |
| Logging | `os.Logger` subsystems `dev.vidsink.app.{engine,ui,store,mcp}` |
| Sandbox | **Disabled** (required to exec downloaded helper binaries). Hardened Runtime on; notarized DMG |
| Signing | `CODE_SIGN_IDENTITY="-"` for local dev; `Developer ID Application` for release |
| Bundle ID | `dev.vidsink.app`; helper binaries in `Contents/Resources/bin` |

### 4.2 Layers

```
SwiftUI Views ── @Observable ViewModels (@MainActor)
        │
        ├── DownloadQueue (actor)  ──►  DownloadEngine (actor)
        │                                  ├── YtDlpRunner (Process)
        │                                  ├── ProgressParser
        │                                  ├── PostProcessor (ffmpeg)
        │                                  └── BinaryManager (yt-dlp/ffmpeg/deno update+verify)
        ├── LibraryStore / HistoryStore (SwiftData @ModelActor)
        ├── SettingsStore (actor, UserDefaults)
        ├── ExtractionBrowser (WKWebView + JS bridge)
        ├── Automation (AppIntents, URL scheme, AppleScript, MCP server)
        └── Notifications / Dock / MenuBar / QuickLook
```

Rules:
- Views never touch `Process`, files, or SwiftData directly.
- `DownloadEngine` is an `actor`; all UI state goes through `@MainActor` view models.
- Every long operation is cancellable via `Task` cancellation and process termination.
- One `ProcessRunner` per download; a global `ProcessRegistry` tracks PIDs for cleanup at quit.

### 4.3 Repository layout

```
vidsink/
├── project.yml                     # XcodeGen manifest
├── SPEC.md                         # this file
├── WIREFRAMES.md
├── README.md
├── DECISIONS.md                    # append-only log from the agent
├── CHANGELOG.md
├── assets/                         # mockups + images (see README)
├── VidSink/
│   ├── App/
│   │   ├── VidSinkApp.swift          # @main, scenes, commands
│   │   ├── AppDelegate.swift       # NSApplicationDelegate, URL handling, termination
│   │   ├── AppEnvironment.swift    # DI container
│   │   └── Info.plist
│   ├── Models/
│   │   ├── DownloadItem.swift      # @Model + state machine
│   │   ├── HistoryRecord.swift
│   │   ├── MediaProbe.swift        # Codable DTOs mirroring yt-dlp JSON
│   │   ├── FormatOption.swift
│   │   ├── Preset.swift
│   │   └── Enums.swift
│   ├── Engine/
│   │   ├── DownloadEngine.swift    # actor; public API
│   │   ├── ProcessRunner.swift     # Process + Pipe + cancellation
│   │   ├── YtDlpCommandBuilder.swift
│   │   ├── ProgressParser.swift
│   │   ├── ProbeService.swift
│   │   ├── FormatSelector.swift
│   │   ├── PostProcessor.swift     # ffmpeg
│   │   ├── BinaryManager.swift
│   │   ├── CookieExporter.swift
│   │   └── EngineError.swift
│   ├── Queue/
│   │   ├── DownloadQueue.swift     # scheduler, priorities, concurrency
│   │   └── QueuePersistence.swift
│   ├── Store/
│   │   ├── PersistenceController.swift
│   │   ├── LibraryStore.swift
│   │   ├── HistoryStore.swift
│   │   └── ThumbnailCache.swift
│   ├── Settings/
│   │   ├── SettingsStore.swift
│   │   ├── SettingKeys.swift
│   │   └── FilenameTemplate.swift
│   ├── Features/
│   │   ├── Main/                   # MainView, URLField, PreviewCard, QualityPicker, Inspector
│   │   ├── Queue/                  # QueueView, QueueRow
│   │   ├── Library/                # LibraryView, MediaCard, HistoryView
│   │   ├── Settings/               # SettingsView + 6 tab views
│   │   ├── Browser/                # ExtractionWindow, WebView, Sniffer, ResultsList, LoginView
│   │   ├── Playlist/               # PlaylistPicker
│   │   ├── Subtitles/              # SubtitlePicker
│   │   └── Onboarding/             # OnboardingView
│   ├── System/
│   │   ├── Notifications.swift
│   │   ├── DockBadge.swift
│   │   ├── MenuBarExtra.swift
│   │   ├── QuickLookController.swift
│   │   ├── LaunchAtLogin.swift
│   │   └── PowerAssertion.swift    # prevent sleep during downloads
│   ├── Automation/
│   │   ├── URLSchemeHandler.swift
│   │   ├── AppIntents.swift
│   │   ├── AppleScriptSupport.swift
│   │   └── MCP/                    # MCPServer, Tools, JSONRPC
│   ├── Integrations/
│   │   ├── CustomIntegration.swift
│   │   ├── IntegrationEngine.swift
│   │   └── IntegrationStore.swift
│   └── Resources/
│       ├── bin/yt-dlp, ffmpeg, ffprobe, deno
│       ├── Localizable.xcstrings
│       └── Assets.xcassets
├── VidSinkTests/                     # Swift Testing
├── VidSinkUITests/
├── extensions/
│   ├── safari/                     # Safari Web Extension resources
│   ├── chrome/                     # MV3
│   └── firefox/                    # MV3
├── scripts/
│   ├── fetch-binaries.sh           # download/verify yt-dlp, ffmpeg, deno
│   ├── release.sh                  # archive, sign, notarize, dmg
│   └── run.sh                      # build + open
└── docs/
    ├── HELP.md                     # in-app help source
    └── MCP.md                      # client config examples
```

### 4.4 Concurrency

- Swift 6 language mode, complete concurrency checking.
- `DownloadQueue` is an actor owning scheduling decisions; it emits `[DownloadItem]` snapshots to the main-actor view model at most 10×/s (coalesced).
- Engine callbacks are `AsyncStream<EngineEvent>`; the queue consumes one stream per item.
- SwiftData writes happen on a `@ModelActor` background context; the main context is read-only for views via `@Query`.
- No `DispatchQueue` except where Apple APIs require it; no timers except `AsyncTimerSequence`-style loops with `Task.sleep`.

---

## 5. Data model

### 5.1 `DownloadItem` (@Model)

| Field | Type | Notes |
|---|---|---|
| id | UUID | primary |
| url | String | original |
| canonicalURL | String | normalized for dedupe |
| title | String | from probe or URL |
| uploader | String? | |
| extractor | String? | domain key |
| thumbnailURL | String? | |
| thumbnailPath | String? | cached jpg |
| duration | Double? | seconds |
| state | String (enum raw) | see 5.4 |
| priority | Int | 0 low, 1 normal, 2 high |
| formatSelection | String? | yt-dlp `-f` string chosen |
| preset | String? | JSON-encoded `DownloadPreset` |
| destinationFolder | String? | absolute, overrides global |
| filenameTemplate | String? | overrides global |
| bytesDownloaded | Int64 | live |
| bytesTotal | Int64? | estimate ok |
| speedBps | Double | live |
| etaSeconds | Double? | live |
| progress | Double | 0…1 |
| phase | String | probe/download/merge/postprocess/move |
| errorMessage | String? | user-facing |
| errorLog | String? | last 100 lines |
| createdAt | Date | |
| startedAt | Date? | |
| finishedAt | Date? | |
| outputPath | String? | final file |
| subtitleLangs | [String] | |
| playlistTitle | String? | |
| playlistIndex | Int? | |
| downloadId | String | short id for templates |
| retryCount | Int | |
| isLive | Bool | |
| liveStopAt | Date? | scheduled stop |
| headers | [String: String] | referer/UA overrides |
| cookiesFile | String? | exported jar path |

### 5.2 `HistoryRecord` (@Model)

id, url, canonicalURL, title, extractor, qualityLabel, bytes, duration, status (`completed|failed|canceled`), errorMessage, destinationPath, startedAt, finishedAt, downloadId, isFavorite, playlistTitle.

### 5.3 `MediaProbe` (Codable, not persisted except cached JSON)

Mirror the yt-dlp `-J` fields actually used: `id, title, description, thumbnail, thumbnails[], duration, uploader, channel, view_count, upload_date, webpage_url, original_url, extractor, extractor_key, is_live, live_status, was_live, chapters[], subtitles{}, automatic_captions{}, formats[], entries[] (playlist), playlist_count, playlist_title`.

`FormatOption`: `format_id, ext, height, width, fps, vcodec, acodec, tbr, vbr, abr, filesize, filesize_approx, dynamic_range, language, protocol, resolution, audio_channels, has_drm`.

### 5.4 State enum

`idle → probing → ready → queued → preparing → downloading → postprocessing → moving → completed` plus terminal `failed`, `canceled`, and non-terminal `paused`.

### 5.5 On-disk layout

```
~/Movies/VidSink/                          default destination
~/Library/Application Support/VidSink/
   engine/{yt-dlp,ffmpeg,ffprobe,deno}   updated binaries
   cookies/<uuid>.txt                    temporary Netscape jars (0600, deleted after use)
   integrations/*.vidsinkintegration
   mcp.json                              {"port":8765,"token":"…"}
~/Library/Caches/VidSink/
   Temp/<uuid>/                          in-progress downloads
   Thumbs/<sha256>.jpg
   probe-cache/<sha256>.json             TTL 10 min
~/Library/Logs/VidSink/                    rotating logs (7 days)
```

---

## 6. Engine specification

### 6.1 Binary management (F-01, F-09)

- The engine ships inside the app: `Contents/Resources/bin` holds `yt-dlp`, `ffmpeg` and `ffprobe` (`scripts/fetch-engine.sh`, static builds). A path set in Settings wins. Then `BinaryManager` runs the later of two yt-dlp builds: the one downloaded into App Support (`engine/yt-dlp`) and the one in the bundle. A downloaded engine therefore never shadows a newer engine that a later app version brings. Then Homebrew and `/usr/local/bin`. The ports do the same with `resources/bin` and `<userData>/bin`, before the PATH.
- Settings › Advanced › Engine has **Update engine**: it downloads the latest build and keeps it in App Support. No reinstall of the app is needed on any system. The old file stays as `yt-dlp.previous`, and **Use bundled** drops the download again.
- Update channel: stable (`https://github.com/yt-dlp/yt-dlp/releases/latest/download/yt-dlp_macos`) or nightly (the `yt-dlp-nightly-builds` repo).
- Verify with `--version` before the file replaces anything; a page or a half download fails here and the old engine stays. If the engine is missing or broken, show the onboarding repair UI.
- The check runs on every start, with no prompt. It reads `tag_name` from `https://api.github.com/repos/yt-dlp/<repo>/releases/latest` (about 50 KB) and fetches the build only when that version is newer. A failed API answer downloads nothing; the next start tries again. With no working engine at all, the check is skipped and the build is downloaded, so a broken install repairs itself.
- The download is safe at any time; only the swap waits for the queue to be empty, so the app never changes the engine under a running download.
- After download: `chmod 0755`, ad-hoc codesign (`codesign --force -s - <path>`), then verify `--version`.
- ffmpeg/ffprobe: ship universal builds in `Resources/bin` for release; dev fallback to `/opt/homebrew/bin`.
- deno: ship for YouTube JS challenges; call with `--js-runtimes "deno:<path>"`.
- Version displayed in Settings › Advanced; "Check for updates" runs synchronously with progress.

### 6.2 Probe

```
yt-dlp -J --no-warnings --no-playlist --flat-playlist=false
       --socket-timeout 15 --retries 2
       [--cookies <file>] [--proxy <url>] [--extractor-args <args>]
       <url>
```
- 20 s timeout; kill process on timeout.
- Cache per canonical URL for 10 minutes.
- For playlists: probe with `--flat-playlist -J` first; do not download metadata for every entry (expensive). On download, expand.
- Map yt-dlp errors to `EngineError` (§9).

### 6.3 Format selection

Inputs: probe, user preset, settings (container preference, codec preference, max height, HDR preference).

```
if audioOnly:
    -x --audio-format <fmt> --audio-quality <kbps>K
else:
    heightCap = preset.height ?? settings.maxHeight
    codec = settings.preferCodec  // h264|h265|av1|vp9|any
    s = "bv*[height<=\(cap)]" + (codec != any ? "[vcodec^=\(codec)]" : "")
    s += "+ba/b[height<=\(cap)]"
    if protocolHLS: s = "bv*[height<=\(cap)]+ba/b"
```
- Highest quality default: `bv*+ba/b` with remux to MP4 when the setting says "MP4 always".
- Language: a video may carry one audio track per language. The recorded track wins over a louder
  dub. Its signs, in order: `language_preference` >= 10, `format_note` contains `original`, or the
  track language matches the probe's `language`. A muxed stream that carries a dub is skipped when
  the recorded track is offered on its own, and `language_preference` -10 (audio description) is
  never used. Audio only asks for
  `bestaudio[format_note*=original]/bestaudio[language_preference>0]/bestaudio/best`.
- HDR preference: when `preferHDR` and no remux/transcode, choose `dynamic_range == "HDR"` first.
- If the chosen `-f` fails at runtime, retry once with `bv*+ba/b` and surface a toast.

### 6.4 Download command (reference)

```
yt-dlp
  --newline --no-colors --no-warnings
  --progress-template "download:PROG %(progress)j"
  --print "after_move:FILE %(filepath)s"
  -f "<selection>" --merge-output-format <mp4|mkv|webm>
  -o "<destination>/<template>"
  [--write-subs --sub-langs <langs> --convert-subs srt [--embed-subs]]
  [--write-auto-subs]
  [--write-thumbnail --convert-thumbnails jpg [--embed-thumbnail]]
  [--embed-metadata] [--embed-chapters]
  [--sponsorblock-remove <cats>]
  [--download-sections "*<start>-<end>"] [--force-keyframes-at-cuts]
  [--cookies <file>] [--add-header "Referer:<url>"] [--user-agent <ua>]
  [--proxy <url>] [-r <rate>] [--concurrent-fragments <n>] [--throttled-rate 100K]
  [--retries 3 --fragment-retries 3]
  [--live-from-start] [--wait-for-video 10]
  [--no-playlist | --playlist-items <range>]
  [--extractor-args <args>]
  [--js-runtimes deno:<path>]
  [--continue] [--no-part]
  <url>
```
- Never use `--exec` (we post-process ourselves).
- Use `--no-part` with our own temp dir to avoid `.part` collisions; resume via `--continue`.
- Pass `--paths temp:<TempDir>` so partials live in our cache.

### 6.5 Progress parsing

`--progress-template "download:PROG %(progress)j"` emits one JSON object per line. Parse `status`, `downloaded_bytes`, `total_bytes`, `total_bytes_estimate`, `speed`, `eta`, `fragment_index`, `fragment_count`, `filename`. Also parse non-JSON yt-dlp info lines for phase detection (`[Merger]`, `[ExtractAudio]`, `[ffmpeg]`).

Coalesce to UI at 10 Hz; always emit a final 100% event. Compute `phase`:
`download` while progress lines; `merge` on `[Merger]`; `postprocess` on `[ExtractAudio]/[ffmpeg]/[EmbedThumbnail]`; `move` after `after_move`.

### 6.6 Pause / resume / cancel

- Pause: `kill(pid, SIGSTOP)`; state `.paused`; UI shows paused; CPU/socket frozen. Resume `SIGCONT` (yt-dlp continues; if the server dropped, retry with `--continue`).
- Cancel: SIGTERM, wait 3 s, SIGKILL; delete temp dir; state `.canceled`; keep history record.
- App quit: terminate all, mark `.queued` items persisted; on launch, resume if setting enabled.
- Download process group: spawn with `setsid` semantics via `posix_spawn` attributes? Simpler: terminate children recursively by PID list from `pgrep -P`.

### 6.7 Subtitles (F-42)

- Language list from `subtitles` + `automatic_captions`.
- Default: settings list intersected with available, else `en`.
- Convert to SRT with `--convert-subs srt`; embed with `--embed-subs` (mp4/mkv only); sidecar mode keeps `.srt` next to file.
- "Subtitles only" mode: `--skip-download --write-subs --sub-langs <langs>`.
- Validate SRT is non-empty; delete zero-byte outputs (known Downie bug class).
- Multi-language naming: `%(title)s.%(ext)s` with `--sub-langs` and yt-dlp's automatic `.en.srt` suffixes.

### 6.8 Postprocessing (F-40, F-41, F-43, F-47)

Order: merge → remux/transcode → audio extract (mutually exclusive with remux) → embed metadata/thumbnail/chapters → sponsorblock already applied by yt-dlp → move.

- **Remux MP4:** `ffmpeg -i in -c copy -movflags +faststart out.mp4` if codecs are MP4-compatible; otherwise **Convert**: `-c:v libx264 -crf 20 -preset medium -c:a aac -b:a 192k` (or `h264_videotoolbox` when hardware acceleration is on and available).
- **Audio:** `ffmpeg -i in -vn -c:a libmp3lame -b:a <k> out.mp3` (or `aac`, `flac`, `libopus`).
- **Embed:** rely on yt-dlp flags where possible; use ffmpeg for cover art on audio (`-i cover.jpg -map 0 -map 1 -c copy -disposition:v attached_pic`).
- Preserve original when "keep original file" is on (move to `originals/` subfolder).
- Failure of postprocessing must not lose the merged file: keep it, mark "postprocessing failed", offer Retry/Open.

### 6.9 Live streams (F-23, F-24)

- Detected via `is_live == true` or `live_status == "is_live"`.
- Default: record from now → `.ts` container (`--hls-use-mpegts`) for crash safety, optional remux to MP4 at stop.
- "Record from start" (`--live-from-start`) toggle, disabled with warning for long streams.
- Scheduled start: `waitDate`; queue shows "Starts at …". Stop at date/time or on user stop; stopping sends SIGINT and waits 10 s for clean finalize.
- Low disk → auto-stop and notify.
- Live rows show "LIVE" badge, elapsed time, and no ETA.

### 6.10 Engine errors → user messages

Map stderr patterns (§9) to `EngineError` with a title, a one-line explanation, and an action (`retry`, `login`, `chooseFolder`, `openBrowser`, `openLog`, `none`).

### 6.11 Cookies & auth (F-63, F-64)

- Browser cookies: `--cookies-from-browser <browser>` (Safari may require Full Disk Access; detect and guide).
- Login browser: WKWebView with `.default()` persistent store; after login, export cookies via `WKHTTPCookieStore.getAllCookies` → Netscape format → `--cookies`.
- Cookie file permissions `0600`; delete after the process exits.
- Never log cookie values.
- Per-site headers: store referer/user-agent/origin overrides from the extraction browser.

### 6.12 Playlists, sections, SponsorBlock

- Playlist sheet uses `--flat-playlist -J`; selection → `--playlist-items "1-3,7"`; reverse order reverses the range; optional subfolder `%(playlist_title)s/`.
- Every playlist file starts with its playlist number: `07 - %(title)s.%(ext)s`. Two digits, more when the list is longer (`001 - ` past 99). An entry downloaded on its own carries the literal number; a single playlist run uses `%(playlist_index)0Nd`. A gap is correct: the number is the site's position, not a count of what was downloaded. `vidsink.output.playlistNumber` (Settings → Output → "Number playlist files") turns the number off for plain names.
- Sections: `--download-sections "*HH:MM:SS-HH:MM:SS"`; validate end > start; optional keyframe-accurate.
- SponsorBlock: categories `sponsor,selfpromo,interaction,intro,outro,preview`; default `sponsor`; `mark` vs `remove`.

---

## 7. Feature deep dives

### 7.1 Queue scheduler (F-20…F-23)

- Priority heap: High > Normal > Low, FIFO within priority, stable ordering for drag-reorder.
- Global concurrency from settings (default 3). Live-recording items do not count against concurrency (they are long-lived); cap 2 live.
- Global throttle applied as `-r` per process (not a shared token bucket) — acceptable approximation; document it.
- Inter-download delay timer between the end of one and the start of the next (not for live).
- Scheduler is the single writer of `state`; views observe snapshots.

### 7.2 Duplicate detection (F-29)

`canonicalize(url)`: lowercase scheme/host, strip `www.`, remove tracking params (`utm_*`, `fbclid`, `gclid`, `si`, `feature`, `t`), sort remaining query params, drop fragment. Prefer `extractor_key + id` when probe data exists. Policies: Ask (default), Skip, Replace, Number (`title (2).mp4`).

### 7.3 History & iCloud (F-50, F-53)

- History is written on every terminal state.
- iCloud: `CKSyncEngine` with record type `VidSinkHistory` keyed by `downloadId`; last-writer-wins on `finishedAt`; merge on launch; no file sync, metadata only.
- Gate behind `SyncService` protocol: `LocalOnlySync` (default) and `CloudKitSync` compiled when the entitlement is present. If CloudKit is unavailable, Settings shows the toggle disabled with an explanation.

### 7.4 User-guided extraction (F-60…F-67)

WebView config: persistent data store, `allowsBackForwardNavigationGestures`, custom user agent (Safari-like), media playback allowed.

Injected script (document start, main frame):
```js
(() => {
  const found = new Map();
  const report = (url, kind, meta = {}) => {
    if (!/^https?:/.test(url)) return;
    const key = url.split('#')[0];
    if (!found.has(key)) { found.set(key, { url: key, kind, ...meta }); }
    window.webkit.messageHandlers.vidsinkFound.postMessage({ url: key, kind, ...meta });
  };
  const isMedia = u => /\.(m3u8|mpd|mp4|webm|m4v|mov|mp3|m4a|aac|flac|jpg|png|webp)(\?|$)/i.test(u);
  const origFetch = window.fetch;
  window.fetch = (...a) => { try { const u = typeof a[0] === 'string' ? a[0] : a[0].url; if (isMedia(u)) report(u, 'fetch'); } catch {} return origFetch.apply(window, a); };
  const open = XMLHttpRequest.prototype.open;
  XMLHttpRequest.prototype.open = function (m, u) { try { if (isMedia(u)) report(u, 'xhr'); } catch {} return open.apply(this, arguments); };
  new PerformanceObserver(list => list.getEntries().forEach(e => { if (isMedia(e.name)) report(e.name, 'perf', { size: e.transferSize }); }))
    .observe({ entryTypes: ['resource'] });
  const scan = () => document.querySelectorAll('video, audio, source').forEach(el => {
    if (el.src) report(el.src, 'tag', { type: el.type });
    el.querySelectorAll?.('source').forEach(s => s.src && report(s.src, 'tag'));
  });
  new MutationObserver(scan).observe(document.documentElement, { childList: true, subtree: true });
  document.addEventListener('DOMContentLoaded', scan);
})();
```
Also parse `application/ld+json` for `contentUrl`/`embedUrl`, and `<meta property="og:video">`.

Native side: dedupe, classify (`hls` if `.m3u8`, `dash` if `.mpd`, audio/image by ext), probe each candidate with yt-dlp `--skip-download -J` (concurrently, max 4) to get size/duration; collapse manifest variants.

### 7.5 Custom integrations (F-70…F-72)

File format:
```json
{
  "id": "example.com", "name": "Example", "version": 1,
  "match": ["^https?://(www\\.)?example\\.com/watch/.*"],
  "request": { "headers": { "Referer": "{pageUrl}" }, "useCookies": true },
  "extract": "function extract(ctx) { return [{ url: ctx.html.match(/\"file\":\"(.*?)\"/)[1], title: ctx.title }]; }",
  "test": "https://example.com/watch/123"
}
```
Executed in a JavaScriptCore context with `ctx = { html, url, title, cookies, fetch(url) }`; `extract` returns an array of `{url,title,headers,kind}`. Timeout 5 s. Results feed the queue with the integration's headers. Validation on import; marketplace = a JSON index the user can add by URL (no server operated by us).

### 7.6 Browser extensions (F-84)

- Shared contract: `GET/POST` to `vidsink://add?url=<encoded>&title=<encoded>&src=<browser>`.
- Safari: included Web Extension target (`SafariWebExtensionHandler`) that validates the message and calls the app group/extension handler; "Close tab after sending" setting in extension options.
- Chrome/Firefox MV3: `background.service_worker` using `chrome.contextMenus`, `chrome.action.onClicked`, and an options page. Manifest lists `nativeMessaging`? No — use the custom URL scheme.
- Extension folder documented in `docs/HELP.md` with install steps.

### 7.7 Automation (F-80…F-85)

**URL scheme** `vidsink://`:
```
vidsink://add?url=<url>&quality=best|2160|1080|720|480|audio&format=mp3&dest=<path>&title=<custom>&playlist=1&pp=none|mp4|audio
vidsink://pauseAll  vidsink://resumeAll  vidsink://open?section=queue
```
Unknown args ignored; `dest` must be an absolute path, otherwise ignored.

**App Intents:** `DownloadVideoIntent(url, quality: QualityEnum?, audioOnly: Bool, destination: FolderEntity?)` returns `DownloadEntity`; `GetDownloadsIntent(filter:)`, `PauseAllIntent`, `ResumeAllIntent`. Expose via `AppShortcutsProvider`.

**AppleScript:** sdef with `add download url`, `downloads` (read-only), `pause all`, `resume all`.

**MCP (F-85):** Streamable HTTP on `127.0.0.1:<port>` (default 8765, configurable), `Authorization: Bearer <token>` from App Support `mcp.json`. Tools:
`vidsink_add(url, quality?, audioOnly?, destination?) → {id,status}`,
`vidsink_list(limit?) → DownloadItem[]`,
`vidsink_status(id) → {state, progress, speed, eta}`,
`vidsink_pause(id?) → ok` (omit id = all), `vidsink_resume`, `vidsink_cancel`,
`vidsink_formats(url) → FormatOption[]`.
All tools are read/write on the queue only; no filesystem browsing. Log requests without URLs' query strings.

### 7.8 Import / export (F-54)

- CSV columns: `url,title,destination,quality,audioOnly`.
- XML schema: `<downloads><download url="" title="" destination="" quality=""/></downloads>`.
- Import shows the playlist-style review sheet; invalid rows are listed and skipped.
- Export history as CSV; settings as JSON (excluding secrets/cookies).

### 7.9 Notifications, dock, sounds (F-91…F-93)

- `UNUserNotificationCenter`, category `VIDSINK_DONE` with actions Reveal/Open/Retry; request permission during onboarding; if denied, fall back to a subtle in-app toast.
- Dock badge = completed-since-last-activation; clears on activation.
- Sounds: `NSSound(named: "Glass")` success, `"Basso"` failure (user-selectable; "None" allowed).
- Group notifications when >3 finish within 10 s: "3 downloads finished".

### 7.10 Updates (Sparkle)

- `SPUStandardUpdaterController`; feed URL placeholder `https://updates.vidsink.dev/appcast.xml`; EdDSA keys generated at release; "Check for Updates…" in the app menu; auto-check weekly; never update while downloads are active (defer to idle).

### 7.11 Localization (F-97)

- `Localizable.xcstrings` with English base; pluralization via String Catalogs.
- Dates/sizes via `Date.FormatStyle`, `ByteCountFormatStyle`; never hand-rolled.
- Ship `en` only in v1 but include a `docs/TRANSLATION.md` describing the export/import flow.

---

## 8. Settings keys & defaults

All keys are `vidsink.` prefixed. Types in parentheses.

| Key | Default | Notes |
|---|---|---|
| `vidsink.general.launchAtLogin` (Bool) | false | SMAppService |
| `vidsink.general.menuBarIcon` (Bool) | false | |
| `vidsink.general.notifications` (Bool) | true | |
| `vidsink.general.sounds` (Bool) | true | |
| `vidsink.general.dockBadge` (Bool) | true | |
| `vidsink.general.autoResume` (Bool) | true | |
| `vidsink.general.autoDownloadOnPaste` (Bool) | false | |
| `vidsink.general.appearance` (String) | system | |
| `vidsink.general.language` (String) | en | |
| `vidsink.output.folder` (String) | ~/Movies/VidSink | security-scoped bookmark stored alongside |
| `vidsink.output.filename` (String) | `%(title)s [%(id)s].%(ext)s` | validated on edit |
| `vidsink.output.playlistSubfolder` (Bool) | true | |
| `vidsink.output.playlistNumber` (Bool) | true | off gives plain playlist file names |
| `vidsink.output.confirmDestination` (Bool) | false | |
| `vidsink.output.duplicatePolicy` (String) | ask | ask/skip/replace/number |
| `vidsink.output.renameOnComplete` (Bool) | false | |
| `vidsink.post.action` (String) | mp4 | none/remuxMP4/convertMP4/audio |
| `vidsink.post.hardwareEncode` (Bool) | true | |
| `vidsink.post.embedThumbnail` (Bool) | true | |
| `vidsink.post.embedMetadata` (Bool) | true | |
| `vidsink.post.embedChapters` (Bool) | false | |
| `vidsink.post.keepOriginal` (Bool) | false | |
| `vidsink.post.scriptPath` (String) | "" | |
| `vidsink.subs.enabled` (Bool) | true | |
| `vidsink.subs.languages` ([String]) | ["en"] | |
| `vidsink.subs.includeAuto` (Bool) | true | |
| `vidsink.subs.format` (String) | srt | |
| `vidsink.subs.mode` (String) | embed | embed/sidecar |
| `vidsink.subs.only` (Bool) | false | |
| `vidsink.audio.format` (String) | mp3 | |
| `vidsink.audio.bitrate` (Int) | 192 | |
| `vidsink.audio.preferredLanguage` (String) | "" | |
| `vidsink.cookies.source` (String) | none | none/safari/chrome/firefox/brave/edge/file |
| `vidsink.cookies.file` (String) | "" | |
| `vidsink.engine.ytdlpPath` (String) | bundled | |
| `vidsink.engine.channel` (String) | stable | stable/nightly |
| `vidsink.engine.autoUpdate` (Bool) | true | |
| `vidsink.engine.ffmpegPath` (String) | bundled | |
| `vidsink.engine.proxy` (String) | "" | |
| `vidsink.engine.maxHeight` (Int) | 2160 | |
| `vidsink.engine.preferCodec` (String) | any | |
| `vidsink.engine.preferHDR` (Bool) | true | |
| `vidsink.engine.playerClient` (String) | default | youtube |
| `vidsink.queue.concurrency` (Int) | 2 | 1–6 |
| `vidsink.queue.throttleKBps` (Int) | 0 | 0 = unlimited |
| `vidsink.queue.delaySeconds` (Int) | 3 | 0–60 |
| `vidsink.queue.retries` (Int) | 3 | |
| `vidsink.queue.fragmentConcurrency` (Int) | 1 | 1–16 |
| `vidsink.queue.gentleDefaults` (Bool) | false | set once after the update |
| `vidsink.queue.chunkSize` (String) | "" | |
| `vidsink.advanced.customYtDlpArgs` ([String]) | [] | |
| `vidsink.advanced.customFfmpegArgs` ([String]) | [] | |
| `vidsink.advanced.suppressActions` (Bool) | false | automated mode |
| `vidsink.mcp.enabled` (Bool) | false | |
| `vidsink.mcp.port` (Int) | 8765 | |
| `vidsink.sync.history` (Bool) | false | requires CloudKit entitlement |
| `vidsink.debug.keepLogs` (Bool) | false | |

---

## 9. Error taxonomy

| Code | Trigger (stderr/JSON) | User message | Action |
|---|---|---|---|
| `unsupportedURL` | "Unsupported URL" | "This site isn't supported directly." | openBrowser |
| `drmProtected` | "DRM", "protected by DRM" | "This video is DRM-protected and can't be downloaded." | none |
| `loginRequired` | "Sign in", "login required", "Private video" | "This video needs a signed-in session." | login |
| `geoBlocked` | "not available in your country" | "Blocked in your region. Try a proxy." | settings(proxy) |
| `notFound` | "Video unavailable", "404", "does not exist" | "The video is unavailable or removed." | none |
| `noFormats` | gate/format error | "No downloadable formats were found." | openBrowser |
| `network` | "Unable to download", timeout, DNS | "Network problem. Check your connection." | retry |
| `rateLimited` | "429", "Too Many Requests" | "The site is rate-limiting. Waiting…" | autoRetry(60s) |
| `ageRestricted` | "confirm your age" | "Age-restricted. Sign in to continue." | login |
| `membersOnly` | "members-only", "join this channel" | "This is members-only content." | login |
| `diskFull` | ENOSPC, "No space left" | "Not enough disk space (needs X, Y free)." | chooseFolder |
| `permissionDenied` | EACCES, sandbox/Gatekeeper | "No permission to write there." | chooseFolder |
| `postprocessFailed` | ffmpeg non-zero | "Downloaded, but conversion failed." | reveal/retryPP |
| `engineMissing` | spawn failure | "The download engine is missing." | repair |
| `canceled` | SIGTERM | "Canceled." | none |
| `unknown` | anything else | "Something went wrong." + last line | copyLog |

Persist the last 100 stderr lines per download in `errorLog`; the log file gets everything.

---

## 10. Testing

### 10.1 Unit (Swift Testing)

- `FormatSelectorTests`: given fixture probes (YouTube-like, Vimeo-like, audio-only, HLS, playlist) assert the exact `-f` string for each preset/settings combination.
- `ProgressParserTests`: JSON lines, partial lines, fragment-only, merge lines, malformed input.
- `FilenameTemplateTests`: token expansion, illegal characters, length clamp (255 bytes), duplicate suffixes, non-Latin titles.
- `CanonicalURLTests`: tracking params, case, fragment, youtu.be vs watch?v=, extractor id.
- `DuplicatePolicyTests`: ask/skip/replace/number.
- `SubtitleParserTests`: zero-byte SRT rejection.
- `CookieExportTests`: Netscape format, 0600 permissions.
- `ErrorMapperTests`: sample stderr → code/action.
- `SettingsStoreTests`: defaults, migration, export/import JSON.
- `CustomIntegrationTests`: rule matching, extraction sandbox timeout.

### 10.2 Integration (no network)

- Fake `yt-dlp` shell script in `VidSinkTests/Fixtures/fake-ytdlp.sh` that emits canned `-J` JSON and progress lines; drive `DownloadEngine` against it, asserting command lines (capture argv to a file) and state transitions.
- Fake `ffmpeg` similarly for postprocessing success/failure.
- Test pause/resume by sending signals to a sleeping fake process.

### 10.3 Live smoke (manual, documented in Appendix G)

- Real download from `https://www.youtube.com/watch?v=aqz-KE-bpKQ` (Big Buck Bunny) at 720p into a temp folder.
- HLS test: a public `.m3u8` test stream.
- Audio extraction → MP3 with metadata.
- Subtitle-only download.
- Playlist range 1–2.
- Cancel mid-download leaves no partial files.
- Low-disk path via a small disk image (`hdiutil create`).

### 10.4 UI

- XCTest smoke: launch, paste fixture URL (mock engine via launch arg `-UITestMockEngine YES`), assert queue row appears and completes.
- Accessibility audit: identifiers on all interactive controls named `vidsink.<screen>.<element>`.

### 10.5 Commands

```sh
xcodegen generate
xcodebuild -project VidSink.xcodeproj -scheme VidSink -configuration Debug build
xcodebuild -project VidSink.xcodeproj -scheme VidSink -destination 'platform=macOS' test
swiftformat . --lint
```

---

## 11. Build & release

### 11.1 First-time setup

```sh
brew install xcodegen swiftformat yt-dlp ffmpeg
mkdir -p VidSink/Resources/bin
./scripts/fetch-binaries.sh          # copies/locates yt-dlp, ffmpeg, ffprobe, deno
xcodegen generate
./scripts/run.sh
```

`scripts/fetch-binaries.sh`: prefer Homebrew copies for dev, download release builds when `--release`; `chmod +x`; print versions.

### 11.2 Info.plist essentials

- `CFBundleURLTypes`: scheme `vidsink`.
- `NSHumanReadableCopyright`, `LSMinimumSystemVersion` 15.0.
- `NSAppleEventsUsageDescription` (AppleScript), `NSDownloadsFolderUsageDescription` if needed.
- `NSAppTransportSecurity`: no exceptions (all https).
- Sparkle keys (`SUFeedURL`, `SUPublicEDKey`).

### 11.3 Entitlements

- `com.apple.security.cs.allow-jit` (JavaScriptCore/WKWebView), `allow-unsigned-executable-memory` (Sparkle/WebKit), `disable-library-validation` (loaded helper binaries).
- App Sandbox **off**.
- Optionally `com.apple.developer.icloud-services` + container when CloudKit build is enabled.

### 11.4 Release pipeline

```sh
./scripts/release.sh 1.0.0
```
Steps: clean build → `xcodebuild archive` → export with Developer ID → verify `codesign --verify --deep --strict` → `xcrun notarytool submit --wait` → `xcrun stapler staple` → create DMG (`hdiutil` or `create-dmg`) with Applications symlink → Sparkle `generate_appcast` → upload artifacts → tag `v1.0.0`.
Homebrew cask template in `docs/cask.rb`.

### 11.5 CI (GitHub Actions, optional but specified)

`macos-15` runner: install deps, `xcodegen`, build, test with fake engine only (no network), `swiftformat --lint`, upload `.app` artifact. Release job on tag with secrets for signing/notarization.

---

## 12. Milestones

Each milestone lists exit criteria. Do not skip ahead.

### M0 — Skeleton (est. 60–100k tokens)
- XcodeGen project builds; app launches to an empty sidebar window matching `assets/01-main.png` structure.
- `AppEnvironment` DI, logging, settings store with defaults, DesignTokens.
- **Exit:** `xcodebuild build` green; empty window opens; no warnings.

### M1 — Engine core (150–250k)
- BinaryManager, ProcessRunner, probe, progress parsing, error mapping, fake engine fixtures.
- A hidden debug screen ("Engine Lab") with a URL field, Probe button, raw JSON viewer, Download button.
- **Exit:** real YouTube probe returns formats; real 720p download to temp completes; unit tests for parser/selector green.

### M2 — Main screen (200–350k)
- URL field, clipboard detection, preview card, quality pills, inspector, download button, onboarding.
- **Exit:** paste link → probe → pick → enqueue works; all states handled; matches mockup.

### M3 — Queue & download flow (250–400k)
- Scheduler, concurrency, priorities, pause/resume/cancel/retry, notifications, reveal, dock badge, atomic move, temp cleanup.
- **Exit:** 3 parallel downloads; cancel leaves no temp; quit/relaunch resumes; low-disk blocks start.

### M4 — Persistence, Library, History (200–300k)
- SwiftData models, queue restore, library grid/list, history table, search/filter/sort, delete-to-Trash, duplicate policy.
- **Exit:** downloads survive relaunch; library reflects files; history records every attempt.

### M5 — Postprocessing & settings (200–300k)
- ffmpeg remux/convert/audio, embed flags, hardware encode, disk checks, full Settings UI with all tabs and persistence, filename templates.
- **Exit:** every postprocessing mode verified with a real file; settings round-trip; template validation.

### M6 — Subtitles, audio, playlists, trim, SponsorBlock (200–300k)
- Language sheet, subtitle-only, playlist picker, sections/trim, SponsorBlock, throttle, delay, retries.
- **Exit:** subtitle sidecar+embed verified; playlist range 1–2 downloads into subfolder; trimmed clip correct duration.

### M7 — Live, menu bar, Quick Look, sounds (150–200k)
- Live detection/recording/scheduling/stop-at, menu bar extra, Quick Look with navigation, drag-out, sound alerts.
- **Exit:** 60 s live capture from a public stream finalizes cleanly; menu bar shows progress.

### M8 — Extraction browser (250–400k)
- WKWebView window, JS sniffer, results list with probing, cookies/referer handoff, login browser, images tab.
- **Exit:** a video found only via sniffing (e.g., an embedded player) downloads successfully; login site works.

### M9 — Automation & integrations (200–300k)
- URL scheme, App Intents, Services, AppleScript, CSV/XML import-export, site data manager, custom script, Sparkle, browser extensions.
- **Exit:** `open "vidsink://add?url=…"` enqueues; Shortcut works; extension sends links; Sparkle check runs.

### M10 — Sync & advanced parity (150–250k)
- iCloud history sync behind flag, custom integrations engine/wizard/marketplace import, bookmarks, VR/player-client options, automated mode.
- **Exit:** CloudKit disabled path clean; integration file import extracts a URL and downloads.

### M11 — MCP, help, localization, a11y (150–250k)
- MCP server + docs, help window, localization pass, VoiceOver labels, keyboard audit.
- **Exit:** MCP `vidsink_add` from an external client enqueues a download; VoiceOver reads all main controls.

### M12 — Release hardening (150–250k)
- Performance pass (10k history rows, 100 queued items), crash-free launch, release script, notarization, README/CHANGELOG, screenshots.
- **Exit:** signed/notarized DMG opens on a clean Mac; Appendix G checklist passes.

**Total realistic budget: ~2.0–3.4M tokens.** Use `low` reasoning for scaffolding/UI boilerplate, `high`/`max` for engine, scheduler, and postprocessing logic. Fresh session per milestone.

---

## 13. Decision log (defaults — do not ask)

| Topic | Decision |
|---|---|
| App name / bundle | VidSink / `dev.vidsink.app` |
| Min macOS | 15.0 |
| Project tool | XcodeGen |
| Sandbox | Off |
| Persistence | SwiftData |
| Default destination | `~/Movies/VidSink` |
| Default quality | Best available (≤2160) |
| Default container | MP4 (remux when possible) |
| Concurrency | 3 |
| Retries | 3 |
| Duplicate policy | Ask |
| Subtitle default | en, embed, auto-captions on |
| Engine update | weekly, stable channel |
| Theme | follow system |
| Window size | 1180×740, min 980×620 |
| Notifications | on, permission requested at onboarding |
| Menu bar icon | off by default |
| MCP | off by default, port 8765 |
| CloudKit | off by default, compile-gated |
| Tabs order | General, Output, Postprocessing, Subtitles & Audio, Cookies & Sites, Advanced |
| Queue sections | Active, Waiting, Completed, Failed |
| Format pill order | 2160, 1440, 1080, 720, 480, 360, Audio |
| Custom args | never shell-interpolated; passed as argv array |
| Logs | `os.Logger` + file, 7-day rotation |
| Telemetry | none |
| Analytics | none |
| License | MIT (code); yt-dlp Unlicense; ffmpeg LGPL/GPL attribution in About |

---

## 14. Risks & mitigations

| Risk | Impact | Mitigation |
|---|---|---|
| yt-dlp breaks for a site | downloads fail | weekly updater, clear error + Copy log, nightly channel, deny-listing broken extractors |
| YouTube JS challenge (PO token) | YouTube failures | bundle Deno, `--js-runtimes`, player-client fallback chain, nightly option |
| Notarization + spawned binaries | app won't run on other Macs | Hardened Runtime + `disable-library-validation`, ad-hoc sign downloaded binaries, test on clean VM |
| Downloading binaries triggers Gatekeeper | update blocked | write outside quarantine (app-created files aren't quarantined), verify `--version` |
| SwiftData concurrency bugs | crashes | single writer ModelActor, snapshots to main actor, stress tests |
| ffmpeg licensing | legal | ship LGPL build, include LICENSE + source offer in About/README |
| Large playlists | memory/time | flat probe, paginated UI, streaming enqueue, cap default 500 items with warning |
| Live stream crashes app | data loss | TS container, periodic flush, stop-at safety, power assertion |
| Users expecting DRM sites | bad reviews | explicit in-product explanation, no dead retry loops |

---

## Appendix A — yt-dlp reference

```sh
# versions
yt-dlp --version
# probe
yt-dlp -J --no-warnings --no-playlist URL
# flat playlist
yt-dlp -J --flat-playlist URL
# formats only
yt-dlp -F URL
# best video+audio mp4
yt-dlp -f "bv*+ba/b" --merge-output-format mp4 -o "%(title)s.%(ext)s" URL
# 1080p cap
yt-dlp -f "bv*[height<=1080]+ba/b[height<=1080]" URL
# audio
yt-dlp -x --audio-format mp3 --audio-quality 192K URL
# subtitles
yt-dlp --write-subs --sub-langs "en,en-US" --convert-subs srt --embed-subs URL
# subtitles only
yt-dlp --skip-download --write-subs --sub-langs en URL
# thumbnail + metadata
yt-dlp --write-thumbnail --convert-thumbnails jpg --embed-thumbnail --embed-metadata URL
# sections
yt-dlp --download-sections "*00:01:00-00:03:30" --force-keyframes-at-cuts URL
# sponsorblock
yt-dlp --sponsorblock-remove sponsor,selfpromo URL
# cookies
yt-dlp --cookies-from-browser safari URL
# live
yt-dlp --live-from-start --hls-use-mpegts -o "%(title)s.ts" URL
# playlist range
yt-dlp --playlist-items "1-3,7" URL
# progress JSON
yt-dlp --newline --progress-template "download:PROG %(progress)j" URL
# final path
yt-dlp --print "after_move:FILE %(filepath)s" URL
```

## Appendix B — ffmpeg reference

```sh
# remux to mp4
ffmpeg -y -i in.mkv -c copy -movflags +faststart out.mp4
# transcode h264/aac
ffmpeg -y -i in.webm -c:v libx264 -crf 20 -preset medium -c:a aac -b:a 192k out.mp4
# hardware encode
ffmpeg -y -i in.mkv -c:v h264_videotoolbox -b:v 8M -c:a copy out.mp4
# audio extract
ffmpeg -y -i in.mp4 -vn -c:a libmp3lame -b:a 192k out.mp3
# cover art into m4a
ffmpeg -y -i in.m4a -i cover.jpg -map 0 -map 1 -c copy -disposition:v attached_pic out.m4a
# probe
ffprobe -v error -show_entries format=duration,size -of json in.mp4
```

## Appendix C — URL scheme

| Command | Parameters |
|---|---|
| `vidsink://add` | `url` (required), `quality`, `format`, `dest`, `title`, `playlist` (0/1), `pp` (none/mp4/audio), `audioOnly` (0/1) |
| `vidsink://pauseAll` | — |
| `vidsink://resumeAll` | — |
| `vidsink://retryFailed` | — |
| `vidsink://open` | `section` = downloads/queue/library/settings |

Rules: percent-encode values; reject non-http(s) URLs; `dest` must exist and be writable; unknown keys ignored; all handled on the main actor; never blocks launch.

## Appendix D — MCP tools

```json
{
  "mcpServers": {
    "vidsink": {
      "type": "http",
      "url": "http://127.0.0.1:8765/mcp",
      "headers": { "Authorization": "Bearer <token from ~/Library/Application Support/VidSink/mcp.json>" }
    }
  }
}
```

Tools: `vidsink_add`, `vidsink_list`, `vidsink_status`, `vidsink_formats`, `vidsink_pause`, `vidsink_resume`, `vidsink_cancel`. Input schemas are strict JSON Schema; all responses are JSON; errors use MCP `isError` with a human-readable message.

## Appendix E — filename template tokens

`%(title)s`, `%(id)s`, `%(ext)s`, `%(resolution)s`, `%(height)s`, `%(fps)s`, `%(duration)s` (seconds), `%(duration_string)s`, `%(upload_date)s`, `%(channel)s`, `%(uploader)s`, `%(extractor)s`, `%(playlist)s`, `%(playlist_index)s`, `%(playlist_title)s`, `%(download_id)s`, `%(epoch)s`.
Sanitization: replace `/ : \0` and control chars, collapse whitespace, trim dots/spaces at ends, clamp to 240 bytes with a 8-char hash suffix when truncated. Never overwrite; apply duplicate policy.

## Appendix F — Glossary

| Term | Meaning |
|---|---|
| Probe | metadata extraction (`-J`) before download |
| Format selection | `-f` expression choosing streams |
| Remux | container change without re-encoding |
| Transcode | re-encode (lossy, slow) |
| HLS / DASH | segmented streaming protocols |
| PO token | YouTube proof-of-origin token needed for some formats |
| SponsorBlock | community segment database |
| User-guided extraction | built-in browser that sniffs media URLs |
| Custom integration | user-authored extraction rule for one site |
| Live-from-start | record a live stream from its beginning |

## Appendix G — final acceptance checklist

- [ ] Paste a YouTube URL → correct title/thumbnail/format list within 3 s.
- [ ] Download 4K with separate audio → MP4 plays in QuickTime with audio.
- [ ] Download MP3 → correct tags and cover art.
- [ ] Subtitle sidecar and embedded variants both correct.
- [ ] Playlist 1–2 downloads into a playlist subfolder, correct order.
- [ ] Trim produces the exact requested duration.
- [ ] Cancel at 50% leaves no files in destination or temp.
- [ ] Pause 30 s, resume → completes without corruption.
- [ ] Quit mid-download, relaunch → resumes.
- [ ] Low-disk image → blocked with a clear message.
- [ ] Duplicate URL → policy respected (ask/skip/replace/number).
- [ ] Drag file out of library to Finder works.
- [ ] Quick Look with ←/→ navigation works.
- [ ] Login-gated site via login browser succeeds using exported cookies.
- [ ] Extraction browser finds an embedded video and downloads it.
- [ ] `open "vidsink://add?url=…"` enqueues.
- [ ] Shortcut "Download Video" runs.
- [ ] `vidsink_add` via MCP enqueues and reports status.
- [ ] Menu bar popover shows live progress.
- [ ] Dock badge increments and clears.
- [ ] Notification actions work.
- [ ] VoiceOver reads every control on the four main screens.
- [ ] Dark/light and Increase Contrast look correct.
- [ ] Release DMG launches on a clean Mac after notarization.
- [ ] No crashes after 100 queued items and a 10k-row history.
