// 공개 데모용 "지난 90일 영업 기록" 생성기 (2026-12-17)
//   node tools/demo/history.mjs  →  deploy/initdb/zz_demo_history.sql.gz  (+ out/zz_demo_history.sql 확인용)
// 날짜는 고정하지 않음: 모든 시각을 "오늘 0시부터 몇 분 전"으로 적고, DB에 넣을 때 CURDATE() 기준으로 계산
//   → 데모 서버를 매일 초기화(deploy/reset.sh)할 때마다 늘 "최근 90일" 데이터가 됨 (통계 화면이 비지 않음)
// 이 파일은 계획(누가·언제·무엇을·어떻게 결제·언제 발송·취소·반품·후기)만 정함.
// 가격·원가·상품명·금액 합계는 SQL이 DB의 상품 값으로 계산 (앱 주문서와 같은 식), 업무 순서는 tests/mysql/flow.sql과 같은 이관 방식
// 결과 확인: bash tests/mysql/demo_history_check.sh (매일 점검 0 + 통계 화면 값 = 원본 다시 계산)
import fs from 'node:fs'
import path from 'node:path'
import zlib from 'node:zlib'
import { fileURLToPath } from 'node:url'
import { buildCatalog, rng } from '../catalog/catalog.mjs'

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..')
const RG = rng(20261217)
const R = RG.next
const DAYS = 90
const DAY = 1440
const SAFE = -15 // 발송·배송·취소·반품·후기 같은 뒷일은 "오늘 0시 15분 전"까지만 (언제 넣어도 미래 시각이 안 생기게)

// ── 작은 도구
const int = (a, b) => a + Math.floor(R() * (b - a + 1))
const pick = (arr) => arr[Math.floor(R() * arr.length)]
function wpick(pairs) { // [[값, 무게], ...]
  const total = pairs.reduce((s, p) => s + p[1], 0)
  let x = R() * total
  for (const [v, w] of pairs) { if ((x -= w) < 0) return v }
  return pairs[pairs.length - 1][0]
}
const q = (s) => (s == null ? 'NULL' : `'${String(s).replace(/\\/g, '\\\\').replace(/'/g, "''")}'`)
const n = (v) => (v == null ? 'NULL' : String(v))
// 하루 중 시각(분): 점심·밤에 많음
const HOUR_W = [3, 2, 1, 1, 1, 1, 2, 4, 6, 8, 9, 10, 13, 12, 9, 8, 8, 8, 9, 11, 13, 14, 13, 8]
const minuteOfDay = () => wpick(HOUR_W.map((w, h) => [h, w])) * 60 + int(0, 59)

// ── 사람 이름·아이디·연락처
const SURNAMES = [['김', 21], ['이', 15], ['박', 8], ['최', 5], ['정', 5], ['강', 3], ['조', 3], ['윤', 3], ['장', 3], ['임', 3], ['한', 2], ['오', 2], ['서', 2], ['신', 2], ['권', 2], ['황', 2], ['안', 2], ['송', 2], ['류', 1], ['홍', 1], ['전', 1], ['고', 1], ['문', 1], ['양', 1], ['배', 1]]
const FEMALE = ['서연', '지우', '서윤', '하은', '민서', '지민', '수아', '하윤', '예은', '채원', '지유', '윤서', '다은', '소율', '예린', '수빈', '지아', '은서', '가은', '나연', '유진', '혜원', '소연', '아린', '세아', '다인', '시은', '하린', '연우', '주아', '보람', '미래', '은지', '현주', '수진', '지혜', '선영', '미진', '혜진', '정은']
const MALE = ['민준', '서준', '도윤', '예준', '시우', '하준', '주원', '지호', '지후', '준우', '현우', '도현', '건우', '우진', '선우', '연준', '유준', '정우', '승우', '승현', '시윤', '준혁', '은우', '지환', '재원', '민재', '현준', '동현', '성민', '태윤', '진우', '상훈', '재현', '영민', '준호', '성훈', '동욱', '정훈', '형준', '우성']
const ID_WORDS = ['sky', 'sun', 'mint', 'luna', 'haru', 'dal', 'byeol', 'momo', 'coco', 'blue', 'ocean', 'river', 'star', 'tree', 'cloud', 'snow', 'rain', 'leaf', 'pine', 'mango', 'peach', 'olive', 'cream', 'latte', 'mocha', 'toffee', 'berry', 'lemon', 'honey', 'maple', 'daisy', 'lily', 'rose', 'cotton', 'linen', 'denim', 'knit', 'wool', 'silk', 'navy', 'ivory', 'beige', 'khaki', 'urban', 'daily', 'simple', 'basic', 'mood', 'vibe', 'tiny']
const usedIds = new Set()
const usedPhones = new Set()
function makePerson() {
  const female = R() < 0.62 // 의류몰이라 여성 고객이 조금 많음
  const name = wpick(SURNAMES) + pick(female ? FEMALE : MALE)
  let id
  do { id = pick(ID_WORDS) + (R() < 0.5 ? '_' : '') + pick(ID_WORDS) + int(1, 999) } while (usedIds.has(id) || id.length > 20)
  usedIds.add(id)
  let phone
  do { phone = `010-${int(2000, 9999)}-${String(int(0, 9999)).padStart(4, '0')}` } while (usedPhones.has(phone))
  usedPhones.add(phone)
  const age = wpick([[int(19, 24), 20], [int(25, 29), 30], [int(30, 34), 24], [int(35, 44), 18], [int(45, 58), 8]])
  const birth = `${2026 - age}-${String(int(1, 12)).padStart(2, '0')}-${String(int(1, 28)).padStart(2, '0')}`
  return { name, gender: female ? '여' : '남', login: id, email: `${id}@example.com`, phone, birth }
}

// 받는 곳 (도서산간·제주 우편번호는 쓰지 않음: 추가 배송비 규칙은 샘플 주문이 이미 보여 줌)
const ADDRS = [
  ['06236', '서울 강남구 테헤란로 152'], ['04524', '서울 중구 세종대로 110'], ['03154', '서울 종로구 종로 1'], ['04050', '서울 마포구 양화로 45'],
  ['07335', '서울 영등포구 여의대로 108'], ['05551', '서울 송파구 올림픽로 300'], ['02841', '서울 성북구 보문로 168'], ['08826', '서울 관악구 관악로 1'],
  ['13529', '경기 성남시 분당구 판교역로 166'], ['16677', '경기 수원시 영통구 광교중앙로 140'], ['10391', '경기 고양시 일산서구 중앙로 1601'], ['14055', '경기 안양시 동안구 시민대로 235'],
  ['21999', '인천 연수구 센트럴로 123'], ['48058', '부산 해운대구 센텀중앙로 79'], ['47285', '부산 부산진구 중앙대로 672'], ['41911', '대구 중구 동성로 30'],
  ['35209', '대전 서구 둔산로 100'], ['61945', '광주 서구 상무중앙로 110'], ['44677', '울산 남구 삼산로 287'], ['54999', '전북 전주시 완산구 홍산로 245'],
  ['28502', '충북 청주시 상당구 상당로 155'], ['31116', '충남 천안시 서북구 불당21로 67'], ['26464', '강원 원주시 시청로 1'], ['51495', '경남 창원시 성산구 중앙대로 151'],
]
const DETAILS = ['101동 1203호', '2층', '302호', '1502호', 'B동 704호', '3층 사무실', '1층 편의점 옆', '205동 901호', '오피스텔 1108호', '단독주택']
const MESSAGES = [null, null, '문 앞에 놓아 주세요', '부재 시 경비실에 맡겨 주세요', '배송 전 연락 부탁드려요', '택배함에 넣어 주세요', '조심히 다뤄 주세요']

// ── 상품 인기도 (카탈로그 250개: 상의·하의가 더 잘 팔림, 몇 개는 특히 인기)
const catalog = buildCatalog()
const TOP_W = { TOP: 1.4, BOTTOM: 1.2, OUTER: 1.0, SHOES: 0.8, ACC: 0.7 }
const order = RG.shuffle(catalog.filter((p) => p.options.some((o) => o.status === '판매중')))
const productW = order.map((p, i) => [p, TOP_W[p.top] / Math.pow(i + 1, 0.75)])
const pickProduct = () => wpick(productW)

// ── 회원: 기존 고객 330명(91~175일 전 가입) + 기간 중 매일 가입
const members = []
function addMember(abs) { const m = { k: members.length + 1, ...makePerson(), abs, orders: 0, loyal: 0.3 + R() * 2.5 }; members.push(m); return m }
for (let i = 0; i < 330; i++) addMember(-(int(91, 175) * DAY) + minuteOfDay())
for (let d = DAYS; d >= 1; d--) { // 어제까지 (오늘 날짜는 넣는 시각보다 뒤일 수 있어 비움)
  const joins = Math.round((9 + 7 * (1 - d / DAYS)) * (0.7 + R() * 0.6) * (d >= 21 && d <= 24 ? 1.8 : 1))
  for (let i = 0; i < joins; i++) addMember(-d * DAY + minuteOfDay())
}
members.sort((a, b) => a.abs - b.abs).forEach((m, i) => (m.k = i + 1))

// ── 주문
const orders = []
const lines = []
const extraCarts = []
const logins = []
const PAY = [['카드', 55], ['간편결제', 33], ['가상계좌', 12]] // 앱이 받는 수단만 (계좌이체·휴대폰은 앱에 없음)
const CARDS = [['C01', 20], ['C02', 18], ['C03', 14], ['C04', 16], ['C05', 8], ['C06', 9], ['C07', 6], ['C08', 9]]
const CARD_BIN = { C01: '451842', C02: '540926', C03: '433290', C04: '536148', C05: '467309', C06: '405753', C07: '944541', C08: '625104' }
const EASY = [['카카오페이', 45], ['네이버페이', 35], ['토스페이', 20]]
const BANKS = ['004', '011', '020', '081', '088']
const CARRIERS = [['04', 70], ['05', 15], ['01', 10], ['06', 5]] // 계약 중인 택배사만 (롯데 08은 2026-06 계약 끝)
const FAIL = [['카드거절', 4], ['한도초과', 3], ['사용자취소', 5], ['인증실패', 2]]
const FAIL_TEXT = { 카드거절: '카드사 승인 거절', 한도초과: '한도 초과', 사용자취소: '결제창에서 취소', 인증실패: '본인 인증 실패' }

function nextShipSlot(payAbs) { // 오후 2시 전 결제는 그날 16~18시 발송, 아니면 다음 날
  const day = Math.floor(payAbs / DAY)
  const tod = payAbs - day * DAY
  return (tod < 14 * 60 ? day : day + 1) * DAY + 16 * 60 + int(0, 120)
}

for (let d = DAYS; d >= 1; d--) {
  const trend = 34 + 24 * (1 - d / DAYS)
  const promo = d >= 21 && d <= 24 ? 1.75 : 1 // 시즌 세일 나흘
  const count = Math.round(trend * promo * (0.78 + R() * 0.44))
  for (let i = 0; i < count; i++) {
    const t = minuteOfDay()
    const abs = -d * DAY + t
    // 사는 사람: 70%는 이미 가입한 단골 쪽, 30%는 최근 가입자의 첫 구매
    const joined = members.filter((m) => m.abs < abs - 30)
    if (!joined.length) continue
    let m
    if (R() < 0.3) {
      const recent = joined.filter((x) => x.abs > abs - 3 * DAY)
      m = recent.length ? pick(recent) : pick(joined)
    } else {
      m = wpick(joined.slice(-600).map((x) => [x, x.loyal * (1 + x.orders)]))
    }
    m.orders++
    const k = orders.length + 1
    const method = wpick(PAY)
    const o = {
      k, m: m.k, abs, ch: wpick([['모바일웹', 50], ['앱', 33], ['PC웹', 17]]), entry: R() < 0.7 ? '장바구니' : '바로구매',
      method, easy: method === '간편결제' ? wpick(EASY) : null,
      card: method === '카드' ? wpick(CARDS) : null, ctype: method === '카드' ? (R() < 0.8 ? '신용' : '체크') : null,
      inst: method === '카드' ? wpick([[0, 82], [2, 5], [3, 9], [6, 4]]) : null,
      bank: method === '가상계좌' ? pick(BANKS) : null, carrier: wpick(CARRIERS),
      addr: int(0, ADDRS.length - 1), detail: pick(DETAILS), msg: pick(MESSAGES), ip: `203.0.113.${int(1, 254)}`,
      fail: method === '카드' && R() < 0.06 ? wpick(FAIL) : null,
      payAbs: null, va: null, cancelAbs: null, shipAbs: null, deliverAbs: null, confirmAbs: null, confirmBy: null,
    }
    // 결제
    if (method === '가상계좌') {
      // 어제 주문: 아직 입금 전 (기한 = 주문 + 24시간. 넣는 시각에 기한이 지났으면 앱의 자동취소 배치가 취소함)
      if (d === 1) o.va = 'pending'
      else if (R() < 0.22) o.va = 'expired'
      else { o.va = 'paid'; o.payAbs = abs + int(20, 20 * 60) }
    } else o.payAbs = abs + int(1, 4)
    if (o.payAbs != null) o.payAbs = Math.min(o.payAbs, Math.max(abs, -1)) // 결제가 오늘 0시를 넘지 않게
    if (o.card) o.masked = CARD_BIN[o.card] + '******' + String(int(0, 9999)).padStart(4, '0')
    // 결제 뒤: 취소(카드·간편결제만, 발송 전) 또는 발송 → 배송완료 → 구매확정
    if (o.payAbs != null) {
      const ship = nextShipSlot(o.payAbs)
      if ((method === '카드' || method === '간편결제') && R() < 0.05) {
        const c = o.payAbs + int(30, 20 * 60)
        if (c < Math.min(ship, SAFE)) o.cancelAbs = c
      }
      if (o.cancelAbs == null && ship < SAFE) {
        o.shipAbs = ship
        const del = (Math.floor(ship / DAY) + (R() < 0.88 ? 1 : 2)) * DAY + int(10 * 60, 20 * 60)
        if (del < SAFE) {
          o.deliverAbs = del
          const byCustomer = R() < 0.3
          const conf = byCustomer ? del + int(2 * 60, 6 * DAY) : del + 7 * DAY + int(1, 10)
          if (conf < SAFE) { o.confirmAbs = conf; o.confirmBy = byCustomer ? '고객' : '시스템' }
        }
      }
    }
    orders.push(o)
    // 상품 줄 (같은 상품은 한 번만)
    const nLines = wpick([[1, 58], [2, 30], [3, 12]])
    const seen = new Set()
    for (let j = 1; j <= nLines; j++) {
      let p
      do { p = pickProduct() } while (seen.has(p.id))
      seen.add(p.id)
      const qty = wpick([[1, 88], [2, 10], [3, 2]])
      const cartAbs = o.entry === '장바구니' ? abs - wpick([[int(3, 60), 60], [int(60, 24 * 60), 28], [int(DAY, 3 * DAY), 12]]) : null
      lines.push({ o: k, n: j, p: p.id, top: p.top, pref: int(0, 99), qty, cartAbs, ret: 0, review: null })
    }
    // 로그인 (주문 조금 전)
    const before = Math.min(abs, ...lines.filter((l) => l.o === k && l.cartAbs != null).map((l) => l.cartAbs))
    logins.push({ m: m.k, abs: before - int(2, 40), ok: 1 })
  }
}

// 반품 (배송완료 주문의 3.5%, 한 줄)
const returns = []
for (const o of orders) {
  // 카드·간편결제만 (입금 결제의 반품 환불은 고객이 환불 계좌를 1원 인증해야 해서 이력 데이터에서는 뺌)
  if (o.deliverAbs == null || R() >= 0.035 || !(o.method === '카드' || o.method === '간편결제')) continue
  const req = o.deliverAbs + int(6 * 60, 5 * DAY)
  const pickShip = (Math.floor(req / DAY) + 1) * DAY + int(13 * 60, 17 * 60)
  const received = pickShip + DAY + int(-120, 180)
  const done = received + int(60, 240)
  if (done >= SAFE) continue
  const ls = lines.filter((l) => l.o === o.k)
  const l = pick(ls)
  l.ret = 1
  returns.push({ o: o.k, req, pickShip, received, done, detail: pick(['사이즈가 생각보다 커요', '사진과 색이 달라요', '마음이 바뀌었어요', '핏이 안 맞아요', '다른 색으로 다시 살게요']) })
  // 전부 반품한 주문은 구매확정 안 함 (앱 자동 구매확정도 건너뜀), 나머지 줄이 있으면 반품 끝난 뒤 확정
  if (ls.length === 1) { o.confirmAbs = null; o.confirmBy = null } else if (o.confirmAbs != null && o.confirmAbs < done) o.confirmAbs = Math.min(done + int(60, 600), SAFE - 1)
}

// 후기 (구매확정한 줄의 22%)
const REVIEW_TEXT = {
  5: ['생각보다 훨씬 예뻐요. 재질도 좋고 마감도 깔끔합니다.', '두 번째 구매예요. 역시 만족합니다!', '핏이 정말 예쁘고 편해요. 색깔별로 사고 싶어요.', '배송 빠르고 포장도 꼼꼼했어요. 추천합니다.', '사진이랑 똑같아요. 데일리로 잘 입을 것 같아요.', '가격 대비 퀄리티 최고예요.', '선물했는데 너무 좋아하네요.'],
  4: ['전체적으로 만족해요. 다만 생각보다 조금 얇아요.', '예쁜데 사이즈가 살짝 커요. 한 치수 작게 추천해요.', '색감이 화면보다 조금 진해요. 그래도 예뻐요.', '편하게 잘 입고 있어요. 세탁 후 줄어듦은 없었어요.', '무난하고 좋아요. 배송이 하루 늦었어요.'],
  3: ['그냥 무난해요. 가격 생각하면 괜찮은 편.', '사이즈가 애매해요. 교환할까 고민 중입니다.', '재질이 생각과 조금 달라요.'],
  2: ['봉제선이 조금 거칠어요. 아쉽네요.', '색이 사진과 많이 달라요.'],
  1: ['한 번 세탁했는데 보풀이 많이 생겼어요.'],
}
let confirmedLines = 0
for (const l of lines) {
  const o = orders[l.o - 1]
  if (o.confirmAbs == null || l.ret) continue
  confirmedLines++
  if (R() >= 0.22) continue
  const at = o.confirmAbs + int(10, 3 * DAY)
  if (at >= SAFE) continue
  const rating = wpick([[5, 55], [4, 28], [3, 10], [2, 4], [1, 3]])
  const wearable = l.top !== 'ACC'
  l.review = {
    rating, text: pick(REVIEW_TEXT[rating]), abs: at,
    size: wearable ? wpick([['정사이즈', 70], ['커요', 18], ['작아요', 12]]) : null,
    h: wearable && R() < 0.5 ? int(152, 185) : null, w: wearable && R() < 0.4 ? int(42, 82) : null,
  }
}

// 사고 끝나지 않은 장바구니 담기 (전환 안 된 담기: 회원 70%, 비회원 30%)
const converted = lines.filter((l) => l.cartAbs != null).length
for (let i = 0; i < Math.round(converted * 1.6); i++) {
  const abs = -int(1, DAYS) * DAY + minuteOfDay()
  const joined = members.filter((m) => m.abs < abs)
  const asMember = R() < 0.7 && joined.length
  const p = pickProduct()
  const m = asMember ? pick(joined.slice(-800)) : null
  extraCarts.push({ m: m ? m.k : null, guest: m ? null : `g-${int(100000, 999999)}${int(10, 99)}`, p: p.id, pref: int(0, 99), qty: wpick([[1, 85], [2, 13], [3, 2]]), ch: wpick([['모바일웹', 55], ['앱', 28], ['PC웹', 17]]), abs })
  if (m) logins.push({ m: m.k, abs: abs - int(1, 30), ok: 1 })
}
// 둘러보기 로그인 (주문 없이) + 가끔 비밀번호 틀림
for (const m of members) {
  const visits = Math.round(((0 - Math.max(m.abs, -DAYS * DAY)) / DAY / 7) * (0.4 + R() * 1.2))
  for (let i = 0; i < visits && m.abs + 5 < -30; i++) {
    const abs = int(Math.max(m.abs + 5, -DAYS * DAY), -30)
    if (R() < 0.04) logins.push({ m: m.k, abs: abs - 1, ok: 0 })
    logins.push({ m: m.k, abs, ok: 1 })
  }
  logins.push({ m: m.k, abs: Math.min(m.abs + int(1, 5), -1), ok: 1 }) // 가입 직후 첫 로그인
}

// 비용 계획: 광고비(거의 매일) · 포장재(1주마다). 택배운임·결제수수료·인건비는 SQL이 실제 데이터로 계산
const costs = []
for (let d = DAYS; d >= 1; d--) {
  if (R() < 0.85) costs.push({ d, type: '광고비', amount: Math.round((120000 + R() * 260000) * (d >= 21 && d <= 26 ? 2.2 : 1) / 1000) * 1000, memo: pick(['인스타그램 광고', '네이버 검색광고', '카카오 모먼트', '유튜브 범퍼 광고']) })
  if (d % 7 === 3) costs.push({ d, type: '포장재', amount: int(28, 42) * 10000, memo: '택배 상자·폴리백·완충재' })
}

// ── SQL
const out = []
const sql = (s) => out.push(s)
function bulk(table, cols, rows, fn) {
  for (let i = 0; i < rows.length; i += 400) {
    sql(`INSERT INTO ${table} (${cols}) VALUES\n${rows.slice(i, i + 400).map((r) => `(${fn(r).join(',')})`).join(',\n')};`)
  }
}
const SQL_BODY = fs.readFileSync(path.join(path.dirname(fileURLToPath(import.meta.url)), 'history_apply.sql'), 'utf8')

sql(`-- 생성: node tools/demo/history.mjs (직접 고치지 않음). 계획 표(DEMO_*) → history_apply.sql이 업무 표로 옮기고 지움
-- 회원 ${members.length} · 주문 ${orders.length} · 상품 줄 ${lines.length} · 반품 ${returns.length} · 후기 ${lines.filter((l) => l.review).length} · 장바구니 담기 ${converted + extraCarts.length} · 로그인 ${logins.length}
SET NAMES utf8mb4 COLLATE utf8mb4_0900_as_cs;
SET SESSION sql_mode = CONCAT(@@SESSION.sql_mode, ',PIPES_AS_CONCAT');
DROP TABLE IF EXISTS DEMO_M, DEMO_O, DEMO_L, DEMO_R, DEMO_C, DEMO_G, DEMO_K;
CREATE TABLE DEMO_M (k INT PRIMARY KEY, name VARCHAR(20), gender VARCHAR(2), birth DATE, login VARCHAR(30), email VARCHAR(60), phone VARCHAR(20), ab INT);
CREATE TABLE DEMO_O (k INT PRIMARY KEY, m INT, ab INT, ch VARCHAR(10), entry VARCHAR(10), method VARCHAR(10), easy VARCHAR(10), card VARCHAR(5), ctype VARCHAR(4), inst INT, masked VARCHAR(20),
  bank VARCHAR(5), carrier VARCHAR(5), zip VARCHAR(5), road VARCHAR(100), detail VARCHAR(50), msg VARCHAR(100), ip VARCHAR(45), fail VARCHAR(10), fail_text VARCHAR(50),
  va VARCHAR(10), pay_ab INT, cancel_ab INT, ship_ab INT, deliver_ab INT, confirm_ab INT, confirm_by VARCHAR(10));
CREATE TABLE DEMO_L (o INT, n INT, p BIGINT, pref INT, qty INT, cart_ab INT, ret TINYINT, rv_rating INT, rv_text VARCHAR(200), rv_size VARCHAR(10), rv_h INT, rv_w INT, rv_ab INT, PRIMARY KEY (o, n));
CREATE TABLE DEMO_R (o INT PRIMARY KEY, req_ab INT, pick_ab INT, recv_ab INT, done_ab INT, detail VARCHAR(100));
CREATE TABLE DEMO_C (m INT, guest VARCHAR(30), p BIGINT, pref INT, qty INT, ch VARCHAR(10), ab INT);
CREATE TABLE DEMO_G (m INT, ab INT, ok TINYINT);
CREATE TABLE DEMO_K (d INT, type VARCHAR(10), amount BIGINT, memo VARCHAR(100));`)
bulk('DEMO_M', 'k, name, gender, birth, login, email, phone, ab', members, (m) => [m.k, q(m.name), q(m.gender), q(m.birth), q(m.login), q(m.email), q(m.phone), m.abs])
bulk('DEMO_O', 'k, m, ab, ch, entry, method, easy, card, ctype, inst, masked, bank, carrier, zip, road, detail, msg, ip, fail, fail_text, va, pay_ab, cancel_ab, ship_ab, deliver_ab, confirm_ab, confirm_by', orders, (o) => [
  o.k, o.m, o.abs, q(o.ch), q(o.entry), q(o.method), q(o.easy), q(o.card), q(o.ctype), n(o.inst), q(o.masked), q(o.bank), q(o.carrier), q(ADDRS[o.addr][0]), q(ADDRS[o.addr][1]), q(o.detail), q(o.msg), q(o.ip),
  q(o.fail), q(o.fail && FAIL_TEXT[o.fail]), q(o.va), n(o.payAbs), n(o.cancelAbs), n(o.shipAbs), n(o.deliverAbs), n(o.confirmAbs), q(o.confirmBy)])
bulk('DEMO_L', 'o, n, p, pref, qty, cart_ab, ret, rv_rating, rv_text, rv_size, rv_h, rv_w, rv_ab', lines, (l) => [
  l.o, l.n, l.p, l.pref, l.qty, n(l.cartAbs), l.ret, n(l.review?.rating), q(l.review?.text), q(l.review?.size), n(l.review?.h), n(l.review?.w), n(l.review?.abs)])
bulk('DEMO_R', 'o, req_ab, pick_ab, recv_ab, done_ab, detail', returns, (r) => [r.o, r.req, r.pickShip, r.received, r.done, q(r.detail)])
bulk('DEMO_C', 'm, guest, p, pref, qty, ch, ab', extraCarts, (c) => [n(c.m), q(c.guest), c.p, c.pref, c.qty, q(c.ch), c.abs])
bulk('DEMO_G', 'm, ab, ok', logins, (g) => [g.m, g.abs, g.ok])
bulk('DEMO_K', 'd, type, amount, memo', costs, (c) => [c.d, q(c.type), c.amount, q(c.memo)])
sql(SQL_BODY)

const text = out.join('\n') + '\n'
fs.mkdirSync(path.join(ROOT, 'out'), { recursive: true })
fs.writeFileSync(path.join(ROOT, 'out/zz_demo_history.sql'), text)
fs.writeFileSync(path.join(ROOT, 'deploy/initdb/zz_demo_history.sql.gz'), zlib.gzipSync(Buffer.from(text), { level: 9 }))
console.log(`회원 ${members.length} · 주문 ${orders.length} (취소 ${orders.filter((o) => o.cancelAbs != null).length}, 입금기한만료 ${orders.filter((o) => o.va === 'expired').length}, 구매확정 ${orders.filter((o) => o.confirmAbs != null).length}) · 줄 ${lines.length} · 반품 ${returns.length} · 후기 ${lines.filter((l) => l.review).length}/${confirmedLines} · 담기 ${converted + extraCarts.length} · 로그인 ${logins.length} · 비용 ${costs.length}`)
console.log(`→ deploy/initdb/zz_demo_history.sql.gz (${(fs.statSync(path.join(ROOT, 'deploy/initdb/zz_demo_history.sql.gz')).size / 1024).toFixed(0)} KB)`)
