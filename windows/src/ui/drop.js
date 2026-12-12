// The small window that sits on top of other windows and takes a dropped link.

import { icon } from './lib.js'

const card = document.getElementById('drop-card')
const hint = document.getElementById('drop-hint')
const title = document.getElementById('drop-title')
const closeButton = document.getElementById('drop-close')

let depth = 0
let resetTimer = null

function reset() {
  card.classList.remove('hot', 'ok', 'bad')
  hint.textContent = 'A video, a track or a playlist'
  title.textContent = 'Drop a link'
}

function showResult(result) {
  card.classList.remove('hot')
  card.classList.add(result.ok ? 'ok' : 'bad')
  title.textContent = result.ok ? 'Added to the queue' : 'Could not add it'
  hint.textContent = (result.title || '').slice(0, 42)
  clearTimeout(resetTimer)
  resetTimer = setTimeout(reset, 2600)
}

window.addEventListener('dragenter', (event) => {
  event.preventDefault()
  depth += 1
  card.classList.add('hot')
  hint.textContent = 'Let go to add it'
})
window.addEventListener('dragover', (event) => event.preventDefault())
window.addEventListener('dragleave', () => {
  depth -= 1
  if (depth <= 0) {
    depth = 0
    reset()
  }
})
window.addEventListener('drop', (event) => {
  event.preventDefault()
  depth = 0
  const transfer = event.dataTransfer
  const text = (transfer.getData('text/uri-list') || transfer.getData('text/plain') || '').trim()
  if (!/^https?:\/\//i.test(text)) {
    showResult({ ok: false, title: 'That is not a link' })
    return
  }
  card.classList.remove('hot')
  hint.textContent = 'Reading the link'
  window.vidsink.probe(text).then((result) => {
    if (result?.error) {
      showResult({ ok: false, title: result.error })
      return
    }
    const probe = result.probe
    window.vidsink.action('start', {
      probe,
      height: 'best',
      audioOnly: probe.isPlaylist ? false : false,
      playlistItems: probe.isPlaylist ? probe.entries.map((entry) => entry.index) : null
    })
    showResult({ ok: true, title: probe.title })
  })
})

window.vidsink.onDrop((result) => showResult(result))

closeButton.addEventListener('click', () => window.close())

document.getElementById('drop-icon').append(icon('downloads', 16))
