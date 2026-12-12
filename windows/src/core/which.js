// Finds an executable without a shell. Works the same on Windows, Linux and macOS.

import fs from 'node:fs'
import path from 'node:path'
import os from 'node:os'

export function pathDirs(env = process.env, platform = process.platform) {
  const raw = env.PATH || env.Path || ''
  const sep = platform === 'win32' ? ';' : ':'
  return raw.split(sep).filter(Boolean)
}

export function extraDirs({ platform = process.platform, env = process.env } = {}) {
  const home = env.HOME || env.USERPROFILE || os.homedir()
  if (platform === 'win32') {
    const local = env.LOCALAPPDATA || path.join(home, 'AppData', 'Local')
    const roaming = env.APPDATA || path.join(home, 'AppData', 'Roaming')
    return [
      path.join(local, 'VidSink', 'bin'),
      path.join(roaming, 'VidSink', 'bin'),
      path.join(local, 'Microsoft', 'WinGet', 'Links'),
      path.join(home, 'scoop', 'shims'),
      'C:\\Program Files\\ffmpeg\\bin'
    ]
  }
  return [
    path.join(home, '.local', 'bin'),
    path.join(home, '.local', 'share', 'VidSink', 'bin'),
    '/usr/local/bin',
    '/usr/bin',
    '/snap/bin',
    '/var/lib/flatpak/exports/bin'
  ]
}

export function isExecutable(file, platform = process.platform) {
  try {
    const stat = fs.statSync(file)
    if (!stat.isFile()) return false
    if (platform === 'win32') return true
    fs.accessSync(file, fs.constants.X_OK)
    return true
  } catch {
    return false
  }
}

/** Absolute path of `name`, or null. `name` may already be an absolute path. */
export function which(name, { env = process.env, platform = process.platform, dirs = [] } = {}) {
  if (!name) return null
  if (path.isAbsolute(name) || name.includes('/') || name.includes('\\')) {
    return isExecutable(name, platform) ? name : null
  }
  const extensions = platform === 'win32'
    ? (env.PATHEXT || '.EXE;.CMD;.BAT').split(';').filter(Boolean)
    : ['']
  for (const dir of [...dirs, ...pathDirs(env, platform), ...extraDirs({ platform, env })]) {
    for (const extension of extensions) {
      const candidate = path.join(dir, name + extension)
      if (isExecutable(candidate, platform)) return candidate
    }
  }
  return null
}

export function findBinaries(settings = {}, options = {}) {
  const ytdlp = which(settings.ytdlpPath || 'yt-dlp', options)
    || which('yt-dlp.exe', options)
    || which('yt-dlp', options)
  const ffmpeg = which(settings.ffmpegPath || 'ffmpeg', options)
    || which('ffmpeg.exe', options)
    || which('ffmpeg', options)
  return { ytdlp, ffmpeg }
}
