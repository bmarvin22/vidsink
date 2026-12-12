# Decisions

Append-only log, per `SPEC.md` §0.2. Newest at the bottom.

## 2026-12-10 — first build

1. **Persistence is JSON, not SwiftData.** `~/Library/Application Support/VidSink/store.json` holds
   the queue, library and history as Codable value types (`PersistedStore`, atomic writes,
   flush on quit). SwiftData's reference-type models would have to cross the engine and scheduler
   actors, which fights Swift concurrency checking and can crash on schema change. The data is
   three flat arrays, so a single JSON document is simpler, testable and still survives relaunch,
   which is what §5 and F-27 actually require. Swapping in SwiftData later only touches
   `PersistedStore`.
2. **Logic tests, not UI tests.** `VidSinkTests` compiles the models and pure engine parts into its
   own module (`project.yml`) so `xcodebuild test` never launches the GUI. A menu bar app holds
   the test host open, which makes `xcodebuild test` hang after the last test. The trade-off is
   that tests cover parsing, selection, templates and error mapping; AppModel behaviour is
   checked with the app itself.
3. **`--no-quiet` is required next to `--print`.** `--print` implies `--quiet`, which suppresses
   every progress line. Without the flag the queue shows no speed, size or ETA (found in a real run).
4. **Codec ranking prefers what macOS plays.** `FormatSelector` picks the exact format ids from the
   probe, preferring H.264, then HEVC, then AV1 for MP4. VP9 in MP4 is not playable by AVFoundation
   (verified), so it ranks last and `PostProcessor` converts it instead of keeping it. This is what
   makes "4K MP4 plays in QuickTime with audio" true.
5. **Primary button is the ramp, not the accent.** On dark the primary fill is off-white with dark
   text; on light it is near-black with white text. Blue is reserved for the accent moments
   (selection, progress, the live dot), which keeps contrast above 4.5:1 at every size.
6. **⌘⇧V adds a link from the clipboard** instead of ⌘V. A menu shortcut on ⌘V would swallow
   paste inside every text field. ⌘N focuses the link field as specified.
7. **Settings live in the window's Settings section**, not a separate Settings scene, so there is
   one place to change a preference. ⌘, selects that section.
8. **Custom options checkbox.** The native `.checkbox` style renders too faintly on the muted
   graphite row; the row uses a 14 pt drawn box with the accent fill and a ramp-coloured check.
9. **Debug launch hooks.** `#if DEBUG` only: `VIDSINK_DEMO_URL`, `VIDSINK_DEMO_QUALITY`,
   `VIDSINK_DEMO_DOWNLOAD`, `VIDSINK_SNAPSHOT` (+ `_DELAY`, `_SECTION`, `_LIBRARY_TAB`,
   `_SETTINGS_TAB`, `_APPEARANCE`, `_ONBOARDING`). They exist so the app can be reviewed with real
   data without screen-recording permission. They do nothing in a release build.
10. **Engine discovery.** yt-dlp and ffmpeg are taken from the settings override, then the app
    bundle, then the app support folder, then Homebrew. ffmpeg and ffprobe use `-version`,
    yt-dlp and deno use `--version`.
11. **Live streams do not take a normal slot.** Up to two live recordings run beside the
    concurrency limit, as §7.1 asks.
12. **Auto captions are written before they are embedded.** `--embed-subs` only embeds captions
already downloaded, so `--write-auto-subs` is added in both the embed and sidecar paths.
Verified: the MP4 carries a `mov_text` subtitle track and no `.srt` is left over.
13. **Resubmitting an item updates it, it does not add it.** The first relaunch test produced
   two rows for one download (one finished, one waiting forever) because the resume path called
   `submit` on an item already in the list. `submit` now replaces the row with a matching id.
14. **A queued link gets its title from a probe, not from the URL.** `vidsink://add` and a bulk paste
   queue an item before any metadata exists, so the row used to read `ZvqYNSnsIDY`. The queue
   now starts one background probe for those items and fills title, uploader, length and artwork
   while the download runs. If that probe fails, the title comes from the finished file name.
15. **A rate limit is retried, it is not a dead end.** SPEC §6.6 asks for an automatic retry after
   60 s; only the message existed. The item now waits a minute and retries itself, up to the
   Retries setting, and is not written to history until the last try fails.
16. **A refused caption is not a failed download.** YouTube answers the caption request with
   HTTP 429 while the video streams fine, and yt-dlp treats that as fatal, so every such
   download died before it started and showed "The site is rate-limiting". The item now sets
   `skipSubtitles`, drops the caption flags and starts again at once, with a toast that says
   why. Verified on both paths: refused captions → file without a subtitle track; allowed
   captions → `mov_text` track still inside the MP4.
17. **The default file name is the title alone.** It used to end in `[<video id>]`, which read as
   noise next to a long title. The name is now `%(title)s.%(ext)s`; a second file with the same
   name still gets ` (2)` from the move step. The duplicate check uses the link, not the name, so
   nothing else changes. Users who typed their own template keep it.
18. **The Downloads screen keeps a live strip of the queue.** Up to three running or waiting items
   sit under the link field: title, a thin progress ruler, percent and time left, plus the total
   speed. The header is a button to the Queue screen, so nothing is lost. It hides itself when the
   queue is empty.
19. **Quality names come from the site, not the raw height.** YouTube uploads with a wide frame,
   such as 3840×1620, carry a height of 1620 but are called 2160p by YouTube. The pills used to
   read from the height, so a 4K upload looked like it had no 4K choice. Each option now takes
   the site's own `format_note` name when there is one, and keeps the raw height only as a
   fallback. Selection still works by exact format id, so the file is unchanged.
20. **The mark is a down feather that points down.** The name says VidSink, and the feather also
   reads as the download arrow, so one shape carries both ideas. It sits on a warm paper plate
   with ink, which keeps it apart from the blue-gradient downloader icons and still reads on a
   white page, a dark dock and a graphite sidebar. `VidSink/Design/VidSinkMark.swift` draws it in the
   app, `scripts/make-icon.swift` draws the same numbers into the icon set, and the small sizes
   drop the barbs and widen the spine so the shape survives 16 px.
21. **The playlist is a list you choose from, not a range you type.** A playlist probe lists every
   entry, so the old `1-5, 8` text field became a sheet: filter, per-row checkboxes, Select all,
   None, the playlist's count, and a folder field that starts with the playlist name and can be
   renamed before anything downloads. Each chosen video becomes its own queue row inside that
   folder, so a single failing video never blocks the rest. The folder name is cleaned for disk
   and a second copy gets " 2". A range field stays only when a site gives no entry list.
22. **A playlist folder can be renamed later.** Library rows offer "Rename folder": the folder
   moves on disk and the saved paths follow. The playlist name is stored on each item, so the
   queue shows where a download will land.
23. **Conversions keep the title.** A transcode used to write `<title>-converted.mp4`. It now
   writes beside the source as `<title>-converting.mp4` and takes the plain name when it is done.
   Verified on a VP9 file: the finished file is `Arcángel - FN8 ( Video Lyric ).mp4`, h264, and it
   plays.
24. **Every list of videos shows its picture.** The playlist picker reads `thumbnails` from the
   flat entry list (it was not decoded before), and shows a 56 × 32 frame per row in a lazy stack,
   so a 182-video playlist loads only the rows you can see. The history table, the sidebar "In
   progress" rows and the menu bar popover got the same small frames. A record made before this
   change has no picture and shows the neutral film placeholder.
25. **Notifications and App Intents are skipped in the test host.** Their registration keeps the
    test process alive (`com.apple.linkd.autoShortcut` retries) and has no value in a test run.

26. **A playlist link opens the picker by itself.** The probe finishes, the sheet appears, and the
   person chooses videos, type and quality in one place. It opens once per link: a re-probe of the
   same URL does not reopen it, and a second look keeps the choice already made in the sheet.
27. **The picker carries the download type and quality.** Video offers a height cap (Best, 2160p,
   1440p, 1080p, 720p, 480p) written as `bv*[height<=N]+ba/b[height<=N]`; audio offers MP3, M4A,
   FLAC, OPUS and 128/192/256/320 kbps. A playlist probe has no per-video formats, so a cap is the
   honest choice: each video takes its best stream under that height.

28. **A playlist add can be taken back.** The toast carries Undo for ten seconds (a plain note
   still goes after four). Undo cancels the queue rows, moves the files of that batch to the Trash,
   removes the folder only when it is empty, and drops the library and history rows for it. The
   batch is kept in memory only: after a relaunch there is nothing to undo, by design.
29. **The picker shows an estimated size.** A playlist probe has no per-video formats, so the
   number is duration times a bitrate for the chosen cap (2160p 14 Mbps … 360p 0.7 Mbps, plus
   128 kbps of audio; audio-only uses the chosen bitrate). It is labelled "about", never exact.
30. **History has a trash button, and surfaces use liquid glass.** Clear history asks first and
   keeps every file on disk. On macOS 26 and later the sidebar, inspector, live strip, toast,
   picker and menu bar popover draw the system glass; older systems keep the flat card.

31. **A drop panel, because a menu bar icon cannot take a drag.** macOS gives drag events to
   windows, not to status items, so the drop target is a borderless `NSPanel` at the floating
   level: no title bar, no Dock entry, joins every Space, moves by dragging its body, and holds
   its place with a frame autosave. The window is 208 × 56, shows the mark, the count of running
   files and the percent, and closes with its own ×. Settings › General › Drop panel and the menu
   bar popover both toggle it; the choice is `vidsink.general.dropPanel`.
32. **The menu bar popover takes a drop too.** Both targets use the same `DropHandler` as the main
   window, so a URL, a file URL, a `.txt` of links and a plain string all land in the queue.

33. **Menu bar only, and a real login item.** `vidsink.general.menuBarOnly` sets the accessory
   activation policy: the delegate reads it from disk at launch, before the model exists, so there
   is no Dock icon even on the first frame. Turning it on also inserts the menu bar icon, so there
   is always a way back into the window. `vidsink.general.launchAtLogin` now calls
   `SMAppService.mainApp.register()`; a refusal flips the switch back and says why, and the switch
   follows System Settings on every launch. Tested: register returns status 1, unregister 0.

34. **Windows and Linux are Electron apps with a plain web front end.** SwiftUI stays on the Mac.
   A second native code base would double the work for the same behaviour; Electron runs the same
   window on both systems and calls the same yt-dlp. The front end is HTML, CSS and ES modules: no
   framework, no bundler, no UI library. Electron and electron-builder are the only new
   dependencies, and only for the port.
35. **`windows/` is the source; `linux/` is a copy.** Both ports share every line, so one folder
   holds the code and `scripts/sync-port.sh` copies `src`, `test` and `scripts` into the other.
   Only `package.json`, `build.sh` and the README differ, for packaging. Two separate folders, as
   asked, without two behaviours.
36. **The port keeps its own data.** The Mac app writes
   `~/Library/Application Support/VidSink/store.json`. The port writes beside that folder: `VidSink` on
   Windows and Linux, `VidSink Port` when it runs on a Mac for development. Sharing another app's
   store file is how a library gets damaged.
37. **The interface loads through a private `vidsink://` scheme.** Chromium refuses ES modules over
   `file://`, so `protocol.handle` serves `src/` with a strict CSP header. The renderer has no Node
   access: it sends actions and draws a snapshot from the main process.
38. **Pause kills the engine and keeps its temp folder.** yt-dlp `--continue` resumes the same
   `.part` file, so resume is a restart of the same command; cancel removes the folder. Tested on
   the real network: a 2.8 MB file downloads, moves out of temp, lands in the library, and the app
   reports it completed at 100%.
39. **One size estimate for both ports.** `core/estimate.js` is the port of
   `PlaylistEstimate.swift`, with the same bitrate table per height cap; the picker and the tests
   use it. It is an "about" number, never exact.
40. **No "Menu bar only" switch on the port.** Windows and Linux have no Dock to hide from. The
   tray icon is always there, and "Keep running when closed" does the same job: the window hides,
   the queue keeps going. The switch stays in the Mac settings.
41. **A long queue is gentle on the site.** Four downloads at once, four parts each and no pause
   gave 16 connections to YouTube, and it slowed the streams until yt-dlp sat in silence. On the Mac
   app and both ports: one part at a time, a 3 second pause between downloads, and
   `--throttled-rate 100K` so a trickling stream is asked for again instead of waited out. The old
   saved values win over new defaults, so a one-time flag (`vidsink.queue.gentleDefaults`) lowers a
   stored "at once" to 2. Every value can be raised again in Advanced settings. The queue row says
   "Waiting for the site" when a download has no speed and no bytes left, because "100% · Zero KB"
   looked like a freeze. Both ports carry the same change.
42. **A playlist file starts with its place in the list.** `%(playlist_index)s` cannot do this for a
   playlist entry: VidSink downloads each entry alone (`--no-playlist`), so yt-dlp writes "NA". The
   number is therefore a literal prefix on the item's template (`07 - %(title)s.%(ext)s`), made from
   `playlistIndex`, which the playlist probe already stores. Width is two digits, and three or more
   when the list is longer, so a folder sorts in online order. A playlist downloaded in one run
   has no per-item index, so there the name uses yt-dlp's own `%(playlist_index)0Nd` token; both
   platforms use the same width rule. The number is not renumbered when files are missing: a gap
   is correct, because the number is the site's position.
43. **The number is a switch, on by default.** Some folders read better with plain titles, so
   Settings → Output → "Number playlist files" turns the prefix off (`vidsink.output.playlistNumber`
   on the Mac, `playlistNumber` in the ports). The switch is read when a download starts, so a
   change never rewrites a file that is already on disk. "Reset to defaults" turns it back on, to
   match the fresh install.
44. **The recorded audio track wins over the loudest one.** A video with several languages lists
   one audio track per language, and the site marks the recorded one `original (default)` in the
   format note. VidSink picked the highest bit rate, and a dub can be louder: on a nine-track video
   (aircAruvnKk) the Spanish track at 149 kbps beat the English original at 134 kbps. `pickAudioID`
   now keeps only tracks whose note says `original`, and falls back to the whole list when no track
   is marked. The Audio pill asks for `bestaudio[format_note*=original]/bestaudio/best` for the same
   reason. Three more signs keep a dub out: `language_preference` 10 (the track the video is
   about), the probe's own `language` when no track says "original", and a muxed video file is
   skipped when it carries a dub and the recorded track is on offer on its own. A track with
   `language_preference` -10 describes the picture for blind listeners and is never used. The ports
   use a format request (`bv*+ba/b`), not fixed format numbers, and yt-dlp sorts that request to
   the recorded track by the same fields, so they needed no change.
45. **One build script writes all three packages, on the Mac.** `scripts/build-releases.sh` writes
   `releases/VidSink-<version>-mac-<arch>.dmg`, `VidSink-<version>-win-x64.exe` and
   `VidSink-<version>-linux-x64.deb`. The Windows and Linux packages are cross-built here with
   electron-builder, so no Windows or Linux machine is needed. Its NSIS and fpm tools are Intel
   programs, so the Mac needs Rosetta 2. The ports now carry the app version (1.0.4), a `homepage`
   for the `.deb` control file, and a 512 px `installer/icon.png` from `make-icons.js`, which stops
   the default Electron icon from appearing. Nothing in `releases/` is signed, notarized or
   committed; `scripts/release.sh` stays the signed Mac path.
46. **Every package carries its own engine.** A package that needs yt-dlp and ffmpeg on the
   machine does not work on a fresh system, and the `.deb` only recommended them. Each package now
   holds yt-dlp, ffmpeg and ffprobe: `VidSink.app/Contents/Resources/bin` on the Mac (a folder
   reference in `project.yml`), `resources/bin` for the ports (`extraResources` in their
   `package.json`). `scripts/fetch-engine.sh` grabs static builds, because a Homebrew ffmpeg links
   against `/opt/homebrew` and would break on another Mac: yt-dlp's own release binaries, and
   Martin Riedl's static macOS and Linux builds (signed) and BtbN's Windows build. The Mac app signs
   the three files ad hoc. Bundled beats the PATH, and an explicit path in Settings beats both.
   The engine adds about 160 MB to each package; `releases/` and the three `resources/bin` folders
   stay out of git.
47. **One logo for three apps, and thumbnails that survive a missing certificate store.** The ports
   drew their own icon with `make-icons.js`; they now take the Mac drawing: `make-port-icons.sh`
   runs `make-icon.swift` and writes `icon.png`, `tray.png`, `tray@2x.png` and `installer/icon.png`
   for both ports, and `make-icons.js` only fills a file that is missing, so a Windows-only build
   still gets something. The `.deb` now depends on `ca-certificates`: Chromium loads an https
   thumbnail through the system store, while yt-dlp ships its own, so a Linux box without the store
   downloaded fine and showed no pictures. `thumb()` also walks down YouTube's sizes
   (`maxresdefault` to `default`) before it gives up, because the largest size can answer 404.

## 2026-12-11 — engine updates

48. **A newer yt-dlp is downloaded, not shipped.** YouTube breaks old extractors every few
    weeks, and three packages on three systems made every fix a reinstall. `EngineUpdater`
    downloads the release binary into `~/Library/Application Support/VidSink/engine/yt-dlp`; the
    ports write `<userData>/bin/yt-dlp`. `BinaryManager` then runs the later of that file and
    the one in the bundle (`preferredYtDlp`), so a later app version still wins and an app
    update cannot be undone by an old download. Nothing replaces the engine before the new
    file answers `--version`, because a proxy page also arrives with status 200; the previous
    file is kept as `yt-dlp.previous` and the row offers "Use bundled". A start first reads
    `tag_name` from the GitHub release API (about 50 KB) and downloads only when that tag is
    newer, because a 37 MB download on every launch is a waste on a metered connection. A
    failed or rate-limited API answer downloads nothing and the next start tries again; a
    missing engine skips the question and downloads. The check runs on every
    start, with no prompt: the download is safe at any time, and only the swap waits for the
    queue to be empty, so a download never changes engine under itself. A swap that cannot find
    a quiet moment in fifteen minutes is dropped and fetched again on the next start. ffmpeg is
    not updated this way: the bundled static build covers every codec the app asks for, and a
    swap mid-queue would break a running merge.

## 2026-12-12 — rename

49. **The app is VidSink, and the old data moves once.** The name was not unique, so the product,
    the bundle id (`dev.vidsink.app`), the link scheme (`vidsink://`), the Xcode project, the
    source folder and the data folder all changed together. A pure rename would have thrown away
    the queue, the library, the engine download and 52 settings for a person who uses the app
    every day, because the preferences domain is the bundle id and the store lives in the data
    folder. So the first launch of VidSink copies the settings it finds under the old bundle id
    (`dev.downy.app`) for each key that is still unset, and copies `store.json`, `engine/` and
    `cookies/` from `~/Library/Application Support/Downy` into `~/Library/Application Support/VidSink`
    when the new store is not there yet. A marker key makes the step run once; the old folder is
    left alone, so going back to the old build still works. The Windows and Linux apps do not
    carry anything over: they were never handed out, so their `userData` folder starts empty. The
    notarytool keychain profile default stays `downy-notary`, because that profile is a name the
    person created in their keychain, not a path in the project.

## 2026-12-12 — Windows downloads

50. **The port gives yt-dlp an absolute output path inside its temp folder.** A relative `-o`
    makes yt-dlp move the finished file into the process working folder, because `--paths temp:`
    names only the temp part and its `home` path defaults to the current folder. That folder
    depends on how the app was started: the installed shortcut sets the install folder, but the
    login entry starts in `C:\Windows\System32`, which a normal user cannot write. There the
    move fails after a complete download. The template now carries the temp folder, so a
    download never depends on the start folder, and the move keeps the playlist folder.
    A failed download also writes the engine path, the full command and the engine's own message
    to `vidsink.log` in the data folder, because a Windows-only failure cannot be reproduced on
    a Mac and the next report should carry the reason instead of a guess.

## 2026-12-12 — a larger icon

51. **The icon fills the tile.** The old drawing kept 8.5% of the canvas as a margin and 17% of
    the plate around the feather, so VidSink looked smaller than VLC and Brave in the Dock and the
    Start menu. The plate now keeps 5% and the feather 7.5%, and the body is wider (0.17–0.83
    instead of 0.20–0.80), so the dark shape is about half the tile wide instead of a third. The
    in-app mark uses the icon's padding too, so the sidebar and the Dock show one drawing. The
    ports get a drawing for every size from 16 to 1024 px, 24 and 48 included, packed into a
    Windows `.ico` and a Linux hicolor set, because one 1024 px image scaled down loses the
    feather's point. The shadow is left out below 128 px, where the canvas edge would cut it.
    `scripts/make-icon.swift` stays the only drawing, and `make-port-icons.sh` writes every port
    file from it.
