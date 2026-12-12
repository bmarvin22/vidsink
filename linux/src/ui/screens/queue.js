// The queue: every item, what it is doing, and the one action that makes sense next.

import { el, icon, button, iconButton, thumb, formatBytes, formatSpeed, formatETA, stateTitle } from '../lib.js'
import { view, setView, act } from '../state.js'

export function renderQueue(state) {
  const refs = new Map()
  const root = el('div', { style: 'display:flex;flex-direction:column;gap:12px' })
  const items = filterItems(state.items || [])

  root.append(el('div', { class: 'rowline' }, [
    el('input', {
      class: 'input',
      id: 'queue-search',
      placeholder: 'Search the queue',
      value: view.queueQuery,
      style: 'width:240px',
      oninput: (event) => {
        view.queueQuery = event.target.value
        setView({ queueQuery: event.target.value })
      }
    }),
    el('span', { class: 'spacer' }),
    button('Pause all', { onClick: () => act('pause-all') }),
    button('Resume all', { onClick: () => act('resume-all') }),
    button('Retry failed', { onClick: () => act('retry-failed') })
  ]))

  if (!items.length) {
    root.append(el('div', { class: 'empty' }, [
      icon('list', 20),
      el('span', { text: (state.items || []).length ? 'Nothing matches that search' : 'The queue is empty' }),
      el('span', { class: 'meta', text: 'Paste a link on the Downloads screen to start' })
    ]))
    return { node: root }
  }

  const rows = el('div', { class: 'rows' })
  for (const item of items) {
    const bar = el('i', { style: `width:${Math.min(100, item.progress || 0)}%` })
    const sub = el('span', { class: 'row-sub', text: details(item) })
    const side = el('span', { class: 'row-side', text: sideText(item) })
    const badge = el('span', { class: badgeClass(item.state), text: stateTitle(item.state) })
    rows.append(el('div', { class: 'row' }, [
      thumb(item.thumbnail),
      el('div', { class: 'row-main' }, [
        el('div', { class: 'row-title', text: item.title }),
        el('div', { class: 'row-sub' }, [badge, sub]),
        item.state === 'downloading' || item.state === 'paused' || item.state === 'preparing'
          ? el('div', { class: 'progress', style: 'margin-top:3px' }, [bar])
          : null
      ]),
      side,
      el('div', { class: 'row-actions' }, actionsFor(item))
    ]))
    refs.set(item.id, { bar, sub, side, badge })
  }

  root.append(el('div', { class: 'panel' }, [rows]))
  return {
    node: root,
    update(next) {
      for (const item of next.items || []) {
        const ref = refs.get(item.id)
        if (!ref) continue
        if (ref.bar) ref.bar.style.width = `${Math.max(0, Math.min(100, item.progress || 0))}%`
        ref.badge.textContent = stateTitle(item.state)
        ref.badge.className = badgeClass(item.state)
        ref.sub.textContent = details(item)
        ref.side.textContent = sideText(item)
      }
    }
  }
}

function filterItems(items) {
  const query = view.queueQuery.trim().toLowerCase()
  if (!query) return items
  return items.filter((item) =>
    item.title.toLowerCase().includes(query) || (item.domain || '').toLowerCase().includes(query))
}

function badgeClass(state) {
  if (state === 'completed') return 'badge done'
  if (state === 'failed') return 'badge fail'
  if (state === 'downloading' || state === 'preparing' || state === 'postprocessing') return 'badge live'
  return 'badge'
}

function waitingForSite(item) {
  return item.state === 'downloading' && !(item.speedBps > 0) && (item.progress || 0) >= 99.9
}

function details(item) {
  if (item.state === 'downloading') {
    if (waitingForSite(item)) return 'Waiting for the site'
    return [formatSpeed(item.speedBps), formatETA(item.etaSeconds),
      item.playlistIndex && item.playlistCount ? `${item.playlistIndex} of ${item.playlistCount}` : '']
      .filter(Boolean).join(' · ')
  }
  if (item.state === 'failed') return item.error || 'The download failed'
  if (item.state === 'paused') return `Paused at ${Math.round(item.progress || 0)}%`
  if (item.state === 'completed') return item.fileCount > 1 ? `${item.fileCount} files saved` : formatBytes(item.bytesTotal)
  if (item.state === 'queued') return item.playlistItems ? `${item.playlistItems} selected` : 'Waiting for a free slot'
  return item.domain || ''
}

function sideText(item) {
  if (item.state === 'downloading') {
    if (waitingForSite(item)) return `${Math.round(item.progress || 0)}% · Waiting`
    const done = formatBytes(item.bytesDownloaded)
    const total = item.bytesTotal ? ` / ${formatBytes(item.bytesTotal)}` : ''
    return `${Math.round(item.progress || 0)}% · ${done}${total}`
  }
  if (item.state === 'completed') return formatBytes(item.bytesTotal)
  if (item.state === 'failed') return 'Needs a retry'
  return item.audioOnly ? 'Audio' : item.height === 'best' ? 'Best' : `${item.height}p`
}

function actionsFor(item) {
  const id = item.id
  switch (item.state) {
    case 'downloading':
    case 'preparing':
    case 'postprocessing':
      return [
        iconButton('pause', { title: 'Pause', onClick: () => act('pause', { id }) }),
        iconButton('x', { title: 'Cancel', danger: true, onClick: () => act('cancel', { id }) })
      ]
    case 'paused':
      return [
        iconButton('play', { title: 'Resume', onClick: () => act('resume', { id }) }),
        iconButton('x', { title: 'Cancel', danger: true, onClick: () => act('cancel', { id }) })
      ]
    case 'queued':
      return [
        iconButton('chevron', { title: 'Higher priority', onClick: () => act('priority', { id, delta: 1 }) }),
        iconButton('x', { title: 'Cancel', danger: true, onClick: () => act('cancel', { id }) })
      ]
    case 'failed':
      return [
        iconButton('refresh', { title: 'Retry', onClick: () => act('retry', { id }) }),
        iconButton('trash', { title: 'Remove', danger: true, onClick: () => act('remove', { id }) })
      ]
    case 'completed':
      return [
        iconButton('play', { title: 'Open', onClick: () => act('open', { path: item.filePath }) }),
        iconButton('folder', { title: 'Show in folder', onClick: () => act('reveal', { path: item.filePath }) }),
        iconButton('trash', { title: 'Remove from list', danger: true, onClick: () => act('remove', { id }) })
      ]
    default:
      return [
        iconButton('refresh', { title: 'Retry', onClick: () => act('retry', { id }) }),
        iconButton('trash', { title: 'Remove', danger: true, onClick: () => act('remove', { id }) })
      ]
  }
}
