// 마지막 재고 동시 결제 녹화 (docs/media/race_last_stock.gif 만들기)
// cd tools/race_gif && npm install && node rec.mjs && node make.mjs ../../docs/media/race_last_stock.gif
// 백엔드 8081(local) + 화면 5173이 떠 있어야 함
import { open, sleep, adminLogin } from '../../tests/ui/b.mjs'
import { writeFileSync } from 'node:fs'

const W = 560
const P = 1010, O = 1   // 스탠다드 워크 자켓 카멜 S

const A = await open(9451, W), Bw = await open(9452, W), ADM = await open(9453)
await adminLogin(ADM)
const unshipped = async () => JSON.parse((await ADM.api('GET', `/admin/stock/${P}/${O}`)).body).option.unshippedQty ?? 0
async function setStock(q) {
  const un = await unshipped()
  const sid = JSON.parse((await ADM.api('POST', '/admin/stocktakes', { memo: '동시 결제 녹화' })).body).stocktakeId
  await ADM.api('POST', `/admin/stocktakes/${sid}/lines`, { productId: P, optionSeq: O, countedQty: q + un })
  await ADM.api('POST', `/admin/stocktakes/${sid}/lines/1/adjust`, { reason: '동시 결제 녹화' })
  await ADM.api('POST', `/admin/stocktakes/${sid}/complete`)
}
const stock0 = JSON.parse((await ADM.api('GET', `/admin/stock/${P}/${O}`)).body).option.stockQty
console.log('처음 재고', stock0)

// 손님 두 명: 가입 · 로그인 · 배송지
async function member(b, tag) {
  await b.go('/login')
  const id = ('v' + tag.toLowerCase() + Date.now()).slice(0, 14)
  const phone = '010-' + String(1000 + Math.floor(Math.random() * 9000)) + '-' + String(1000 + Math.floor(Math.random() * 9000))
  const code = JSON.parse((await b.api('POST', '/auth/phone/send', { phone })).body).devCode
  await b.api('POST', '/auth/phone/verify', { phone, code })
  const terms = JSON.parse((await b.api('GET', '/terms/signup')).body).map((t) => t.termsId)
  await b.api('POST', '/members', { loginId: id, password: 'shop-test-77', memberName: '동시결제', memberPhone: phone, memberEmail: id + '@example.com', agreedTermsIds: terms })
  const lg = await b.api('POST', '/auth/login', { loginId: id, password: 'shop-test-77' }); if (lg.status !== 200) throw new Error('로그인 ' + lg.body)
  await b.api('POST', '/mypage/addresses', { alias: '집', receiverName: '동시결제', receiverPhone: '010-5555-6666', zipcode: '06236', baseAddress: '서울 강남구 테헤란로 1', detailAddress: '101호', makeDefault: true })
}
await member(A, 'A'); await member(Bw, 'B')
await setStock(1)

// 화면 위 표시 (손님 이름 · 지금 단계)
const cap = (b, who, color, text) => b.js(`(()=>{let d=document.getElementById('rec-cap');if(!d){d=document.createElement('div');d.id='rec-cap';document.body.appendChild(d)}
  d.style.cssText='position:fixed;left:0;right:0;bottom:0;z-index:99999;padding:12px 16px;font:600 15px/1.45 SUIT,system-ui,sans-serif;color:#fff;background:${color};box-shadow:0 -2px 8px rgba(0,0,0,.15)';
  d.innerHTML='<div style="opacity:.8;font-size:12px;margin-bottom:2px">${who}</div>'+${JSON.stringify(text)};return 1})()`)
const both = (text, color = '#111827') => Promise.all([cap(A, '손님 A', color, text), cap(Bw, '손님 B', color, text)])

// 녹화: 두 화면을 계속 찍음
const frames = []
let rec = false, loop = Promise.resolve()
const shot = async (b) => Buffer.from((await b.cdp('Page.captureScreenshot', { format: 'png' })).result.data, 'base64')
const start = () => { rec = true; loop = (async () => { while (rec) { const t = Date.now(); const [a, b] = await Promise.all([shot(A), shot(Bw)]); frames.push({ t, a, b }); await sleep(Math.max(0, 180 - (Date.now() - t))) } })() }
const noBar = (b) => b.js(`(()=>{if(!document.getElementById('rec-nobar')){const s=document.createElement('style');s.id='rec-nobar';s.textContent='html{scrollbar-width:none}::-webkit-scrollbar{display:none}#rec-cap b{color:#fde68a!important;font-weight:800}';document.head.appendChild(s)}return 1})()`)

try {
  await Promise.all([A.go(`/product/${P}`), Bw.go(`/product/${P}`)])
  for (const b of [A, Bw]) {
    await b.until(`document.querySelectorAll('.pdp-boxes').length>=2`, '옵션')
    await b.js(`window.scrollTo(0,0)`)
  }
  await Promise.all([noBar(A), noBar(Bw)])
  for (const b of [A, Bw]) {
    await b.js(`[...document.querySelectorAll('.pdp-boxes')][0].querySelectorAll('button').forEach(x=>{if(x.innerText.trim().startsWith('카멜'))x.click()})`); await sleep(200)
    await b.js(`[...document.querySelectorAll('.pdp-boxes')][1].querySelectorAll('button').forEach(x=>{if(x.innerText.trim()==='S')x.click()})`); await sleep(200)
    await b.js(`(()=>{const e=document.querySelector('.pdp-boxes');window.scrollTo(0,e.getBoundingClientRect().top+scrollY-260);return 1})()`)
  }
  await both('같은 자켓 <b>카멜 S · 재고 1개</b> — 두 사람이 동시에 보고 있음')
  await sleep(400); start()
  await sleep(2000)
  await Promise.all([A.click('바로 구매'), Bw.click('바로 구매')])
  for (const b of [A, Bw]) await b.until(`location.pathname.includes('order')`, '주문서')
  await sleep(500)
  for (const b of [A, Bw]) {
    await b.until(`!!document.querySelector('button.btn-block[type=submit]')`, '주문 단추')
    await b.js(`[...document.querySelectorAll('input[type=checkbox]')].forEach(c=>{if(!c.checked)c.click()})`)
  }
  await Promise.all([noBar(A), noBar(Bw)])
  await both('둘 다 주문서까지 옴 — <b>주문만으로는 재고를 잡지 않음</b>')
  await sleep(1400)
  for (const b of [A, Bw]) {
    await b.until(`!document.querySelector('button.btn-block[type=submit]').disabled`, '주문 단추 켜짐')
    await b.js(`document.querySelector('button.btn-block[type=submit]').click()`)
    await b.until(`[...document.querySelectorAll('.modal button.btn-block, dialog button.btn-block')].some(e=>e.innerText.includes('결제하기')&&!e.disabled)`, '결제 단추 켜짐', 15000)
  }
  await both('결제창 — 두 사람이 <b>같은 순간</b>에 결제하기')
  await sleep(1200)
  await ADM.api('POST', '/dev/fake-pg/approve-delay?millis=1800')
  const press = `[...document.querySelectorAll('.modal button.btn-block, dialog button.btn-block')].find(e=>e.innerText.includes('결제하기')).click()`
  await Promise.all([A.js(press), Bw.js(press)])
  await both('카드사 승인 기다리는 중… <b>둘 다 승인을 받음</b>', '#1e3a8a')
  const outcome = async (b) => {
    for (let t = 0; t < 20000; t += 200) {
      if (await b.js(`location.pathname.includes('/mypage/orders/')`)) return 'win'
      if (await b.js(`!!document.querySelector('.modal p.error')`)) return 'lose'
      await sleep(200)
    }
    throw new Error('결과 없음')
  }
  const [ra, rb] = await Promise.all([outcome(A), outcome(Bw)])
  console.log('결과', ra, rb)
  const win = ra === 'win' ? A : Bw, lose = ra === 'win' ? Bw : A
  const wn = ra === 'win' ? '손님 A' : '손님 B', ln = ra === 'win' ? '손님 B' : '손님 A'
  await win.js('window.scrollTo(0,0)')
  await cap(win, wn, '#047857', '✔ 결제 완료 — 재고 1개가 0개로')
  await cap(lose, ln, '#b91c1c', '✖ 재고 잠금에서 막힘 · <b>카드 승인 자동 취소</b> · 주문 품절취소')
  await sleep(2600)
  await lose.js(`document.querySelector('.modal button[aria-label="닫기"]').click()`)
  await lose.until(`location.pathname.includes('/mypage/orders/')`, '주문 상세')
  await lose.has('품절취소')
  await sleep(300)
  await lose.js(`[...document.querySelectorAll('main *')].find(e=>e.children.length===0&&e.innerText&&e.innerText.includes('품절취소'))?.scrollIntoView({block:'center'})`)
  await cap(lose, ln, '#b91c1c', '내 주문: 주문취소(품절취소) · 돈은 나가지 않음')
  await win.js('window.scrollTo(0,0)')
  await win.js('window.scrollTo(0,0)')
  await cap(win, wn, '#047857', '내 주문: 상품준비중 · 재고는 음수가 되지 않음')
  await sleep(3000)
} catch (e) {
  for (const [n, b] of [["A", A], ["B", Bw]]) console.log(n, await b.js("location.pathname"), (await b.text("body")).slice(0, 300).replace(/\n/g, " / "))
  throw e
} finally {
  rec = false; await loop
  await ADM.api('POST', '/dev/fake-pg/approve-delay?millis=0')
  await setStock(stock0)
  console.log('재고 되돌림', JSON.parse((await ADM.api('GET', `/admin/stock/${P}/${O}`)).body).option.stockQty)
  A.close(); Bw.close(); ADM.close()
}

// 장면 저장 → node make.mjs 로 GIF
import { mkdirSync, rmSync } from 'node:fs'
const DIR = new URL('./frames/', import.meta.url)
rmSync(DIR, { recursive: true, force: true }); mkdirSync(DIR)
frames.forEach((f, k) => { const n = String(k).padStart(3, '0'); writeFileSync(new URL(n + '-a.png', DIR), f.a); writeFileSync(new URL(n + '-b.png', DIR), f.b) })
writeFileSync(new URL('times.json', DIR), JSON.stringify(frames.map((f) => f.t)))
console.log('장면', frames.length)
process.exit(0)
