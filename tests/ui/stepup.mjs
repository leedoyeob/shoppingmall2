// 위험 작업 전 다시 인증 창 (2026-12-22): 적립금 지급 → 6자리 창 → 맞히면 하던 지급이 이어서 됨 · 닫으면 안 됨
// 백엔드 8081(local) + 화면 5173이 떠 있어야 함. 사용법: node tests/ui/stepup.mjs [화면 저장 폴더]
import { open, sleep, adminLogin, step, result } from './b.mjs'

const out = process.argv[2]
globalThis.NO_STEPUP = true   // 로그인만 하고 다시 인증은 안 한 세션
const b = await open(9481, 1280)
await adminLogin(b)
const list = JSON.parse((await b.api('GET', '/admin/members?status=%EC%A0%95%EC%83%81')).body)
const id = list.rows[0].memberId
const points = async () => JSON.parse((await b.api('GET', `/admin/members/${id}`)).body).member.totalPoint

const give = async (amount) => {
  await b.go(`/admin/members/${id}`)
  await b.fill('input[aria-label="지급 금액"]', amount)
  await b.fill('input[aria-label="지급 이유"]', '다시 인증 시험')
  await b.click('지급')
}

await step('다시 인증 전 지급 → 6자리 창이 뜸', async () => {
  const before = await points()
  await give(7)
  await b.has('인증 앱의 6자리 번호를 한 번 더')
  if (out) await b.shot(`${out}/stepup_dialog.png`)
  await b.click('✕', '[aria-label="다시 인증"]')
  await sleep(500)
  if ((await points()) !== before) throw new Error('창을 닫았는데 지급됨')
})

await step('틀린 번호 → 창에 오류, 그대로 열림', async () => {
  await give(7)
  await b.has('개발 서버: 지금 번호')
  await b.fill('input[autocomplete=one-time-code]', '000000')
  await b.click('확인하고 계속')
  await b.has('맞지 않습니다')
})

await step('맞는 번호 → 하던 지급이 이어서 됨', async () => {
  const before = await points()
  const code = await b.js(`document.body.innerText.match(/지금 번호 (\\d{6})/)[1]`)
  await b.fill('input[autocomplete=one-time-code]', code)
  await b.click('확인하고 계속')
  await b.has('적립금 7원을 지급했습니다')
  if ((await points()) !== before + 7) throw new Error('지급 안 됨')
})

await step('10분 안에는 다시 안 물음', async () => {
  await give(3)
  await b.has('적립금 3원을 지급했습니다')
})

if (b.errors.length) console.log('콘솔 오류', b.errors.slice(0, 3))
result()
b.close()
process.exit(0)
