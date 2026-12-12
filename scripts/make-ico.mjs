// Packs PNG files into one Windows .ico file. No dependencies.
// The ICO format is a small header, one 16 byte entry per image, then the PNG bytes.
// Windows Vista and later read PNG entries, so each size keeps its own drawing instead of one
// 1024 px image that the shell has to shrink.
// Usage: node scripts/make-ico.mjs out.ico 16.png 24.png 32.png ...

import fs from 'node:fs'
import path from 'node:path'

const [output, ...inputs] = process.argv.slice(2)
if (!output || !inputs.length) {
  console.error('Usage: node scripts/make-ico.mjs out.ico 16.png 24.png ...')
  process.exit(1)
}

const images = inputs.map((file) => {
  const data = fs.readFileSync(file)
  if (data.readUInt32BE(0) !== 0x89504e47) throw new Error(`${file} is not a PNG`)
  const width = data.readUInt32BE(16)
  const height = data.readUInt32BE(20)
  if (width !== height || width > 256) throw new Error(`${file} must be square and 256 px or less`)
  return { data, width }
})

const header = Buffer.alloc(6)
header.writeUInt16LE(0, 0) // reserved
header.writeUInt16LE(1, 2) // type 1: icon
header.writeUInt16LE(images.length, 4)

let offset = 6 + images.length * 16
const entries = images.map(({ data, width }) => {
  const entry = Buffer.alloc(16)
  // 256 px is written as 0 in this byte.
  entry[0] = width === 256 ? 0 : width
  entry[1] = width === 256 ? 0 : width
  entry.writeUInt16LE(1, 4) // colour planes
  entry.writeUInt16LE(32, 6) // bits per pixel
  entry.writeUInt32LE(data.length, 8)
  entry.writeUInt32LE(offset, 12)
  offset += data.length
  return entry
})

fs.mkdirSync(path.dirname(output), { recursive: true })
fs.writeFileSync(output, Buffer.concat([header, ...entries, ...images.map((image) => image.data)]))
console.log(`wrote ${path.basename(output)} (${images.map((image) => image.width).join(', ')} px)`)
