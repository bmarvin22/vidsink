// Builds yt-dlp argument lists. Every value stays one argv entry, so no shell quoting is needed.

import path from 'node:path'

export const PROGRESS_TEMPLATE = 'download:PROG %(progress)j'

/** Codec hint for the video stream. `any` adds nothing. */
function codecFilter(codec) {
  switch (codec) {
    case 'h264': return '[vcodec^=avc1]'
    case 'h265': return '[vcodec^=hev1]'
    case 'av1': return '[vcodec^=av01]'
    case 'vp9': return '[vcodec^=vp9]'
    default: return ''
  }
}

/** Format string for a height cap. `best` means no cap. */
export function videoSelection({ height = 'best', codec = 'any' } = {}) {
  const filter = codecFilter(codec)
  const cap = height && height !== 'best' && Number(height) > 0 ? `[height<=${Number(height)}]` : ''
  if (!filter && !cap) return 'bv*+ba/b'
  return `bv*${filter}${cap}+ba/b${filter}${cap}`
}

/** Format string for audio only. */
export function audioSelection({ audioFormat = 'mp3', audioBitrate = 192 } = {}) {
  return {
    format: 'bestaudio/best',
    args: ['-x', '--audio-format', audioFormat, '--audio-quality', `${clampBitrate(audioBitrate)}K`]
  }
}

export function clampBitrate(value) {
  const n = Number(value) || 192
  return Math.max(64, Math.min(320, Math.round(n)))
}

function baseArgs(binaries = {}) {
  const args = ['--ignore-config']
  if (binaries.ffmpeg) args.push('--ffmpeg-location', path.dirname(binaries.ffmpeg))
  return args
}

/** Cookies, proxy and extractor choices. Shared by probe and download. */
export function accessArgs(settings = {}) {
  const args = []
  const cookies = settings.cookies || {}
  if (cookies.source === 'file' && cookies.file) args.push('--cookies', cookies.file)
  else if (cookies.source && cookies.source !== 'off') args.push('--cookies-from-browser', cookies.source)
  if (settings.proxy) args.push('--proxy', settings.proxy)
  if (settings.extractorArgs) args.push('--extractor-args', settings.extractorArgs)
  return args
}

/** One cheap request. Flat keeps a large playlist to a single call. */
export function probeArgs({ url, settings = {}, binaries = {}, flat = true, playlist = true }) {
  const args = baseArgs(binaries)
  args.push('-J', '--no-warnings', '--no-colors', '--socket-timeout', '15', '--retries', '2')
  args.push(flat && playlist ? '--flat-playlist' : '--no-playlist')
  args.push(...accessArgs(settings))
  args.push(url)
  return args
}

/**
 * The plan is what the queue stores for a download: format, container and where the files go.
 */
export function buildPlan({
  settings = {},
  url,
  title = '',
  audioOnly = false,
  height = 'best',
  playlistItems = null
}) {
  const audio = audioSelection({ audioFormat: settings.audioFormat, audioBitrate: settings.audioBitrate })
  return {
    url,
    title,
    audioOnly,
    height,
    playlistItems,
    selection: audioOnly ? audio.format : videoSelection({ height, codec: settings.codec }),
    audioArgs: audioOnly ? audio.args : [],
    container: settings.container || 'mp4',
    label: audioOnly
      ? `${String(settings.audioFormat || 'mp3').toUpperCase()} ${clampBitrate(settings.audioBitrate)} kbps`
      : height === 'best' ? 'Best quality' : `${height}p`
  }
}

/** The largest number in a range such as "1-4,9-12". */
function largestNumber(text) {
  const numbers = String(text || '').match(/\d+/g) || []
  return numbers.reduce((max, n) => Math.max(max, Number(n)), 0)
}

/** "%(playlist_index)03d - " so a playlist folder sorts in online order. */
export function playlistNumberToken(range) {
  const width = Math.max(2, String(largestNumber(range)).length)
  return `%(playlist_index)0${width}d - `
}

/**
 * Name of the saved file. The temp folder is separate, so the file is moved only on success.
 * `tempDir` makes the path absolute. yt-dlp then keeps the file in the temp folder; a relative
 * path would make it move the finished file into the app's working folder, and that folder
 * depends on how the app was started (the login entry uses `C:\Windows\System32` on Windows).
 */
export function outputTemplate(plan, settings = {}, tempDir = '') {
  const template = settings.filenameTemplate || '%(title)s.%(ext)s'
  const folder = plan.playlistItems ? '%(playlist_title)s/' : ''
  const numbered = plan.playlistItems && settings.playlistNumber !== false
  const number = numbered ? playlistNumberToken(plan.playlistItems) : ''
  const name = `${folder}${number}${template}`
  return tempDir ? path.join(tempDir, name) : name
}

export function downloadArgs(plan, { settings = {}, binaries = {}, tempDir }) {
  const args = baseArgs(binaries)
  args.push('--newline', '--no-colors', '--no-warnings')
  args.push('--progress-template', PROGRESS_TEMPLATE)
  // --print turns off the normal output, so the PROG lines need --no-quiet.
  args.push('--no-simulate', '--print', 'after_move:FILE %(filepath)s', '--no-quiet')
  args.push('--socket-timeout', '15')
  args.push('--retries', String(Math.max(0, Number(settings.retries ?? 3))))
  args.push('--fragment-retries', String(Math.max(0, Number(settings.retries ?? 3))))
  args.push('--concurrent-fragments', String(Math.max(1, Number(settings.fragmentConcurrency ?? 1))))
  // A stream that trickles is throttled: ask for fresh links instead of waiting it out.
  args.push('--throttled-rate', '100K')
  args.push('--trim-filenames', '200')

  args.push('-f', plan.selection || 'bv*+ba/b')
  if (plan.audioOnly) args.push(...plan.audioArgs)
  else args.push('--merge-output-format', plan.container || 'mp4')

  const subs = settings.subtitles || {}
  if (subs.enabled && subs.langs) {
    args.push('--sub-langs', String(subs.langs))
    if (subs.mode === 'embed' && !plan.audioOnly) args.push('--embed-subs')
    else args.push('--write-subs', '--convert-subs', subs.format || 'srt')
    if (subs.auto) args.push('--write-auto-subs')
  }

  if (settings.embedThumbnail) {
    args.push('--write-thumbnail', '--convert-thumbnails', 'jpg')
    if (!plan.audioOnly) args.push('--embed-thumbnail')
  }
  if (settings.embedMetadata && !plan.audioOnly) args.push('--embed-metadata')
  if (settings.embedChapters && !plan.audioOnly) args.push('--embed-chapters')
  if (Array.isArray(settings.sponsorBlock) && settings.sponsorBlock.length) {
    args.push('--sponsorblock-remove', settings.sponsorBlock.join(','))
  }

  args.push('-o', outputTemplate(plan, settings, tempDir))
  args.push('--continue', '--no-mtime')

  if (plan.playlistItems) args.push('--playlist-items', plan.playlistItems)
  else args.push('--no-playlist')

  args.push(...accessArgs(settings))

  const rate = Number(settings.rateLimitKbps) || 0
  if (rate > 0) args.push('-r', `${Math.max(1, Math.round(rate))}K`)

  args.push(plan.url)
  return args
}

/** Readable command for the inspector. Display only. */
export function commandPreview(plan, { settings = {} } = {}) {
  const parts = ['yt-dlp', '-f', `"${plan.selection}"`]
  if (plan.audioOnly) parts.push('--extract-audio')
  else parts.push('--merge-output-format', plan.container)
  if (plan.playlistItems) parts.push('--playlist-items', plan.playlistItems)
  parts.push('-o', `"${outputTemplate(plan, settings)}"`)
  parts.push(`'${plan.url}'`)
  return parts.join(' ')
}
