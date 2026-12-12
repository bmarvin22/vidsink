// Small platform words. The key cap shows Command on a Mac and Ctrl elsewhere.

export const platform = window.vidsink?.platform || 'linux'

export function shortcutLabel(key) {
  return platform === 'darwin' ? `⌘${key}` : `Ctrl ${key}`
}

export function pathSeparator() {
  return platform === 'win32' ? '\\' : '/'
}
