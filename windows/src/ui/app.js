// Boot, routing and the window-wide small things: title, actions, toast, drops.

import { el, icon, button } from './lib.js'
import { view, setView, subscribe, screenKey, act, notify } from './state.js'
import { renderDownloads } from './screens/downloads.js'
import { renderQueue } from './screens/queue.js'
import { renderLibrary } from './screens/library.js'
import { renderSettings } from './screens/settings.js'
import { renderPicker } from './picker.js'
import { shortcutLabel } from './platform.js'

document.body.dataset.platform = window.vidsink.platform || 'linux'

const SECTIONS = [
  { id: 'downloads', title: 'Downloads', icon: 'downloads', key: '1' },
  { id: 'queue', title: 'Queue', icon: 'list', key: '2' },
  { id: 'library', title: 'Library', icon: 'grid', key: '3' },
  { id: 'settings', title: 'Settings', icon: 'gear', key: '4' }
]

const nav = document.getElementById('nav')
const screenRoot = document.getElementById('screen')
const titleNode = document.getElementById('screen-title')
const actionsNode = document.getElementById('topbar-actions')
const toastNode = document.getElementById('toast')
const veil = document.getElementById('dropveil')
const engineNode = document.getElementById('engine')

let rendered = null
let lastKey = ''
let pickerNode = null

function counts(state) {
  const active = (state.items || []).filter((item) => ['downloading', 'preparing', 'postprocessing', 'queued'].includes(item.state)).length
  return { downloads: active || null, queue: (state.items || []).length || null, library: (state.library || []).length || null }
}

function renderNav(state) {
  const values = counts(state)
  nav.replaceChildren(...SECTIONS.map((section) => {
    const count = values[section.id]
    return el('button', {
      class: 'nav-item',
      'aria-current': view.screen === section.id ? 'true' : 'false',
      onClick: () => setView({ screen: section.id })
    }, [
      icon(section.icon, 16),
      el('span', { text: section.title }),
      count ? el('span', { class: 'count', text: String(count) }) : el('kbd', { text: shortcutLabel(section.key) })
    ])
  }))
}

function renderChrome(state) {
  const section = SECTIONS.find((entry) => entry.id === view.screen)
  titleNode.textContent = section?.title || 'Downloads'
  const actions = []
  if (view.screen === 'downloads') {
    actions.push(button('Open folder', { iconName: 'folder', onClick: () => act('open-output') }))
  } else if (view.screen === 'queue') {
    actions.push(button('Clear finished', { onClick: () => act('clear-completed') }))
  } else if (view.screen === 'library' && view.libraryTab === 'history') {
    actions.push(button('Export CSV', { onClick: () => act('export-csv') }))
  }
  actionsNode.replaceChildren(...actions)

  const binaries = state.binaries || {}
  const found = Boolean(binaries.ytdlp)
  // A file that is there but does not answer is a different problem from a missing file.
  const ytdlp = found && Boolean(binaries.version)
  const ffmpeg = Boolean(binaries.ffmpeg)
  const ytdlpText = ytdlp ? `yt-dlp ${binaries.version}` : found ? 'yt-dlp cannot start' : 'yt-dlp missing'
  engineNode.replaceChildren(
    el('div', { class: 'engine-row' }, [el('span', { class: `dot ${ytdlp ? 'ok' : 'bad'}` }), el('span', { text: ytdlpText })]),
    el('div', { class: 'engine-row' }, [el('span', { class: `dot ${ffmpeg ? 'ok' : 'bad'}` }), el('span', { text: ffmpeg ? 'ffmpeg ready' : 'ffmpeg missing' })])
  )

  if (state.toast?.text) {
    toastNode.hidden = false
    toastNode.textContent = state.toast.text
  } else {
    toastNode.hidden = true
  }
}

function renderScreen(state) {
  switch (view.screen) {
    case 'queue': return renderQueue(state)
    case 'library': return renderLibrary(state)
    case 'settings': return renderSettings(state)
    default: return renderDownloads(state)
  }
}

function render() {
  const state = view.state
  if (!state) return
  renderNav(state)
  renderChrome(state)

  const key = screenKey(state)
  if (key !== lastKey) {
    lastKey = key
    const focusId = document.activeElement?.id || null
    const selection = document.activeElement?.selectionStart ?? null
    rendered = renderScreen(state)
    screenRoot.replaceChildren(rendered.node)
    if (focusId) {
      const node = document.getElementById(focusId)
      if (node) {
        node.focus()
        if (selection !== null && node.setSelectionRange) {
          try { node.setSelectionRange(selection, selection) } catch { /* not a text field */ }
        }
      }
    }
  } else {
    rendered?.update?.(state)
  }

  syncPicker(state)
}

function syncPicker(state) {
  if (!view.picker) {
    pickerNode?.remove()
    pickerNode = null
    return
  }
  if (pickerNode && view.pickerURL === view.picker.url) return
  pickerNode?.remove()
  pickerNode = renderPicker(view.picker)
  view.pickerURL = view.picker.url
  document.body.append(pickerNode)
}

function schedule() {
  requestAnimationFrame(render)
}

async function probeLink(raw) {
  const url = String(raw || '').trim()
  if (!url) return
  setView({ url, busy: true, probeError: null })
  const result = await window.vidsink.probe(url)
  if (result?.error) setView({ busy: false, probeError: result.error })
  else setView({ busy: false, probeError: null, height: 'best' })
}

// Window drops. The whole window is a target, as on the Mac.
let dragDepth = 0
window.addEventListener('dragenter', (event) => {
  event.preventDefault()
  dragDepth += 1
  veil.hidden = false
})
window.addEventListener('dragover', (event) => event.preventDefault())
window.addEventListener('dragleave', () => {
  dragDepth -= 1
  if (dragDepth <= 0) veil.hidden = true
})
window.addEventListener('drop', (event) => {
  event.preventDefault()
  dragDepth = 0
  veil.hidden = true
  const transfer = event.dataTransfer
  const text = transfer.getData('text/uri-list') || transfer.getData('text/plain')
  if (text) {
    setView({ screen: 'downloads' })
    probeLink(text)
  }
})

window.addEventListener('keydown', (event) => {
  const modifier = event.metaKey || event.ctrlKey
  if (!modifier) return
  if (event.key === 'v' && view.screen === 'downloads' && document.activeElement?.id !== 'url-input') {
    navigator.clipboard.readText().then((text) => {
      if (/^https?:\/\//i.test(text.trim())) probeLink(text.trim())
    }).catch(() => {})
  }
  const match = SECTIONS.find((section) => section.key === event.key)
  if (match) {
    event.preventDefault()
    setView({ screen: match.id })
  }
})

// A small handle for screenshots and for the console during development.
window.__vidsink = { view, setView, notify, probe: probeLink }

subscribe(schedule)

// A playlist opens its picker once. A second look keeps the sheet's own choice.
function maybeOpenPicker(state) {
  if (!state.probe?.isPlaylist) return false
  if (state.probe.url === view.pickerURL || view.picker || view.screen !== 'downloads') return false
  setView({ picker: { probe: state.probe, selected: null, audioOnly: false, height: 'best' } })
  return true
}

window.vidsink.onState((state) => {
  view.state = state
  if (maybeOpenPicker(state)) return
  schedule()
})

window.vidsink.snapshot().then((state) => {
  if (!view.state) {
    view.state = state
    if (!maybeOpenPicker(state)) schedule()
  }
})
