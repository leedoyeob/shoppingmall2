// 대표 사진용 "흰 배경·제품만" 사진 모으기 (2026-12-21) → tools/catalog/photos_studio.json
//   목록·홈의 대표 사진 배경이 제각각(거리·숲·눈밭)이라 동떨어져 보여서, 종류마다 밝은 배경 제품 사진을 따로 찾음
//   거르는 규칙은 photos.mjs와 같음 (옷 이름이 설명에 있어야 함 · 상표·여성·아이 사진 뺌) + 평균색이 밝고 무채색 + 야외 낱말 없음
//   착용 사진(추가·상세)은 그대로 photos.json
//   사용법: node tools/catalog/studio.mjs   (한 번 돌리면 됨, 결과는 저장소에 둠. 중간에 멈춰도 다시 돌리면 이어서)
import fs from 'node:fs'
import path from 'node:path'
import { fileURLToPath } from 'node:url'
import { QUERIES, bad, mustOf, search } from './photos.mjs'

const OUT = path.join(path.dirname(fileURLToPath(import.meta.url)), 'photos_studio.json')
const PER_KIND = 8
const OUTDOOR = /\b(field|grass|road|street|sidewalk|forest|tree|trees|outdoor|outside|beach|sea|mountain|sky|snow|park|city|building|car|vehicle|daytime|garden|rock|sand|water|lake|river|bench|stairs)\b/i
const rgb = (h) => [1, 3, 5].map((i) => parseInt(h.slice(i, i + 2), 16))
const light = (h) => {
  const c = rgb(h)
  return Math.max(...c) >= 200 && Math.max(...c) - Math.min(...c) <= 40
}
const sleep = (ms) => new Promise((r) => setTimeout(r, ms))

const prev = fs.existsSync(OUT) ? JSON.parse(fs.readFileSync(OUT, 'utf8')) : {}
const out = { source: 'Unsplash (https://unsplash.com/license) — 무료 사진만. 대표 사진용 밝은 배경 제품 사진', kinds: prev.kinds ?? {} }
const seen = new Set(Object.values(out.kinds).flat().map((p) => p.id))

for (const [kind, qs] of Object.entries(QUERIES)) {
  if (out.kinds[kind]) continue
  const first = Array.isArray(qs) ? qs[0] : qs
  const [word, must] = mustOf(first)
  const core = first.replace(/\b(men|outfit|casual|streetwear)\b/gi, '').replace(/\s+/g, ' ').trim()
  const queries = [`${core} white background`, `${core} flat lay`, `${word} product white background`, `${word} isolated`]
  const list = []
  for (const q of queries) for (let page = 1; page <= 2 && list.length < PER_KIND; page++) {
    for (const x of await search(q, page)) {
      if (x.premium || x.plus || !x.urls?.raw?.startsWith('https://images.unsplash.com/')) continue
      const alt = `${x.alt_description ?? ''} ${x.description ?? ''}`
      const id = x.urls.raw.split('?')[0].replace('https://images.unsplash.com/', '')
      if (seen.has(id) || !must.test(alt) || bad(id, alt) || OUTDOOR.test(alt) || !light(x.color ?? '#000000')) continue
      seen.add(id)
      list.push({ id, color: x.color, alt: (x.alt_description ?? '').slice(0, 120), user: x.user?.name ?? '', link: x.links?.html ?? '' })
      if (list.length >= PER_KIND) break
    }
    await sleep(1200)
  }
  out.kinds[kind] = list
  fs.writeFileSync(OUT, JSON.stringify(out, null, 1))
  console.log(kind.padEnd(12), core.padEnd(26), list.length)
}
fs.writeFileSync(OUT, JSON.stringify(out, null, 1))
console.log('→', OUT)
