// 대시보드에서 눌러서 바로 이동 (2026-12-22): 숫자 칸 → 주문 목록(숫자를 센 날짜 기준: 결제일 등, 칸 숫자 = 목록 건수) · 조건 지우기 · 목록 줄 아무 데나 → 상세 · 주문 흐름 단계 → 그 상태 목록
// 백엔드 8081(local) + 화면 5173. 사용법: node tests/ui/dashboard_nav.mjs
import { open, sleep, adminLogin, step, result } from './b.mjs'

const b = await open(9482, 1440)
await adminLogin(b)
const path = () => b.js('location.pathname + location.search')

// 오늘 결제 주문 칸 = 맨 위 현황판 (오늘 결제가 없으면 마지막 결제일로 넘어가 있어서 '오늘'을 누름). 숫자가 다 올라갈 때까지 기다림
const TILE = `[...document.querySelectorAll('a.lb-kpi')].find((a) => a.innerText.includes('결제 주문'))`
const todayTile = async () => {
  await b.until(`!!${TILE}`, '결제 주문 칸', 10000)
  await b.click('오늘', '.lb-seg'); await sleep(2500)
}

await step('오늘 결제 주문 칸 → 오늘 주문 목록', async () => {
  await b.go('/admin/dashboard')
  await todayTile()
  await b.js(`${TILE}.click()`)
  await sleep(800)
  const p = decodeURIComponent(await path())
  if (!/^\/admin\/orders\?view=전체&from=(\d{4}-\d{2}-\d{2})&to=\1&by=paid$/.test(p)) throw new Error(p)
  await b.has('결제일')
  // 칸 숫자 = 목록 건수 (오늘 결제된 주문)
  await b.go('/admin/dashboard'); await todayTile()
  const tile = await b.js(`${TILE}.querySelector('strong').innerText.replace(/[^0-9]/g, '')`)
  await b.js(`${TILE}.click()`)
  await b.until(`location.pathname === '/admin/orders' && (!!document.querySelector('.empty') || /^[\\d,]+건/.test(document.querySelector('main p.muted.small')?.innerText ?? ''))`, '목록 건수', 10000)
  const list = await b.js(`(document.querySelector('main p.muted.small')?.innerText.match(/^([\\d,]+)건/)||[,'0'])[1].replace(/,/g, '')`)
  if (tile !== list) throw new Error(`칸 ${tile} ≠ 목록 ${list}`)
})

await step('날짜 조건 지우기 ✕', async () => {
  await b.js(`document.querySelector('[aria-label="날짜 조건 지우기"]').click()`)
  await sleep(600)
  const p = decodeURIComponent(await path())
  if (p.includes('from=')) throw new Error(p)
})

await step('목록 줄 빈 곳을 눌러도 주문 상세로', async () => {
  await b.go('/admin/orders?view=%EC%A0%84%EC%B2%B4')
  await b.until(`!!document.querySelector('.admin-table tbody tr a')`, '주문 줄', 8000)
  const no = await b.js(`document.querySelector('.admin-table tbody tr a').textContent.trim()`)
  await b.js(`document.querySelector('.admin-table tbody tr td:nth-child(2)').click()`)
  await sleep(800)
  const p = await path()
  if (p !== `/admin/orders/${no}`) throw new Error(`${p} (기대 ${no})`)
})

await step('주문 흐름 단계 → 그 상태 목록', async () => {
  await b.go('/admin/dashboard')
  await b.has('지금 어디까지 왔나', 12000)
  await b.js(`[...document.querySelectorAll('.viz-seg-legend li a')].find((a) => a.textContent === '구매확정').click()`)
  await sleep(800)
  const p = decodeURIComponent(await path())
  if (!p.startsWith('/admin/orders?view=구매확정&from=')) throw new Error(p)
  await b.has('구매확정')
})

if (b.errors.length) console.log('콘솔 오류', b.errors.slice(0, 3))
result()
b.close()
process.exit(0)
