// Small helpers: elements, icons, and the words for numbers.

export function el(tag, props = {}, children = []) {
  const node = document.createElement(tag)
  for (const [key, value] of Object.entries(props || {})) {
    if (value === null || value === undefined || value === false) continue
    if (key === 'class') node.className = value
    else if (key === 'text') node.textContent = value
    else if (key === 'html') node.innerHTML = value
    else if (key.startsWith('on') && typeof value === 'function') node.addEventListener(key.slice(2).toLowerCase(), value)
    else if (key === 'checked' || key === 'value' || key === 'selected') node[key] = value
    else node.setAttribute(key, value === true ? '' : String(value))
  }
  for (const child of [].concat(children)) {
    if (child === null || child === undefined || child === false) continue
    node.append(child.nodeType ? child : document.createTextNode(String(child)))
  }
  return node
}

const PATHS = {
  downloads: 'M12 3v11m0 0 4-4m-4 4-4-4M4 17v2a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2v-2',
  list: 'M8 6h13M8 12h13M8 18h13M3.5 6h.01M3.5 12h.01M3.5 18h.01',
  grid: 'M3 3h7v7H3zM14 3h7v7h-7zM14 14h7v7h-7zM3 14h7v7H3z',
  gear: 'M12 15a3 3 0 1 0 0-6 3 3 0 0 0 0 6zM19.4 15a1.7 1.7 0 0 0 .3 1.8l.1.1a2 2 0 1 1-2.8 2.8l-.1-.1a1.7 1.7 0 0 0-1.8-.3 1.7 1.7 0 0 0-1 1.5V21a2 2 0 1 1-4 0v-.2a1.7 1.7 0 0 0-1.1-1.5 1.7 1.7 0 0 0-1.8.3l-.1.1a2 2 0 1 1-2.8-2.8l.1-.1a1.7 1.7 0 0 0 .3-1.8 1.7 1.7 0 0 0-1.5-1H3a2 2 0 1 1 0-4h.2a1.7 1.7 0 0 0 1.5-1.1 1.7 1.7 0 0 0-.3-1.8l-.1-.1a2 2 0 1 1 2.8-2.8l.1.1a1.7 1.7 0 0 0 1.8.3H9a1.7 1.7 0 0 0 1-1.5V3a2 2 0 1 1 4 0v.2a1.7 1.7 0 0 0 1 1.5 1.7 1.7 0 0 0 1.8-.3l.1-.1a2 2 0 1 1 2.8 2.8l-.1.1a1.7 1.7 0 0 0-.3 1.8V9a1.7 1.7 0 0 0 1.5 1H21a2 2 0 1 1 0 4h-.2a1.7 1.7 0 0 0-1.4 1z',
  play: 'M7 4.5v15l13-7.5z',
  pause: 'M8 4v16M16 4v16',
  x: 'M6 6l12 12M18 6 6 18',
  folder: 'M3 7a2 2 0 0 1 2-2h4l2 2.5h8a2 2 0 0 1 2 2V18a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2z',
  trash: 'M3 6h18M8 6V4h8v2M6 6l1 14h10l1-14M10 10v6M14 10v6',
  star: 'M12 3.5l2.6 5.4 5.9.8-4.3 4.1 1.1 5.9-5.3-2.9-5.3 2.9 1.1-5.9L3.5 9.7l5.9-.8z',
  alert: 'M12 4l9 16H3zM12 9v5M12 17h.01',
  refresh: 'M20 11a8 8 0 1 0-2.3 6.3M20 4v7h-7',
  copy: 'M9 9h10v10H9zM5 15V5h10',
  external: 'M14 4h6v6M20 4l-9 9M18 14v5a1 1 0 0 1-1 1H5a1 1 0 0 1-1-1V7a1 1 0 0 1 1-1h5',
  check: 'M4 12.5l5 5L20 6.5',
  chevron: 'M6 9l6 6 6-6',
  link: 'M10 13a5 5 0 0 0 7 0l3-3a5 5 0 0 0-7-7l-1 1M14 11a5 5 0 0 0-7 0l-3 3a5 5 0 0 0 7 7l1-1',
  clock: 'M12 21a9 9 0 1 0 0-18 9 9 0 0 0 0 18zM12 7v5l3 2'
}

export function icon(name, size = 15) {
  const node = document.createElementNS('http://www.w3.org/2000/svg', 'svg')
  node.setAttribute('viewBox', '0 0 24 24')
  node.setAttribute('width', String(size))
  node.setAttribute('height', String(size))
  node.setAttribute('fill', 'none')
  node.setAttribute('stroke', 'currentColor')
  node.setAttribute('stroke-width', name === 'play' ? '1.5' : '1.7')
  node.setAttribute('stroke-linecap', 'round')
  node.setAttribute('stroke-linejoin', 'round')
  if (name === 'play') node.setAttribute('fill', 'currentColor')
  const path = document.createElementNS('http://www.w3.org/2000/svg', 'path')
  path.setAttribute('d', PATHS[name] || PATHS.link)
  node.append(path)
  return node
}

export function formatBytes(bytes) {
  const value = Number(bytes)
  if (!Number.isFinite(value) || value <= 0) return '0 MB'
  if (value >= 1e9) return `${(value / 1e9).toFixed(2)} GB`
  if (value >= 1e6) return `${(value / 1e6).toFixed(0)} MB`
  if (value >= 1e3) return `${(value / 1e3).toFixed(0)} KB`
  return `${Math.round(value)} B`
}

export function formatDuration(seconds) {
  const total = Math.round(Number(seconds) || 0)
  if (total <= 0) return ''
  const hours = Math.floor(total / 3600)
  const minutes = Math.floor((total % 3600) / 60)
  const rest = total % 60
  if (hours) return `${hours}:${String(minutes).padStart(2, '0')}:${String(rest).padStart(2, '0')}`
  return `${minutes}:${String(rest).padStart(2, '0')}`
}

export function formatSpeed(bytesPerSecond) {
  const value = Number(bytesPerSecond)
  if (!Number.isFinite(value) || value <= 0) return ''
  return `${formatBytes(value)}/s`
}

export function formatETA(seconds) {
  const total = Number(seconds)
  if (!Number.isFinite(total) || total <= 0) return ''
  if (total < 60) return `${Math.round(total)} s left`
  if (total < 3600) return `${Math.round(total / 60)} min left`
  return `${Math.round(total / 3600)} h left`
}

export function formatDate(timestamp) {
  if (!timestamp) return ''
  const date = new Date(Number(timestamp))
  const today = new Date()
  const sameDay = date.toDateString() === today.toDateString()
  return sameDay
    ? date.toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' })
    : date.toLocaleDateString([], { month: 'short', day: 'numeric' })
}

export const STATE_TITLES = {
  queued: 'Waiting',
  preparing: 'Starting',
  downloading: 'Downloading',
  paused: 'Paused',
  postprocessing: 'Converting',
  moving: 'Saving',
  completed: 'Done',
  failed: 'Failed',
  canceled: 'Canceled'
}

export function stateTitle(state) {
  return STATE_TITLES[state] || 'Ready'
}

const YOUTUBE_THUMB = /^(https?:\/\/i\.ytimg\.com\/vi\/[^/]+\/)([a-z0-9]+)\.jpg$/i
const YOUTUBE_SIZES = ['maxresdefault', 'sddefault', 'hqdefault', 'mqdefault', 'default']

/** YouTube lists a size that can answer 404. These are the smaller sizes to try after it. */
export function thumbnailFallbacks(url) {
  const match = YOUTUBE_THUMB.exec(String(url || ''))
  if (!match) return []
  const at = YOUTUBE_SIZES.indexOf(match[2].toLowerCase())
  return YOUTUBE_SIZES.slice(at + 1).map((size) => `${match[1]}${size}.jpg`)
}

export function thumb(url, className = 'thumb') {
  const node = el('div', { class: className })
  if (!url) {
    node.append(icon('play', 14))
    return node
  }
  const image = el('img', { src: url, alt: '', loading: 'lazy' })
  const smaller = thumbnailFallbacks(url)
  image.addEventListener('error', () => {
    const next = smaller.shift()
    if (next) {
      image.src = next
      return
    }
    // Nothing loaded: keep the row's shape with the play mark, not an empty box.
    image.remove()
    node.append(icon('play', 14))
  })
  node.append(image)
  return node
}

export function button(label, { onClick, variant = '', iconName = null, disabled = false, title = '' } = {}) {
  const node = el('button', { class: `btn ${variant}`.trim(), onClick, disabled, title }, [
    iconName ? icon(iconName, 14) : null,
    label ? el('span', { text: label }) : null
  ])
  return node
}

export function iconButton(name, { onClick, title = '', danger = false } = {}) {
  return el('button', { class: `icon-btn${danger ? ' danger' : ''}`, title, onClick, 'aria-label': title }, [icon(name, 15)])
}

export function switchControl(checked, onChange) {
  return el('button', {
    class: 'switch',
    role: 'switch',
    'aria-checked': checked ? 'true' : 'false',
    onClick: () => onChange(!checked)
  })
}

export function copyText(text) {
  window.vidsink.action('copy-text', { text })
}
