# VidSink help

VidSink saves video and audio from web pages to a folder on your computer. It uses
`yt-dlp` and `ffmpeg`, so it works with about 1,800 sites and every format the site offers.

## Save a video

1. Copy a link, then switch to VidSink. The link field takes the link from the clipboard.
2. VidSink reads the page and shows the title, the thumbnail and the qualities the site offers.
3. Pick a quality, then press **Download**.

Several links at once: paste them on separate lines. Each link goes to the queue.

## Quality and formats

- **Best** takes the highest quality the site offers, up to your maximum height in Settings.
- **1080p**, **720p** and the other pills cap the height for that download.
- **Audio** saves only the sound, as MP3, M4A, FLAC or Opus. Set the format and bitrate in
  Settings ▸ Subtitles & Audio.

VidSink remuxes into MP4 when the codecs allow it. It converts only when the streams are not
MP4 compatible, because converting takes time and lowers quality.

## Where files go

Default folder: `~/Movies/VidSink`. Change it in Settings ▸ Output. The filename template uses
yt-dlp tokens such as `%(title)s`, `%(id)s` and `%(ext)s`. Playlists can get their own subfolder.

## Private and login-only videos

Some sites need a signed-in session. In Settings ▸ Cookies & Sites, pick the browser whose
cookies VidSink should reuse (Safari may ask for Full Disk Access), or open the built-in browser,
sign in once, and download from there.

## The extraction browser

Some pages hide the video behind a player. Open the extraction browser (Window ▸ Extraction
browser), load the page, and start playback. VidSink collects the media URLs it sees, then you
select the ones you want and add them to the queue.

## Playlists, subtitles, clips

- **Playlist**: enter a range such as `1-5,8` on the main screen before you download.
- **Subtitles**: choose languages; VidSink converts them to SRT and can embed them in the file.
- **Trim**: set a start and end time to save only that section.

## Automation

**URL scheme**

```
open "vidsink://add?url=https%3A%2F%2Fexample.com%2Fwatch%3Fv%3Dabc&quality=1080"
open "vidsink://pauseAll"
open "vidsink://resumeAll"
open "vidsink://open?section=queue"
```

`quality` accepts `best`, `2160`, `1080`, `720`, `480` or `audio`. `dest` takes an absolute folder
path. Other keys are ignored.

**Shortcuts**: the *Download with VidSink* action adds a link, with an optional quality and folder.

**AppleScript**:

```applescript
tell application "VidSink" to open location "vidsink://add?url=https%3A%2F%2Fexample.com%2Fvideo"
```

## Keyboard

| Keys | Action |
|---|---|
| ⌘N | Focus the link field |
| ⌘⇧V | Add a link from the clipboard |
| ⌘↩ | Start the download |
| ⌘1 … ⌘4 | Downloads, Queue, Library, Settings |
| ⌥⌘I | Show or hide the inspector |
| ⌘⇧P | Pause or resume all |
| Space | Quick Look in the library |
| ⌘⌫ | Remove the selected queue item |
| ⌘. | Cancel the selected download |

## Limits

VidSink does not and cannot download DRM-protected content, such as Netflix, Disney+, Spotify or
Audible. It stops with a clear message instead of retrying.

Download only what you have the right to keep. Respect each site's terms.

## The engine

`yt-dlp` is updated often because sites change. Settings ▸ Advanced shows the current version and
has **Check for updates**. If a site stops working, update the engine first, then send the log
with **Copy log** on the failed row. Logs live in `~/Library/Logs/VidSink`.
