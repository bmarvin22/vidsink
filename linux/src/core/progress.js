// Turns yt-dlp output lines into events. Pure: no process, no state beyond the phase.

export function parseProgressJson(text) {
  let data
  try {
    data = JSON.parse(text)
  } catch {
    return null
  }
  const info = data.info_dict || {}
  const downloaded = number(data.downloaded_bytes)
  const total = number(data.total_bytes) ?? number(data.total_bytes_estimate)
  const speed = number(data.speed)
  if (downloaded === null && total === null && speed === null) return null
  return {
    bytesDownloaded: downloaded ?? 0,
    bytesTotal: total,
    speedBps: speed ?? 0,
    etaSeconds: number(data.eta),
    fragmentIndex: number(data.fragment_index),
    fragmentCount: number(data.fragment_count),
    playlistIndex: number(info.playlist_index),
    playlistCount: number(info.playlist_count),
    filename: typeof data.filename === 'string' ? data.filename : info._filename || null
  }
}

/** One line in. One event out, or null when the line says nothing useful. */
export function consumeLine(rawLine) {
  const line = String(rawLine || '').trim()
  if (!line) return null

  if (line.startsWith('PROG ')) {
    const progress = parseProgressJson(line.slice(5))
    return progress ? { kind: 'progress', progress } : null
  }

  if (line.startsWith('FILE ')) {
    const file = line.slice(5).trim()
    return file ? { kind: 'file', path: file } : null
  }

  const phase = phaseFor(line)
  if (phase) return { kind: 'phase', phase }
  return { kind: 'note', text: line }
}

export function phaseFor(line) {
  if (line.includes('[Merger]')) return 'merge'
  if (line.includes('[ExtractAudio]') || line.includes('[VideoConvertor]')
    || line.includes('[EmbedThumbnail]') || line.includes('[Metadata]')
    || line.startsWith('[ffmpeg]')) return 'postprocess'
  if (line.startsWith('[download]') || line.includes('[hlsnative]')) return 'download'
  return null
}

/** Lines that would only fill the log view. */
export function isNoise(line) {
  if (line.startsWith('[download]')) return true
  if (line.startsWith('[youtube]') && line.includes('Downloading')) return true
  return false
}

function number(value) {
  if (typeof value === 'number' && Number.isFinite(value)) return value
  if (typeof value === 'string') {
    const parsed = Number(value)
    return Number.isFinite(parsed) ? parsed : null
  }
  return null
}
