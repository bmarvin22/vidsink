// Engine updates: which build to fetch, how versions compare, and which copy runs.
// Plain functions only, so the tests and the interface use them without Electron.

export const ENGINE_CHANNELS = { stable: 'yt-dlp/yt-dlp', nightly: 'yt-dlp/yt-dlp-nightly-builds' }

/** The file yt-dlp publishes for this platform and CPU. The nightly repo uses the same names. */
export function assetName(platform, arch = 'x64') {
  if (platform === 'win32') return 'yt-dlp.exe'
  // One universal build covers Apple silicon and Intel.
  if (platform === 'darwin') return 'yt-dlp_macos'
  return arch === 'arm64' ? 'yt-dlp_linux_aarch64' : 'yt-dlp_linux'
}

/** The name of the engine on disk. The download keeps its own name; the copy we run does not. */
export function engineFileName(platform = process.platform) {
  return platform === 'win32' ? 'yt-dlp.exe' : 'yt-dlp'
}

export function downloadURL(platform, arch, channel = 'stable') {
  const repo = ENGINE_CHANNELS[channel] || ENGINE_CHANNELS.stable
  return `https://github.com/${repo}/releases/latest/download/${assetName(platform, arch)}`
}

/** The release answer that names the version. It is about 50 KB; the build is 37 MB. */
export function releaseURL(channel = 'stable') {
  const repo = ENGINE_CHANNELS[channel] || ENGINE_CHANNELS.stable
  return `https://api.github.com/repos/${repo}/releases/latest`
}

/**
 * The version from a release answer, or null. A rate-limit message has no `tag_name`, and an
 * error page is not JSON at all, so both give null and the caller downloads nothing.
 */
export function versionFromReleaseJSON(text) {
  try {
    const data = JSON.parse(text)
    if (!data || typeof data.tag_name !== 'string') return null
    return normalisedVersion(data.tag_name)
  } catch {
    return null
  }
}

/**
 * `yt-dlp --version` prints `2026.12.11`, and a nightly adds the time: `2026.12.11.123456`.
 * An error page or a half download gives null, which stops the install.
 */
export function normalisedVersion(text) {
  if (typeof text !== 'string') return null
  const line = (text.split(/\r?\n/, 1)[0] || '').trim()
  const token = line.replace(/^yt-dlp(?: version)?\s+/i, '').split(/\s+/)[0] || ''
  return /^\d+(\.\d+)+$/.test(token) ? token : null
}

/** True when `candidate` is a later build. A missing part counts as zero, so a nightly wins. */
export function isNewer(candidate, current) {
  if (!candidate || !current) return false
  const left = String(candidate).split('.').map((part) => Number(part) || 0)
  const right = String(current).split('.').map((part) => Number(part) || 0)
  for (let index = 0; index < Math.max(left.length, right.length); index += 1) {
    const one = left[index] ?? 0
    const two = right[index] ?? 0
    if (one !== two) return one > two
  }
  return false
}

/**
 * A start always checks, unless the person turned it off. A recent check is not a reason to skip:
 * a site can break between two launches on the same day.
 */
export function shouldCheckOnStart(settings = {}) {
  return settings.autoUpdateEngine !== false
}

/**
 * What to do with a build that was fetched and verified:
 * `skip` when it is not newer, `wait` while a download runs (no file may change under it),
 * `install` when the queue is quiet.
 */
export function installDecision({ current = null, version = null, busy = false } = {}) {
  if (!version) return 'skip'
  if (current && !isNewer(version, current)) return 'skip'
  return busy ? 'wait' : 'install'
}

/**
 * The engine to run: the downloaded copy only when it is newer than the one inside the app,
 * so a later app update that carries a newer engine is never shadowed by an old download.
 * `versionOf` is called at most twice, and returns null for a file that does not run.
 */
export function preferredEngine({ bundled = null, downloaded = null, versionOf = () => null } = {}) {
  if (!downloaded) return bundled
  if (!bundled) return downloaded
  const candidate = versionOf(downloaded)
  const current = versionOf(bundled)
  // A copy that cannot answer with a version is not trusted.
  if (!candidate || !current) return bundled
  return isNewer(candidate, current) ? downloaded : bundled
}
