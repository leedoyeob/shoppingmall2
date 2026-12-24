// 관리자 패스키 화면 (2026-12-24): 등록 → 다시 로그인(패스키) → 다시 인증 창(패스키) → 지우기 + 작업 기록 봉인 확인
//   브라우저의 가상 인증기(CDP WebAuthn)로 진짜 브라우저 창구(navigator.credentials)를 그대로 지남. 시험용 관리자를 만들고 끝나면 퇴사 처리
// 백엔드 8081(local) + 화면 5173이 떠 있어야 함. 사용법: node tests/ui/passkey.mjs [화면 저장 폴더]
import { open, sleep, adminLogin, step, result } from './b.mjs'
const out = process.argv[2], ID = 'ui' + Date.now().toString(36).slice(-6), PW = 'Passkey-test-2026!'
const boss = await open(9491, 1280), b = await open(9492, 1280)
const shot = (n) => out && b.shot(`${out}/${n}.png`)
await adminLogin(boss)
try {
  await boss.api('POST', '/admin/admins', { adminId: ID, name: '화면시험', phone: '010-0000-1234', password: 'Temp-pass-1234', menus: { 관리자: '조회', 주문: '조회' } })
  await b.go('/admin/login')
  let r = JSON.parse((await b.api('POST', '/admin/auth/login', { adminId: ID, password: 'Temp-pass-1234' })).body)
  await b.api('POST', '/admin/auth/otp', { code: r.devCode })
  await b.api('POST', '/admin/auth/password', { password: PW })
  await b.cdp('WebAuthn.enable')
  await b.cdp('WebAuthn.addVirtualAuthenticator', { options: { protocol: 'ctap2', transport: 'internal', hasResidentKey: true, hasUserVerification: true, isUserVerified: true, automaticPresenceSimulation: true } })
  const otp = async () => { const c = await b.js(`document.body.innerText.match(/지금 번호 (\\d{6})/)[1]`); await b.fill('input[autocomplete=one-time-code]', c); await b.click('확인하고 계속') }

  await step('복구 코드 없이 등록 → 먼저 만들라고 안내', async () => {
    await b.go('/admin/my-password'); await b.has('아직 등록하지 않았습니다')
    await b.fill('기기 이름', '시험 노트북'); await b.click('이 기기를 패스키로 등록')
    await b.has('개발 서버: 지금 번호'); await otp(); await b.has('복구 코드를 먼저')
  })
  await step('복구 코드 만든 뒤 등록', async () => {
    await b.api('POST', '/admin/auth/recovery-code'); await b.go('/admin/my-password'); await b.has('아직 등록하지 않았습니다')
    await b.fill('기기 이름', '시험 노트북'); await b.click('이 기기를 패스키로 등록'); await b.has('시험 노트북'); await b.has('아직 안 씀'); await shot('passkey_box')
  })
  await step('다시 로그인 → 6자리 대신 패스키', async () => {
    await b.api('POST', '/admin/auth/logout'); await b.go('/admin/login')
    await b.fill('input[autocomplete=username]', ID); await b.fill('input[type=password]', PW); await b.js(`document.querySelector('form button[type=submit]').click()`)
    await b.has('패스키로 로그인'); await b.has('복구 코드로 들어가기'); await shot('passkey_login')
    await b.click('패스키로 로그인'); await b.until(`!location.pathname.includes('login')`, '로그인 후 이동')
  })
  await step('위험 작업 → 다시 인증 창도 패스키 → 하던 작업이 이어짐 (지우기)', async () => {
    await b.go('/admin/my-password'); await b.has('시험 노트북'); await b.click('지우기')
    await b.has('패스키로 확인하고 계속'); await shot('passkey_stepup'); await b.click('패스키로 확인하고 계속'); await b.has('아직 등록하지 않았습니다')
  })
  await step('작업 기록: 봉인 확인', async () => {
    await b.go('/admin/logs'); await b.click('지금 확인'); await b.has('처음 그대로입니다'); await shot('log_integrity')
  })
} finally {
  await boss.api('POST', `/admin/admins/${ID}/status`, { status: '퇴사', reason: '시험 끝' })
}
if (b.errors.length) console.log('콘솔 오류', b.errors.slice(0, 3))
result()
b.close(); boss.close(); await sleep(200)
process.exit(0)
