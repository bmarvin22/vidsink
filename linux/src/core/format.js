// Turns the yt-dlp -J document into the small model the interface uses.

export function domainOf(url) {
  try {
    return new URL(url).hostname.replace(/^www\./, '')
  } catch {
    return ''
  }
}

export function parseProbe(raw, fallbackURL = '') {
  if (!raw || typeof raw !== 'object') throw new Error('The engine returned no data')
  const isPlaylist = raw._type === 'playlist' || Array.isArray(raw.entries)
  const url = raw.webpage_url || raw.original_url || fallbackURL
  const entries = Array.isArray(raw.entries) ? raw.entries.filter(Boolean) : []

  const probe = {
    url,
    domain: domainOf(url),
    title: raw.title || 'Untitled',
    uploader: raw.uploader || raw.channel || raw.playlist_uploader || '',
    duration: numberOrNull(raw.duration),
    thumbnail: thumbnailOf(raw),
    isPlaylist,
    entryCount: entries.length,
    entries: entries.slice(0, 500).map((entry, index) => ({
      id: entry.id || String(index),
      index: index + 1,
      title: entry.title || `Item ${index + 1}`,
      url: entry.url && entry.url.startsWith('http') ? entry.url : (entry.webpage_url || ''),
      duration: numberOrNull(entry.duration),
      thumbnail: thumbnailOf(entry),
      uploader: entry.uploader || ''
    })),
    heights: [],
    audioBitrates: [],
    subtitles: Object.keys(raw.subtitles || {}).slice(0, 40),
    formats: []
  }

  probe.heights = heightsOf(raw)
  probe.audioBitrates = audioBitratesOf(raw)
  probe.formats = (raw.formats || []).map((format) => ({
    id: String(format.format_id || ''),
    height: numberOrNull(format.height),
    ext: format.ext || '',
    vcodec: format.vcodec || 'none',
    acodec: format.acodec || 'none',
    filesize: numberOrNull(format.filesize) ?? numberOrNull(format.filesize_approx),
    note: format.format_note || ''
  }))
  return probe
}

/** Heights on offer, largest first. A flat playlist has none. */
export function heightsOf(raw) {
  const caps = [4320, 2160, 1440, 1080, 720, 480, 360, 240]
  const present = new Set()
  for (const format of raw.formats || []) {
    const height = numberOrNull(format.height)
    if (!height) continue
    // The smallest cap that still fits this stream, so 1080 does not also claim 1440.
    const fits = caps.filter((cap) => cap >= height)
    const cap = fits.length ? Math.min(...fits) : caps[caps.length - 1]
    present.add(cap)
  }
  return caps.filter((cap) => present.has(cap))
}

export function audioBitratesOf(raw) {
  const seen = new Set()
  for (const format of raw.formats || []) {
    const bitrate = numberOrNull(format.abr)
    if (bitrate) seen.add(Math.round(bitrate))
  }
  return [...seen].sort((a, b) => b - a).slice(0, 6)
}

export function thumbnailOf(raw) {
  if (typeof raw.thumbnail === 'string') return raw.thumbnail
  const thumbs = Array.isArray(raw.thumbnails) ? raw.thumbnails.filter((t) => t && t.url) : []
  if (!thumbs.length) return null
  const best = thumbs.reduce((a, b) => ((b.width || 0) > (a.width || 0) ? b : a), thumbs[0])
  return best.url
}

/** Sentence-case quality pills for the picker. */
export function qualityChoices(probe) {
  const choices = [{ value: 'best', label: 'Best' }]
  for (const height of probe.heights) {
    if (height >= 2160) choices.push({ value: height, label: '2160p' })
    else choices.push({ value: height, label: `${height}p` })
  }
  if (probe.heights.length === 0) {
    for (const height of [2160, 1440, 1080, 720, 480]) {
      choices.push({ value: height, label: `${height}p` })
    }
  }
  return choices
}

function numberOrNull(value) {
  const parsed = typeof value === 'number' ? value : Number(value)
  return Number.isFinite(parsed) ? parsed : null
}
