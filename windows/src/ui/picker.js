// The playlist picker. It keeps its own selection and footer, so a click never rebuilds the list.

import { el, icon, button, formatDuration, iconButton } from './lib.js'
import { estimateText } from '../../core/estimate.js'
import { qualityChoices } from '../../core/format.js'
import { setView, act } from './state.js'

const AUDIO_FORMATS = ['mp3', 'm4a', 'flac', 'opus']
const BITRATES = [128, 192, 256, 320]

export function renderPicker(picker) {
  const probe = picker.probe
  const entries = probe.entries || []
  const selected = new Set(entries.map((entry) => entry.index))
  const audioFormats = AUDIO_FORMATS
  let audioOnly = Boolean(picker.audioOnly)
  let height = picker.height || 'best'
  let audioFormat = picker.audioFormat || 'mp3'
  let bitrate = picker.audioBitrate || 192

  const footerText = el('span', { class: 'meta tabular' })
  const addButton = button('', { variant: 'primary', onClick: () => confirm() })
  const listNode = el('div')
  const pillsWrap = el('div', { class: 'pills' })
  const typeSeg = el('div', { class: 'seg' })
  const qualityBlock = el('div', { class: 'rowline' })

  for (const entry of entries) {
    const box = el('input', {
      type: 'checkbox',
      checked: true,
      onchange: (event) => {
        if (event.target.checked) selected.add(entry.index)
        else selected.delete(entry.index)
        refresh()
      }
    })
    listNode.append(el('label', { class: 'entry' }, [
      box,
      el('span', { class: 'entry-index', text: String(entry.index) }),
      el('span', { class: 'entry-title', text: entry.title }),
      entry.duration ? el('span', { class: 'meta tabular', text: formatDuration(entry.duration) }) : null
    ]))
  }

  function buildPills() {
    pillsWrap.replaceChildren()
    if (audioOnly) {
      for (const format of audioFormats) {
        pillsWrap.append(el('button', {
          class: 'pill',
          'aria-pressed': audioFormat === format ? 'true' : 'false',
          onClick: () => { audioFormat = format; buildPills(); refresh() }
        }, [format.toUpperCase()]))
      }
      for (const rate of BITRATES) {
        pillsWrap.append(el('button', {
          class: 'pill',
          'aria-pressed': bitrate === rate ? 'true' : 'false',
          onClick: () => { bitrate = rate; buildPills(); refresh() }
        }, [`${rate} kbps`]))
      }
      return
    }
    const choices = qualityChoices(probe)
    for (const choice of choices) {
      pillsWrap.append(el('button', {
        class: 'pill',
        'aria-pressed': height === String(choice.value) ? 'true' : 'false',
        onClick: () => { height = String(choice.value); buildPills(); refresh() }
      }, [choice.label]))
    }
  }

  function buildType() {
    typeSeg.replaceChildren(...[
      { label: 'Video', value: false },
      { label: 'Audio', value: true }
    ].map((option) => el('button', {
      'aria-pressed': audioOnly === option.value ? 'true' : 'false',
      onClick: () => { audioOnly = option.value; buildType(); buildPills(); refresh() }
    }, [option.label])))
  }

  function selectedEntries() {
    return entries.filter((entry) => selected.has(entry.index))
  }

  function refresh() {
    const chosen = selectedEntries()
    footerText.textContent = estimateText({
      count: chosen.length,
      entries: chosen,
      audioOnly,
      height,
      audioBitrate: bitrate
    })
    addButton.disabled = chosen.length === 0
    addButton.replaceChildren(icon('downloads', 14), el('span', { text: chosen.length ? `Add ${chosen.length}` : 'Add' }))
    qualityBlock.style.display = chosen.length ? 'flex' : 'none'
  }

  function confirm() {
    const chosen = selectedEntries()
    if (!chosen.length) return
    if (audioOnly) act('settings', { audioFormat, audioBitrate: bitrate })
    act('start', {
      probe,
      height,
      audioOnly,
      playlistItems: chosen.map((entry) => entry.index)
    })
    setView({ picker: null, pickerURL: null })
  }

  function close() {
    setView({ picker: null, pickerURL: null })
  }

  const selectAll = () => {
    for (const entry of entries) selected.add(entry.index)
    for (const box of listNode.querySelectorAll('input')) box.checked = true
    refresh()
  }
  const selectNone = () => {
    selected.clear()
    for (const box of listNode.querySelectorAll('input')) box.checked = false
    refresh()
  }

  buildType()
  buildPills()
  refresh()

  const veil = el('div', { class: 'modal-veil', onClick: (event) => { if (event.target === veil) close() } }, [
    el('div', { class: 'modal', role: 'dialog', 'aria-label': 'Choose items' }, [
      el('div', { class: 'modal-head' }, [
        el('h2', { class: 'modal-title', text: probe.title }),
        el('span', { class: 'meta', text: `${entries.length} items` }),
        el('span', { class: 'spacer' }),
        iconButton('x', { title: 'Close', onClick: close })
      ]),
      el('div', { class: 'modal-body' }, [listNode]),
      el('div', { class: 'modal-foot', style: 'flex-direction:column;align-items:stretch;gap:8px' }, [
        el('div', { class: 'rowline', style: 'justify-content:space-between' }, [
          el('div', { class: 'rowline' }, [typeSeg]),
          el('div', { class: 'rowline' }, [
            el('button', { class: 'btn quiet', text: 'Select all', onClick: selectAll }),
            el('button', { class: 'btn quiet', text: 'None', onClick: selectNone })
          ])
        ]),
        qualityBlock,
        el('div', { class: 'rowline' }, [footerText, el('span', { class: 'spacer' }), addButton])
      ])
    ])
  ])

  qualityBlock.append(pillsWrap)
  veil.addEventListener('keydown', (event) => { if (event.key === 'Escape') close() })
  return veil
}
