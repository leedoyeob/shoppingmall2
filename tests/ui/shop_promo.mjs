import { open, step, result, sleep, adminLogin } from './b.mjs'
// 화면 시험 (2026-12-16): node tests/ui/<이 파일> — 백엔드 8081 + npm run dev(5173) 띄운 뒤. 그림은 이 폴더에 저장 (.gitignore)
const b = await open(9336)
const A = await open(9337)  // 관리자 (1+1 행사 준비·정리)
await adminLogin(A)
const pad = (v) => String(v).padStart(2, '0'); const fmt = (x) => `${x.getFullYear()}-${pad(x.getMonth() + 1)}-${pad(x.getDate())}T${pad(x.getHours())}:${pad(x.getMinutes())}:${pad(x.getSeconds())}`
const now = new Date(), end = new Date(Date.now() + 86400000)
for (const r of JSON.parse((await A.api('GET', '/admin/promotions')).body).rows) if ([1001, 1002].includes(r.targetProductId) && r.use) await A.api('PUT', `/admin/promotions/${r.promotionId}`, { use: false })
const bogo = JSON.parse((await A.api('POST', '/admin/promotions', { type: '1+1', name: '화면 시험 1+1', targetProductId: 1001, startAt: fmt(now), endAt: fmt(end) })).body).promotionId
// 1002 특가 (133,000원 → 119,000원): 시험 DB를 새로 만들면 없으므로 시험이 직접 만듦
const deal = JSON.parse((await A.api('POST', '/admin/promotions', { type: '특가', name: '화면 시험 특가', targetProductId: 1002, specialPrice: 119000, startAt: fmt(now), endAt: fmt(end) })).body).promotionId
console.log('1+1 행사', bogo, '특가', deal)
// 회원 만들기 (API) → 화면 로그인
await b.go('/login')
const id = ('u' + Date.now()).slice(0, 14), phone = '010-' + String(1000 + Math.floor(Math.random() * 9000)) + '-' + String(1000 + Math.floor(Math.random() * 9000))
const code = JSON.parse((await b.api('POST', '/auth/phone/send', { phone })).body).devCode
await b.api('POST', '/auth/phone/verify', { phone, code })
const terms = JSON.parse((await b.api('GET', '/terms/signup')).body).map((t) => t.termsId)
const sg = await b.api('POST', '/members', { loginId: id, password: 'shop-test-77', memberName: '화면시험', memberPhone: phone, memberEmail: id + '@example.com', agreedTermsIds: terms }); console.log('가입', sg.status, sg.body)
await step('회원 로그인 (화면)', async () => {
  await b.go('/login'); await b.fill('input[autocomplete=username]', id); await b.fill('input[type=password]', 'shop-test-77')
  await b.js(`document.querySelector('main form button[type=submit]').click()`); await b.until(`!location.pathname.includes('login')`, '로그인 후 이동')
})
console.log('주소', (await b.api('POST', '/mypage/addresses', { alias: '집', receiverName: '화면시험', receiverPhone: '010-5555-6666', zipcode: '06236', baseAddress: '서울 강남구 테헤란로 1', detailAddress: '101호', makeDefault: true })).status)
await step('목록: 특가·1+1 표시', async () => {
  await b.go('/search?q=' + encodeURIComponent('블레이저')); await b.has('언스트럭쳐드')
  const t = await b.js(`[...document.querySelectorAll('.promo-tag')].map(e=>e.closest('a,li,article')?.innerText.split('\\n')[0]+' → '+e.innerText).join(' | ')`)
  console.log('   ', t); if (!t.includes('특가') || !t.includes('1+1')) throw new Error('표시 없음')
})
await b.shot('shop_list.png', 'main')
await step('상세(1002): 특가가 판매가 · 행사 안내', async () => {
  await b.go('/product/1002'); await b.has('119,000원'); await b.has('평소 133,000원 → 119,000원'); await b.has('이상 사면 사은품 에코백')
})
await b.shot('shop_pdp_special.png', '.pdp-info, main')
await step('상세(1002): 옵션 골라 장바구니', async () => {
  await b.js(`document.querySelector('.pdp-boxes button:not(.off)').click()`); await sleep(200)
  await b.js(`[...document.querySelectorAll('.pdp-boxes')][1].querySelector('button:not([disabled])').click()`); await sleep(300)
  await b.click('장바구니 담기'); await b.has('장바구니 보기')
})
await step('상세(1001): 1+1 안내 → 옵션 골라 장바구니', async () => {
  await b.go('/product/1001'); await b.has('화면 시험 1+1 · 1개 사면 같은 옵션 1개 더')
  await b.js(`document.querySelector('.pdp-boxes button:not(.off)').click()`); await sleep(200)
  await b.js(`[...document.querySelectorAll('.pdp-boxes')][1].querySelector('button:not([disabled])').click()`); await sleep(300)
  await b.click('장바구니 담기'); await b.has('장바구니 보기')
})
await step('장바구니: 특가·1+1 표시', async () => {
  await b.go('/cart'); await b.has('119,000원'); const t = await b.js(`[...document.querySelectorAll('.promo-tag')].map(e=>e.innerText).join(',')`)
  if (!t.includes('특가') || !t.includes('1+1')) throw new Error('표시: ' + t)
})
await b.shot('shop_cart.png', 'main')
await step('주문서: 증정 줄 2개 (1+1 · 사은품) · 안내', async () => {
  await b.click('ORDER'); await b.until(`location.pathname.includes('order')`, '주문서'); await b.has('1+1 증정'); await b.has('사은품 에코백'); await b.has('사은품은 일부만 취소')
})
await b.shot('shop_sheet.png', '.order-main')
let orderNo
await step('주문서 → 결제 (카드)', async () => {
  await b.js(`[...document.querySelectorAll('input[type=checkbox]')].forEach(c=>{if(!c.checked)c.click()})`); await sleep(500)
  await b.until(`!document.querySelector('button.btn-block[type=submit]').disabled`, '결제 버튼 켜짐')
  await b.js(`document.querySelector('button.btn-block[type=submit]').click()`); await b.has('결제하기')
  // 결제하기 단추는 카드사 목록을 불러온 뒤에 켜짐
  await b.until(`[...document.querySelectorAll('.modal button.btn-block, dialog button.btn-block')].some(e=>e.innerText.includes('결제하기')&&!e.disabled)`, '결제 단추 켜짐')
  await b.js(`[...document.querySelectorAll('.modal button.btn-block, dialog button.btn-block')].find(e=>e.innerText.includes('결제하기')).click()`)
  await b.until(`location.pathname.includes('/mypage/orders/')`, '주문 상세로 이동', 15000)
  orderNo = await b.js(`location.pathname.split('/').pop()`)
})
await step('주문 상세: 증정 줄 표시 · 후기·취소 대상 아님', async () => {
  await b.has('1+1 증정 (1번 상품)'); await b.has('사은품'); await b.has('특가')
})
await b.shot('shop_order.png', 'main')
await step('취소 창: 고를 수 있는 건 산 상품만 · 안내 문장', async () => {
  await b.click('취소 신청'); await b.has('1+1 증정품은 원래 상품을 취소한 수량만큼')
  const names = await b.js(`[...document.querySelectorAll('.modal li, dialog li')].map(l=>l.innerText.split('\\n')[0]).join(' | ')`)
  console.log('    취소 창 줄:', names); if (names.includes('에코백')) throw new Error('증정 줄이 보임')
})
await b.shot('shop_cancel.png')
console.log('errors', JSON.stringify(b.errors), JSON.stringify(A.errors), orderNo)
await A.api('PUT', `/admin/promotions/${bogo}`, { use: false })
await A.api('PUT', `/admin/promotions/${deal}`, { use: false })
b.close(); A.close(); result()
