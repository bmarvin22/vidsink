# VidSink for Windows

VidSink for Windows: paste a link, pick a quality, done. It shares the logo, the engine and the
main screens with the Mac app, and it is a plain web front end inside Electron. No framework, no
build step for the interface.

## Run it

```powershell
cd windows
npm install
node node_modules\electron\install.js   # only if Electron's own download was skipped
node scripts\make-icons.js
npm start
```

The last line needs `yt-dlp` and `ffmpeg`. VidSink finds them on the PATH, in
`%LOCALAPPDATA%\VidSink\bin`, in the WinGet links folder or in a Scoop shims folder. You can also
set both paths in Settings › Engine.

```powershell
winget install yt-dlp.yt-dlp
winget install Gyan.FFmpeg
```

Other ways: `scoop install yt-dlp ffmpeg`.

## Engine updates

Sites change, and an old yt-dlp stops working on them. Settings › Engine → **Update engine**
downloads the latest yt-dlp into the app's own data folder and runs that copy in place of the one
inside the package. The package copy stays untouched, so **Use bundled** takes you back. VidSink
checks at every start, without a prompt, and swaps the file in as soon as no download is running.
It asks GitHub for the latest version first (about 50 KB) and downloads the build only when that
version is newer, so a start with nothing new costs one small request.
The switch there turns the check off. The downloaded copy is used only when it is newer than the
package copy, so a later VidSink install never goes backwards.

## Build the installer

```powershell
.\build.ps1
```

It installs the packages, draws the icons, runs the logic tests and writes an NSIS installer and a
portable `.exe` to `windows\dist`.

On a Mac, `scripts/build-releases.sh win` writes the same installer, and
`scripts/fetch-engine.sh` brings the engine: `yt-dlp.exe`, `ffmpeg.exe` and `ffprobe.exe` travel
inside the package at `resources\bin`, so an installed VidSink needs nothing else.


## What works

- Paste, drag or drop a link, or a `.txt` of links. A `.url` file works through the same drop.
- Probe with yt-dlp, thumbnails, a height choice and an audio-only choice with format and bitrate.
- Playlist picker: select all or a few, video or audio, a height cap and an estimated size.
- Queue with a limit of one to four at once, priority, pause, resume, cancel, retry and search.
  Pause stops the engine and keeps its temp folder, so resume continues the same file.
- Library grid with favorites, a history with CSV export, and delete to the Recycle Bin.
- Settings for the output folder, file name, container, codec, subtitles, metadata,
  SponsorBlock, network limits, cookies, proxy and the engine paths.
- Tray icon with a menu, a small always-on-top drop panel, open at login, and a choice to keep
  running when the window closes.

## Where it keeps things

| What | Where |
| --- | --- |
| Settings, library, history, queue | `%APPDATA%\VidSink\store.json` |
| Temp files during a download | `%TEMP%\vidsink\<id>` |
| Finished files | `Downloads\VidSink`, or the folder you choose |
| A failed download | `%APPDATA%\VidSink\vidsink.log` |

## Not done yet

- Code signing. An unsigned installer shows the SmartScreen warning.
- Auto-update.
- Windows-specific thumbnails in the taskbar jump list.
- A window snap layout check on Windows 11 with a frameless title bar.

## Notes

The interface loads through a private `vidsink://` scheme, so ES modules and the shared core in
`src/core` work in the renderer. The renderer has no Node access: it sends actions and draws a
snapshot from the main process.

Windows is the source of truth for both ports. After a change, run `scripts/sync-port.sh` from the
repository root to copy `src`, `test` and `scripts` into `linux/`.
