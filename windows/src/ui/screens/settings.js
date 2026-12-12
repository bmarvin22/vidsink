// Settings. One column of rows: the words on the left, the control on the right.

import { el, button, switchControl, icon } from '../lib.js'
import { act } from '../state.js'

export function renderSettings(state) {
  const settings = state.settings || {}
  const binaries = state.binaries || {}
  const root = el('div', { class: 'settings' })

  const set = (patch) => act('settings', patch)

  root.append(group('Where files go', [
    row('Folder', settings.outputFolder || 'Not chosen', [
      button('Choose', { onClick: () => act('choose-folder') }),
      button('Open', { onClick: () => act('open-output') })
    ]),
    textRow('File name', '%(title)s.%(ext)s keeps yt-dlp’s default', settings.filenameTemplate,
      (value) => set({ filenameTemplate: value || '%(title)s.%(ext)s' })),
    switchRow('Number playlist files', 'Start each name with its place, as in 07 - Title.mp4',
      settings.playlistNumber !== false, (value) => set({ playlistNumber: value })),
    selectRow('Downloads at once', 'The rest wait in the queue', settings.maxConcurrent,
      [1, 2, 3, 4], (value) => set({ maxConcurrent: Number(value) }), (value) => String(value)),
    selectRow('Pause between downloads', 'A pause keeps the site from stopping a long queue',
      settings.delaySeconds ?? 3, [0, 2, 3, 5, 10],
      (value) => set({ delaySeconds: Number(value) }),
      (value) => (Number(value) === 0 ? 'Off' : `${value} s`))
  ]))

  root.append(group('Picture and sound', [
    selectRow('Container', 'The file type for video', settings.container, ['mp4', 'mkv', 'webm'],
      (value) => set({ container: value }), (value) => value.toUpperCase()),
    selectRow('Codec', 'Any codec lets the site pick', settings.codec,
      ['any', 'h264', 'h265', 'av1', 'vp9'], (value) => set({ codec: value }), codecLabel),
    selectRow('Audio format', 'Used for audio only downloads', settings.audioFormat,
      ['mp3', 'm4a', 'flac', 'opus'], (value) => set({ audioFormat: value }), (value) => value.toUpperCase()),
    selectRow('Audio bitrate', 'Higher is larger', settings.audioBitrate,
      [128, 192, 256, 320], (value) => set({ audioBitrate: Number(value) }), (value) => `${value} kbps`),
    selectRow('Default height', 'The first pick on the Downloads screen', settings.videoHeight,
      ['best', 2160, 1440, 1080, 720, 480], (value) => set({ videoHeight: value }),
      (value) => (value === 'best' ? 'Best' : `${value}p`))
  ]))

  const subtitles = settings.subtitles || {}
  root.append(group('Subtitles', [
    switchRow('Download subtitles', 'A language list, comma separated', subtitles.enabled,
      (value) => set({ subtitles: { enabled: value } })),
    textRow('Languages', 'For example en, fr, sw', subtitles.langs,
      (value) => set({ subtitles: { langs: value } })),
    selectRow('Where they go', '', subtitles.mode, ['embed', 'sidecar'],
      (value) => set({ subtitles: { mode: value } }), (value) => (value === 'embed' ? 'In the video' : 'Separate file')),
    selectRow('Format', '', subtitles.format, ['srt', 'vtt', 'ass'],
      (value) => set({ subtitles: { format: value } }), (value) => value.toUpperCase()),
    switchRow('Include auto captions', 'When the site has them', subtitles.auto,
      (value) => set({ subtitles: { auto: value } }))
  ]))

  root.append(group('After the download', [
    switchRow('Embed the thumbnail', 'Cover art inside the file', settings.embedThumbnail,
      (value) => set({ embedThumbnail: value })),
    switchRow('Embed metadata', 'Title, artist and date', settings.embedMetadata,
      (value) => set({ embedMetadata: value })),
    switchRow('Embed chapters', 'When the site gives them', settings.embedChapters,
      (value) => set({ embedChapters: value })),
    switchRow('Remove sponsor parts', 'Uses SponsorBlock segments', (settings.sponsorBlock || []).length > 0,
      (value) => set({ sponsorBlock: value ? ['sponsor', 'selfpromo'] : [] }))
  ]))

  root.append(group('Network', [
    selectRow('Retries', 'Tries before a download fails', settings.retries, [0, 1, 2, 3, 5],
      (value) => set({ retries: Number(value) }), (value) => String(value)),
    selectRow('Parts at once', 'Fewer is gentler on the site', settings.fragmentConcurrency, [1, 2, 4, 8, 16],
      (value) => set({ fragmentConcurrency: Number(value) }), (value) => String(value)),
    textRow('Speed limit in KB', 'Empty means no limit', settings.rateLimitKbps || '',
      (value) => set({ rateLimitKbps: Number(value) || 0 }), 'No limit'),
    textRow('Proxy', 'For example socks5://127.0.0.1:1080', settings.proxy,
      (value) => set({ proxy: value.trim() }), 'None')
  ]))

  const cookies = settings.cookies || {}
  root.append(group('Cookies', [
    selectRow('Signed-in session', 'Needed for private or age-restricted videos', cookies.source,
      ['off', 'chrome', 'edge', 'firefox', 'brave', 'opera', 'file'], (value) => set({ cookies: { source: value } }), cookieLabel),
    row('Cookie file', cookies.file || 'Only used when the session is set to Cookie file', [
      button('Choose', {
        onClick: () => act('choose-file', { key: 'cookies.file', title: 'Choose a cookie file' })
      })
    ])
  ]))

  const update = state.engineUpdate || { state: 'idle' }
  const updating = update.state === 'updating'
  const waiting = update.state === 'waiting'
  const fromDownload = Boolean(binaries.downloaded)

  root.append(group('Engine', [
    textRow('yt-dlp', 'Empty uses the copy inside the app', settings.ytdlpPath,
      (value) => set({ ytdlpPath: value.trim() }), 'Automatic'),
    textRow('ffmpeg', 'Empty finds it on the PATH', settings.ffmpegPath,
      (value) => set({ ffmpegPath: value.trim() }), 'Automatic'),
    row('Found now', engineText(binaries, update), []),
    row('Update engine', 'Sites change, and a newer yt-dlp keeps them working. The copy inside the app is never touched.', [
      button(updating ? 'Updating…' : waiting ? 'Waiting for the queue' : 'Update now',
        { disabled: updating || waiting, onClick: () => act('update-engine') }),
      fromDownload
        ? button('Use bundled', { variant: 'quiet', onClick: () => act('use-bundled-engine') })
        : null
    ]),
    selectRow('Update channel', 'Nightly builds fix a broken site first, and break more often',
      settings.engineChannel || 'stable', ['stable', 'nightly'],
      (value) => set({ engineChannel: value }),
      (value) => (value === 'nightly' ? 'Nightly' : 'Stable')),
    switchRow('Update the engine automatically',
      'Checked each time VidSink opens, and installed when the queue is empty',
      settings.autoUpdateEngine !== false, (value) => set({ autoUpdateEngine: value }))
  ]))

  root.append(group('This computer', [
    selectRow('Appearance', '', settings.appearance, ['system', 'light', 'dark'],
      (value) => set({ appearance: value }), (value) => (value === 'system' ? 'Follow the system' : value === 'light' ? 'Light' : 'Dark')),
    switchRow('Open at login', 'Start VidSink with the computer', settings.launchAtLogin,
      (value) => set({ launchAtLogin: value })),
    switchRow('Drop panel', 'A small window that takes a dropped link', settings.dropPanel,
      (value) => set({ dropPanel: value })),
    switchRow('Keep running when closed', 'The tray icon stays', settings.closeToTray,
      (value) => set({ closeToTray: value })),
    switchRow('Tell me when a download finishes', '', settings.notifyOnFinish,
      (value) => set({ notifyOnFinish: value }))
  ]))

  root.append(el('div', { class: 'rowline', style: 'padding:0 4px' }, [
    el('span', { class: 'meta', text: `VidSink ${state.version || ''} · ${state.platform || ''}` }),
    el('span', { class: 'spacer' }),
    button('Quit VidSink', { variant: 'quiet', onClick: () => act('quit') })
  ]))

  return { node: root }
}

function group(title, rows) {
  return el('div', {}, [
    el('div', { class: 'section-head' }, [el('span', { text: title })]),
    el('div', { class: 'group-wrap' }, rows)
  ])
}

function row(label, description, controls) {
  return el('div', { class: 'setting-row' }, [
    el('div', { class: 'label' }, [
      el('b', { text: label }),
      description ? el('span', { text: description }) : null
    ]),
    el('div', { class: 'rowline' }, controls)
  ])
}

function textRow(label, description, value, onCommit, placeholder = '') {
  const input = el('input', {
    class: 'input',
    value: value ?? '',
    placeholder,
    spellcheck: 'false',
    onchange: (event) => onCommit(event.target.value)
  })
  return row(label, description, [input])
}

function switchRow(label, description, checked, onChange) {
  return row(label, description, [switchControl(Boolean(checked), onChange)])
}

function selectRow(label, description, value, options, onChange, labelFor = String) {
  const select = el('select', {
    class: 'select',
    onchange: (event) => onChange(event.target.value)
  }, options.map((option) => el('option', {
    value: String(option),
    text: labelFor(option),
    selected: String(option) === String(value)
  })))
  return row(label, description, [select])
}

function engineText(binaries, update = {}) {
  const name = (file) => (file ? file.split(/[\\/]/).pop() : null)
  const labels = { bundled: 'inside the app', downloaded: 'downloaded', settings: 'set in Settings', path: 'on the PATH' }
  const engine = binaries.ytdlp
    ? `yt-dlp ${binaries.version || name(binaries.ytdlp)} · ${labels[binaries.source] || 'found'}`
    : 'yt-dlp not found'
  return el('span', { class: 'meta rowline', style: 'gap:6px' }, [
    icon(binaries.ytdlp ? 'check' : 'alert', 13),
    el('span', { text: engine }),
    el('span', { text: '·' }),
    icon(binaries.ffmpeg ? 'check' : 'alert', 13),
    el('span', { text: binaries.ffmpeg ? 'ffmpeg ready' : 'ffmpeg not found' }),
    update.state === 'failed' && update.error ? el('span', { text: `· ${update.error}` }) : null
  ])
}

function codecLabel(value) {
  const labels = { any: 'Any codec', h264: 'H.264', h265: 'HEVC', av1: 'AV1', vp9: 'VP9' }
  return labels[value] || value
}

function cookieLabel(value) {
  const labels = { off: 'None', chrome: 'Chrome', edge: 'Edge', firefox: 'Firefox', brave: 'Brave', opera: 'Opera', file: 'Cookie file' }
  return labels[value] || value
}
