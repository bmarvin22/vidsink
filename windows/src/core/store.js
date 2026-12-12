// JSON persistence. One file, written whole, atomic through a rename.

import fs from 'node:fs'
import path from 'node:path'

export const DEFAULT_SETTINGS = {
  outputFolder: '',
  filenameTemplate: '%(title)s.%(ext)s',
  playlistNumber: true,
  maxConcurrent: 2,
  postAction: 'off',
  container: 'mp4',
  codec: 'any',
  audioFormat: 'mp3',
  audioBitrate: 192,
  videoHeight: 'best',
  subtitles: { enabled: false, langs: 'en', mode: 'embed', format: 'srt', auto: false },
  embedThumbnail: true,
  embedMetadata: true,
  embedChapters: false,
  sponsorBlock: [],
  rateLimitKbps: 0,
  retries: 3,
  fragmentConcurrency: 1,
  delaySeconds: 3,
  gentleDefaults: false,
  cookies: { source: 'off', file: '' },
  proxy: '',
  extractorArgs: '',
  ytdlpPath: '',
  ffmpegPath: '',
  engineChannel: 'stable',
  autoUpdateEngine: true,
  lastEngineCheck: 0,
  appearance: 'system',
  menuBarOnly: false,
  launchAtLogin: false,
  dropPanel: true,
  closeToTray: true,
  notifyOnFinish: true,
  keepAudioInOriginalForm: false
}

export const EMPTY_STORE = { settings: DEFAULT_SETTINGS, library: [], history: [], items: [] }

function isPlainObject(value) {
  return value !== null && typeof value === 'object' && !Array.isArray(value)
}

export function mergeSettings(base = {}, patch = {}) {
  const out = { ...base }
  for (const [key, value] of Object.entries(patch || {})) {
    if (value === undefined) continue
    out[key] = isPlainObject(value) && isPlainObject(base?.[key]) ? mergeSettings(base[key], value) : value
  }
  return out
}

export function normalizeStore(raw) {
  const data = raw && typeof raw === 'object' ? raw : {}
  return {
    settings: mergeSettings(DEFAULT_SETTINGS, data.settings || {}),
    library: Array.isArray(data.library) ? data.library.filter(isPlainObject) : [],
    history: Array.isArray(data.history) ? data.history.filter(isPlainObject) : [],
    items: Array.isArray(data.items) ? data.items.filter(isPlainObject) : []
  }
}

export function loadStore(file) {
  try {
    return normalizeStore(JSON.parse(fs.readFileSync(file, 'utf8')))
  } catch {
    return normalizeStore({})
  }
}

export function saveStore(file, data) {
  const dir = path.dirname(file)
  fs.mkdirSync(dir, { recursive: true })
  const temp = `${file}.tmp`
  fs.writeFileSync(temp, JSON.stringify(normalizeStore(data), null, 2))
  fs.renameSync(temp, file)
}

/** Keep the history short. Newest first. */
export function pushHistory(history, entry, limit = 500) {
  return [entry, ...history].slice(0, limit)
}

export function pushLibrary(library, entry) {
  return [entry, ...library.filter((item) => item.filePath !== entry.filePath)]
}

export function removeLibraryEntry(library, id) {
  return library.filter((item) => item.id !== id)
}

export function toggleFavorite(library, id) {
  return library.map((item) => (item.id === id ? { ...item, favorite: !item.favorite } : item))
}

export function historyToCSV(history) {
  const header = 'title,url,domain,status,size_bytes,finished_at,path'
  const escape = (value) => `"${String(value ?? '').replace(/"/g, '""')}"`
  const rows = history.map((entry) => [
    entry.title, entry.url, entry.domain, entry.status,
    entry.sizeBytes ?? '', entry.finishedAt ?? '', entry.filePath ?? ''
  ].map(escape).join(','))
  return [header, ...rows].join('\n')
}
