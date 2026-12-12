// Rough size for a playlist choice. Exact sizes need a probe of every entry, which is slow.

const BITS_PER_SECOND = {
  4320: 40000000,
  2160: 15000000,
  1440: 7000000,
  1080: 4500000,
  720: 2500000,
  480: 1100000,
  360: 800000,
  240: 500000
}

const FALLBACK_SECONDS = 300

export function bytesPerSecond({ audioOnly = false, height = 'best', audioBitrate = 192 } = {}) {
  if (audioOnly) return (Math.max(64, Math.min(320, Number(audioBitrate) || 192)) * 1000) / 8
  const cap = height === 'best' ? 1080 : Number(height) || 1080
  const known = BITS_PER_SECOND[cap]
  if (known) return known / 8
  const caps = Object.keys(BITS_PER_SECOND).map(Number).sort((a, b) => a - b)
  const next = caps.find((value) => value >= cap) ?? caps[caps.length - 1]
  return BITS_PER_SECOND[next] / 8
}

export function estimateBytes({ entries = [], audioOnly = false, height = 'best', audioBitrate = 192 }) {
  if (!entries.length) return 0
  const rate = bytesPerSecond({ audioOnly, height, audioBitrate })
  let seconds = 0
  for (const entry of entries) {
    const duration = Number(entry.duration)
    seconds += Number.isFinite(duration) && duration > 0 ? duration : FALLBACK_SECONDS
  }
  return Math.round(seconds * rate)
}

export function formatBytes(bytes) {
  if (!Number.isFinite(bytes) || bytes <= 0) return '0 MB'
  if (bytes >= 1e9) return `${(bytes / 1e9).toFixed(2)} GB`
  if (bytes >= 1e6) return `${(bytes / 1e6).toFixed(0)} MB`
  if (bytes >= 1e3) return `${(bytes / 1e3).toFixed(0)} KB`
  return `${Math.round(bytes)} B`
}

/** `16 videos · Best quality · about 3.51 GB` */
export function estimateText({ count, entries, audioOnly, height, audioBitrate }) {
  const noun = audioOnly ? (count === 1 ? 'track' : 'tracks') : count === 1 ? 'video' : 'videos'
  const quality = audioOnly
    ? `${String(audioBitrate || 192)} kbps`
    : height === 'best' ? 'Best quality' : `${height}p`
  const bytes = estimateBytes({ entries, audioOnly, height, audioBitrate })
  return `${count} ${noun} · ${quality} · about ${formatBytes(bytes)}`
}
