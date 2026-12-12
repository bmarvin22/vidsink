// The one place the interface keeps its own small state. Screens read it and ask for changes.

export const view = {
  state: null,
  screen: 'downloads',
  url: '',
  probeError: null,
  busy: false,
  height: 'best',
  audioOnly: false,
  picker: null,
  pickerURL: null,
  libraryTab: 'library',
  filter: 'all',
  sort: 'newest',
  query: '',
  queueQuery: ''
}

const listeners = new Set()

export function subscribe(listener) {
  listeners.add(listener)
  return () => listeners.delete(listener)
}

export function setView(patch) {
  Object.assign(view, patch)
  for (const listener of listeners) listener()
}

export function notify() {
  for (const listener of listeners) listener()
}

export const act = (type, payload) => window.vidsink.action(type, payload)

export function screenKey(state) {
  const items = (state.items || []).map((item) => `${item.id}:${item.state}:${item.priority}`).join(',')
  const settings = JSON.stringify(state.settings || {})
  return [
    items,
    (state.library || []).length,
    (state.history || []).length,
    state.probe?.url || '',
    view.screen,
    view.libraryTab,
    view.filter,
    view.sort,
    view.query,
    view.queueQuery,
    view.height,
    view.audioOnly,
    view.busy,
    state.engineUpdate?.state || '',
    state.engineUpdate?.error || '',
    view.probeError || '',
    view.picker?.url || '',
    settings
  ].join('|')
}
