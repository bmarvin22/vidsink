// Library and history. One screen, two tabs, the same quiet grid and rows.

import { el, icon, button, iconButton, thumb, formatBytes, formatDate } from '../lib.js'
import { view, setView, act } from '../state.js'

const FILTERS = [
  { id: 'all', label: 'All' },
  { id: 'video', label: 'Video' },
  { id: 'audio', label: 'Audio' },
  { id: 'favorites', label: 'Favorites' }
]

const SORTS = [
  { id: 'newest', label: 'Newest' },
  { id: 'oldest', label: 'Oldest' },
  { id: 'title', label: 'Title' },
  { id: 'size', label: 'Size' }
]

export function renderLibrary(state) {
  const root = el('div', { style: 'display:flex;flex-direction:column;gap:16px' })
  const tabs = el('div', { class: 'seg' }, [
    tabButton('Library', 'library'),
    tabButton('History', 'history')
  ])

  const search = el('input', {
    class: 'input',
    id: 'library-search',
    placeholder: view.libraryTab === 'history' ? 'Search history' : 'Search the library',
    value: view.query,
    style: 'width:240px',
    oninput: (event) => { setView({ query: event.target.value }) }
  })

  root.append(el('div', { class: 'rowline' }, [tabs, el('span', { class: 'spacer' }), search]))

  if (view.libraryTab === 'history') {
    root.append(historySection(state))
    return { node: root }
  }

  root.append(el('div', { class: 'rowline' }, [
    el('div', { class: 'pills' }, FILTERS.map((filter) => el('button', {
      class: 'pill',
      'aria-pressed': view.filter === filter.id ? 'true' : 'false',
      onClick: () => setView({ filter: filter.id })
    }, [filter.label]))),
    el('span', { class: 'spacer' }),
    el('select', {
      class: 'select',
      style: 'width:140px',
      onchange: (event) => setView({ sort: event.target.value })
    }, SORTS.map((sort) => el('option', { value: sort.id, text: sort.label, selected: view.sort === sort.id })))
  ]))

  const entries = filteredLibrary(state)
  if (!entries.length) {
    root.append(el('div', { class: 'empty' }, [
      icon('grid', 20),
      el('span', { text: (state.library || []).length ? 'Nothing matches that search' : 'The library is empty' }),
      el('span', { class: 'meta', text: 'Finished downloads appear here' })
    ]))
    return { node: root }
  }

  const grid = el('div', { class: 'library-grid' }, entries.map((entry) => card(entry)))
  root.append(grid)
  return { node: root }
}

function tabButton(label, value) {
  return el('button', {
    'aria-pressed': view.libraryTab === value ? 'true' : 'false',
    onClick: () => setView({ libraryTab: value })
  }, [label])
}

function filteredLibrary(state) {
  const query = view.query.trim().toLowerCase()
  let entries = [...(state.library || [])]
  if (view.filter === 'video') entries = entries.filter((entry) => !entry.audioOnly)
  if (view.filter === 'audio') entries = entries.filter((entry) => entry.audioOnly)
  if (view.filter === 'favorites') entries = entries.filter((entry) => entry.favorite)
  if (query) {
    entries = entries.filter((entry) => entry.title.toLowerCase().includes(query)
      || (entry.filePath || '').toLowerCase().includes(query))
  }
  switch (view.sort) {
    case 'oldest': entries.sort((a, b) => (a.addedAt || 0) - (b.addedAt || 0)); break
    case 'title': entries.sort((a, b) => a.title.localeCompare(b.title)); break
    case 'size': entries.sort((a, b) => (b.sizeBytes || 0) - (a.sizeBytes || 0)); break
    default: entries.sort((a, b) => (b.addedAt || 0) - (a.addedAt || 0))
  }
  return entries
}

function card(entry) {
  return el('div', { class: 'media-card' }, [
    el('div', { class: 'media-thumb', ondblclick: () => act('open', { path: entry.filePath }) }, [
      entry.thumbnail ? el('img', { src: entry.thumbnail, alt: '', loading: 'lazy' }) : icon('play', 20)
    ]),
    el('div', { class: 'media-info' }, [
      el('div', { class: 'media-title', title: entry.title, text: entry.title }),
      el('div', { class: 'rowline' }, [
        el('span', { class: 'meta', text: formatBytes(entry.sizeBytes) }),
        el('span', { class: 'meta', text: '·' }),
        el('span', { class: 'meta', text: entry.audioOnly ? 'Audio' : 'Video' })
      ]),
      el('div', { class: 'media-card-actions' }, [
        iconButton('play', { title: 'Play', onClick: () => act('open', { path: entry.filePath }) }),
        iconButton('folder', { title: 'Show in folder', onClick: () => act('reveal', { path: entry.filePath }) }),
        iconButton('star', { title: entry.favorite ? 'Remove from favorites' : 'Add to favorites', onClick: () => act('favorite', { id: entry.id }) }),
        iconButton('trash', { title: 'Move to the bin', danger: true, onClick: () => removeEntry(entry) })
      ])
    ])
  ])
}

async function removeEntry(entry) {
  if (!window.confirm(`Move “${entry.title}” to the bin?`)) return
  await act('library-delete', { id: entry.id })
}

function historySection(state) {
  const query = view.query.trim().toLowerCase()
  let entries = [...(state.history || [])]
  if (query) {
    entries = entries.filter((entry) => (entry.title || '').toLowerCase().includes(query)
      || (entry.domain || '').toLowerCase().includes(query))
  }
  if (!entries.length) {
    return el('div', { class: 'empty' }, [
      icon('clock', 20),
      el('span', { text: (state.history || []).length ? 'Nothing matches that search' : 'No history yet' })
    ])
  }

  const rows = el('div', { class: 'rows' }, entries.slice(0, 200).map((entry) => el('div', { class: 'row' }, [
    el('div', { class: 'row-main' }, [
      el('div', { class: 'row-title', text: entry.title || 'Untitled' }),
      el('div', { class: 'row-sub' }, [
        el('span', { text: entry.domain || '' }),
        el('span', { text: '·' }),
        el('span', { text: formatDate(entry.finishedAt) }),
        el('span', { text: '·' }),
        el('span', { text: statusLabel(entry.status) })
      ])
    ]),
    el('span', { class: 'row-side', text: formatBytes(entry.sizeBytes) }),
    el('div', { class: 'row-actions' }, [
      entry.filePath ? iconButton('play', { title: 'Open', onClick: () => act('open', { path: entry.filePath }) }) : null,
      iconButton('trash', { title: 'Remove from history', danger: true, onClick: () => act('history-remove', { id: entry.id }) })
    ])
  ])))

  return el('div', {}, [
    el('div', { class: 'section-head' }, [
      el('span', { text: `${entries.length} entries` }),
      el('span', { class: 'spacer' }),
      button('Export CSV', { onClick: () => act('export-csv') }),
      button('Clear history', {
        variant: 'quiet',
        onClick: async () => {
          if (window.confirm('Clear the whole history? The files stay on disk.')) act('history-clear')
        }
      })
    ]),
    el('div', { class: 'panel' }, [rows])
  ])
}

function statusLabel(status) {
  if (status === 'completed') return 'Done'
  if (status === 'canceled') return 'Canceled'
  if (status === 'failed') return 'Failed'
  return status || ''
}
