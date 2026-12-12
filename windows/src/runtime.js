// Runtime: the queue, the store and the state every window draws.

import { app, Notification, net } from 'electron'
import path from 'node:path'
import fs from 'node:fs'
import { execFileSync } from 'node:child_process'
import { randomUUID } from 'node:crypto'

import { findBinaries, isExecutable, which } from './core/which.js'
import { engineFileName, installDecision, normalisedVersion, preferredEngine, shouldCheckOnStart } from './core/update.js'
import { holdUntilQuiet, planEngineUpdate } from './engine-update.js'
import { loadStore, saveStore, pushHistory, pushLibrary } from './core/store.js'
import { Runner } from './runner.js'
import { Scheduler } from './core/scheduler.js'

export const state = {
  items: [],
  library: [],
  history: [],
  settings: null,
  probe: null,
  binaries: {},
  toast: null,
  // The engine update the interface shows: idle, updating, or failed with a short reason.
  engineUpdate: { state: 'idle', error: null }
}

let saveTimer = null
let broadcastTimer = null
export let runner = null
export let scheduler = null

export const dataFile = () => path.join(app.getPath('userData'), 'store.json')
export const defaultFolder = () => path.join(app.getPath('downloads'), 'VidSink')

export function load() {
  const saved = loadStore(dataFile())
  state.settings = saved.settings
  state.library = saved.library
  state.history = saved.history
  if (!state.settings.outputFolder) state.settings.outputFolder = defaultFolder()
  // One time: a store that already remembers "4 at once, 4 parts" becomes gentle.
  if (!state.settings.gentleDefaults) {
    state.settings.maxConcurrent = Math.min(2, Math.max(1, Number(state.settings.maxConcurrent) || 2))
    state.settings.fragmentConcurrency = 1
    state.settings.delaySeconds = Math.max(3, Number(state.settings.delaySeconds) || 0)
    state.settings.gentleDefaults = true
  }
  state.items = saved.items.map((item) => ({
    ...item,
    // An interrupted download waits for the user, with its temp folder intact.
    state: ['downloading', 'preparing', 'postprocessing', 'moving', 'queued'].includes(item.state) ? 'paused' : item.state,
    speedBps: 0
  }))
  refreshBinaries()
}

/// The engine travels inside the package, at resources/bin. It wins over anything on the PATH.
export const bundledBinDir = () => path.join(process.resourcesPath || '', 'bin')
/// A downloaded engine lives outside the package, so it stays through an update of the app.
export const userBinDir = () => path.join(app.getPath('userData'), 'bin')
export const userEngineFile = (platform = process.platform) => path.join(userBinDir(), engineFileName(platform))

const versionCache = new Map()

/** What a yt-dlp file reports, or null. A broken build must not hold the app, so it has a timeout. */
export function engineVersion(file) {
  if (!file) return null
  try {
    const stat = fs.statSync(file)
    const key = `${file}:${stat.size}:${stat.mtimeMs}`
    if (versionCache.has(key)) return versionCache.get(key)
    const output = execFileSync(file, ['--version'], { timeout: 20000, encoding: 'utf8', windowsHide: true })
    const version = normalisedVersion(output)
    versionCache.set(key, version)
    return version
  } catch {
    return null
  }
}

function engineIn(dir, platform) {
  const file = path.join(dir, engineFileName(platform))
  return isExecutable(file, platform) ? file : null
}

export function refreshBinaries() {
  const platform = process.platform
  const bundled = engineIn(bundledBinDir(), platform)
  const downloaded = engineIn(userBinDir(), platform)
  const chosen = preferredEngine({ bundled, downloaded, versionOf: engineVersion })
  // A path typed in Settings wins over both copies.
  const fromSettings = state.settings.ytdlpPath ? which(state.settings.ytdlpPath, { platform }) : null
  const ytdlp = fromSettings || chosen || which('yt-dlp', { platform })
  const source = fromSettings ? 'settings'
    : !ytdlp ? 'missing'
      : chosen === downloaded ? 'downloaded'
        : chosen ? 'bundled' : 'path'
  state.binaries = {
    ytdlp,
    ffmpeg: findBinaries(state.settings, { platform, dirs: [bundledBinDir()] }).ffmpeg,
    source,
    // Kept apart from `source`, so the interface can offer a rollback even when the copy is old.
    downloaded: Boolean(downloaded),
    version: engineVersion(ytdlp),
    bundledVersion: engineVersion(bundled)
  }
}

/** True while the queue holds work that an engine swap would break. */
function queueBusy() {
  return state.items.some((item) => ['queued', 'preparing', 'downloading', 'postprocessing', 'moving'].includes(item.state))
}

function installEngine(staged) {
  const target = userEngineFile()
  fs.mkdirSync(userBinDir(), { recursive: true })
  // Copy beside the target, then rename: the file is never half written.
  const incoming = `${target}.new`
  fs.copyFileSync(staged, incoming)
  if (process.platform !== 'win32') fs.chmodSync(incoming, 0o755)
  if (fs.existsSync(target)) fs.copyFileSync(target, `${target}.previous`)
  fs.renameSync(incoming, target)
}

// A start check may find a download running. The verified file waits in the temp folder, and
// the swapper installs it at the first quiet moment, so no running download loses its engine.
let stopEngineWait = null

function finishUpdate(version) {
  refreshBinaries()
  state.engineUpdate = { state: 'idle', error: null }
  state.settings.lastEngineCheck = Date.now()
  persist()
  broadcast()
  toast(`Engine updated to ${version}`)
}

/**
 * Fetches the latest yt-dlp and keeps it only when it runs and is newer. The copy inside the app
 * stays untouched, so a failed update is never a broken install. A quiet check waits for the
 * queue instead of refusing.
 */
export async function updateEngine({ channel = state.settings.engineChannel || 'stable', quiet = false } = {}) {
  if (!quiet && queueBusy()) {
    const error = 'Downloads are still running. Try again when the queue is empty.'
    state.engineUpdate = { state: 'failed', error }
    broadcast()
    return { ok: false, error }
  }
  state.engineUpdate = { state: 'updating', error: null }
  broadcast()
  try {
    stopEngineWait?.()
    const current = state.binaries.version
    const plan = await planEngineUpdate({
      channel,
      current,
      quiet,
      fetchJSON: net.fetch,
      fetchBinary: net.fetch,
      versionOf: engineVersion,
      tempDir: app.getPath('temp')
    })
    if (plan.status === 'current') {
      state.engineUpdate = { state: 'idle', error: null }
      state.settings.lastEngineCheck = Date.now()
      persist()
      broadcast()
      if (!quiet) toast('The engine is already up to date')
      return { ok: true, version: current, updated: false, latest: plan.latest }
    }
    // No answer from GitHub on an automatic start is normal on a laptop. The next start asks again.
    if (plan.status === 'quiet') {
      state.engineUpdate = { state: 'idle', error: null }
      broadcast()
      return { ok: true, version: current, updated: false, checked: false }
    }
    const { staged, version } = plan
    if (installDecision({ current, version, busy: queueBusy() }) === 'skip') {
      fs.rmSync(staged, { force: true })
      state.engineUpdate = { state: 'idle', error: null }
      state.settings.lastEngineCheck = Date.now()
      persist()
      broadcast()
      if (!quiet) toast('The engine is already up to date')
      return { ok: true, version: current, updated: false }
    }
    if (queueBusy()) {
      stopEngineWait = holdUntilQuiet({
        staged,
        busy: queueBusy,
        install: (file) => {
          installEngine(file)
          finishUpdate(version)
        },
        onWaiting: () => {
          state.engineUpdate = { state: 'waiting', error: null }
          broadcast()
        },
        onGiveUp: () => {
          state.engineUpdate = { state: 'idle', error: null }
          broadcast()
        },
        onFail: (error) => {
          state.engineUpdate = { state: 'failed', error: error?.message || 'The engine could not be updated.' }
          broadcast()
        }
      })
      return { ok: true, version, updated: false, waiting: true }
    }
    installEngine(staged)
    fs.rmSync(staged, { force: true })
    finishUpdate(version)
    return { ok: true, version, updated: true }
  } catch (error) {
    const message = error?.message || 'The engine could not be updated.'
    state.engineUpdate = quiet ? { state: 'idle', error: null } : { state: 'failed', error: message }
    broadcast()
    return { ok: false, error: message }
  }
}

/** Throws the downloaded engine away, so the copy inside the app runs again. */
export function useBundledEngine() {
  stopEngineWait?.()
  stopEngineWait = null
  const target = userEngineFile()
  for (const file of [target, `${target}.previous`, `${target}.new`]) fs.rmSync(file, { force: true })
  refreshBinaries()
  state.engineUpdate = { state: 'idle', error: null }
  persist()
  broadcast()
  toast('Using the engine inside the app')
  return { ok: true, version: state.binaries.version }
}

/** Every start, without a prompt. The swap waits for a quiet queue. */
export function autoUpdateEngine() {
  if (!shouldCheckOnStart(state.settings)) return
  updateEngine({ quiet: true })
}

export function persist() {
  clearTimeout(saveTimer)
  saveTimer = setTimeout(() => {
    try {
      saveStore(dataFile(), {
        settings: state.settings,
        library: state.library,
        history: state.history,
        items: state.items
      })
    } catch (error) {
      console.error('Could not save the store', error)
    }
  }, 300)
}

export function snapshot() {
  return {
    items: state.items,
    library: state.library,
    history: state.history,
    settings: state.settings,
    probe: state.probe,
    binaries: state.binaries,
    toast: state.toast,
    engineUpdate: state.engineUpdate,
    platform: process.platform,
    version: app.getVersion()
  }
}

export function broadcast() {
  if (broadcastTimer) return
  broadcastTimer = setTimeout(() => {
    broadcastTimer = null
    const data = snapshot()
    for (const win of windows()) {
      if (!win.isDestroyed()) win.webContents.send('vidsink:state', data)
    }
  }, 90)
}

// Windows are passed in at start, so this module needs nothing from the window code.
let windowSource = () => []
export function setWindowSource(source) {
  windowSource = source
}
const windows = () => windowSource()

export function itemById(id) {
  return state.items.find((item) => item.id === id)
}

export function patch(id, changes) {
  const item = itemById(id)
  if (!item) return
  Object.assign(item, changes)
  broadcast()
}

export function toast(text) {
  state.toast = { text, at: Date.now() }
  broadcast()
  setTimeout(() => {
    if (state.toast?.text === text) {
      state.toast = null
      broadcast()
    }
  }, 3200)
}

/** Turn picked item numbers into a yt-dlp range: [1, 2, 3, 5] becomes "1-3,5". */
export function rangeString(indices) {
  const sorted = [...new Set(indices)].map(Number).filter((n) => n > 0).sort((a, b) => a - b)
  const parts = []
  let start = null
  let previous = null
  for (const value of sorted) {
    if (start === null) { start = value; previous = value; continue }
    if (value === previous + 1) { previous = value; continue }
    parts.push(start === previous ? String(start) : `${start}-${previous}`)
    start = value
    previous = value
  }
  if (start !== null) parts.push(start === previous ? String(start) : `${start}-${previous}`)
  return parts.join(',')
}

export function initQueue() {
  runner = new Runner({
    getSettings: () => state.settings,
    getBinaries: () => state.binaries,
    tempRoot: () => path.join(app.getPath('temp'), 'vidsink'),
    onProgress: (id, changes) => patch(id, changes),
    // A failed download writes its command and the engine's message here, ready to send.
    logFile: () => path.join(app.getPath('userData'), 'vidsink.log')
  })
  scheduler = new Scheduler({
    limit: state.settings.maxConcurrent,
    delaySeconds: state.settings.delaySeconds,
    execute: (task) => {
      const item = itemById(task.id)
      if (!item) return Promise.resolve()
      return runItem(item)
    }
  })
  scheduler.onDone = () => broadcast()
}

export function startDownload({ probe, height = 'best', audioOnly = false, playlistItems = null, title = '' }) {
  const selection = Array.isArray(playlistItems) && playlistItems.length ? rangeString(playlistItems) : null
  const item = {
    id: randomUUID(),
    url: probe.url,
    title: title || probe.title,
    thumbnail: probe.thumbnail || null,
    duration: probe.duration || null,
    domain: probe.domain || '',
    audioOnly: Boolean(audioOnly),
    height: audioOnly ? 'best' : height,
    playlistItems: selection,
    entryCount: Array.isArray(playlistItems) && playlistItems.length ? playlistItems.length : 1,
    state: 'queued',
    progress: 0,
    bytesDownloaded: 0,
    bytesTotal: null,
    speedBps: 0,
    etaSeconds: null,
    destination: state.settings.outputFolder,
    addedAt: Date.now(),
    priority: 0,
    retryCount: 0,
    error: null,
    filePath: null,
    fileCount: 0
  }
  state.items.unshift(item)
  state.probe = null
  persist()
  broadcast()
  scheduler.enqueue({ id: item.id, priority: 0, addedAt: item.addedAt })
  return item
}

async function runItem(item) {
  patch(item.id, { state: 'preparing', progress: 0, bytesDownloaded: 0, error: null })
  try {
    const result = await runner.execute(item)
    const current = itemById(item.id)
    if (!current || current.state === 'canceled') return
    finishItem(current, result)
  } catch (error) {
    const current = itemById(item.id)
    if (!current) return
    if (error.stopped) {
      if (current.state === 'canceled') recordHistory(current, 'canceled')
      broadcast()
      return
    }
    failItem(current, error.message || 'The download failed')
  }
}

function finishItem(item, result) {
  const files = result.files
  const size = files.reduce((sum, file) => sum + (fs.existsSync(file) ? fs.statSync(file).size : 0), 0)
  for (const file of files) {
    state.library = pushLibrary(state.library, {
      id: randomUUID(),
      title: path.basename(file, path.extname(file)),
      filePath: file,
      sizeBytes: fs.existsSync(file) ? fs.statSync(file).size : 0,
      duration: files.length === 1 ? item.duration : null,
      thumbnail: item.thumbnail,
      audioOnly: item.audioOnly,
      favorite: false,
      addedAt: Date.now(),
      sourceUrl: item.url
    })
  }
  item.state = 'completed'
  item.progress = 100
  item.speedBps = 0
  item.etaSeconds = 0
  item.filePath = files[0]
  item.fileCount = files.length
  item.bytesTotal = size || item.bytesTotal
  item.bytesDownloaded = size || item.bytesDownloaded
  recordHistory(item, 'completed', size)
  runner.removeTemp(item.id)
  if (state.settings.notifyOnFinish && Notification.isSupported()) {
    new Notification({ title: 'Download finished', body: item.title }).show()
  }
  persist()
  broadcast()
}

function failItem(item, message) {
  item.state = 'failed'
  item.speedBps = 0
  item.error = message
  recordHistory(item, 'failed')
  persist()
  broadcast()
}

export function recordHistory(item, status, size = 0) {
  state.history = pushHistory(state.history, {
    id: randomUUID(),
    title: item.title,
    url: item.url,
    domain: item.domain,
    status,
    filePath: item.filePath || null,
    sizeBytes: size || item.bytesTotal || 0,
    finishedAt: Date.now(),
    thumbnail: item.thumbnail
  })
}

export function enqueueItem(item) {
  item.state = 'queued'
  item.error = null
  item.progress = 0
  item.bytesDownloaded = 0
  item.speedBps = 0
  persist()
  broadcast()
  scheduler.enqueue({ id: item.id, priority: item.priority || 0, addedAt: item.addedAt || Date.now() })
}
