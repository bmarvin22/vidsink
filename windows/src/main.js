// Main process: the app lifecycle and the bridge. Windows, actions and the queue live in
// their own modules; this file only starts them and answers the interface.

import { app, BrowserWindow, Menu, ipcMain, protocol, net } from 'electron'
import path from 'node:path'
import { fileURLToPath } from 'node:url'

import { parseProbe } from './core/format.js'
import { probeURL } from './runner.js'
import { state, load, snapshot, broadcast, initQueue, setWindowSource, refreshBinaries, autoUpdateEngine } from './runtime.js'
import { handleAction, createMainWindow, createTray, createDropPanel, showMain, applyAppearance, setQuitting } from './windows.js'
import { seedDemo } from './demo.js'

const here = path.dirname(fileURLToPath(import.meta.url))
const isMac = process.platform === 'darwin'

app.setName('VidSink')

// Data lives beside the Mac app's folder, never inside it: this build has its own store.
app.setPath('userData', path.join(app.getPath('appData'), process.platform === 'darwin' ? 'VidSink Port' : 'VidSink'))

// The interface loads through a private scheme, so ES modules and imports of the core work.
protocol.registerSchemesAsPrivileged([
  { scheme: 'vidsink', privileges: { standard: true, secure: true, supportFetchAPI: true } }
])

function serveFiles() {
  protocol.handle('vidsink', async (request) => {
    const { pathname } = new URL(request.url)
    const file = path.normalize(path.join(here, decodeURIComponent(pathname)))
    if (!file.startsWith(here)) return new Response('Not found', { status: 404 })
    const response = await net.fetch(`file://${file}`)
    const headers = new Headers(response.headers)
    headers.set('Content-Security-Policy',
      "default-src 'self'; img-src 'self' https: data:; style-src 'self' 'unsafe-inline'; script-src 'self'")
    return new Response(response.body, { status: response.status, headers })
  })
}

function start() {
  load()
  if (process.env.VIDSINK_PORT_DEMO) seedDemo()
  applyAppearance()
  serveFiles()
  setWindowSource(() => BrowserWindow.getAllWindows())
  initQueue()

  ipcMain.handle('vidsink:action', (_event, message) => handleAction(message))
  ipcMain.handle('vidsink:snapshot', () => snapshot())
  ipcMain.handle('vidsink:probe', async (_event, { url }) => {
    const link = String(url || '').trim()
    if (!/^https?:\/\//i.test(link)) return { error: 'Paste a link that starts with http' }
    refreshBinaries()
    try {
      const raw = await probeURL({ url: link, settings: state.settings, binaries: state.binaries })
      state.probe = parseProbe(raw, link)
      broadcast()
      return { probe: state.probe }
    } catch (error) {
      return { error: error.message || 'The link could not be read' }
    }
  })

  if (isMac) {
    Menu.setApplicationMenu(Menu.buildFromTemplate([
      { role: 'appMenu' },
      { role: 'editMenu' },
      { role: 'viewMenu' },
      { role: 'windowMenu' }
    ]))
  } else {
    Menu.setApplicationMenu(null)
  }

  if (process.env.VIDSINK_PORT_OUTPUT) state.settings.outputFolder = process.env.VIDSINK_PORT_OUTPUT

  createMainWindow()
  createTray()
  if (state.settings.dropPanel) createDropPanel()
  broadcast()
  app.on('activate', () => showMain())

  // A quiet engine check at every start, after the window is up. A running download keeps the
  // old engine until the queue is quiet, so nothing changes under it.
  setTimeout(() => autoUpdateEngine(), 6000)

  // Debug hooks: add a link at start, then leave after a fixed time.
  if (process.env.VIDSINK_PORT_ADD_URL) {
    const url = process.env.VIDSINK_PORT_ADD_URL
    setTimeout(async () => {
      try {
        const raw = await probeURL({ url, settings: state.settings, binaries: state.binaries })
        state.probe = parseProbe(raw, url)
        const item = await handleAction({ type: 'start', payload: { probe: state.probe, height: 'best' } })
        console.log(`added ${item.title}`)
      } catch (error) {
        console.error(`add failed: ${error.message}`)
      }
    }, 800)
  }
  if (process.env.VIDSINK_PORT_EXIT_AFTER) {
    setTimeout(() => {
      for (const item of state.items) console.log(`item ${item.title} ${item.state} ${Math.round(item.progress)}% ${item.filePath || ''}`)
      console.log(`library ${state.library.length}`)
      app.exit(0)
    }, Number(process.env.VIDSINK_PORT_EXIT_AFTER))
  }
}

if (!app.requestSingleInstanceLock()) {
  app.quit()
} else {
  app.on('second-instance', () => showMain())
  app.whenReady().then(start)
  app.on('before-quit', () => setQuitting(true))
  app.on('window-all-closed', () => { if (!isMac) app.quit() })
}
