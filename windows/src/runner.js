// Downloads one item at a time. Spawns yt-dlp with no shell, reads its lines, moves the
// finished file out of the temp folder. Pause and cancel kill the process; the temp folder
// stays so a resume continues the same file.

import { spawn } from 'node:child_process'
import fs from 'node:fs'
import path from 'node:path'
import { buildPlan, downloadArgs, probeArgs } from './core/args.js'
import { consumeLine } from './core/progress.js'

export class StopError extends Error {
  constructor(reason) {
    super(reason)
    this.stopped = true
  }
}

/** One probe request. Resolves with the parsed yt-dlp document. */
export function probeURL({ url, settings, binaries, playlist = true, timeout = 60000 }) {
  return new Promise((resolve, reject) => {
    if (!binaries?.ytdlp) {
      reject(new Error('yt-dlp was not found. Set its path in Settings'))
      return
    }
    const child = spawn(binaries.ytdlp, probeArgs({ url, settings, binaries, flat: true, playlist }), {
      windowsHide: true
    })
    let out = ''
    let err = ''
    const timer = setTimeout(() => {
      killTree(child)
      reject(new Error('The engine took too long to answer'))
    }, timeout)

    child.stdout.on('data', (chunk) => { out += chunk })
    child.stderr.on('data', (chunk) => { err += chunk })
    child.on('error', (error) => {
      clearTimeout(timer)
      reject(error)
    })
    child.on('close', (code) => {
      clearTimeout(timer)
      if (code !== 0) {
        reject(new Error(firstError(err) || 'The engine could not read this link'))
        return
      }
      try {
        resolve(JSON.parse(out))
      } catch {
        reject(new Error('The engine sent unreadable data'))
      }
    })
  })
}

export class Runner {
  constructor({ getSettings, getBinaries, tempRoot, onProgress, logFile = null }) {
    this.getSettings = getSettings
    this.getBinaries = getBinaries
    this.tempRoot = tempRoot
    this.onProgress = onProgress
    this.logFile = logFile
    this.active = new Map()
  }

  /** One failed download in a plain text log, so a failure leaves the reason on disk. */
  logFailure(item, args, message, stderr = '') {
    if (!this.logFile) return
    try {
      const binary = this.getBinaries()?.ytdlp || 'yt-dlp'
      const lines = [
        `--- ${new Date().toISOString()} ${item.title || ''}`.trimEnd(),
        `url: ${item.url}`,
        `engine: ${binary}`,
        `command: ${[binary, ...args].map(quoteArg).join(' ')}`,
        `error: ${message}`,
        stderr.trim() ? `stderr:\n${stderr.trim()}` : ''
      ].filter(Boolean)
      appendLog(this.logFile(), `${lines.join('\n')}\n\n`)
    } catch {
      // A log must never stop a download.
    }
  }

  isActive(id) {
    return this.active.has(id)
  }

  /** Runs to the end, or throws. `paused` and `canceled` results are left to the caller. */
  execute(item) {
    const settings = this.getSettings()
    const binaries = this.getBinaries()
    const tempDir = path.join(this.tempRoot(), item.id)
    fs.mkdirSync(tempDir, { recursive: true })
    const destination = item.destination || settings.outputFolder
    if (!destination) throw new Error('Choose a folder for the download')

    const plan = buildPlan({
      settings,
      url: item.url,
      title: item.title,
      audioOnly: item.audioOnly,
      height: item.height,
      playlistItems: item.playlistItems
    })
    const args = downloadArgs(plan, { settings, binaries, tempDir })

    return new Promise((resolve, reject) => {
      if (!binaries?.ytdlp) {
        reject(new Error('yt-dlp was not found. Set its path in Settings'))
        return
      }
      // The output path is absolute and inside the temp folder. The working folder is still set
      // here, so a stray relative path can never land in the app's folder.
      const child = spawn(binaries.ytdlp, args, { windowsHide: true, cwd: tempDir })
      const files = []
      const entry = { child, files, stopReason: null, stderr: '' }
      this.active.set(item.id, entry)
      let perFile = { percent: 0, bytesDownloaded: 0, bytesTotal: null, speedBps: 0, etaSeconds: null }
      let index = 1
      let count = item.entryCount || 1

      const handle = (line) => {
        const event = consumeLine(line)
        if (!event) return
        if (event.kind === 'progress') {
          const progress = event.progress
          if (progress.playlistIndex) index = progress.playlistIndex
          if (progress.playlistCount) count = progress.playlistCount
          const percent = progress.bytesTotal
            ? Math.min(100, (progress.bytesDownloaded / progress.bytesTotal) * 100)
            : perFile.percent
          perFile = {
            percent,
            bytesDownloaded: progress.bytesDownloaded,
            bytesTotal: progress.bytesTotal,
            speedBps: progress.speedBps,
            etaSeconds: progress.etaSeconds
          }
          const overall = count > 1 ? ((index - 1) + percent / 100) / count * 100 : percent
          this.onProgress?.(item.id, {
            state: 'downloading',
            progress: Number.isFinite(overall) ? Number(overall.toFixed(1)) : 0,
            bytesDownloaded: perFile.bytesDownloaded,
            bytesTotal: isFinite(perFile.bytesTotal) ? perFile.bytesTotal : null,
            speedBps: perFile.speedBps,
            etaSeconds: perFile.etaSeconds,
            playlistIndex: count > 1 ? index : null,
            playlistCount: count > 1 ? count : null
          })
          return
        }
        if (event.kind === 'phase') {
          this.onProgress?.(item.id, { state: event.phase === 'download' ? 'downloading' : 'postprocessing' })
          return
        }
        if (event.kind === 'file') {
          files.push(event.path)
        }
      }

      readLines(child.stdout, handle)
      child.stderr.on('data', (chunk) => { entry.stderr = (entry.stderr + chunk).slice(-8000) })

      child.on('error', (error) => {
        this.active.delete(item.id)
        this.logFailure(item, args, error.message, entry.stderr)
        reject(error)
      })

      child.on('close', (code) => {
        this.active.delete(item.id)
        if (entry.stopReason) {
          reject(new StopError(entry.stopReason))
          return
        }
        if (code !== 0) {
          const message = firstError(entry.stderr) || 'The download failed'
          this.logFailure(item, args, message, entry.stderr)
          reject(new Error(message))
          return
        }
        try {
          const moved = moveFiles(files, tempDir, destination)
          if (!moved.length) {
            this.logFailure(item, args, 'The download finished but no file arrived', entry.stderr)
            reject(new Error('The download finished but no file arrived'))
            return
          }
          for (const file of moved) this.registerFile?.(item, file)
          resolve({ files: moved, folder: folderOf(moved[0]), tempDir })
        } catch (error) {
          this.logFailure(item, args, error.message, entry.stderr)
          reject(error)
        }
      })
    })
  }

  pause(id) {
    const entry = this.active.get(id)
    if (!entry) return false
    entry.stopReason = 'paused'
    killTree(entry.child)
    return true
  }

  cancel(id) {
    const entry = this.active.get(id)
    if (entry) {
      entry.stopReason = 'canceled'
      killTree(entry.child)
    }
    fs.rmSync(path.join(this.tempRoot(), id), { recursive: true, force: true })
    return Boolean(entry)
  }

  removeTemp(id) {
    fs.rmSync(path.join(this.tempRoot(), id), { recursive: true, force: true })
  }
}

/** yt-dlp may print a progress block without newlines, so split on \r as well. */
function readLines(stream, onLine) {
  let buffer = ''
  stream.on('data', (chunk) => {
    buffer += chunk.toString()
    const parts = buffer.split(/\r?\n|\r/)
    buffer = parts.pop() || ''
    for (const part of parts) if (part.trim()) onLine(part)
  })
  stream.on('end', () => {
    if (buffer.trim()) onLine(buffer)
    buffer = ''
  })
}

/**
 * The real path when the file is there, so a temp folder that is a symlink still matches: on macOS
 * `/var/folders/...` comes back from the engine as `/private/var/folders/...`.
 */
function realPath(file) {
  try {
    return fs.realpathSync.native(file)
  } catch {
    return path.resolve(file)
  }
}

/** Windows ignores the case of a path, so `C:\Users` and `c:\users` are the same file. */
function samePath(one, other) {
  const left = path.resolve(one)
  const right = path.resolve(other)
  return process.platform === 'win32'
    ? left.toLowerCase() === right.toLowerCase()
    : left === right
}

export function moveFiles(files, tempDir, destination) {
  const moved = []
  fs.mkdirSync(destination, { recursive: true })
  const base = realPath(tempDir)
  for (const file of files) {
    if (!fs.existsSync(file) || !fs.statSync(file).isFile()) continue
    const relative = path.relative(base, realPath(file))
    // Outside the temp folder, or on another drive (Windows), only the name is safe to keep.
    const safe = relative && !relative.startsWith('..') && !path.isAbsolute(relative)
    const target = path.join(destination, safe ? relative : path.basename(file))
    if (samePath(target, file)) {
      moved.push(target)
      continue
    }
    fs.mkdirSync(path.dirname(target), { recursive: true })
    try {
      fs.renameSync(file, target)
    } catch {
      fs.copyFileSync(file, target)
      fs.rmSync(file, { force: true })
    }
    moved.push(target)
  }
  return moved
}

export function folderOf(file) {
  return path.dirname(file)
}

export function killTree(child) {
  if (!child || child.killed) return
  try {
    if (process.platform === 'win32' && child.pid) {
      spawn('taskkill', ['/pid', String(child.pid), '/T', '/F'], { windowsHide: true, stdio: 'ignore' })
    } else {
      child.kill('SIGTERM')
      setTimeout(() => { if (!child.killed) child.kill('SIGKILL') }, 2500).unref?.()
    }
  } catch {
    // The process is already gone.
  }
}

/** Adds quotes only where a person would need them to read a command. */
function quoteArg(value) {
  const text = String(value)
  return /[\s"]/.test(text) ? `"${text.replace(/"/g, '\\"')}"` : text
}

/** Appends one block and keeps the file small: the last 200 KB stay, newest at the end. */
function appendLog(file, text) {
  const limit = 200 * 1024
  let current = ''
  try {
    if (fs.statSync(file).size > limit) current = fs.readFileSync(file, 'utf8')
  } catch {
    // The file does not exist yet.
  }
  fs.mkdirSync(path.dirname(file), { recursive: true })
  const next = `${current}${text}`
  fs.writeFileSync(file, next.length > limit ? next.slice(next.length - limit) : next)
}

export function firstError(text) {
  const lines = String(text || '').split(/\r?\n/).map((line) => line.trim()).filter(Boolean)
  const error = lines.find((line) => line.startsWith('ERROR:'))
  const source = (error || lines[lines.length - 1] || '').replace(/^ERROR:\s*/, '')
  return source.slice(0, 300)
}
