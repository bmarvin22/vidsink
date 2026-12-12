// The engine swap: fetch and verify a build, then hold it until no download is running.
// Plain node here: the caller passes `fetch` and the temp folder, so the tests can use this too.

import fs from 'node:fs'
import path from 'node:path'

import { downloadURL, isNewer, releaseURL, versionFromReleaseJSON } from './core/update.js'

const POLL_MS = 15 * 1000
const WAIT_MS = 15 * 60 * 1000
const API_TIMEOUT_MS = 20 * 1000

/**
 * The version of the latest release, before any build is downloaded.
 * Throws when GitHub cannot be read: no network, a rate limit, or an answer without a version.
 */
export async function fetchLatestVersion(channel, { fetch: fetchImpl, timeoutMs = API_TIMEOUT_MS }) {
  const response = await fetchImpl(releaseURL(channel), {
    redirect: 'follow',
    headers: {
      'User-Agent': 'VidSink',
      Accept: 'application/vnd.github+json'
    },
    signal: AbortSignal.timeout(timeoutMs)
  })
  if (!response.ok) throw new Error(`GitHub answered ${response.status}.`)
  const version = versionFromReleaseJSON(await response.text())
  if (!version) throw new Error('GitHub did not name a version.')
  return version
}

/**
 * The whole check in one place, so a test can count the downloads: read the version first, fetch
 * the 37 MB build only when it is later than the one in use. A start with no working engine
 * skips the question and downloads, so a broken install can repair itself.
 *
 * status: `current` (nothing to do), `quiet` (GitHub gave no answer on an automatic start),
 * `fetched` (a verified build waits in `staged`).
 */
export async function planEngineUpdate({
  channel = 'stable',
  current = null,
  quiet = false,
  fetchJSON,
  fetchBinary,
  versionOf,
  tempDir
}) {
  let latest = null
  if (current) {
    try {
      latest = await fetchLatestVersion(channel, { fetch: fetchJSON })
    } catch (error) {
      if (quiet) return { status: 'quiet', latest: null, version: current, error }
      throw error
    }
    if (!isNewer(latest, current)) return { status: 'current', latest, version: current }
  }
  const { staged, version } = await fetchEngine(channel, { versionOf, tempDir, fetch: fetchBinary })
  return { status: 'fetched', latest, staged, version }
}

/**
 * Fetches the latest build for this platform and checks that it answers with a version.
 * Nothing is swapped. An error page, a proxy message or a half download throws here.
 */
export async function fetchEngine(channel, { versionOf, tempDir, fetch: fetchImpl }) {
  const url = downloadURL(process.platform, process.arch, channel)
  const response = await fetchImpl(url, { redirect: 'follow', headers: { 'User-Agent': 'VidSink' } })
  if (!response.ok) throw new Error(`The site answered ${response.status}.`)
  const bytes = Buffer.from(await response.arrayBuffer())
  if (bytes.length < 1024) throw new Error('The file that came back was empty.')
  const staged = path.join(tempDir, `vidsink-engine-${Date.now()}`)
  fs.writeFileSync(staged, bytes)
  if (process.platform !== 'win32') fs.chmodSync(staged, 0o755)
  const version = versionOf(staged)
  if (!version) {
    fs.rmSync(staged, { force: true })
    throw new Error('The new engine did not run.')
  }
  return { staged, version }
}

/**
 * Holds a verified build until `busy()` is false, then calls `install(file)`.
 * After `waitMs` with no quiet moment it keeps the old engine; the next start tries again.
 * Returns a stop function that also deletes the held file.
 */
export function holdUntilQuiet({
  staged,
  busy,
  install,
  onWaiting = null,
  onGiveUp = null,
  onFail = null,
  pollMs = POLL_MS,
  waitMs = WAIT_MS
}) {
  let held = staged
  const deadline = Date.now() + waitMs
  const tick = () => {
    if (busy() && Date.now() < deadline) return
    clearInterval(timer)
    const file = held
    held = null
    if (!file) return
    if (busy()) {
      fs.rmSync(file, { force: true })
      onGiveUp?.()
      return
    }
    try {
      install(file)
    } catch (error) {
      onFail?.(error)
    } finally {
      fs.rmSync(file, { force: true })
    }
  }
  const timer = setInterval(tick, pollMs)
  // A timer must not keep a closed app alive.
  timer.unref?.()
  onWaiting?.()
  return function stop() {
    clearInterval(timer)
    if (held) fs.rmSync(held, { force: true })
    held = null
  }
}
