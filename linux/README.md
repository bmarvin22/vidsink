# VidSink for Linux

VidSink for Linux: paste a link, pick a quality, done. It shares the logo, the engine and the
main screens with the Mac app, and it is a plain web front end inside Electron.

## Run it

```bash
cd linux
npm install
node node_modules/electron/install.js   # only if Electron's own download was skipped
node scripts/make-icons.js
npm start
```

The last line needs `yt-dlp` and `ffmpeg`:

```bash
# Debian, Ubuntu
sudo apt install yt-dlp ffmpeg

# Fedora
sudo dnf install yt-dlp ffmpeg

# Arch
sudo pacman -S yt-dlp ffmpeg
```

VidSink finds both on the PATH, in `~/.local/bin`, in `/usr/local/bin`, `/usr/bin` and `/snap/bin`,
or in the paths you set in Settings › Engine.

## Engine updates

Sites change, and an old yt-dlp stops working on them. Settings › Engine → **Update engine**
downloads the latest yt-dlp into the app's own data folder and runs that copy in place of the one
inside the package. The package copy stays untouched, so **Use bundled** takes you back. VidSink
checks at every start, without a prompt, and swaps the file in as soon as no download is running.
It asks GitHub for the latest version first (about 50 KB) and downloads the build only when that
version is newer, so a start with nothing new costs one small request.
The switch there turns the check off. The downloaded copy is used only when it is newer than the
package copy, so a later VidSink install never goes backwards.

On a minimal install, Electron needs a few system libraries. For Debian and Ubuntu:

```bash
sudo apt install libgtk-3-0 libnotify4 libnss3 libxss1 libxtst6 xdg-utils libatspi2.0-0 libsecret-1-0
```

## Build the packages

```bash
./build.sh
```

It installs the packages, draws the icons, runs the logic tests and writes an AppImage and a
`.deb` to `linux/dist`.

On a Mac, `scripts/build-releases.sh linux` writes the same `.deb`, and `scripts/fetch-engine.sh`
brings the engine: `yt-dlp`, `ffmpeg` and `ffprobe` travel inside the package at
`/opt/VidSink/resources/bin`, so an installed VidSink needs nothing else.

## What works

- Paste, drag or drop a link, or a `.txt` of links.
- Probe with yt-dlp, thumbnails, a height choice and an audio-only choice with format and bitrate.
- Playlist picker: select all or a few, video or audio, a height cap and an estimated size.
- Queue with a limit of one to four at once, priority, pause, resume, cancel, retry and search.
- Library grid with favorites, a history with CSV export, and delete to the trash.
- Settings for the output folder, file name, container, codec, subtitles, metadata,
  SponsorBlock, network limits, cookies, proxy and the engine paths.
- Tray icon where the desktop shows one, a small always-on-top drop panel, and open at login
  through `~/.config/autostart/vidsink.desktop`.
- Close to tray, so the queue keeps running when the window closes.

## Where it keeps things

| What | Where |
| --- | --- |
| Settings, library, history, queue | `~/.config/VidSink/store.json` |
| Temp files during a download | `/tmp/vidsink/<id>` |
| Finished files | `~/Downloads/VidSink`, or the folder you choose |
| A failed download | `~/.config/VidSink/vidsink.log` |

## Not done yet

- Wayland: the drop panel stays on top through the compositor, which some desktops ignore.
- A Flatpak or Snap package. The AppImage is the simple path.
- Code signing. The AppImage runs unsigned.

## Notes

The interface loads through a private `vidsink://` scheme, so ES modules and the shared core in
`src/core` work in the renderer. The renderer has no Node access: it sends actions and draws a
snapshot from the main process.

This folder is a copy of `windows/`. Change the code in `windows/`, then run
`scripts/sync-port.sh` from the repository root. Only `package.json`, `build.sh` and this file
differ on purpose.
