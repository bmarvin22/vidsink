# Changelog

## 1.3.0 — 2026-12-12 · The app is now VidSink

A name of its own. The code, the menu bar, the packages and the data folder all say VidSink now,
and nothing in your queue is lost.

- The app is called **VidSink** in every place you see it: window, menu bar, About, help, the
  Windows and Linux apps, and the package names.
- The bundle id is `dev.vidsink.app` and the link scheme is `vidsink://`. The Xcode project is
  `VidSink.xcodeproj`, the scheme `VidSink`, the source folder `VidSink/`.
- The data folder is `~/Library/Application Support/VidSink`. On the first launch, the app
  carries over the old settings and the old queue from the previous name once, then leaves the
  old folder alone.
- New packages: `VidSink-1.3.0-mac-arm64.dmg`, `VidSink-1.3.0-win-x64.exe` and
  `VidSink-1.3.0-linux-x64.deb`. The Linux package name is `vidsink`.
- The Windows and Linux apps start with an empty data folder. Nobody has used them yet, so
  there is nothing to carry over.
- A download in the Windows and Linux apps no longer depends on the folder the app was started
  from: the engine keeps the file in the app's temp folder, and the app moves it to your folder,
  playlist folder included. A failed download writes its command and the engine's message to
  `vidsink.log` in the app's data folder.
- The app icon is larger. The plate keeps a thin margin and the feather fills it, so VidSink
  reads as big as VLC or Brave in the Dock, the Start menu and the app grid. Windows and Linux
  get one drawing for each size from 16 to 1024 px, and their sidebar shows the same mark.
- The description no longer says the app is for the Mac only. The README, the help, the Windows
  installer and the Linux package now call VidSink a video and audio downloader for macOS,
  Windows and Linux.


## 1.2.0 — 2026-12-11 · A newer engine without a new app

A site changes, yt-dlp gets a fix, and the app you already installed kept the old engine. The
only way out was a new package on every machine.

- Settings › Advanced › Engine › **Update engine** downloads the latest yt-dlp from GitHub and
  keeps it in the app's own data folder. The installed app uses it from the next download on.
- Nothing is replaced before the new file answers `--version`. A page, a proxy error or a half
  download leaves the old engine in place. The previous file stays as `yt-dlp.previous`.
- The later of two builds runs: a downloaded engine never hides a newer engine inside a newer
  app version. **Use bundled** drops the download again.
- Every start asks GitHub for the version only (about 50 KB) and downloads the build only when
  that version is newer. A launch with nothing new costs almost no data.
- The install happens in the background with no question to answer. If the queue is busy, the
  checked file waits and is swapped in at the first quiet moment, so an engine never changes under
  a running download.
- The same row is in the Windows and Linux apps, with the same stable and nightly channels.


## 1.1.1 — 2026-12-11 · One logo, and thumbnails that load

The ports drew their own icon, an arrow, so Downy looked like two different apps. On Linux the
video thumbnails also stayed empty.

- `scripts/make-port-icons.sh` draws the Windows and Linux icons with `scripts/make-icon.swift`, the
  same feather on the same paper plate as the Mac app. `make-icons.js` now only fills a missing
  file, so the fallback never replaces the logo.
- The `.deb` now depends on `ca-certificates`. The web view needs a certificate store to load an
  https thumbnail, and yt-dlp carries its own, which is why downloads worked while images did not.
- A thumbnail that 404s steps down to the next smaller YouTube size, then to the play mark, instead
  of leaving an empty box.


## 1.1.0 — 2026-12-11 · The engine travels with the app

The packages needed yt-dlp and ffmpeg on the machine. A fresh Mac, Windows PC or Linux desktop had
nothing to download with.

- Each package carries yt-dlp, ffmpeg and ffprobe: `Contents/Resources/bin` on the Mac,
  `resources/bin` for the two ports. The Mac app signs the three files at build time.
- `scripts/fetch-engine.sh` downloads the three sets. They are static builds, so no Homebrew, no
  system ffmpeg and no extra library is needed at run time.
- The ports look in the bundled folder before the PATH. A path set in Settings still wins.
- The `.deb` no longer recommends yt-dlp and ffmpeg, because it brings its own.


## 1.0.4 — 2026-12-11 · The spoken language, not the loudest track

Some videos carry several audio tracks, one per language. Downy took the track with the highest
bit rate, and a dub can be louder than the language the video was recorded in. A nine-track video
came down in Spanish.

- Downy takes the track the site marks `original`, whatever its bit rate.
- Three more signs keep a dub out: the site's own language for the video, a video file that
  brings a dub with it is skipped, and a description track for blind listeners is never taken.
- The Audio pill asks for the recorded track first, then for the video's language, then for plain
  best audio.
- The ports needed no change: yt-dlp already prefers the recorded track when the format is a
  request such as `bv*+ba/b`, and the ports use requests, not fixed format numbers.


## 1.0.3 — 2026-12-10 · A switch for the playlist number

Not every folder wants a number in front of the name. The new row in Settings → Output turns it
on and off. It is on by default.

- Settings → Output → "Number playlist files". Off gives plain `Title.mp4` names.
- The choice is kept, and "Reset to defaults" turns it back on.
- The Windows and Linux ports get the same row.


## 1.0.2 — 2026-12-10 · Playlist files in online order

A playlist folder sorted by title, because the file name had no number in it. The number of a
video in the playlist is now the start of its file name.

- `01 - Title.mp4`, `02 - Title.mp4`. The width grows for a long list: `001 - Title.mp4`.
- The number is the site's own playlist position, so a skipped video leaves a gap, never a wrong
  number.
- A playlist downloaded in one run (`--playlist-items`) gets the same number from yt-dlp's
  `%(playlist_index)0Nd` token.
- The Windows and Linux ports get the same change.


## 1.0.1 — 2026-12-10 · Long queues no longer stop

A playlist of 40 videos stopped for minutes after the first files. The cause was the number of
connections to YouTube at once, and yt-dlp waiting on a slowed stream without printing anything.

- One part at a time (`--concurrent-fragments 1`), and a 3 second pause between downloads.
- `--throttled-rate 100K`: a stream below that rate is asked for again instead of waited out.
- A one-time change to saved settings: 2 downloads at once, 1 part, 3 second pause. Each value can
  be raised again in Advanced settings.
- The queue row says "Waiting for the site" when a download has no speed and nothing left, instead
  of "100% · Zero KB".
- The Windows and Linux ports get the same change, plus a "Pause between downloads" row.


## 0.1.0 — 2026-12-10 · Windows and Linux

First build of the two ports. Same features and the same interface as the Mac app.

- `windows/` — Electron app with a plain HTML, CSS and ES module front end; NSIS installer and
  portable exe through `build.ps1` and electron-builder.
- `linux/` — the same code, packaged as an AppImage and a deb through `build.sh`;
  `scripts/sync-port.sh` keeps it equal to the Windows copy.
- Ported engine: yt-dlp argv builder, probe document model, progress parser, format selection,
  playlist estimate, JSON store, scheduler with a concurrency limit and priority.
- Interface: paste bar, preview with quality and audio choices, playlist picker with a size
  estimate, queue with pause/resume/cancel/retry, library with favorites, history with CSV export,
  settings, tray icon, drop panel, open at login and close to tray.
- 14 logic tests over the ported core, run with `node --test`.
- Verified on a Mac as the development host: an in-app download of a 2.8 MB file reached the
  library at 100%, the temp folder was cleaned, and screenshots of every screen were taken.
  The Windows and Linux packages were not built or run on their systems.

## 1.0.0 — 2026-12-10

First working build.

- SwiftUI app with a graphite desktop shell, one blue accent, real thumbnails and a
  byte-ruler progress meter (unslop pass).
- yt-dlp probe with 10-minute cache, format ranking that prefers codecs macOS can play.
- Download queue with concurrency 1–6, pause/resume (SIGSTOP/SIGCONT), cancel with temp cleanup,
  retry, priority, live speed/ETA/size, and resume after relaunch.
- ffmpeg postprocessing: remux, convert, audio extraction, unique destination names, atomic moves.
- Subtitles, trim, SponsorBlock, chapters, playlist ranges, live recording.
- Library, history, Quick Look, CSV export, duplicates policy.
- Six settings tabs, engine discovery, `downy://` scheme, App Intents, Services, menu bar extra.
- Extraction browser with a media sniffer.
- 12 logic tests covering selection, parsing, templates, URLs and error mapping.
