import test from 'node:test'
import assert from 'node:assert/strict'
import fs from 'node:fs'
import os from 'node:os'
import path from 'node:path'

import { isNewer, releaseURL, versionFromReleaseJSON } from '../src/core/update.js'
import { fetchLatestVersion, planEngineUpdate } from '../src/engine-update.js'

const release = (tag) => JSON.stringify({ tag_name: tag, assets: [] })

/** A stand-in for a GitHub answer: only `ok`, `status` and `text` are used by the version read. */
const jsonAnswer = (text, { ok = true, status = 200 } = {}) => ({
  ok,
  status,
  text: async () => text
})

/** A stand-in for the build itself. Any bytes above 1 KB are enough; `versionOf` reads the rest. */
const binaryAnswer = () => ({
  ok: true,
  status: 200,
  arrayBuffer: async () => new Uint8Array(4096)
})

test('the version address follows the channel', () => {
  assert.equal(releaseURL('stable'), 'https://api.github.com/repos/yt-dlp/yt-dlp/releases/latest')
  assert.equal(
    releaseURL('nightly'),
    'https://api.github.com/repos/yt-dlp/yt-dlp-nightly-builds/releases/latest'
  )
})

test('a release answer names the version', () => {
  assert.equal(versionFromReleaseJSON(release('2026.12.11')), '2026.12.11')
  assert.equal(versionFromReleaseJSON(release('2026.12.11.153045')), '2026.12.11.153045')
})

test('a rate limit message or an error page is not a version', () => {
  assert.equal(versionFromReleaseJSON(JSON.stringify({ message: 'API rate limit exceeded' })), null)
  assert.equal(versionFromReleaseJSON('<html>Not found</html>'), null)
  assert.equal(versionFromReleaseJSON(release('latest')), null)
})

test('the latest version is read without the build', async () => {
  let asked = null
  const version = await fetchLatestVersion('stable', {
    fetch: async (url, options) => {
      asked = { url, accept: options.headers.Accept }
      return jsonAnswer(release('2026.12.11'))
    }
  })
  assert.equal(version, '2026.12.11')
  assert.match(asked.url, /api\.github\.com/)
  assert.equal(asked.accept, 'application/vnd.github+json')
})

test('a refused answer throws, so nothing is downloaded', async () => {
  await assert.rejects(
    fetchLatestVersion('stable', {
      fetch: async () => jsonAnswer(JSON.stringify({ message: 'rate limit' }), { ok: false, status: 403 })
    }),
    /403/
  )
})

/** A start whose latest version equals the one in use must not touch the 37 MB file. */
test('an up to date start downloads nothing', async () => {
  let downloads = 0
  const plan = await planEngineUpdate({
    channel: 'stable',
    current: '2026.12.11',
    quiet: true,
    fetchJSON: async () => jsonAnswer(release('2026.12.11')),
    fetchBinary: async () => {
      downloads += 1
      return binaryAnswer()
    },
    versionOf: () => '2026.12.11',
    tempDir: os.tmpdir()
  })
  assert.equal(plan.status, 'current')
  assert.equal(downloads, 0)
})

test('a newer version downloads the build once', async () => {
  let downloads = 0
  const plan = await planEngineUpdate({
    channel: 'stable',
    current: '2026.12.10',
    quiet: true,
    fetchJSON: async () => jsonAnswer(release('2026.12.11')),
    fetchBinary: async () => {
      downloads += 1
      return binaryAnswer()
    },
    versionOf: () => '2026.12.11',
    tempDir: os.tmpdir()
  })
  assert.equal(plan.status, 'fetched')
  assert.equal(plan.version, '2026.12.11')
  assert.equal(downloads, 1)
  fs.rmSync(plan.staged, { force: true })
})

test('an automatic start with no answer from GitHub downloads nothing', async () => {
  let downloads = 0
  const plan = await planEngineUpdate({
    channel: 'stable',
    current: '2026.12.11',
    quiet: true,
    fetchJSON: async () => jsonAnswer(JSON.stringify({ message: 'rate limit' }), { ok: false, status: 403 }),
    fetchBinary: async () => {
      downloads += 1
      return binaryAnswer()
    },
    versionOf: () => '2026.12.11',
    tempDir: os.tmpdir()
  })
  assert.equal(plan.status, 'quiet')
  assert.equal(downloads, 0)
})

test('the button reports a refused answer instead of downloading', async () => {
  await assert.rejects(
    planEngineUpdate({
      channel: 'stable',
      current: '2026.12.11',
      quiet: false,
      fetchJSON: async () => jsonAnswer(JSON.stringify({ message: 'rate limit' }), { ok: false, status: 403 }),
      fetchBinary: async () => binaryAnswer(),
      versionOf: () => '2026.12.11',
      tempDir: os.tmpdir()
    }),
    /403/
  )
})

/** No working engine: the app repairs itself without asking GitHub anything. */
test('a missing engine downloads without a version check', async () => {
  let lookups = 0
  let downloads = 0
  const plan = await planEngineUpdate({
    channel: 'stable',
    current: null,
    quiet: true,
    fetchJSON: async () => {
      lookups += 1
      return jsonAnswer(release('2026.12.11'))
    },
    fetchBinary: async () => {
      downloads += 1
      return binaryAnswer()
    },
    versionOf: () => '2026.12.11',
    tempDir: os.tmpdir()
  })
  assert.equal(plan.status, 'fetched')
  assert.equal(lookups, 0)
  assert.equal(downloads, 1)
  fs.rmSync(plan.staged, { force: true })
})

test('a nightly of the same day counts as newer', () => {
  assert.equal(isNewer('2026.12.11.153045', '2026.12.11'), true)
  assert.equal(isNewer('2026.12.11', '2026.12.11.153045'), false)
})
