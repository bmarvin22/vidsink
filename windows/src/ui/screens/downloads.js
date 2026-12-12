// Downloads: one link, one choice, one button. The running queue stays in sight.

import { el, icon, button, iconButton, thumb, formatBytes, formatDuration, formatSpeed, formatETA, stateTitle } from '../lib.js'
import { qualityChoices } from '../../../core/format.js'
import { view, setView, act } from '../state.js'

const AUDIO_FORMATS = ['mp3', 'm4a', 'flac', 'opus']
const BITRATES = [128, 192, 256, 320]

export function renderDownloads(state) {
  const refs = new Map()
  const settings = state.settings || {}
  const root = el('div', { style: 'display:flex;flex-direction:column;gap:16px' })

  root.append(pasteBar())
  if (view.probeError) {
    root.append(el('div', { class: 'rowline', style: 'color:var(--danger);gap:6px' }, [icon('alert', 14), el('span', { text: view.probeError })]))
  }
  if (state.probe) root.append(previewCard(state, settings))
  else root.append(hintCard(state))

  const active = (state.items || []).filter((item) =>
    ['downloading', 'preparing', 'postprocessing', 'queued', 'paused'].includes(item.state))
  if (active.length) {
    const rows = el('div', { class: 'rows' })
    for (const item of active.slice(0, 4)) {
      const bar = el('i', { style: `width:${Math.min(100, item.progress || 0)}%` })
      const sub = el('span', { class: 'row-sub', text: liveSub(item) })
      const side = el('span', { class: 'meta tabular', text: liveSide(item) })
      rows.append(el('div', { class: 'row' }, [
        thumb(item.thumbnail),
        el('div', { class: 'row-main' }, [
          el('div', { class: 'row-title', text: item.title }),
          el('div', { class: 'progress', style: 'margin-top:4px' }, [bar]),
          sub
        ]),
        side,
        el('div', { class: 'row-actions' }, [
          item.state === 'paused'
            ? iconButton('play', { title: 'Resume', onClick: () => act('resume', { id: item.id }) })
            : iconButton('pause', { title: 'Pause', onClick: () => act('pause', { id: item.id }) }),
          iconButton('x', { title: 'Cancel', onClick: () => act('cancel', { id: item.id }) })
        ])
      ]))
      refs.set(item.id, { bar, sub, side })
    }
    root.append(el('div', {}, [
      el('div', { class: 'section-head' }, [
        el('span', { text: 'In progress' }),
        el('span', { class: 'spacer' }),
        el('button', { class: 'btn quiet', text: 'Open queue', onClick: () => setView({ screen: 'queue' }) })
      ]),
      el('div', { class: 'panel' }, [rows])
    ]))
  }

  const done = (state.items || []).filter((item) => item.state === 'completed').slice(0, 4)
  if (done.length) {
    const rows = el('div', { class: 'rows' })
    for (const item of done) {
      const size = Number(item.bytesTotal) || 0
      rows.append(el('div', { class: 'row' }, [
        thumb(item.thumbnail),
        el('div', { class: 'row-main' }, [
          el('div', { class: 'row-title', text: item.title }),
          el('div', { class: 'row-sub' }, [
            el('span', { class: 'badge done', text: 'Done' }),
            el('span', { text: item.fileCount > 1 ? `${item.fileCount} files` : formatBytes(size) })
          ])
        ]),
        el('div', { class: 'row-actions' }, [
          iconButton('play', { title: 'Open', onClick: () => act('open', { path: item.filePath }) }),
          iconButton('folder', { title: 'Show in folder', onClick: () => act('reveal', { path: item.filePath }) }),
          iconButton('trash', { title: 'Remove from list', danger: true, onClick: () => act('remove', { id: item.id }) })
        ])
      ]))
    }
    root.append(el('div', {}, [
      el('div', { class: 'section-head' }, [el('span', { text: 'Finished' })]),
      el('div', { class: 'panel' }, [rows])
    ]))
  }

  return {
    node: root,
    update(next) {
      for (const item of next.items || []) {
        const ref = refs.get(item.id)
        if (!ref) continue
        ref.bar.style.width = `${Math.max(0, Math.min(100, item.progress || 0))}%`
        ref.side.textContent = liveSide(item)
        ref.sub.textContent = liveSub(item)
      }
    }
  }
}

function liveSide(item) {
  return item.state === 'downloading' ? `${Math.round(item.progress || 0)}%` : stateTitle(item.state)
}

function liveSub(item) {
  const parts = [stateTitle(item.state)]
  if (item.state === 'downloading') {
    const speed = formatSpeed(item.speedBps)
    const eta = formatETA(item.etaSeconds)
    if (speed) parts.push(speed)
    if (eta) parts.push(eta)
    if (item.playlistIndex && item.playlistCount) parts.push(`${item.playlistIndex} of ${item.playlistCount}`)
  } else if (item.state === 'paused') {
    parts.push('Ready to continue')
  } else if (item.state === 'queued') {
    return 'Waiting for a free slot'
  }
  return parts.join(' · ')
}

function pasteBar() {
  const input = el('input', {
    class: 'input',
    id: 'url-input',
    placeholder: 'Paste a video, a track or a playlist link',
    value: view.url,
    spellcheck: 'false',
    autocomplete: 'off'
  })
  input.addEventListener('input', (event) => { view.url = event.target.value })
  input.addEventListener('keydown', (event) => {
    if (event.key === 'Enter') read(view.url)
  })
  const paste = async () => {
    const result = await act('paste')
    if (result?.url) {
      view.url = result.url
      input.value = result.url
      input.focus()
    }
  }
  return el('div', { class: 'paste' }, [
    el('span', { style: 'color:var(--text-3)' }, [icon('link', 16)]),
    input,
    button('Paste', { variant: 'quiet', onClick: paste }),
    button(view.busy ? 'Reading…' : 'Read link', { variant: 'primary', disabled: view.busy, onClick: () => read(view.url) })
  ])
}

async function read(url) {
  const text = String(url || '').trim()
  if (!text) return
  setView({ busy: true, probeError: null, url: text })
  const result = await window.vidsink.probe(text)
  if (result?.error) setView({ busy: false, probeError: result.error })
  else setView({ busy: false, probeError: null })
}

function hintCard(state) {
  const settings = state.settings || {}
  return el('div', { class: 'card', style: 'padding:16px' }, [
    el('div', { class: 'rowline', style: 'justify-content:space-between' }, [
      el('div', { style: 'display:flex;flex-direction:column;gap:2px' }, [
        el('span', { style: 'font-weight:500', text: 'Paste a link, or drop it anywhere in this window' }),
        el('span', { class: 'meta', text: `Saved to ${settings.outputFolder || 'the Downloads folder'}` })
      ]),
      button('Change folder', { onClick: () => act('choose-folder') })
    ])
  ])
}

function previewCard(state, settings) {
  const probe = state.probe
  const heights = qualityChoices(probe)
  const pillBox = el('div', { class: 'pills' })
  const typeSeg = el('div', { class: 'seg' })
  let audioOnly = view.audioOnly
  let height = view.height

  const buildPills = () => {
    pillBox.replaceChildren()
    if (audioOnly) {
      for (const format of AUDIO_FORMATS) {
        pillBox.append(el('button', {
          class: 'pill',
          'aria-pressed': (settings.audioFormat || 'mp3') === format ? 'true' : 'false',
          onClick: () => act('settings', { audioFormat: format })
        }, [format.toUpperCase()]))
      }
      for (const rate of BITRATES) {
        pillBox.append(el('button', {
          class: 'pill',
          'aria-pressed': Number(settings.audioBitrate || 192) === rate ? 'true' : 'false',
          onClick: () => act('settings', { audioBitrate: rate })
        }, [`${rate} kbps`]))
      }
      return
    }
    for (const choice of heights) {
      pillBox.append(el('button', {
        class: 'pill',
        'aria-pressed': String(height) === String(choice.value) ? 'true' : 'false',
        onClick: () => { height = String(choice.value); setView({ height }); buildPills() }
      }, [choice.label]))
    }
  }

  const buildType = () => {
    typeSeg.replaceChildren(...[
      { label: 'Video', value: false },
      { label: 'Audio', value: true }
    ].map((option) => el('button', {
      'aria-pressed': audioOnly === option.value ? 'true' : 'false',
      onClick: () => { audioOnly = option.value; setView({ audioOnly }); buildType(); buildPills() }
    }, [option.label])))
  }

  buildType()
  buildPills()

  const download = () => {
    act('start', {
      probe,
      height,
      audioOnly,
      playlistItems: probe.isPlaylist ? probe.entries.map((entry) => entry.index) : null
    })
    setView({ url: '', audioOnly: false, height: 'best' })
  }

  const meta = [probe.uploader, probe.isPlaylist ? `${probe.entryCount} items` : formatDuration(probe.duration), probe.domain]
    .filter(Boolean)

  return el('div', { class: 'preview card' }, [
    thumb(probe.thumbnail, 'preview-thumb'),
    el('div', { class: 'preview-body' }, [
      el('h2', { class: 'preview-title', text: probe.title }),
      el('div', { class: 'preview-meta' }, meta.map((text) => el('span', { text }))),
      el('div', { class: 'rowline', style: 'gap:16px;flex-wrap:wrap' }, [typeSeg, pillBox]),
      el('div', { class: 'rowline', style: 'margin-top:auto' }, [
        button(audioOnly ? 'Download audio' : 'Download', { variant: 'primary', iconName: 'downloads', onClick: download }),
        probe.isPlaylist
          ? button('Choose items', {
            iconName: 'list',
            onClick: () => setView({ picker: { probe, audioOnly, height } })
          })
          : null,
        el('span', { class: 'spacer' }),
        iconButton('x', { title: 'Clear the link', onClick: () => { act('clear-probe'); setView({ url: '', probeError: null }) } })
      ])
    ])
  ])
}
