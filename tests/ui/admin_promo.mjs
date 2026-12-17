import { open, step, result, sleep, adminLogin } from './b.mjs'
// 화면 시험 (2026-12-16): node tests/ui/<이 파일> — 백엔드 8081 + npm run dev(5173) 띄운 뒤. 그림은 이 폴더에 저장 (.gitignore)
const b = await open(9334)
const pad = (v) => String(v).padStart(2, '0'); const d = new Date(); const t = new Date(d.getTime() + 2 * 86400000)
const loc = (x) => `${x.getFullYear()}-${pad(x.getMonth() + 1)}-${pad(x.getDate())}T${pad(x.getHours())}:${pad(x.getMinutes())}`
// 시험 상품의 남은 행사 멈춤
await step('관리자 로그인 (화면)', async () => {
  await adminLogin(b)
})
const pre = await b.api('GET', '/admin/promotions')
for (const r of JSON.parse(pre.body).rows) if ([1003, 1002].includes(r.targetProductId) && r.use) await b.api('PUT', `/admin/promotions/${r.promotionId}`, { use: false })
await step('메뉴에 프로모션 · 누르면 목록', async () => {
  await b.go('/admin/dashboard'); await b.click('프로모션', 'nav'); await b.until(`location.pathname==='/admin/promotions'`, '주소'); await b.has('5만원 이상 에코백')
})
await step('행사 만들기 열기 → 종류 특가 → 상품 찾기', async () => {
  await b.click('행사 만들기'); await b.fill('종류', '특가'); await b.has('대상 상품')
  await b.fill('input[placeholder="상품명·코드로 찾기"]', '더블 블레이저'); await b.click('찾기'); await b.has('#1002')
  await b.click('#1002'); await b.has('· [자체제작] 언스트럭쳐드 더블 블레이저')
})
await step('특가가 판매가 이상이면 오류 문장', async () => {
  await b.fill('이름', '화면 시험 특가'); await b.fill('특가', '200000')
  await b.fill('시작', loc(d)); await b.fill('끝', loc(t))
  await b.click('만들기', 'form.problem-form'); await b.has('판매가(133,000원)보다 낮아야')
})
await b.shot('admin_promo_error.png', 'main')
await step('특가 119,000으로 만들기 → 목록에 진행중', async () => {
  await b.fill('특가', '119000'); await b.click('만들기', 'form.problem-form'); await b.has('행사 "화면 시험 특가"를 만들었습니다')
  await b.has('133,000원 → 119,000원')
})
await step('같은 상품 1+1 → 겹침 오류', async () => {
  await b.click('행사 만들기'); await b.fill('종류', '1+1'); await b.fill('이름', '겹침'); await b.fill('input[placeholder="상품명·코드로 찾기"]', '더블 블레이저'); await b.click('찾기'); await b.click('#1002')
  await b.fill('시작', loc(d)); await b.fill('끝', loc(t)); await b.click('만들기', 'form.problem-form'); await b.has('기간이 겹치는 행사')
  await b.click('닫기')
})
await step('사은품 고르기 목록 (비매품)', async () => {
  await b.click('행사 만들기'); await b.fill('종류', '사은품'); await b.has('사은품 에코백'); await b.click('닫기')
})
await step('진행중 탭', async () => { await b.click('진행중', '.admin-tabs'); await b.until(`location.search.includes('state')`, '탭 주소'); await b.has('화면 시험 특가') })
await b.shot('admin_promo_list.png', 'main')
await step('고치기 → 이름 바꿔 저장 (시작은 잠김)', async () => {
  const i = await b.js(`[...document.querySelectorAll('tbody tr')].findIndex(r=>r.innerText.includes('화면 시험 특가'))`)
  await b.js(`[...document.querySelectorAll('tbody tr')][${i}].querySelector('button').click()`); await sleep(300)
  await b.has('(이미 시작함)')
  if (!(await b.js(`[...document.querySelectorAll('label')].find(l=>l.innerText.startsWith('시작')).querySelector('input').disabled`))) throw new Error('시작 입력이 안 잠김')
  await b.fill('이름', '화면 시험 특가2'); await b.click('저장'); await b.has('"화면 시험 특가2"을 고쳤습니다')
})
console.log('errors', JSON.stringify(b.errors))
b.close(); result()
