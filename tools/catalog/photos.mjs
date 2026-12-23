// 상품 사진 목록 만들기: Unsplash에서 옷 종류마다 무료 사진(Unsplash License, 상업 사용 가능)을 찾아 tools/catalog/photos.json에 적음
//   - 유료(Unsplash+, plus.unsplash.com) 사진은 뺌
//   - 사진 설명(alt)에 그 옷 이름이 있어야 함 (선글라스·아기 사진 같은 엉뚱한 사진 빼려고)
//   - 상표 이름이 보이는 사진(나이키·아디다스 등)과 여성·아이 사진은 뺌 (남성 의류 쇼핑몰, 남의 상표를 우리 상품처럼 보이지 않게)
//   - 사진 파일은 받지 않고 images.unsplash.com 주소로 바로 보여 줌 (Unsplash가 권하는 방식). 작가 이름·링크는 출처로 남김
//   사용법: node tools/catalog/photos.mjs   (한 번만 돌리면 됨, 결과 photos.json은 저장소에 둠)
import fs from 'node:fs'
import path from 'node:path'
import { fileURLToPath } from 'node:url'

const OUT = path.join(path.dirname(fileURLToPath(import.meta.url)), 'photos.json')

/** 상품 종류(catalog.mjs의 이름) → 찾을 말 */
export const QUERIES = {
  '싱글 블레이저': 'men blazer outfit', '더블 블레이저': 'double breasted blazer men', '워크 자켓': 'men work jacket', '트러커 자켓': 'men denim jacket',
  '코듀로이 셔츠자켓': 'corduroy jacket men', '스웨이드 블루종': 'suede jacket men', '레더 자켓': 'leather jacket men',
  '싱글 롱코트': 'men long coat', '더블 롱코트': 'men overcoat', '발마칸 코트': 'men wool coat', '벨티드 코트': 'trench coat men', '헤링본 코트': 'men tweed coat',
  '숏패딩': 'men puffer jacket', '후드 패딩': 'hooded puffer jacket', '글로시 패딩': 'down jacket winter', 'MA-1 항공점퍼': 'bomber jacket men',
  '바시티 점퍼': 'varsity jacket', '플리스 점퍼': 'fleece jacket',
  '라운드 가디건': 'men cardigan', '포켓 가디건': 'knit cardigan', '후드 집업': 'zip up hoodie', '스웨트 집업': 'men zip jacket casual', '니트 집업': 'zip knit sweater',
  '오버핏 반팔티': 'men oversized t-shirt', '포켓 반팔티': 'men plain t-shirt', '레터링 반팔티': 'graphic t-shirt men', '긴팔티': 'men long sleeve t-shirt',
  '헨리넥 티셔츠': ['henley shirt men', 'men button t-shirt', 'men long sleeve tee'], '스트라이프 긴팔티': 'striped long sleeve shirt', '터틀넥 티셔츠': 'men turtleneck',
  '옥스포드 셔츠': 'men oxford shirt', '체크 셔츠': 'flannel shirt men', '스트라이프 셔츠': 'striped button shirt men', '린넨 셔츠': 'linen shirt men',
  '데님 셔츠': 'denim shirt men', '코듀로이 셔츠': 'corduroy shirt',
  '라운드 니트': 'men knit sweater', '브이넥 니트': 'v neck sweater men', '터틀넥 니트': 'turtleneck sweater men', '케이블 니트': 'cable knit sweater', '하프집업 니트': 'half zip sweater',
  '맨투맨': 'men sweatshirt', '레터링 맨투맨': 'crewneck sweatshirt', '후드티': 'men hoodie', '로고 후드티': 'hoodie streetwear', '하프집업 맨투맨': 'quarter zip pullover',
  '와이드 슬랙스': 'wide leg trousers men', '원턱 슬랙스': 'pleated trousers', '밴딩 슬랙스': 'men trousers outfit', '치노 팬츠': 'chino pants men',
  '카고 팬츠': 'cargo pants', '코듀로이 팬츠': 'corduroy pants',
  '와이드 데님팬츠': 'wide leg jeans', '스트레이트 데님팬츠': 'men straight jeans', '세미부츠컷 데님팬츠': ['flare jeans men', 'men denim jeans', 'vintage jeans'], '테이퍼드 데님팬츠': 'men jeans outfit',
  '조거 팬츠': 'jogger pants', '트레이닝 팬츠': 'sweatpants', '트랙 팬츠': 'track pants', '나일론 팬츠': 'men nylon pants',
  '로우 스니커즈': 'white sneakers', '캔버스 스니커즈': 'canvas sneakers', '하이탑 스니커즈': 'high top sneakers', '러닝화': 'running shoes', '슬립온': 'slip on shoes',
  '페니 로퍼': ['penny loafers', 'leather loafers', 'loafers men'], '테슬 로퍼': ['tassel loafers', 'loafer shoes', 'brown leather shoes'], '더비 슈즈': 'derby shoes', '몽크 스트랩': 'monk strap shoes',
  '첼시 부츠': 'chelsea boots', '트랙솔 첼시부츠': 'chunky boots', '워커 부츠': 'leather boots men', '사이드집 부츠': 'men boots',
  '볼캡': 'baseball cap', '비니': 'beanie hat', '버킷햇': 'bucket hat', '양말 3팩': 'socks', '장목 양말': 'crew socks',
  '토트백': 'tote bag', '로고 에코백': 'canvas tote bag', '백팩': 'backpack', '크로스백': 'crossbody bag',
  '레더 벨트': 'leather belt', '웨빙 벨트': 'belt buckle', '머플러': 'knit scarf', '체크 머플러': 'plaid scarf',
}
const PER_KIND = 24

/** 검색어의 마지막 옷 이름 → 사진 설명에 있어야 하는 낱말 */
const MUST = {
  blazer: 'blazer|suit|jacket', jacket: 'jacket|coat', coat: 'coat|jacket', overcoat: 'coat', cardigan: 'cardigan|knit|sweater',
  hoodie: 'hoodie|hooded|sweatshirt', sweatshirt: 'sweatshirt|hoodie|crewneck|sweater', pullover: 'pullover|sweater|sweatshirt',
  sweater: 'sweater|knit|jumper|cardigan', turtleneck: 'turtleneck|sweater|knit', 't-shirt': 't-shirt|shirt|tee', shirt: 'shirt|tee', tee: 'shirt|tee',
  trousers: 'trouser|pants|slacks', pants: 'pant|trouser|jeans', jeans: 'jean|denim', sweatpants: 'sweatpant|jogger|pant|trouser',
  sneakers: 'sneaker|shoe', shoes: 'shoe|sneaker|loafer|boot', loafers: 'loafer|shoe', boots: 'boot', cap: 'cap|hat', hat: 'hat|beanie|cap',
  socks: 'sock', bag: 'bag|tote', backpack: 'backpack|bag', belt: 'belt', buckle: 'belt|buckle', scarf: 'scarf|muffler',
}
const STOP = new Set(['men', 'outfit', 'casual', 'winter', 'streetwear', 'plain', 'up', 'leg', 'top', 'long', 'zip', 'vintage', 'leather', 'button', 'sleeve'])
const BRAND = /nike|adidas|jordan|converse|vans|puma|reebok|new balance|gucci|louis|vuitton|supreme|balenciaga|chanel|dior|prada|levi|zara|uniqlo|north face|patagonia|carhartt|champion|fila|asics|timberland|martens|ralph|tommy|lacoste|burberry|off-white|yeezy|air force|air max|stussy|logo|brand/i
const NOT_MEN = /\b(woman|women|womens|girl|girls|lady|ladies|female|baby|child|children|kid|kids|boy|dog|cat|statue)\b/i
/** 옷이 아닌 사진·여성 옷 (dress shoes·dress shirt는 남성 옷이라 둠) */
const NOT_ITEM = /snowman|decoration|ornament|doll|toy|figurine|skirt|bikini|heels|makeup|lipstick|dress(?! (shoe|shirt|pant|trouser|boot))/i
/** 사람이 보고 뺀 사진 (설명만으로 못 거른 것: 여성 착용 등) */
const BLOCK = new Set(['photo-1776951129328-d85072dbdefe'])
export const bad = (id, alt) => BLOCK.has(id) || BRAND.test(alt) || NOT_MEN.test(alt) || NOT_ITEM.test(alt)
export function mustOf(q) {
  const words = q.toLowerCase().split(' ').filter((w) => !STOP.has(w))
  for (let i = words.length - 1; i >= 0; i--) {
    const w = words[i]
    if (MUST[w]) return [w, new RegExp(MUST[w], 'i')]   // 위 MUST 표의 고정값 — nosemgrep: javascript.lang.security.audit.detect-non-literal-regexp.detect-non-literal-regexp
    const one = w.replace(/s$/, '')
    if (MUST[one]) return [one, new RegExp(MUST[one], 'i')]   // 위 MUST 표의 고정값 — nosemgrep: javascript.lang.security.audit.detect-non-literal-regexp.detect-non-literal-regexp
  }
  throw new Error(`옷 이름을 모름: ${q}`)
}

const sleep = (ms) => new Promise((r) => setTimeout(r, ms))
export async function search(q, page) {
  const url = `https://unsplash.com/napi/search/photos?query=${encodeURIComponent(q)}&per_page=30&page=${page}&orientation=portrait`
  for (let i = 0; i < 6; i++) {
    const res = await fetch(url, { headers: { 'User-Agent': 'shop-catalog-script', Accept: 'application/json' } }).catch(() => null)
    if (res?.ok) return (await res.json()).results ?? []
    console.log(`  (${res?.status ?? '연결 실패'}) ${30 * (i + 1)}초 쉬고 다시: ${q}`)
    await sleep(30000 * (i + 1))   // 너무 자주 부르면 막힘 → 점점 길게 쉼
  }
  throw new Error(`검색 실패: ${q}`)
}

// 직접 돌릴 때만 (studio.mjs가 위 함수를 가져다 씀)
if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  // 중간에 멈춰도 다시 돌리면 이어서 (filter 2 = 지금 거르는 규칙으로 모은 종류만 그대로 둠)
  const prev = fs.existsSync(OUT) ? JSON.parse(fs.readFileSync(OUT, 'utf8')) : {}
  const out = { source: 'Unsplash (https://unsplash.com/license) — 무료 사진만, 출처 표기는 선택이지만 남겨 둠', filter: 2, kinds: prev.filter === 2 ? prev.kinds : {} }
  // 저장된 사진도 지금 규칙으로 다시 거름 (규칙을 고친 뒤 검색 없이 돌릴 수 있게). 남은 사진 설명에 옷 이름이 꼭 있어야 함
  for (const [kind, list] of Object.entries(out.kinds)) {
    const qs = QUERIES[kind]
    if (!qs) { delete out.kinds[kind]; continue }
    const [, must] = mustOf(Array.isArray(qs) ? qs[0] : qs)
    out.kinds[kind] = list.filter((p) => must.test(p.alt) && !bad(p.id, p.alt))
  }
  const seen = new Set(Object.values(out.kinds).flat().map((p) => p.id))
  for (const [kind, qs] of Object.entries(QUERIES)) {
    if (out.kinds[kind]) continue
    const queries = Array.isArray(qs) ? [...qs] : [qs]
    const [word, must] = mustOf(queries[0])
    queries.push(`men ${word} fashion`, `${word} clothing`)   // 모자라면 넓게 다시 찾음
    const list = []
    for (const q of queries) for (let page = 1; page <= 3 && list.length < PER_KIND; page++) {
      for (const x of await search(q, page)) {
        if (x.premium || x.plus || !x.urls?.raw?.startsWith('https://images.unsplash.com/')) continue
        const alt = `${x.alt_description ?? ''} ${x.description ?? ''}`
        const id = x.urls.raw.split('?')[0].replace('https://images.unsplash.com/', '')
        if (!must.test(alt) || bad(id, alt)) continue
        if (seen.has(id)) continue
        seen.add(id)
        list.push({ id, color: x.color, alt: (x.alt_description ?? '').slice(0, 120), user: x.user?.name ?? '', link: x.links?.html ?? '' })
        if (list.length >= PER_KIND) break
      }
      await sleep(1200)
    }
    out.kinds[kind] = list
    fs.writeFileSync(OUT, JSON.stringify(out, null, 1))   // 종류마다 저장
    console.log(kind.padEnd(12), queries[0].padEnd(30), list.length)
  }
  fs.writeFileSync(OUT, JSON.stringify(out, null, 1))
  console.log('→', OUT)
}
