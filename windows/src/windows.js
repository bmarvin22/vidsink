// Actions and windows: what the interface can ask for, and the two windows plus the tray.

import { BrowserWindow, Tray, Menu, dialog, shell, clipboard, screen, nativeImage, nativeTheme, app } from 'electron'
import path from 'node:path'
import fs from 'node:fs'
import { fileURLToPath } from 'node:url'

import { parseProbe } from './core/format.js'
import { probeURL } from './runner.js'
import {
  state, broadcast, persist, toast, itemById, patch, refreshBinaries,
  startDownload, enqueueItem, recordHistory, runner, scheduler,
  updateEngine, useBundledEngine
} from './runtime.js'
import { removeLibraryEntry, toggleFavorite, historyToCSV } from './core/store.js'

const here = path.dirname(fileURLToPath(import.meta.url))
const isMac = process.platform === 'darwin'
const isWindows = process.platform === 'win32'

export let mainWindow = null
export let dropWindow = null
export let tray = null
export let quitting = false

export function setQuitting(value) {
  quitting = value
}

// MARK: - Actions

export async function handleAction(message) {
  const { type, payload = {} } = message || {}
  switch (type) {
    case 'start':
      return startDownload(payload)
    case 'pause': {
      if (!itemById(payload.id)) return false
      scheduler.dequeue(payload.id)
      runner.pause(payload.id)
      patch(payload.id, { state: 'paused', speedBps: 0 })
      persist()
      return true
    }
    case 'resume': {
      const item = itemById(payload.id)
      if (!item) return false
      enqueueItem(item)
      return true
    }
    case 'cancel': {
      const item = itemById(payload.id)
      if (!item) return false
      scheduler.dequeue(payload.id)
      runner.cancel(payload.id)
      patch(payload.id, { state: 'canceled', speedBps: 0, filePath: null })
      recordHistory(item, 'canceled')
      persist()
      return true
    }
    case 'retry': {
      const item = itemById(payload.id)
      if (!item) return false
      item.retryCount = (item.retryCount || 0) + 1
      enqueueItem(item)
      return true
    }
    case 'remove': {
      scheduler.dequeue(payload.id)
      runner.cancel(payload.id)
      state.items = state.items.filter((item) => item.id !== payload.id)
      persist()
      broadcast()
      return true
    }
    case 'clear-completed': {
      state.items = state.items.filter((item) => item.state !== 'completed' && item.state !== 'canceled')
      persist()
      broadcast()
      return true
    }
    case 'retry-failed': {
      for (const item of state.items.filter((entry) => entry.state === 'failed')) enqueueItem(item)
      return true
    }
    case 'pause-all': {
      for (const item of state.items) {
        if (['queued', 'downloading', 'preparing'].includes(item.state)) {
          scheduler.dequeue(item.id)
          runner.pause(item.id)
          patch(item.id, { state: 'paused', speedBps: 0 })
        }
      }
      persist()
      return true
    }
    case 'resume-all': {
      for (const item of state.items.filter((entry) => entry.state === 'paused')) enqueueItem(item)
      return true
    }
    case 'priority': {
      const item = itemById(payload.id)
      if (!item) return false
      item.priority = Math.max(0, Math.min(2, (item.priority || 0) + Number(payload.delta || 0)))
      if (item.state === 'queued') {
        scheduler.enqueue({ id: item.id, priority: item.priority, addedAt: item.addedAt })
      }
      persist()
      broadcast()
      return true
    }
    case 'settings':
      return applySettings(payload)
    case 'choose-folder': {
      const result = await dialog.showOpenDialog(mainWindow, {
        title: 'Where should downloads go?',
        defaultPath: state.settings.outputFolder,
        properties: ['openDirectory', 'createDirectory']
      })
      if (result.canceled || !result.filePaths[0]) return false
      state.settings.outputFolder = result.filePaths[0]
      persist()
      broadcast()
      return true
    }
    case 'choose-file': {
      const result = await dialog.showOpenDialog(mainWindow, {
        title: payload.title || 'Choose a file',
        properties: ['openFile']
      })
      if (result.canceled || !result.filePaths[0]) return false
      applySettings({ [payload.key]: result.filePaths[0] })
      return true
    }
    case 'open':
      if (payload.path) await shell.openPath(payload.path)
      return true
    case 'reveal':
      if (payload.path) shell.showItemInFolder(payload.path)
      return true
    case 'copy-text':
      clipboard.writeText(String(payload.text || ''))
      toast('Copied')
      return true
    case 'open-output':
      fs.mkdirSync(state.settings.outputFolder, { recursive: true })
      await shell.openPath(state.settings.outputFolder)
      return true
    case 'paste':
      return { url: clipboard.readText().trim() }
    case 'library-delete':
      return deleteLibraryEntry(payload.id)
    case 'library-remove':
      state.library = removeLibraryEntry(state.library, payload.id)
      persist()
      broadcast()
      return true
    case 'favorite':
      state.library = toggleFavorite(state.library, payload.id)
      persist()
      broadcast()
      return true
    case 'history-remove':
      state.history = state.history.filter((entry) => entry.id !== payload.id)
      persist()
      broadcast()
      return true
    case 'history-clear':
      state.history = []
      persist()
      broadcast()
      return true
    case 'export-csv':
      return exportCSV()
    case 'update-engine':
      return updateEngine({ channel: payload.channel })
    case 'use-bundled-engine':
      return useBundledEngine()
    case 'toggle-drop-panel':
      applySettings({ dropPanel: !state.settings.dropPanel })
      return true
    case 'quit':
      quitting = true
      app.quit()
      return true
    default:
      return false
  }
}

async function deleteLibraryEntry(id) {
  const entry = state.library.find((item) => item.id === id)
  if (!entry) return false
  try {
    if (entry.filePath && fs.existsSync(entry.filePath)) await shell.trashItem(entry.filePath)
  } catch {
    toast('The file could not be moved to the bin')
    return false
  }
  state.library = removeLibraryEntry(state.library, id)
  persist()
  broadcast()
  toast('Moved to the bin')
  return true
}

async function exportCSV() {
  const result = await dialog.showSaveDialog(mainWindow, {
    title: 'Export history',
    defaultPath: path.join(app.getPath('downloads'), 'VidSink history.csv'),
    filters: [{ name: 'CSV', extensions: ['csv'] }]
  })
  if (result.canceled || !result.filePath) return false
  fs.writeFileSync(result.filePath, historyToCSV(state.history))
  toast('History exported')
  return true
}

function applySettings(patchObject = {}) {
  const previous = state.settings
  state.settings = { ...state.settings, ...patchObject }
  if (patchObject.subtitles) state.settings.subtitles = { ...previous.subtitles, ...patchObject.subtitles }
  if (patchObject.cookies) state.settings.cookies = { ...previous.cookies, ...patchObject.cookies }
  if (patchObject.maxConcurrent) scheduler.setLimit(patchObject.maxConcurrent)
  if (patchObject.delaySeconds !== undefined) scheduler.setDelay(patchObject.delaySeconds)
  if (patchObject.ytdlpPath !== undefined || patchObject.ffmpegPath !== undefined) refreshBinaries()
  if (patchObject.launchAtLogin !== undefined) setLoginItem(Boolean(patchObject.launchAtLogin))
  if (patchObject.dropPanel !== undefined) syncDropPanel()
  if (patchObject.appearance !== undefined) applyAppearance()
  persist()
  broadcast()
  return true
}

function setLoginItem(enabled) {
  try {
    if (process.platform === 'linux') {
      const dir = path.join(app.getPath('home'), '.config', 'autostart')
      const file = path.join(dir, 'vidsink.desktop')
      if (enabled) {
        fs.mkdirSync(dir, { recursive: true })
        fs.writeFileSync(file, [
          '[Desktop Entry]',
          'Type=Application',
          'Name=VidSink',
          `Exec=${process.execPath} --hidden`,
          'X-GNOME-Autostart-enabled=true',
          ''
        ].join('\n'))
      } else {
        fs.rmSync(file, { force: true })
      }
      return
    }
    app.setLoginItemSettings({
      openAtLogin: enabled,
      openAsHidden: true,
      path: process.execPath,
      args: process.platform === 'win32' ? ['--hidden'] : []
    })
  } catch (error) {
    console.error('Login item change failed', error)
  }
}

// MARK: - Windows

export function applyAppearance() {
  nativeTheme.themeSource = state.settings?.appearance === 'light' || state.settings?.appearance === 'dark'
    ? state.settings.appearance
    : 'system'
}

export function createMainWindow() {
  const windowOptions = {
    width: 1180,
    height: 780,
    minWidth: 960,
    minHeight: 620,
    show: false,
    title: 'VidSink',
    backgroundColor: '#141415',
    icon: path.join(here, 'assets', 'icon.png'),
    webPreferences: {
      preload: path.join(here, 'preload.cjs'),
      contextIsolation: true,
      nodeIntegration: false,
      sandbox: true,
      spellcheck: false
    }
  }
  if (isMac) {
    windowOptions.titleBarStyle = 'hiddenInset'
    windowOptions.trafficLightPosition = { x: 16, y: 18 }
  } else if (isWindows) {
    windowOptions.titleBarStyle = 'hidden'
    windowOptions.titleBarOverlay = { color: '#0f0f10', symbolColor: '#a1a1a6', height: 44 }
  }
  mainWindow = new BrowserWindow(windowOptions)
  mainWindow.loadURL('vidsink://local/ui/index.html')
  mainWindow.once('ready-to-show', () => {
    mainWindow.show()
    if (process.argv.includes('--hidden')) mainWindow.hide()
  })
  mainWindow.on('close', (event) => {
    if (!quitting && state.settings.closeToTray && tray) {
      event.preventDefault()
      mainWindow.hide()
    }
  })
  mainWindow.on('closed', () => { mainWindow = null })
  mainWindow.webContents.setWindowOpenHandler(({ url }) => {
    shell.openExternal(url)
    return { action: 'deny' }
  })
  mainWindow.webContents.on('will-navigate', (event, url) => {
    if (!url.startsWith('file:')) {
      event.preventDefault()
      shell.openExternal(url)
    }
  })
  attachSnapshot(mainWindow)
}

export function createDropPanel() {
  if (dropWindow && !dropWindow.isDestroyed()) {
    dropWindow.show()
    return
  }
  const { workArea } = screen.getPrimaryDisplay()
  dropWindow = new BrowserWindow({
    width: 248,
    height: 72,
    x: workArea.x + workArea.width - 272,
    y: workArea.y + 48,
    frame: false,
    transparent: true,
    resizable: false,
    skipTaskbar: true,
    alwaysOnTop: true,
    hasShadow: true,
    show: false,
    webPreferences: {
      preload: path.join(here, 'preload.cjs'),
      contextIsolation: true,
      nodeIntegration: false,
      sandbox: true
    }
  })
  dropWindow.setAlwaysOnTop(true, 'floating')
  dropWindow.setVisibleOnAllWorkspaces(true, { visibleOnFullScreen: true })
  dropWindow.loadURL('vidsink://local/ui/drop.html')
  dropWindow.once('ready-to-show', () => {
    dropWindow.showInactive()
    if (process.env.VIDSINK_PORT_SNAPSHOT_DROP) {
      setTimeout(async () => {
        const image = await dropWindow.webContents.capturePage()
        fs.writeFileSync(process.env.VIDSINK_PORT_SNAPSHOT_DROP, image.toPNG())
        console.log('snapshot drop panel')
      }, 700)
    }
  })
  dropWindow.on('closed', () => { dropWindow = null })
}

export function syncDropPanel() {
  if (state.settings.dropPanel) createDropPanel()
  else if (dropWindow && !dropWindow.isDestroyed()) dropWindow.close()
}

export function showMain() {
  if (!mainWindow) createMainWindow()
  mainWindow.show()
  mainWindow.focus()
}

export function createTray() {
  let image = nativeImage.createFromPath(path.join(here, 'assets', 'tray.png'))
  if (isMac) image = image.resize({ width: 18, height: 18 })
  tray = new Tray(image)
  tray.setToolTip('VidSink')
  const menu = Menu.buildFromTemplate([
    { label: 'Open VidSink', click: () => showMain() },
    { label: 'Download the link on the clipboard', click: addFromClipboard },
    { type: 'separator' },
    {
      label: 'Drop panel',
      type: 'checkbox',
      checked: Boolean(state.settings.dropPanel),
      click: () => applySettings({ dropPanel: !state.settings.dropPanel })
    },
    { type: 'separator' },
    { label: 'Quit VidSink', click: () => { quitting = true; app.quit() } }
  ])
  tray.setContextMenu(menu)
  tray.on('click', () => showMain())
}

async function addFromClipboard() {
  const url = clipboard.readText().trim()
  if (!/^https?:\/\//i.test(url)) {
    toast('The clipboard has no link')
    return
  }
  try {
    const raw = await probeURL({ url, settings: state.settings, binaries: state.binaries })
    const probe = parseProbe(raw, url)
    const item = startDownload({
      probe,
      height: state.settings.videoHeight,
      audioOnly: state.settings.postAction === 'audioOnly',
      playlistItems: probe.isPlaylist ? probe.entries.map((entry) => entry.index) : null
    })
    if (dropWindow && !dropWindow.isDestroyed()) {
      dropWindow.webContents.send('vidsink:dropped', { ok: true, title: item.title })
    }
    toast(`Added ${item.title}`)
  } catch (error) {
    if (dropWindow && !dropWindow.isDestroyed()) {
      dropWindow.webContents.send('vidsink:dropped', { ok: false, title: error.message })
    }
    toast(error.message)
  }
}

// MARK: - Screenshots for development

function attachSnapshot(win) {
  if (!process.env.VIDSINK_PORT_SNAPSHOT) return
  win.webContents.once('did-finish-load', () => {
    setTimeout(async () => {
      const base = process.env.VIDSINK_PORT_SNAPSHOT
      const screens = (process.env.VIDSINK_PORT_SNAPSHOT_SCREEN || '').split(',').filter(Boolean)
      try {
        if (screens.length) {
          for (const screen of screens) {
            await win.webContents.executeJavaScript(`window.__vidsink.setView({ screen: '${screen}' })`)
            await new Promise((resolve) => setTimeout(resolve, 450))
            const image = await win.webContents.capturePage()
            fs.writeFileSync(base.replace(/\.png$/, `-${screen}.png`), image.toPNG())
            console.log(`snapshot ${screen}`)
          }
        } else {
          const image = await win.webContents.capturePage()
          fs.writeFileSync(base, image.toPNG())
          console.log(`snapshot ${base}`)
        }
      } catch (error) {
        console.error(error)
      }
      app.exit(0)
    }, Number(process.env.VIDSINK_PORT_SNAPSHOT_DELAY || 1200))
  })
}
