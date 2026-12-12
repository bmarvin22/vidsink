import test from 'node:test'
import assert from 'node:assert/strict'
import fs from 'node:fs'
import os from 'node:os'
import path from 'node:path'

import { buildPlan, downloadArgs, probeArgs, videoSelection, outputTemplate } from '../src/core/args.js'
import { consumeLine, parseProgressJson } from '../src/core/progress.js'
import { parseProbe, heightsOf, qualityChoices, domainOf } from '../src/core/format.js'
import { estimateBytes, estimateText, formatBytes } from '../src/core/estimate.js'
import { loadStore, saveStore, mergeSettings, DEFAULT_SETTINGS, historyToCSV } from '../src/core/store.js'
import { Scheduler } from '../src/core/scheduler.js'
import { which, pathDirs, findBinaries } from '../src/core/which.js'
import { downloadURL, engineFileName, installDecision, isNewer, normalisedVersion, preferredEngine, shouldCheckOnStart } from '../src/core/update.js'
import { holdUntilQuiet } from '../src/engine-update.js'
import { moveFiles, Runner } from '../src/runner.js'
import { thumbnailFallbacks } from '../src/ui/lib.js'

const settings = { ...DEFAULT_SETTINGS, filenameTemplate: '%(title)s.%(ext)s' }

test('a height cap picks a merged stream and a playlist range', () => {
  const plan = buildPlan({ settings, url: 'https://x.test/p', height: 1080, playlistItems: '1-4' })
  assert.equal(plan.selection, 'bv*[height<=1080]+ba/b[height<=1080]')
  const args = downloadArgs(plan, { settings, binaries: {}, tempDir: '/tmp/dn' })
  assert.equal(args[args.indexOf('--playlist-items') + 1], '1-4')
  assert.equal(args[args.indexOf('--merge-output-format') + 1], 'mp4')
  assert.ok(args.includes('--progress-template'))
  assert.equal(args.at(-1), 'https://x.test/p')
})

test('audio only adds the extraction flags and no merge format', () => {
  const plan = buildPlan({ settings, url: 'https://x.test/t', audioOnly: true })
  assert.equal(plan.audioOnly, true)
  assert.equal(plan.selection, 'bestaudio/best')
  const args = downloadArgs(plan, { settings, binaries: {}, tempDir: '/tmp/dn' })
  assert.equal(args[args.indexOf('--audio-format') + 1], 'mp3')
  assert.equal(args[args.indexOf('--audio-quality') + 1], '192K')
  assert.ok(!args.includes('--merge-output-format'))
  assert.ok(args.includes('--write-thumbnail'))
})

test('one link never becomes a playlist by accident', () => {
  const plan = buildPlan({ settings, url: 'https://x.test/v' })
  const args = downloadArgs(plan, { settings, tempDir: '/tmp/dn' })
  assert.ok(args.includes('--no-playlist'))
  assert.ok(!args.includes('--playlist-items'))
  assert.equal(outputTemplate(plan, settings), '%(title)s.%(ext)s')
})

test('a playlist gets its own folder', () => {
  const plan = buildPlan({ settings, url: 'https://x.test/p', playlistItems: '1-2' })
  assert.equal(outputTemplate(plan, settings), '%(playlist_title)s/%(playlist_index)02d - %(title)s.%(ext)s')
})

test('playlist files carry a padded number, so a folder sorts in order', () => {
  const short = buildPlan({ settings, url: 'https://x.test/p', playlistItems: '1-9' })
  assert.ok(outputTemplate(short, settings).startsWith('%(playlist_title)s/%(playlist_index)02d - '))
  const long = buildPlan({ settings, url: 'https://x.test/p', playlistItems: '95-120' })
  assert.ok(outputTemplate(long, settings).startsWith('%(playlist_title)s/%(playlist_index)03d - '))
  assert.ok(!outputTemplate(buildPlan({ settings, url: 'https://x.test/v' }), settings).includes('playlist_index'))
})

test('the numbering switch turns the playlist number off', () => {
  const plain = { ...settings, playlistNumber: false }
  const plan = buildPlan({ settings: plain, url: 'https://x.test/p', playlistItems: '1-4' })
  assert.equal(outputTemplate(plan, plain), '%(playlist_title)s/%(title)s.%(ext)s')
})

test('a codec hint and no cap keep the format simple', () => {
  assert.equal(videoSelection({ height: 'best', codec: 'h264' }), 'bv*[vcodec^=avc1]+ba/b[vcodec^=avc1]')
  assert.equal(videoSelection({ height: 'best' }), 'bv*+ba/b')
})

test('probe args are flat for a playlist and quiet', () => {
  const args = probeArgs({ url: 'https://x.test/p', settings, flat: true })
  assert.ok(args.includes('--flat-playlist'))
  assert.ok(args.includes('-J'))
  assert.equal(args.at(-1), 'https://x.test/p')
})

test('progress lines carry bytes, speed and the playlist position', () => {
  const line = 'PROG {"downloaded_bytes":100,"total_bytes":400,"speed":50,"eta":6,'
    + '"info_dict":{"playlist_index":3,"playlist_count":16}}'
  const event = consumeLine(line)
  assert.equal(event.kind, 'progress')
  assert.equal(event.progress.bytesDownloaded, 100)
  assert.equal(event.progress.bytesTotal, 400)
  assert.equal(event.progress.playlistIndex, 3)
  assert.equal(event.progress.playlistCount, 16)
  assert.equal(parseProgressJson('not json'), null)
})

test('file and phase lines are told apart from notes', () => {
  assert.deepEqual(consumeLine('FILE /tmp/dn/a.mp4'), { kind: 'file', path: '/tmp/dn/a.mp4' })
  assert.deepEqual(consumeLine('[Merger] Merging formats'), { kind: 'phase', phase: 'merge' })
  assert.deepEqual(consumeLine('[ExtractAudio] Destination: a.mp3'), { kind: 'phase', phase: 'postprocess' })
  assert.equal(consumeLine('some text').kind, 'note')
  assert.equal(consumeLine('   '), null)
})

test('a flat playlist keeps entries and has no heights', () => {
  const probe = parseProbe({
    _type: 'playlist',
    title: 'Urakunzwe',
    webpage_url: 'https://music.test/album',
    entries: [
      { id: 'a', title: 'One', url: 'https://music.test/1', duration: 200 },
      { id: 'b', title: 'Two', url: 'https://music.test/2', duration: 210 }
    ]
  })
  assert.equal(probe.isPlaylist, true)
  assert.equal(probe.entryCount, 2)
  assert.equal(probe.entries[1].index, 2)
  assert.equal(probe.heights.length, 0)
  assert.equal(qualityChoices(probe).length, 6)
})

test('a video probe lists heights largest first and the best thumbnail', () => {
  const probe = parseProbe({
    id: 'v', title: 'Clip', duration: 90, webpage_url: 'https://www.test/watch?v=1',
    thumbnails: [{ url: 'small.jpg', width: 120 }, { url: 'big.jpg', width: 1280 }],
    formats: [
      { format_id: '1', height: 1080, ext: 'mp4', vcodec: 'avc1', acodec: 'none' },
      { format_id: '2', height: 2160, ext: 'mp4', vcodec: 'av01', acodec: 'none' },
      { format_id: '3', height: 720, ext: 'mp4', vcodec: 'avc1', acodec: 'none' }
    ]
  })
  assert.deepEqual(probe.heights, [2160, 1080, 720])
  assert.equal(probe.thumbnail, 'big.jpg')
  assert.equal(probe.domain, 'test')
  assert.deepEqual(qualityChoices(probe).map((c) => c.label), ['Best', '2160p', '1080p', '720p'])
  assert.equal(domainOf('nope'), '')
})

test('missing durations still give a size estimate', () => {
  assert.equal(formatBytes(0), '0 MB')
  assert.equal(formatBytes(3_510_000_000), '3.51 GB')
  const bytes = estimateBytes({ entries: [{ duration: 60 }, {}], height: 720 })
  assert.ok(bytes > 60 * 250000)
  assert.equal(
    estimateText({ count: 2, entries: [{ duration: 60 }, { duration: 60 }], height: 'best' }),
    `2 videos · Best quality · about ${formatBytes(estimateBytes({ entries: [{ duration: 60 }, { duration: 60 }], height: 'best' }))}`
  )
  assert.match(estimateText({ count: 1, entries: [{ duration: 60 }], audioOnly: true, audioBitrate: 192 }), /^1 track · 192 kbps/)
})

test('the store survives a round trip and fills missing settings', () => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'vidsink-store-'))
  const file = path.join(dir, 'nested', 'store.json')
  saveStore(file, { settings: { maxConcurrent: 4 }, library: [{ id: 'l1', filePath: '/a.mp4' }], history: [] })
  const loaded = loadStore(file)
  assert.equal(loaded.settings.maxConcurrent, 4)
  assert.equal(loaded.settings.container, 'mp4')
  assert.equal(loaded.library.length, 1)
  assert.equal(loadStore(path.join(dir, 'missing.json')).settings.maxConcurrent, 2)
  const merged = mergeSettings(DEFAULT_SETTINGS, { subtitles: { enabled: true } })
  assert.equal(merged.subtitles.enabled, true)
  assert.equal(merged.subtitles.langs, 'en')
  assert.match(historyToCSV([{ title: 'A "quote"', url: 'u', status: 'completed' }]), /"A ""quote"""/)
  fs.rmSync(dir, { recursive: true, force: true })
})

test('the scheduler keeps the limit and picks the higher priority next', async () => {
  const started = []
  const gates = []
  const scheduler = new Scheduler({
    limit: 2,
    execute: (task) => { started.push(task.id); return new Promise((resolve) => gates.push(resolve)) }
  })
  scheduler.enqueue({ id: 'first', priority: 0, addedAt: 1 })
  scheduler.enqueue({ id: 'second', priority: 0, addedAt: 2 })
  scheduler.enqueue({ id: 'high', priority: 2, addedAt: 3 })
  scheduler.enqueue({ id: 'middle', priority: 1, addedAt: 4 })
  await new Promise((resolve) => setTimeout(resolve, 0))
  assert.deepEqual(started, ['first', 'second'])
  assert.equal(scheduler.activeCount, 2)
  gates[0]()
  await new Promise((resolve) => setTimeout(resolve, 0))
  assert.deepEqual(started, ['first', 'second', 'high'])
  assert.equal(scheduler.dequeue('middle'), true)
  scheduler.stop()
})

test('a missing thumbnail size steps down to a smaller one', () => {
  const smaller = thumbnailFallbacks('https://i.ytimg.com/vi/abc123/maxresdefault.jpg')
  assert.equal(smaller[0], 'https://i.ytimg.com/vi/abc123/sddefault.jpg')
  assert.ok(smaller.includes('https://i.ytimg.com/vi/abc123/default.jpg'))
  assert.deepEqual(thumbnailFallbacks('https://i.ytimg.com/vi/abc123/hqdefault.jpg').at(-1),
    'https://i.ytimg.com/vi/abc123/default.jpg')
  assert.deepEqual(thumbnailFallbacks('https://example.com/a.png'), [])
})

test('the engine inside the package wins over the PATH', () => {
  const bundled = fs.mkdtempSync(path.join(os.tmpdir(), 'vidsink-bundled-'))
  const system = fs.mkdtempSync(path.join(os.tmpdir(), 'vidsink-system-'))
  for (const dir of [bundled, system]) {
    const file = path.join(dir, 'yt-dlp')
    fs.writeFileSync(file, '#!/bin/sh\n')
    fs.chmodSync(file, 0o755)
  }
  const found = findBinaries({}, { env: { PATH: system }, platform: 'linux', dirs: [bundled] })
  assert.equal(found.ytdlp, path.join(bundled, 'yt-dlp'))
  fs.rmSync(bundled, { recursive: true, force: true })
  fs.rmSync(system, { recursive: true, force: true })
})

test('the update URL names the right build for each system', () => {
  assert.equal(downloadURL('win32', 'x64'), 'https://github.com/yt-dlp/yt-dlp/releases/latest/download/yt-dlp.exe')
  assert.equal(downloadURL('darwin', 'arm64'), 'https://github.com/yt-dlp/yt-dlp/releases/latest/download/yt-dlp_macos')
  assert.equal(downloadURL('linux', 'x64'), 'https://github.com/yt-dlp/yt-dlp/releases/latest/download/yt-dlp_linux')
  assert.equal(downloadURL('linux', 'arm64'), 'https://github.com/yt-dlp/yt-dlp/releases/latest/download/yt-dlp_linux_aarch64')
  assert.equal(downloadURL('linux', 'x64', 'nightly'),
    'https://github.com/yt-dlp/yt-dlp-nightly-builds/releases/latest/download/yt-dlp_linux')
  assert.equal(engineFileName('win32'), 'yt-dlp.exe')
  assert.equal(engineFileName('linux'), 'yt-dlp')
})

test('a version is read from the engine output and a web page is not', () => {
  assert.equal(normalisedVersion('2026.12.11\n'), '2026.12.11')
  assert.equal(normalisedVersion('yt-dlp version 2026.12.11'), '2026.12.11')
  assert.equal(normalisedVersion('2026.12.11.123456'), '2026.12.11.123456')
  assert.equal(normalisedVersion('<!DOCTYPE html>\n<html>'), null)
  assert.equal(normalisedVersion(''), null)
  assert.equal(normalisedVersion(undefined), null)
})

test('a later build wins, and a nightly beats the same day', () => {
  assert.equal(isNewer('2026.12.11', '2026.12.10'), true)
  assert.equal(isNewer('2026.12.10', '2026.12.11'), false)
  assert.equal(isNewer('2026.12.11', '2026.12.11'), false)
  assert.equal(isNewer('2026.12.11.123456', '2026.12.11'), true)
  assert.equal(isNewer(null, '2026.12.11'), false)
})

test('a downloaded engine is used only when it is newer than the bundled one', () => {
  const versions = { '/app/bin/yt-dlp': '2026.12.11', '/data/bin/yt-dlp': '2026.12.20' }
  const versionOf = (file) => versions[file] || null
  assert.equal(preferredEngine({ bundled: '/app/bin/yt-dlp', downloaded: '/data/bin/yt-dlp', versionOf }),
    '/data/bin/yt-dlp')
  assert.equal(preferredEngine({
    bundled: '/app/bin/yt-dlp',
    downloaded: '/data/bin/yt-dlp',
    versionOf: (file) => (file === '/data/bin/yt-dlp' ? '2026.12.01' : '2026.12.11')
  }), '/app/bin/yt-dlp')
  assert.equal(preferredEngine({ bundled: '/app/bin/yt-dlp', downloaded: null, versionOf }), '/app/bin/yt-dlp')
  assert.equal(preferredEngine({ bundled: null, downloaded: '/data/bin/yt-dlp', versionOf }), '/data/bin/yt-dlp')
  // A download that does not answer with a version is ignored.
  assert.equal(preferredEngine({ bundled: '/app/bin/yt-dlp', downloaded: '/data/bin/broken', versionOf }),
    '/app/bin/yt-dlp')
  assert.equal(preferredEngine({}), null)
})

// A start check runs while downloads may be in flight: fetch first, swap only when quiet.
test('a newer build waits for a quiet queue before it is swapped in', () => {
  assert.equal(installDecision({ current: '2026.12.10', version: '2026.12.11', busy: true }), 'wait')
  assert.equal(installDecision({ current: '2026.12.10', version: '2026.12.11', busy: false }), 'install')
  // A first install has no current version and still goes in.
  assert.equal(installDecision({ current: null, version: '2026.12.11', busy: false }), 'install')
})

test('a build that is not newer is never installed', () => {
  assert.equal(installDecision({ current: '2026.12.11', version: '2026.12.11', busy: false }), 'skip')
  assert.equal(installDecision({ current: '2026.12.12', version: '2026.12.11', busy: false }), 'skip')
  assert.equal(installDecision({ current: '2026.12.11', version: null }), 'skip')
})

// The weekly limit is gone: a site can break between two launches on the same day.
test('every start checks the engine, and a recent check does not stop it', () => {
  assert.equal(shouldCheckOnStart({ autoUpdateEngine: true, lastEngineCheck: Date.now() }), true)
  assert.equal(shouldCheckOnStart({ lastEngineCheck: Date.now() }), true)
  assert.equal(shouldCheckOnStart({ autoUpdateEngine: false }), false)
})

// The launch check runs while downloads may still be going: the file waits, then swaps.
test('a build held behind a busy queue is never swapped in', async () => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'vidsink-hold-'))
  const file = path.join(dir, 'yt-dlp')
  fs.writeFileSync(file, 'engine')
  let installed = null
  let gaveUp = 0
  let waiting = 0
  holdUntilQuiet({
    staged: file,
    busy: () => true,
    install: (held) => { installed = held },
    onWaiting: () => { waiting += 1 },
    onGiveUp: () => { gaveUp += 1 },
    pollMs: 5,
    waitMs: 10
  })
  await new Promise((resolve) => setTimeout(resolve, 60))
  assert.equal(installed, null)
  assert.equal(gaveUp, 1)
  assert.equal(waiting, 1)
  assert.equal(fs.existsSync(file), false)
  fs.rmSync(dir, { recursive: true, force: true })
})

test('a quiet queue swaps the held build in once', async () => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'vidsink-hold-'))
  const file = path.join(dir, 'yt-dlp')
  fs.writeFileSync(file, 'engine')
  const installed = []
  holdUntilQuiet({
    staged: file,
    busy: () => false,
    install: (held) => installed.push(held),
    pollMs: 5,
    waitMs: 100
  })
  await new Promise((resolve) => setTimeout(resolve, 40))
  assert.deepEqual(installed, [file])
  fs.rmSync(dir, { recursive: true, force: true })
})

test('a failed download leaves its command and reason in the log', async () => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'vidsink-log-'))
  const log = path.join(dir, 'vidsink.log')
  // Node is not yt-dlp: every call fails at once, which is what this test needs.
  const runner = new Runner({
    getSettings: () => settings,
    getBinaries: () => ({ ytdlp: process.execPath }),
    tempRoot: () => path.join(dir, 'temp'),
    logFile: () => log
  })
  await assert.rejects(runner.execute({ id: 'bad', url: 'https://x.test/bad', title: 'Bad link', destination: dir }))
  const text = fs.readFileSync(log, 'utf8')
  assert.match(text, /engine: /)
  assert.match(text, /command: .*--ignore-config/)
  assert.match(text, /url: https:\/\/x\.test\/bad/)
  assert.match(text, /error: /)
  fs.rmSync(dir, { recursive: true, force: true })
})

test('the output path is absolute, so yt-dlp never writes in the app folder', () => {
  const tempDir = path.join(os.tmpdir(), 'vidsink-out')
  const plan = buildPlan({ settings, url: 'https://x.test/v' })
  const args = downloadArgs(plan, { settings, tempDir })
  assert.equal(args[args.indexOf('-o') + 1], path.join(tempDir, '%(title)s.%(ext)s'))
  // `--paths` is ignored when the output is absolute, so it must not be there either.
  assert.ok(!args.includes('--paths'))
  const playlist = buildPlan({ settings, url: 'https://x.test/p', playlistItems: '1-2' })
  const playlistArgs = downloadArgs(playlist, { settings, tempDir })
  assert.equal(
    playlistArgs[playlistArgs.indexOf('-o') + 1],
    path.join(tempDir, '%(playlist_title)s/%(playlist_index)02d - %(title)s.%(ext)s')
  )
})

test('a finished file leaves the temp folder and keeps its playlist folder', () => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'vidsink-move-'))
  const tempDir = path.join(dir, 'temp')
  const destination = path.join(dir, 'out')
  fs.mkdirSync(path.join(tempDir, 'Album'), { recursive: true })
  const file = path.join(tempDir, 'Album', '01 - One.mp4')
  fs.writeFileSync(file, 'video')
  const moved = moveFiles([file], tempDir, destination)
  assert.deepEqual(moved, [path.join(destination, 'Album', '01 - One.mp4')])
  assert.equal(fs.existsSync(moved[0]), true)
  assert.equal(fs.existsSync(file), false)
  // A file that is already in the destination stays there, and is not copied onto itself.
  const inside = path.join(destination, 'Two.mp4')
  fs.writeFileSync(inside, 'video')
  assert.deepEqual(moveFiles([inside], tempDir, destination), [inside])
  assert.equal(fs.readFileSync(inside, 'utf8'), 'video')
  fs.rmSync(dir, { recursive: true, force: true })
})

test('binary lookup reads PATH and platform folders', () => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'vidsink-which-'))
  const file = path.join(dir, 'yt-dlp')
  fs.writeFileSync(file, '#!/bin/sh\n')
  fs.chmodSync(file, 0o755)
  const env = { PATH: dir }
  assert.equal(which('yt-dlp', { env, platform: 'linux' }), file)
  assert.equal(which('missing', { env, platform: 'linux' }), null)
  assert.deepEqual(pathDirs({ PATH: '/a:/b' }, 'linux'), ['/a', '/b'])
  fs.rmSync(dir, { recursive: true, force: true })
})
