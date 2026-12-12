# VidSink — UI Spec & Wireframes

The screens of the macOS app: a native video downloader. SwiftUI, macOS 27+, light + dark,
SF Pro, SF Symbols. Engine: bundled `yt-dlp` + `ffmpeg`. Window style: translucent sidebar,
`.inspector` panel, `.searchable` toolbar, unified title bar.

The Windows and Linux apps keep these screens where they have them.

Visual references: `assets/01-main-window.png`, `02-download-queue.png`,
`03-library-grid.png`, `04-settings.png`, `05-wireframe.png`.

---

## Design system

| Token | Value |
|---|---|
| Accent | System accent (default Blue) |
| Background | `.windowBackground` / `.sidebar` materials |
| Card radius | 12 pt, 1 pt border `separatorColor` at 40% |
| Spacing scale | 4 / 8 / 12 / 16 / 24 / 32 |
| Title | `.title2` semibold |
| Body | `.body` regular |
| Metadata | `.caption` secondary |
| Progress | 4 pt capsule track, accent fill, shimmer when indeterminate |
| Motion | 0.2 s ease-out; progress interpolated, never stepped |

---

## Screen 1 — Main / Download (default)

```
┌──────────────────────────────────────────────────────────────────────────┐
│ ● ● ●   [⌘K  paste a link…]                        ⟳  ⚙︎   ──────────  │
├────────────┬──────────────────────────────────────────┬──────────────────┤
│  Downloads │  ╭────────────────────────────────────╮  │  FORMAT          │
│  Queue  3  │  │  ⬇  Paste a video link, or drop it │  │  MP4 · H.264     │
│  Library   │  │     anywhere in this window        │  │  3840×2160       │
│  Settings  │  ╰────────────────────────────────────╯  │  1.2 GB (est.)   │
│            │                                          │  60 fps          │
│  ──────    │  ┌────────────────────────────────────┐  │  ──────────────  │
│  Recent    │  │ [thumb]  How Neural Networks Learn │  │  Audio: AAC 128k │
│  · video 1 │  │          youtube.com · 12:34 · 4K  │  │                  │
│  · video 2 │  └────────────────────────────────────┘  │  [ Open folder ] │
│            │                                          │                  │
│            │   Quality  ( 4K ) ( 1080p ) ( 720p ) ( MP3 )              │
│            │   Subtitles ☑   Playlist ☐   Chapters ☐                   │
│            │                                          │                  │
│            │            [        Download        ]     │                  │
└────────────┴──────────────────────────────────────────┴──────────────────┘
```

Behavior
- Auto-detect URL from clipboard on focus (`NSPasteboard` change count).
- Debounced 400 ms metadata probe → thumbnail, title, duration, formats.
- Quality pills enable only for formats yt-dlp actually offers; MP3 = audio-only.
- ⌘V anywhere in window pastes and starts the probe.
- Drag-and-drop of a URL or a `.txt` of URLs.
- Right inspector collapsible (⌥⌘I); remembers state per window.

## Screen 2 — Queue

```
┌──────────────────────────────────────────────────────────────────────────┐
│  Active (3)                                        [ Pause all ]  [ ⚙ ] │
│  ┌────────────────────────────────────────────────────────────────────┐  │
│  │ [th] How Neural Networks Learn      4K · MP4   68%  4.2 MB/s  0:42 │  │
│  │ ▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓░░░░░░░░░░░░░░░░░░        [⏸] [✕]        │  │
│  ├────────────────────────────────────────────────────────────────────┤  │
│  │ [th] Lo-fi Beats to Code To         MP3 · 320k 42%  2.1 MB/s  1:10 │  │
│  │ ▓▓▓▓▓▓▓▓▓▓▓▓▓░░░░░░░░░░░░░░░░░░░░░░░░░░░░        [⏸] [✕]        │  │
│  └────────────────────────────────────────────────────────────────────┘  │
│  Completed (2)                                              [ Clear ]    │
│  ✔ Rick Astley — Never Gonna Give You Up   1080p · 3:33   [Show] [↗]     │
└──────────────────────────────────────────────────────────────────────────┘
```

Behavior
- Rows are diffable; no full-list reload.
- Per-item speed + ETA parsed from yt-dlp `--newline --progress-template`.
- Concurrency: default 3, adjustable 1–6.
- Pause = SIGSTOP (resumable via `--continue`), cancel = terminate + cleanup `.part`.
- Failure row turns red, shows yt-dlp's last meaningful line, offers Retry + Copy log.
- Notification Center banner per completion; click reveals file.

## Screen 3 — Library

```
┌──────────────────────────────────────────────────────────────────────────┐
│  Library        [ 🔍 Search ]      ( All )( Videos )( Audio )( ★ )  Sort▾│
│  ┌──────────┐ ┌──────────┐ ┌──────────┐ ┌──────────┐                    │
│  │ [thumb]  │ │ [thumb]  │ │ [thumb]  │ │ [thumb]  │                    │
│  │    12:34 │ │     4:02 │ │     1:12 │ │    22:10 │                    │
│  │ Title    │ │ Title    │ │ Title    │ │ Title    │                    │
│  │ 1.2 GB   │ │ 84 MB    │ │ 12 MB    │ │ 2.4 GB   │                    │
│  └──────────┘ └──────────┘ └──────────┘ └──────────┘                    │
└──────────────────────────────────────────────────────────────────────────┘
```

Behavior
- Grid ↔ list toggle; list shows source, format, size, date.
- Context menu: Play, Reveal in Finder, Copy source URL, Re-download, Delete record/file.
- Delete moves file to Trash (never hard-deletes without confirmation).
- Library lives in SwiftData; thumbnail cached to `~/Library/Caches/VidSink/Thumbs`.

## Screen 4 — Settings

```
┌──────────────────────────────────────────────────────────────────────────┐
│  ( General )( Output )( Cookies )( Advanced )                            │
│                                                                          │
│  Save to      [ ~/Movies/VidSink            ]  [ Choose… ]                 │
│  Default      [ Best available        ▾ ]                                │
│  Filename     [ %(title)s [%(id)s].%(ext)s ]                             │
│                                                                          │
│  ☑ Download subtitles (auto if none)     ☑ Embed thumbnail               │
│  ☑ Write metadata                        ☐ Keep separate audio           │
│  ☑ SponsorBlock: mark segments           ☐ Limit to 1080p max            │
│                                                                          │
│  yt-dlp 2026.12.01   ● Up to date     [ Check for updates ]              │
└──────────────────────────────────────────────────────────────────────────┘
```

- Cookies tab: "Use cookies from" → Safari / Chrome / Firefox / Brave / Edge / custom file.
- Advanced: concurrency, retries, proxy, custom yt-dlp args text area.
- Updates: background check on launch + weekly; shows changelog before installing.

## Screen 5 — Menu bar extra (optional v1.1)

Icon shows aggregate progress ring; popover lists active downloads with pause/cancel.

---

## Feature checklist

**Core**
- [x] URL paste / drag-drop / clipboard auto-detect
- [x] Metadata probe with thumbnail, title, duration, uploader
- [x] Format + quality selection (video, audio-only, containers)
- [x] Download queue with concurrency, pause/resume/cancel, retry
- [x] Live progress, speed, ETA, remaining size
- [x] Library with search, filters, grid/list, thumbnails
- [x] Notifications + reveal in Finder

**Nice-to-have**
- [x] Subtitles (download / embed / auto-translate selection)
- [x] Playlists & channels (select range)
- [x] SponsorBlock segment removal
- [x] Audio extraction to MP3/M4A/FLAC with bitrate choice
- [x] Cookie import for login-gated sites
- [x] Trim / clip a section before download (`--download-sections`)
- [x] Filename templating
- [x] yt-dlp self-update with rollback
- [x] Menu bar extra with progress
- [x] Keyboard-first: ⌘V, ⌘N, ⌘R retry, ⌘⌫ remove, space to preview
- [x] Quick Look preview of finished files
- [x] Per-site defaults (e.g. always 1080p for one domain)

**Out of scope**
- DRM-protected streaming services (illegal / impossible)
- App Store distribution
- Browser extension (separate project)

---

## Notes for the SwiftUI build

- `NavigationSplitView` (sidebar + detail) + `.inspector` for the format panel.
- Two-column minimum; window min size 980×620, default 1180×740.
- `.background(.ultraThinMaterial)` sidebar; `.containerBackground` for cards.
- Use `@Observable` models; `SwiftData` for Library; no Core Data.
- Process layer: `Process` + `Pipe`, line-buffered parsing, `@MainActor` state.
- All yt-dlp interaction behind a `DownloadEngine` protocol so it is testable with a mock.
