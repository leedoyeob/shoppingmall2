// frames/ → GIF. node make.mjs <출력.gif> [미리보기 장면 번호들, 쉼표]
import { readFileSync, writeFileSync } from 'node:fs'
import { PNG } from 'pngjs'
import gifenc from 'gifenc'
const { GIFEncoder, quantize, applyPalette } = gifenc

const OUT = process.argv[2]
const PREVIEW = (process.argv[3] || '').split(',').filter(Boolean).map(Number)
const DIR = new URL('./frames/', import.meta.url)
const times = JSON.parse(readFileSync(new URL('times.json', DIR)))
const n = (k) => String(k).padStart(3, '0')
const GAP = 12
const MAX_HOLD = 1500   // 같은 장면이 이보다 오래 이어지면 줄임 (기다리는 시간)

const first = PNG.sync.read(readFileSync(new URL(n(0) + '-a.png', DIR)))
const w = first.width, h = first.height, CW = w * 2 + GAP, CH = h
function compose(k) {
  const out = new Uint8Array(CW * CH * 4)
  for (let i = 0; i < out.length; i += 4) { out[i] = 209; out[i + 1] = 213; out[i + 2] = 219; out[i + 3] = 255 }
  for (const [side, x0] of [['a', 0], ['b', w + GAP]]) {
    const img = PNG.sync.read(readFileSync(new URL(n(k) + '-' + side + '.png', DIR)))
    for (let y = 0; y < Math.min(h, img.height); y++) {
      const src = y * img.width * 4
      out.set(img.data.subarray(src, src + Math.min(w, img.width) * 4), (y * CW + x0) * 4)
    }
  }
  return out
}
const comp = times.map((t, k) => ({ t, px: compose(k) }))
for (const k of PREVIEW) {
  const png = new PNG({ width: CW, height: CH }); png.data = Buffer.from(comp[k].px)
  writeFileSync(new URL(`preview-${n(k)}.png`, import.meta.url), PNG.sync.write(png))
}
// 색 255개 + 투명 1개 (앞 장면과 같은 점은 투명 → 파일이 작아짐)
const sample = []
for (let k = 0; k < comp.length; k += Math.max(1, Math.floor(comp.length / 16))) { const px = comp[k].px; for (let i = 0; i < px.length; i += 4 * 5) sample.push(px[i], px[i + 1], px[i + 2], 255) }
const palette = quantize(new Uint8Array(sample), 255)
while (palette.length < 255) palette.push([0, 0, 0])
const pal255 = palette.slice(0, 255)
palette.push([255, 0, 255])
const TR = 255
const gif = GIFEncoder()
let prev = null, pending = null, lastT = comp[0].t, total = 0, written = 0
const flush = (delay) => {
  if (!pending) return
  gif.writeFrame(pending.idx, CW, CH, { palette, delay, transparent: !pending.first, transparentIndex: TR, dispose: 1, repeat: 0 })
  total += delay; written++; pending = null
}
for (let k = 0; k < comp.length; k++) {
  const idx = applyPalette(comp[k].px, pal255)
  if (prev) {
    const d = new Uint8Array(idx.length); let changed = false
    for (let i = 0; i < idx.length; i++) { if (idx[i] === prev[i]) d[i] = TR; else { d[i] = idx[i]; changed = true } }
    if (!changed) continue
    flush(Math.min(comp[k].t - lastT, MAX_HOLD))
    pending = { idx: d }
  } else pending = { idx, first: true }
  prev = idx; lastT = comp[k].t
}
flush(3500)
gif.finish()
writeFileSync(OUT, gif.bytes())
console.log('GIF', CW + 'x' + CH, written + '장', (gif.bytes().length / 1024).toFixed(0) + 'KB', (total / 1000).toFixed(1) + '초')
