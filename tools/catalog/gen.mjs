// 운영용 상품 목록 만들기
//   node tools/catalog/gen.mjs          → 원단 그림(frontend/public/img/catalog/) + SQL(tests/mysql/catalog.sql)
//   node tools/catalog/gen.mjs --images → 그림만 (화면 서버를 켤 때 자동으로 돌림, 이미 있으면 건너뜀)
// 상품 사진은 Unsplash 무료 사진 (photos.json, photos.mjs로 모음). 옷 종류마다 고른 예시 사진이라 옵션 색과 다를 수 있음
// 원단 정보(d2)만 그림으로 만듦
import fs from 'node:fs'
import path from 'node:path'
import { fileURLToPath } from 'node:url'
import { buildCatalog, describe, TREE } from './catalog.mjs'
import { fabricSvg } from './draw.mjs'

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..')
const IMG_DIR = path.join(ROOT, 'frontend/public/img/catalog')
const SQL_FILE = path.join(ROOT, 'tests/mysql/catalog.sql')
const onlyImages = process.argv.includes('--images')

const products = buildCatalog()
const PHOTOS = JSON.parse(fs.readFileSync(path.join(path.dirname(fileURLToPath(import.meta.url)), 'photos.json'), 'utf8')).kinds
/** Unsplash 사진 주소: 3:4로 잘라 받음 (Unsplash가 크기를 맞춰 줌) */
const photoUrl = (id, w = 800) => `https://images.unsplash.com/${id}?w=${w}&h=${Math.round((w * 4) / 3)}&fit=crop&crop=entropy&q=80&auto=format`
const url = (p, f) => `/img/catalog/${p.code}/${f}`

/**
 * 사진 나눠 주기: 같은 사진을 두 상품이 쓰지 않게.
 *  - 상품마다 자기 종류 사진 → 모자라면 같은 무리(같은 소분류, 양말·모자·벨트·머플러는 따로) 사진
 *  - 돌아가며 한 장씩 → 모두 대표 사진을 먼저 받고, 남는 사진으로 추가·상세 (사진이 모자란 무리는 추가 사진이 적음)
 */
const FAMILY = { '양말 3팩': 'socks', '장목 양말': 'socks', '볼캡': 'hats', '비니': 'hats', '버킷햇': 'hats', '레더 벨트': 'belts', '웨빙 벨트': 'belts', '머플러': 'scarves', '체크 머플러': 'scarves' }
const familyOf = (noun, catId) => FAMILY[noun] ?? 'cat' + catId
const MAX_PHOTOS = 6   // 대표 1 + 추가 4 + 상세 1
const famPool = new Map()
for (const p of products) {
  const f = familyOf(p.noun, p.catId)
  const list = famPool.get(f) ?? []
  if (!list.includes(p.noun)) list.push(p.noun)
  famPool.set(f, list)
}
const used = new Set()
const chosen = new Map(products.map((p) => [p.id, []]))
/**
 * 대표 사진은 밝은 무채색 배경 사진부터 (2026-12-21): 목록·홈에서 배경이 제각각이면 동떨어져 보여서.
 * Unsplash 사진의 평균색(color)이 밝고 색이 거의 없으면 흰·회색 배경 사진으로 봄.
 * 순서: 자기 종류의 밝은 사진 → 같은 무리의 밝은 사진 → 자기 종류에서 가장 밝은 사진 → 같은 무리에서 가장 밝은 사진
 * 추가·상세 사진(착용·분위기)은 원래 순서대로
 */
const rgbOf = (h) => [1, 3, 5].map((i) => parseInt(h.slice(i, i + 2), 16))
const isLight = (x) => {
  const c = rgbOf(x.color)
  return Math.max(...c) >= 190 && Math.max(...c) - Math.min(...c) <= 35
}
const lightness = (x) => {
  const c = rgbOf(x.color)
  return Math.max(...c) - 2 * (Math.max(...c) - Math.min(...c))
}
const byLight = (list) => [...list].sort((a, b) => lightness(b) - lightness(a))
/** 흰 배경 제품 사진 (studio.mjs로 모음). 없으면 빈 목록 → 위 밝은 사진 순서로 */
const STUDIO_FILE = path.join(path.dirname(fileURLToPath(import.meta.url)), 'photos_studio.json')
const STUDIO = fs.existsSync(STUDIO_FILE) ? JSON.parse(fs.readFileSync(STUDIO_FILE, 'utf8')).kinds : {}
for (let round = 0; round < MAX_PHOTOS; round++) {
  for (const p of products) {
    const own = PHOTOS[p.noun] ?? []
    const fam = famPool.get(familyOf(p.noun, p.catId)).filter((n) => n !== p.noun).flatMap((n) => PHOTOS[n] ?? [])
    const free = (list) => list.find((x) => !used.has(x.id))
    const pick =
      round === 0
        ? free(STUDIO[p.noun] ?? []) ??
          free(famPool.get(familyOf(p.noun, p.catId)).filter((n) => n !== p.noun).flatMap((n) => STUDIO[n] ?? [])) ??
          free(own.filter(isLight)) ?? free(fam.filter(isLight)) ?? free(byLight(own)) ?? free(byLight(fam))
        : free(own) ?? free(fam)
    if (!pick) continue
    used.add(pick.id)
    chosen.get(p.id).push(pick)
  }
}
for (const p of products) if (chosen.get(p.id).length < 2) throw new Error(`사진 모자람: ${p.noun}`)
/** 사람이 보고 고른 대표 사진 (photos_pick.json, 상품번호 → 사진). 위에서 자동으로 고른 대표 사진 대신 씀 */
const { picks: PICKS, extras: EXTRAS } = JSON.parse(fs.readFileSync(path.join(path.dirname(fileURLToPath(import.meta.url)), 'photos_pick.json'), 'utf8'))
for (const p of products) if (PICKS[p.id]) chosen.get(p.id)[0] = PICKS[p.id]
// 추가 사진도 고른 것으로 (상품번호 → 옛 사진 id → 새 사진)
for (const p of products) if (EXTRAS[p.id]) chosen.set(p.id, chosen.get(p.id).map((x, i) => (i > 0 && EXTRAS[p.id][x.id]) || x))
const photosOf = (p) => chosen.get(p.id)

/** 상품 하나의 사진 목록 (PRODUCT_IMAGE 행). 사진은 색 구분 없음 (COLOR_NAME NULL) */
function images(p) {
  const ph = photosOf(p)
  const extra = ph.length >= MAX_PHOTOS ? ph.slice(1, MAX_PHOTOS - 1) : ph.slice(1)   // 다 받았으면 마지막 한 장은 상세용
  const list = []
  let seq = 1
  list.push({ seq: seq++, type: '대표', color: null, src: photoUrl(ph[0].id), alt: `${p.baseName} 대표 사진`, sort: 1 })
  extra.forEach((x, i) => list.push({ seq: seq++, type: '추가', color: null, src: photoUrl(x.id), alt: `${p.baseName} 착용 사진 ${i + 1}`, sort: i + 1 }))
  // 상세 설명: 분위기 사진 + 갤러리 사진을 크게 이어서 (쇼핑몰 상세처럼 사진 여러 장) → 마지막에 원단 정보
  const big = ph.length >= MAX_PHOTOS ? [ph[MAX_PHOTOS - 1], ...extra] : extra
  big.forEach((x, i) => list.push({ seq: seq++, type: '상세', color: null, src: photoUrl(x.id, 1000), alt: `${p.baseName} 상세 사진 ${i + 1}`, sort: i + 1 }))
  list.push({ seq: seq++, type: '상세', color: null, src: url(p, 'd2.svg'), file: 'd2.svg', alt: `${p.baseName} 원단 정보`, sort: big.length + 1 })
  return list
}

// ── 그림
function writeImages() {
  const stamp = path.join(IMG_DIR, '.version')
  const version = 'v3-' + products.length
  if (onlyImages && fs.existsSync(stamp) && fs.readFileSync(stamp, 'utf8') === version) return 0
  fs.rmSync(IMG_DIR, { recursive: true, force: true })
  let n = 0
  for (const p of products) {
    const dir = path.join(IMG_DIR, p.code)
    fs.mkdirSync(dir, { recursive: true })
    fs.writeFileSync(path.join(dir, 'd2.svg'), fabricSvg(p))
    n++
  }
  fs.writeFileSync(stamp, version)
  return n
}

/** 시험 데이터(tests/mysql/master.sql)의 상품: 비슷한 종류의 사진 (카탈로그 상품이 안 쓰는 끝쪽 사진) */
const SAMPLES = [
  { id: 101, code: 'TS001', kind: '포켓 반팔티' },
  { id: 102, code: 'PT001', kind: '와이드 슬랙스' },
  { id: 103, code: 'SK001', kind: '장목 양말' },
  { id: 104, code: 'CP001', kind: '볼캡' },
  { id: 105, code: 'SH001', kind: '옥스포드 셔츠' },
  { id: 106, code: 'PT002', kind: '치노 팬츠' },
  { id: 107, code: 'GF001', kind: '로고 에코백' },   // 사은품
].map((s) => {
  // 흰 배경 사진 (자기 종류 → 같은 무리, 안 쓴 것 먼저, 없으면 겹쳐 씀) → 밝은 사진
  const fam = [...famPool.values()].find((l) => l.includes(s.kind)) ?? [s.kind]
  const studio = [...(STUDIO[s.kind] ?? []), ...fam.filter((n) => n !== s.kind).flatMap((n) => STUDIO[n] ?? [])]
  const pick =
    studio.find((x) => !used.has(x.id)) ?? studio[0] ??
    byLight(PHOTOS[s.kind]).find((x) => !used.has(x.id)) ?? byLight(PHOTOS[s.kind])[0]
  used.add(pick.id)
  // 추가 사진 4장: 같은 종류·무리의 흰 배경 → 밝은 사진, 이 상품 안에서는 겹치지 않게 (다른 상품과는 겹쳐도 됨)
  const pool = [...studio, ...byLight([...(PHOTOS[s.kind] ?? []), ...fam.filter((n) => n !== s.kind).flatMap((n) => PHOTOS[n] ?? [])])]
  const extra = []
  for (const x of [...pool.filter((x) => !used.has(x.id)), ...pool]) {
    if (extra.length === 4) break
    if (x.id !== pick.id && !extra.some((e) => e.id === x.id)) extra.push(x)
  }
  extra.forEach((x) => used.add(x.id))
  return { ...s, src: photoUrl((PICKS[s.id] ?? pick).id), extra }
})

// ── SQL
const q = (v) => (v === null || v === undefined ? 'NULL' : typeof v === 'number' ? String(v) : `'${String(v).replace(/'/g, "''")}'`)
const dt = (d) => {
  const k = new Date(d.getTime() + 9 * 3600000)   // KST
  return k.toISOString().slice(0, 19).replace('T', ' ')
}
function chunked(head, rows, size = 200) {
  const out = []
  for (let i = 0; i < rows.length; i += size) out.push(`${head}\n${rows.slice(i, i + size).join(',\n')};`)
  return out.join('\n')
}

function writeSql() {
  const s = []
  s.push(`-- 운영처럼 보이는 상품 목록: 대분류 5개 × 50개 = 250개 (상품 1001~1250)
-- tools/catalog/gen.mjs가 만듦 (직접 고치지 말고 생성기를 고친 뒤 다시 만듦). 넣기: bash tools/load_catalog.sh
-- 사진은 Unsplash 무료 사진 (옷 종류별 예시, 옵션 색과 다를 수 있음). 원단 정보 그림만 frontend/public/img/catalog/
SET NAMES utf8mb4 COLLATE utf8mb4_0900_as_cs;`)
  // 카테고리: 새 대분류(아우터·신발)와 소분류, 메뉴 순서
  s.push('-- 카테고리')
  for (const top of TREE) {
    s.push(`INSERT INTO CATEGORY (CATEGORY_ID, CATEGORY_CODE, PARENT_CATEGORY_ID, CATEGORY_NAME, DEPTH, SORT_ORDER, USE_YN) VALUES (${top.id}, ${q(top.code)}, NULL, ${q(top.name)}, 1, ${top.sort}, 'Y') ON DUPLICATE KEY UPDATE SORT_ORDER = VALUES(SORT_ORDER);`)
    top.subs.forEach((sub, i) =>
      s.push(`INSERT INTO CATEGORY (CATEGORY_ID, CATEGORY_CODE, PARENT_CATEGORY_ID, CATEGORY_NAME, DEPTH, SORT_ORDER, USE_YN) VALUES (${sub.id}, ${q(sub.code)}, ${top.id}, ${q(sub.name)}, 2, ${i + 1}, 'Y') ON DUPLICATE KEY UPDATE CATEGORY_NAME = VALUES(CATEGORY_NAME), SORT_ORDER = VALUES(SORT_ORDER);`))
  }
  // 상품: 판매중지로 넣고 → 옵션 → 사진 → 판매중 (대표 사진 없이 판매중 금지 -20420)
  s.push('-- 상품')
  s.push(chunked(
    'INSERT INTO PRODUCT (PRODUCT_ID, PRODUCT_CODE, CATEGORY_ID, PRODUCT_STATUS, SALE_TYPE, FREE_SHIPPING_YN, PRODUCT_NAME, SUMMARY, GENDER, SEASON_CODE, PRODUCT_DESC, ORIGINAL_PRICE, SALE_PRICE, MATERIAL, MADE_IN, MANUFACTURER, MADE_YM, CARE_INSTRUCTION, QUALITY_GUARANTEE, AS_PHONE, MODEL_HEIGHT, MODEL_WEIGHT, MODEL_TOP_SIZE, MODEL_BOTTOM_SIZE, MODEL_SHOE_SIZE, MODEL_WEAR_SIZE, CREATED_AT, UPDATED_AT) VALUES',
    products.map((p) => `(${[p.id, q(p.code), p.catId, q('판매중지'), q('판매'), q(p.freeShip), q(p.name), q(p.summary), q('남성'), q(p.season), q(describe(p)), p.original, p.sale, q(p.material), q(p.madeIn), q(p.manufacturer), q(p.madeYm), q(p.care), q('소비자분쟁해결기준(공정거래위원회 고시)에 따라 보상'), q('아워브랜드 1588-0000'),
      p.model?.h ?? 'NULL', p.model?.w ?? 'NULL', q(p.model?.top ?? null), q(p.model?.bottom ?? null), p.model?.shoe ?? 'NULL', q(p.model?.wear ?? null), q(dt(p.created)), q(dt(p.created))].join(', ')})`), 50))
  s.push('-- 옵션 (재고 0이면 품절, 2XL·36은 +2,000원)')
  const optRows = []
  for (const p of products)
    for (const o of p.options)
      optRows.push(`(${[p.id, o.seq, q(o.code), q(o.color), q(o.size), q(o.status), o.sort, o.add, o.cost, o.stock, o.safety,
        o.delay ? `DATE_ADD(CURDATE(), INTERVAL ${o.delay} DAY)` : 'NULL', o.delay ? q('원단 입고가 늦어져 출고가 조금 늦어집니다. 기다려 주셔서 감사합니다.') : 'NULL', q(dt(p.created))].join(', ')})`)
  s.push(chunked('INSERT INTO PRODUCT_OPTION (PRODUCT_ID, OPTION_SEQ, OPTION_CODE, COLOR_NAME, SIZE_NAME, OPTION_STATUS, SORT_ORDER, ADD_PRICE, PURCHASE_COST, STOCK_QTY, SAFETY_STOCK, EXPECTED_SHIP_DATE, DELAY_NOTICE, CREATED_AT) VALUES', optRows))
  // 기초 재고도 입고 1건 + 옵션마다 줄·재고 이력 (샘플 master.sql과 같은 방식, 점검 C14: 재고 = 마지막 재고 이력). 2026-12-17
  //   재고 이력을 넣으면 DB가 재고를 더하는 규칙(-20406) 때문에 이관 모드로
  s.push(`-- 기초 재고 (이관): 입고 1건 + 옵션마다 입고 줄 + 재고 이력
SET @load_mode = 1;
INSERT INTO STOCK_RECEIPT (RECEIPT_NO, SUPPLIER_NAME, RECEIPT_STATUS, COMPLETED_AT, ADMIN_ID, MEMO) VALUES ('R-CATALOG-OPEN', '기초 재고 (이관)', '입고완료', '2026-11-01 09:00', 'admin02', '상품 목록(1001~) 도입 때 이미 있던 재고');
SET @rid = LAST_INSERT_ID();
INSERT INTO STOCK_RECEIPT_LINE (RECEIPT_ID, RECEIPT_LINE_NO, PRODUCT_ID, OPTION_SEQ, EXPECTED_QTY, ARRIVED_QTY, DEFECTIVE_QTY, LINE_STATUS)
SELECT @rid, ROW_NUMBER() OVER (ORDER BY PRODUCT_ID, OPTION_SEQ), PRODUCT_ID, OPTION_SEQ, STOCK_QTY, STOCK_QTY, 0, '입고완료' FROM PRODUCT_OPTION WHERE PRODUCT_ID BETWEEN 1001 AND ${1000 + products.length} AND STOCK_QTY > 0;
INSERT INTO PRODUCT_HISTORY (PRODUCT_ID, OPTION_SEQ, HISTORY_TYPE, CHANGE_TYPE, CHANGE_QTY, STOCK_AFTER, RECEIPT_ID, RECEIPT_LINE_NO, REASON, ACTOR, ADMIN_ID, OCCURRED_AT)
SELECT l.PRODUCT_ID, l.OPTION_SEQ, '재고', '입고', l.ARRIVED_QTY, l.ARRIVED_QTY, @rid, l.RECEIPT_LINE_NO, '첫 입고', '관리자', 'admin02', '2026-11-01 09:00' FROM STOCK_RECEIPT_LINE l WHERE l.RECEIPT_ID = @rid ORDER BY l.RECEIPT_LINE_NO;
SET @load_mode = 0;`)
  s.push('-- 사진 (대표 1 + 추가 4 + 상세 = 분위기 사진·원단 정보)')
  const imgRows = []
  for (const p of products)
    for (const im of images(p))
      imgRows.push(`(${[p.id, im.seq, q(im.type), q(im.color), q(im.src), q(im.alt), im.sort, q('Y')].join(', ')})`)
  s.push(chunked('INSERT INTO PRODUCT_IMAGE (PRODUCT_ID, IMAGE_SEQ, IMAGE_TYPE, COLOR_NAME, IMAGE_URL, ALT_TEXT, SORT_ORDER, DISPLAY_YN) VALUES', imgRows))
  s.push('-- 실측 (cm)')
  const specRows = []
  for (const p of products)
    for (const sp of p.specs)
      specRows.push(`(${[p.id, q(sp.size), sp.TOTAL_LENGTH ?? 'NULL', sp.CHEST ?? 'NULL', sp.SHOULDER ?? 'NULL', sp.SLEEVE ?? 'NULL', sp.WAIST ?? 'NULL', sp.THIGH ?? 'NULL', sp.RISE ?? 'NULL', sp.HEM ?? 'NULL'].join(', ')})`)
  s.push(chunked('INSERT INTO SIZE_SPEC (PRODUCT_ID, SIZE_NAME, TOTAL_LENGTH, CHEST, SHOULDER, SLEEVE, WAIST, THIGH, RISE, HEM) VALUES', specRows))
  s.push('-- 함께 보면 좋은 상품 (코디 4 + 비슷한 상품 4)')
  const relRows = []
  for (const p of products) {
    const seen = new Set()
    p.related.forEach((x, i) => {
      if (x.id === p.id || seen.has(x.id)) return
      seen.add(x.id)
      relRows.push(`(${p.id}, ${x.id}, ${q(x.type)}, ${i + 1})`)
    })
  }
  s.push(chunked('INSERT INTO RELATED_PRODUCT (PRODUCT_ID, RELATED_PRODUCT_ID, RELATION_TYPE, SORT_ORDER) VALUES', relRows))
  s.push(`-- 판매 시작 (+ 일부 품절)
UPDATE PRODUCT SET PRODUCT_STATUS = '판매중', UPDATED_AT = CREATED_AT WHERE PRODUCT_ID BETWEEN 1001 AND ${1000 + products.length};
UPDATE PRODUCT SET PRODUCT_STATUS = '품절', UPDATED_AT = CREATED_AT WHERE PRODUCT_ID IN (${products.filter((p) => p.soldOut).map((p) => p.id).join(', ')});`)
  s.push('-- 시험 상품(101~107) 대표 사진 경로를 사진으로 (판매중 상품의 대표 사진은 경로만 바꿀 수 있음)')
  for (const x of SAMPLES)
    s.push(`UPDATE PRODUCT_IMAGE SET IMAGE_URL = ${q(x.src)} WHERE PRODUCT_ID = ${x.id} AND IMAGE_TYPE = '대표' AND IMAGE_URL = ${q(`/img/${x.code}.jpg`)};`)
  // 시험 상품 추가·상세 사진 (대표 1장뿐이라 상세 화면이 비어 보임). 이미 있으면 건너뜀 (IGNORE: 같은 번호)
  const sampleRows = SAMPLES.flatMap((x) => [
    ...x.extra.map((e, i) => `(${x.id}, ${i + 2}, '추가', NULL, ${q(photoUrl(e.id))}, ${q(`착용 사진 ${i + 1}`)}, ${i + 1}, 'Y')`),
    ...x.extra.map((e, i) => `(${x.id}, ${i + 2 + x.extra.length}, '상세', NULL, ${q(photoUrl(e.id, 1000))}, ${q(`상세 사진 ${i + 1}`)}, ${i + 1}, 'Y')`),
  ])
  s.push('INSERT IGNORE INTO PRODUCT_IMAGE (PRODUCT_ID, IMAGE_SEQ, IMAGE_TYPE, COLOR_NAME, IMAGE_URL, ALT_TEXT, SORT_ORDER, DISPLAY_YN) VALUES\n' + sampleRows.join(',\n') + ';')
  s.push(`-- 시험 주문(flow.sql) 줄은 주문 당시 사진을 안 남겨 빈칸 → 그 상품 대표 사진으로 (화면에 회색 칸 대신)
UPDATE ORDER_DETAIL D JOIN PRODUCT_IMAGE I ON I.PRODUCT_ID = D.PRODUCT_ID AND I.IMAGE_TYPE = '대표' AND I.IMAGE_SEQ = 1
   SET D.IMAGE_URL = I.IMAGE_URL WHERE D.IMAGE_URL IS NULL AND D.PRODUCT_ID BETWEEN 101 AND 107;`)
  fs.writeFileSync(SQL_FILE, s.join('\n') + '\n')
  return { products: products.length, options: optRows.length, images: imgRows.length, specs: specRows.length, related: relRows.length }
}

const n = writeImages()
if (onlyImages) {
  if (n) console.log(`[catalog] 원단 그림 ${n}장 만듦`)
} else {
  console.log(`그림 ${n}장 → ${path.relative(ROOT, IMG_DIR)}`)
  console.log('SQL →', path.relative(ROOT, SQL_FILE), writeSql())
}
