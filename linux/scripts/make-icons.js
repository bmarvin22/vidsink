// Draws the app icon and the tray icon and writes PNGs. No tools, no libraries.
// Run: node scripts/make-icons.js

import fs from 'node:fs'
import path from 'node:path'
import zlib from 'node:zlib'
import { fileURLToPath } from 'node:url'

const here = path.dirname(fileURLToPath(import.meta.url))
const outDir = path.join(here, '..', 'src', 'assets')

const PLATE = [243, 239, 230]
const INK = [23, 24, 27]

function roundedAlpha(x, y, size, radius) {
  const pad = size * 0.04
  const min = pad
  const max = size - pad
  if (x < min || y < min || x > max || y > max) return 0
  const r = size * radius
  const cx = Math.min(Math.max(x, min + r), max - r)
  const cy = Math.min(Math.max(y, min + r), max - r)
  const distance = Math.hypot(x - cx, y - cy)
  if (distance <= r) return 1
  return Math.max(0, 1 - (distance - r) * 1.6)
}

/** A plate with a down arrow, drawn in plain pixels. */
function drawIcon(size) {
  const buffer = Buffer.alloc(size * size * 4)
  const stroke = Math.max(1, size * 0.055)
  const stemTop = size * 0.31
  const stemBottom = size * 0.5
  const headTop = size * 0.47
  const headBottom = size * 0.7
  const halfWidth = size * 0.19
  const centerX = size / 2

  for (let y = 0; y < size; y++) {
    for (let x = 0; x < size; x++) {
      const index = (y * size + x) * 4
      const alpha = size >= 32 ? roundedAlpha(x + 0.5, y + 0.5, size, 0.22) : (x > 0 && y > 0 && x < size - 1 && y < size - 1 ? 1 : 0)
      const px = x + 0.5
      const py = y + 0.5
      let ink = 0
      if (py >= stemTop && py <= stemBottom && Math.abs(px - centerX) <= stroke / 2) ink = 1
      if (py >= headTop && py <= headBottom) {
        const t = (py - headTop) / (headBottom - headTop)
        const width = halfWidth * (1 - t)
        if (Math.abs(px - centerX) <= width) ink = 1
      }
      const color = ink ? INK : PLATE
      buffer[index] = color[0]
      buffer[index + 1] = color[1]
      buffer[index + 2] = color[2]
      buffer[index + 3] = Math.round(alpha * 255)
    }
  }
  return encodePNG(size, size, buffer)
}

function encodePNG(width, height, rgba) {
  const raw = Buffer.alloc((width * 4 + 1) * height)
  for (let y = 0; y < height; y++) {
    raw[y * (width * 4 + 1)] = 0
    rgba.copy(raw, y * (width * 4 + 1) + 1, y * width * 4, (y + 1) * width * 4)
  }
  const chunk = (type, data) => {
    const length = Buffer.alloc(4)
    length.writeUInt32BE(data.length)
    const body = Buffer.concat([Buffer.from(type, 'ascii'), data])
    const crc = Buffer.alloc(4)
    crc.writeUInt32BE(crc32(body) >>> 0)
    return Buffer.concat([length, body, crc])
  }
  const header = Buffer.alloc(13)
  header.writeUInt32BE(width, 0)
  header.writeUInt32BE(height, 4)
  header[8] = 8
  header[9] = 6
  return Buffer.concat([
    Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]),
    chunk('IHDR', header),
    chunk('IDAT', zlib.deflateSync(raw)),
    chunk('IEND', Buffer.alloc(0))
  ])
}

let table = null
function crc32(buffer) {
  if (!table) {
    table = new Int32Array(256)
    for (let i = 0; i < 256; i++) {
      let c = i
      for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1
      table[i] = c
    }
  }
  let crc = -1
  for (const byte of buffer) crc = (crc >>> 8) ^ table[(crc ^ byte) & 0xff]
  return crc ^ -1
}

fs.mkdirSync(outDir, { recursive: true })
const files = [
  ['icon.png', 256],
  ['tray.png', 32],
  ['tray@2x.png', 64]
]
// `scripts/make-port-icons.sh` draws the real logo (the Mac feather) into these same folders.
// This file only fills a gap, so the fallback never overwrites it.
for (const [name, size] of files) {
  const target = path.join(outDir, name)
  if (fs.existsSync(target)) {
    console.log(`${name} kept`)
    continue
  }
  fs.writeFileSync(target, drawIcon(size))
  console.log(`${name} ${size}x${size}`)
}

// The installer reads its icon from the build resources folder, at 512 or more.
const installerDir = path.join(here, '..', 'installer')
const installerIcon = path.join(installerDir, 'icon.png')
if (fs.existsSync(installerIcon)) {
  console.log('installer/icon.png kept')
} else {
  fs.mkdirSync(installerDir, { recursive: true })
  fs.writeFileSync(installerIcon, drawIcon(512))
  console.log('installer/icon.png 512x512')
}
