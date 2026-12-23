import { open, step, result, sleep, adminLogin } from './b.mjs'
// 화면 시험 (2026-12-16): node tests/ui/<이 파일> — 백엔드 8081 + npm run dev(5173) 띄운 뒤. 그림은 이 폴더에 저장 (.gitignore)
// 앞 시나리오 회원으로 새 주문 (1+1 블레이저 + 특가 자켓) → 화면에서 취소 → 남은 것 배송 → 화면에서 반품
const [, , loginId] = process.argv
const b = await open(9339), A = await open(9340)
await adminLogin(A)
const pad = (v) => String(v).padStart(2, '0'); const fmt = (x) => `${x.getFullYear()}-${pad(x.getMonth() + 1)}-${pad(x.getDate())}T${pad(x.getHours())}:${pad(x.getMinutes())}:${pad(x.getSeconds())}`
for (const r of JSON.parse((await A.api('GET', '/admin/promotions')).body).rows) if (r.targetProductId === 1001 && r.use) await A.api('PUT', `/admin/promotions/${r.promotionId}`, { use: false })
const bogo = JSON.parse((await A.api('POST', '/admin/promotions', { type: '1+1', name: '화면 시험 1+1', targetProductId: 1001, startAt: fmt(new Date()), endAt: fmt(new Date(Date.now() + 86400000)) })).body).promotionId
await b.go('/login'); await b.fill('input[autocomplete=username]', loginId); await b.fill('input[type=password]', 'shop-test-77')
await b.js(`document.querySelector('main form button[type=submit]').click()`); await b.until(`!location.pathname.includes('login')`, '로그인')
// 주문·결제는 앞 시나리오에서 화면으로 확인함 → 여기서는 API로 빨리
const items = [{ productId: 1001, optionSeq: 2, quantity: 1 }, { productId: 1002, optionSeq: 2, quantity: 1 }]
const sh = JSON.parse((await b.api('POST', '/orders/sheet', { items })).body)
const cr = JSON.parse((await b.api('POST', '/orders', { items, receiver: { name: '화면시험', phone: '010-5555-6666', zipcode: '06236', roadAddress: '서울 강남구 테헤란로 1', addressDetail: '', message: '' }, usePoint: 0, agreed: true, termsId: sh.notice.termsId, requestKey: 'ui-' + Date.now(), expectedFinalAmount: sh.pricing.finalAmount })).body)
const NO = cr.orderNo
await b.api('POST', `/orders/${NO}/pay`, { cardCompanyCode: 'C03', installmentMonths: 0, idempotencyKey: 'ui-' + Date.now(), simulateDecline: false })
console.log('주문', NO, sh.pricing.finalAmount)
await step('취소 창: 산 상품만 고름 · 안내', async () => {
  await b.go('/mypage/orders/' + NO); await b.has('1+1 증정 (1번 상품)'); await b.click('취소 신청'); await b.has('1+1 증정품은 원래 상품을 취소한 수량만큼')
  const names = await b.js(`[...document.querySelectorAll('.cancel-picks li')].map(l=>l.innerText.split('\\n')[0]).join(' | ')`)
  console.log('    고를 수 있는 줄:', names); if (names.includes('에코백') || names.split('|').length !== 2) throw new Error('줄: ' + names)
})
await step('블레이저만 고르면 → 미리보기에 같이 취소되는 증정품', async () => {
  await b.js(`[...document.querySelectorAll('.cancel-picks li')].find(l=>l.innerText.includes('더블')).querySelector('input[type=checkbox]').click()`); await sleep(1200)
  await b.has('같이 취소되는 증정품'); console.log('    ', (await b.text('.modal .pay-info')).replace(/\n/g, ' / '))
})
await b.shot('shop_cancel.png', '.modal')
await step('취소하기 → 블레이저·1+1 증정 취소됨, 사은품은 남음', async () => {
  await b.click('선택한 상품 취소하기', '.modal'); await sleep(1500); await b.until(`!document.querySelector('.modal')`, '창 닫힘')
  const rows = await b.js(`[...document.querySelectorAll('.order-lines li')].map(l=>l.innerText.replace(/\\n/g,' ')).join('\\n')`); console.log(rows)
  const cancelled = rows.split('\n').filter((r) => r.includes('취소됨')).length
  if (cancelled !== 2 || !rows.split('\n').find((r) => r.includes('에코백') && !r.includes('취소됨'))) throw new Error('줄 상태가 기대와 다름')
})
await b.shot('shop_after_cancel.png', 'main')
// 관리자: 자켓만 골라 상자 → 사은품 자동 포함 확인 (화면)
await step('관리자 주문 상세: 증정품 안내 · 자켓만 골라 상자', async () => {
  await A.go('/admin/orders/' + NO); await A.has('증정품(1+1·사은품)은 따로 고르지 않아도 같이 담깁니다')
  await A.shot('admin_order_box.png', 'main')
  await A.js(`(()=>{for(const tr of document.querySelectorAll('tbody tr')){const s=tr.querySelector('select');if(!s)continue;const v=tr.innerText.includes('더블')?'1':'0';Object.getOwnPropertyDescriptor(HTMLSelectElement.prototype,'value').set.call(s,v);s.dispatchEvent(new Event('change',{bubbles:true}))}})()`); await sleep(300)
  await A.click('상자 만들기'); await A.has('상자를 만들었습니다')
})
const det = JSON.parse((await A.api('GET', '/admin/orders/' + NO)).body)
console.log('   안 보낸 수량', JSON.stringify(det.unsent), '상자', det.boxes.map((x) => x.dispatchId))
const bx = det.boxes[0].dispatchId
await A.api('PUT', `/admin/boxes/${bx}/tracking`, { carrierCode: '04', trackingNo: '7' + Date.now() }); await A.api('POST', `/admin/boxes/${bx}/ship`); await A.api('POST', `/admin/boxes/${bx}/deliver`)
await step('받은 뒤 반품 창: 산 상품만 · 안내 · 같이 보낼 증정품(사은품)', async () => {
  await b.go('/mypage/orders/' + NO); await b.click('반품·교환 신청'); await b.has('반품하면 1+1 증정품도')
  const names = await b.js(`[...document.querySelectorAll('.modal li')].map(l=>l.innerText.split('\\n')[0]).filter(Boolean).join(' | ')`)
  console.log('    반품 창 줄:', names); if (names.includes('에코백')) throw new Error('사은품이 고르게 나옴')
  await b.js(`(()=>{const c=document.querySelector('.modal li input[type=checkbox]');if(!c.checked)c.click()})()`); await sleep(300)
  await b.fill('.modal textarea', '사이즈가 작아요'); await sleep(1500)
  await b.has('같이 보낼 증정품'); console.log('    ', (await b.text('.modal .pay-info')).replace(/\n/g, ' / '))
})
await b.shot('shop_return.png', '.modal')
console.log('errors', JSON.stringify(b.errors), JSON.stringify(A.errors))
await A.api('PUT', `/admin/promotions/${bogo}`, { use: false })
b.close(); A.close(); result()
