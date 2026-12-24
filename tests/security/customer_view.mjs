// 고객에게 내부 정보가 새는지 시험 (2026-12-24): 관리자 아이디·이름, 관리자 메모, 원가·정확한 재고, DB 규칙 이름이 고객 응답에 없어야 함
//   고객이 주문·결제하고 관리자가 상자 발송·적립금 지급·후기 숨김을 한 뒤, 고객·비로그인으로 볼 수 있는 응답을 모두 뒤져 봄 (화면에 안 보여도 F12로 보이므로 응답을 봄)
//   local 프로필 서버만 상대로 (devCode를 씀). 사용법: node tests/security/customer_view.mjs [주소]     DB: SQL_DB(기본 shop) · MYSQL_C(기본 mysql84)
import { execFileSync } from 'node:child_process'
const B = process.argv[2] ?? 'http://localhost:8081'
let ok = 0, ng = 0
const want = (name, cond, got) => { cond ? ok++ : ng++; console.log(`${cond ? 'OK ' : 'NG '} ${name}${cond ? '' : ' :: ' + JSON.stringify(got)?.slice(0, 500)}`) }
const sql = (q) => execFileSync('docker', ['exec', process.env.MYSQL_C ?? 'mysql84', 'mysql', '-uroot', '-proot', '-N', '--default-character-set=utf8mb4', process.env.SQL_DB ?? 'shop', '-e', q], { encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'] }).trim()

class Browser {
  jar = new Map()
  async call(method, path, body) {
    if (!this.jar.has('XSRF-TOKEN') && path !== '/api/auth/csrf') await this.call('GET', '/api/auth/csrf')
    const r = await fetch(B + path, { method, body: body === undefined ? undefined : JSON.stringify(body), headers: { 'Content-Type': 'application/json',
      Cookie: [...this.jar].map(([k, v]) => `${k}=${v}`).join('; '), 'X-XSRF-TOKEN': this.jar.get('XSRF-TOKEN') ?? '' } })
    for (const c of r.headers.getSetCookie()) { const [k, v] = c.split(';')[0].split(/=(.*)/s); v ? this.jar.set(k, v) : this.jar.delete(k) }
    const text = await r.text(); let j = null; try { j = JSON.parse(text) } catch { /* 본문 없음 */ }
    return { status: r.status, body: j, text }
  }
}
const need = (r, what) => { if (r.status >= 300) { console.log(`NG  준비 실패: ${what} ${r.status} ${r.text.slice(0, 300)}`); process.exit(1) } return r.body }

// ── 새면 안 되는 것
const admins = sql("SELECT CONCAT(ADMIN_ID, '\\t', ADMIN_NAME) FROM ADMIN").split('\n').flatMap((l) => l.trim().split('\t'))
const BAD_KEY = /admin(Id|Name|Memo)$|^(createdBy|updatedBy|handledBy|holdReason|failType|actor|unitCost|purchaseCost|safetyStock|stockQty|nonsaleQty|adminMemo|inspectionMemo|suspendReason)$/i
const SECRET = `내부메모${Date.now()}`   // 관리자가 적는 이유에 넣고, 고객 응답에서 찾음
const BAD_TEXT = new RegExp(`${SECRET}|관리자 지급|승인 후 처리 실패|처리 오류|TRG_|\\bCK_|\\bUQ_|-20\\d{3}\\b`)
function leaks(o, path = '') {
  if (Array.isArray(o)) return o.flatMap((x, i) => leaks(x, `${path}[${i}]`))
  if (o && typeof o === 'object') return Object.entries(o).flatMap(([k, v]) => [...(BAD_KEY.test(k) ? [`${path}.${k}`] : []), ...leaks(v, `${path}.${k}`)])
  return typeof o === 'string' && (admins.includes(o) || BAD_TEXT.test(o)) ? [`${path}=${o}`] : []
}
want('판정 자체 확인: 관리자 아이디·칸 이름을 잡아냄', leaks({ boxes: [{ adminId: null }, { x: admins[0] }] }).length === 2, admins)

// ── 준비: 고객 주문·결제 → 관리자 발송·적립금·후기 숨김
const c = new Browser(), run = Date.now(), tail = String(run).slice(-8), id = `view${run}`.slice(0, 20), PW = 'Customer-view-2026!'
const phone = `010-5${tail.slice(1, 4)}-${tail.slice(4)}`
const sent = need(await c.call('POST', '/api/auth/phone/send', { phone }), '인증번호')
need(await c.call('POST', '/api/auth/phone/verify', { phone, code: sent.devCode }), '휴대폰 인증')
const terms = (await c.call('GET', '/api/terms/signup')).text.match(/"termsId":\d+/g).map((x) => Number(x.split(':')[1]))
need(await c.call('POST', '/api/members', { loginId: id, password: PW, memberName: '노출시험', memberPhone: phone, memberEmail: `${id}@example.com`, agreedTermsIds: terms }), '가입')
need(await c.call('POST', '/api/auth/login', { loginId: id, password: PW }), '로그인')
// 재고가 넉넉한(11개 이상) 상품: 정확한 수가 나가면 안 되는 경우
const [productId, optionSeq, stock] = sql(`SELECT O.PRODUCT_ID, O.OPTION_SEQ, O.STOCK_QTY FROM PRODUCT_OPTION O JOIN PRODUCT P ON P.PRODUCT_ID = O.PRODUCT_ID
  WHERE P.PRODUCT_STATUS = '판매중' AND P.SALE_TYPE = '판매' AND O.OPTION_STATUS = '판매중' AND O.STOCK_QTY BETWEEN 15 AND 500
    AND NOT EXISTS (SELECT 1 FROM PROMOTION X WHERE X.TARGET_PRODUCT_ID = P.PRODUCT_ID) ORDER BY O.PRODUCT_ID LIMIT 1`).split('\t').map(Number)
const items = [{ productId, optionSeq, quantity: 1 }], sheets = []
async function order(n, items) {
  const s = need(await c.call('POST', '/api/orders/sheet', { items }), '주문서'); sheets.push(s)
  return need(await c.call('POST', '/api/orders', { items, receiver: { name: '노출시험', phone, zipcode: '06236', roadAddress: '서울 강남구 테헤란로 1' }, usePoint: 0, agreed: true,
    termsId: s.notice.termsId, requestKey: `view-${run}-${n}`, expectedFinalAmount: s.pricing.finalAmount }), '주문').orderNo
}
const pay = (no, key) => c.call('POST', `/api/orders/${no}/pay`, { cardCompanyCode: 'C03', installmentMonths: 0, idempotencyKey: `view-${run}-${key}`, simulateDecline: false })
const paid = await order(1, items)
need(await pay(paid, 1), '결제')
// 얼마 안 남은 옵션을 두 주문이 동시에 결제 → 진 쪽은 카드 승인 뒤 처리 실패로 자동 승인취소 (이때 남는 내부 문구가 고객에게 가면 안 됨)
const [lowId, lowSeq, lowQty] = sql(`SELECT O.PRODUCT_ID, O.OPTION_SEQ, O.STOCK_QTY FROM PRODUCT_OPTION O JOIN PRODUCT P ON P.PRODUCT_ID = O.PRODUCT_ID
  WHERE P.PRODUCT_STATUS = '판매중' AND P.SALE_TYPE = '판매' AND O.OPTION_STATUS = '판매중' AND O.STOCK_QTY BETWEEN 1 AND 5
    AND NOT EXISTS (SELECT 1 FROM PROMOTION X WHERE X.TARGET_PRODUCT_ID = P.PRODUCT_ID) ORDER BY O.STOCK_QTY, O.PRODUCT_ID DESC LIMIT 1`).split('\t').map(Number)
const low = [{ productId: lowId, optionSeq: lowSeq, quantity: lowQty }], pair = [await order(2, low), await order(3, low)]
need(await c.call('POST', '/api/dev/fake-pg/approve-delay?millis=1500'), '승인 늦추기')
const raced = await Promise.all(pair.map((no, i) => pay(no, i + 2)))
await c.call('POST', '/api/dev/fake-pg/approve-delay?millis=0')
const failed = pair[raced.findIndex((r) => r.body?.code === 'PAY_SOLD_OUT')]
want('준비: 동시 결제에서 진 주문이 있음', failed, raced)
need(await c.call('POST', '/api/cart/items', { items }), '장바구니')

const a = new Browser(), A = '/api/admin/auth'
const first = need(await a.call('POST', `${A}/login`, { adminId: 'admin02', password: 'admin1234!' }), '관리자 로그인')
need(await a.call('POST', `${A}/otp`, { code: first.devCode }), '관리자 2차 인증')
need(await a.call('POST', `${A}/step-up`, { code: (await a.call('GET', `${A}/step-up`)).body.devCode }), '관리자 다시 인증')
const box = need(await a.call('POST', `/api/admin/orders/${paid}/boxes`, { lines: [{ orderCode: 1, qty: 1 }] }), '상자').dispatchId
need(await a.call('PUT', `/api/admin/boxes/${box}/tracking`, { carrierCode: '04', trackingNo: `55${tail}${tail.slice(0, 2)}` }), '운송장')
need(await a.call('POST', `/api/admin/boxes/${box}/ship`), '발송')
need(await a.call('POST', `/api/admin/boxes/${box}/deliver`), '배송완료')
const memberId = sql(`SELECT MEMBER_ID FROM MEMBER WHERE LOGIN_ID = '${id}'`)
need(await a.call('POST', `/api/admin/members/${memberId}/points`, { amount: 100, reason: SECRET }), '적립금 지급')
need(await c.call('POST', `/api/orders/${paid}/confirm`), '구매확정')
const REVIEW = `숨길 후기입니다 ${run}`
const review = need(await c.call('POST', '/api/reviews', { orderNo: paid, orderCode: 1, rating: 1, content: REVIEW, photos: [] }), '후기')
const reviewId = review?.reviewId ?? sql(`SELECT REVIEW_ID FROM REVIEW WHERE ORDER_NO = '${paid}'`)
need(await a.call('POST', `/api/admin/reviews/${reviewId}/status`, { status: '숨김', reason: SECRET }), '후기 숨김')

// ── 고객이 볼 수 있는 것
console.log('\n== 고객 응답 뒤지기')
const detail = (await c.call('GET', `/api/orders/${paid}`)).body, bad = (await c.call('GET', `/api/orders/${failed}`)).body
want('주문 상세(발송됨): 상자가 보이고 내부 정보는 없음', detail.boxes?.[0]?.trackingNo && leaks(detail).length === 0, leaks(detail))
want('주문 상세(결제 실패): 쉬운 문장만', bad.head.failReason === '결제를 완료하지 못했습니다.' && leaks(bad).length === 0, bad.head.failReason)
const points = (await c.call('GET', '/api/mypage/points')).body
want('적립금: 지급은 보이고 관리자가 적은 이유는 없음', points.history.some((h) => h.reason === '적립금 지급') && leaks(points).length === 0, points.history)
const cart = (await c.call('GET', '/api/cart')).body
want(`얼마 안 남았으면(${lowQty}개) 수를 알려 줌`, sheets[1].lines[0].stockLeft === lowQty, sheets[1].lines[0])
want(`장바구니·주문서: 재고가 넉넉하면(${stock}개) 수를 안 보냄`, cart.items?.[0]?.stockLeft === null && sheets[0].lines[0].stockLeft === null && leaks([cart, sheets]).length === 0, [cart.items?.[0], sheets[0].lines[0]])
const PUBLIC = ['/api/home', '/api/categories', '/api/products', `/api/products/${productId}`, `/api/products/${productId}/reviews`, `/api/products/${productId}/qna`, '/api/products/105', '/api/products/105/reviews', '/api/products/105/qna',
  '/api/shipping-policy', '/api/health', '/api/auth/session', '/api/terms/signup', '/api/orders/banks', '/api/orders/card-companies']
const MINE = ['/api/orders', '/api/cart', '/api/wishes', '/api/mypage/profile', '/api/mypage/addresses', '/api/mypage/points', '/api/mypage/reviews', '/api/mypage/inquiries', '/api/mypage/notifications',
  '/api/mypage/restock', '/api/mypage/marketing', '/api/mypage/withdraw', '/api/mypage/social', `/api/orders/${paid}/lines/1/exchange-options?qty=1`]
for (const [who, b, urls] of [['고객', c, [...PUBLIC, ...MINE]], ['비로그인', new Browser(), PUBLIC]]) {
  for (const u of urls) {
    const r = await b.call('GET', u), found = leaks(r.body)
    const optional = who === '비로그인' && r.status === 401   // 로그인해야 보이는 것이면 새는 것도 없음
    want(`${who} ${u.replace(paid, '{주문}')}`, (r.status === 200 || optional) && found.length === 0, { status: r.status, found })
  }
}
const shown = await new Browser().call('GET', `/api/products/${productId}/reviews`)
want('숨긴 후기는 다른 사람에게 흔적 없음', !shown.text.includes(REVIEW) && !shown.text.includes('숨김'), shown.text)

// ── DB 규칙에 막혔을 때 (local은 개발용 rule 칸이 켜져 있어 code·message만 봄. 운영에서 꺼지는 것은 CustomerFacingTest)
const p2 = `010-6${tail.slice(1, 4)}-${tail.slice(4)}`, n = new Browser()
await n.call('POST', '/api/auth/phone/verify', { phone: p2, code: (await n.call('POST', '/api/auth/phone/send', { phone: p2 })).body.devCode })
const dup = await n.call('POST', '/api/members', { loginId: id, password: PW, memberName: '노출시험', memberPhone: p2, memberEmail: `x${id}@example.com`, agreedTermsIds: terms })
want('아이디 중복: 제약 이름 대신 쉬운 코드', dup.status === 409 && dup.body.code === 'LOGIN_ID_TAKEN' && leaks([dup.body.code, dup.body.message]).length === 0, dup.body)

// ── 관리자는 그대로 볼 수 있어야 함
console.log('\n== 관리자 화면에는 남아 있음')
const ad = (await a.call('GET', `/api/admin/orders/${paid}`)).body, af = (await a.call('GET', `/api/admin/orders/${failed}`)).body
want('상자 담당 관리자', ad.boxes?.[0]?.adminId === 'admin02', ad.boxes)
want('결제 실패 원문', af.head?.failReason?.includes('승인 후 처리 실패'), af.head?.failReason)
want('적립금 지급 이유', (await a.call('GET', `/api/admin/members/${memberId}`)).text.includes(SECRET))
console.log(`\n고객 노출 시험: 통과 ${ok}, 실패 ${ng}`)
process.exit(ng ? 1 : 0)
