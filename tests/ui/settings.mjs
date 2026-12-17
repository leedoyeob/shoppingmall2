// 관리자 2차 인증 로그인 + 계정·작업 기록·회원 등급·약관·배송비 화면 + 고객 안내 화면 (2026-12-17)
// 사용법: MSYS_NO_PATHCONV=1 node tests/ui/settings.mjs [그림 저장 폴더]
import { open, step, result, adminLogin } from './b.mjs'
const out = process.argv[2]
const b = await open(9341)
await step('관리자 로그인: 비밀번호 → 인증번호 (화면)', async () => { await adminLogin(b) })
const pages = [
  ['/admin/admins', '관리자 계정', 'admin02'],
  ['/admin/logs', '작업 기록', '로그인'],
  ['/admin/grades', '회원 등급', '브론즈'],
  ['/admin/terms', '약관', '이용약관'],
  ['/admin/shipping', '배송비 정책', '제주'],
  ['/admin/my-password', '내 비밀번호', '지금 비밀번호'],
]
for (const [path, title, text] of pages) {
  await step(`${title} 화면`, async () => {
    await b.go(path); await b.has(text)
    if (out) await b.shot(`${out}/${path.split('/').pop()}.png`)
  })
}
await step('계정 관리 펼치기 (권한·상태·초기화 칸)', async () => {
  await b.go('/admin/admins'); await b.has('admin01'); await b.js(`[...document.querySelectorAll('.admin-table button.link')].find((x) => x.textContent === '관리').click()`); await b.has('인증 앱 초기화')
  if (out) await b.shot(`${out}/admins-open.png`)
})
await step('왼쪽 메뉴에 새 메뉴', async () => {
  for (const m of ['관리자 계정', '작업 기록', '회원 등급', '약관', '배송비 정책']) await b.has(m)
})
for (const [path, text, name] of [['/guide/shipping', '제주·도서산간 추가 배송비', 'guide-shipping'], ['/terms/이용약관', '이용약관', 'terms'], ['/guide/grades', '골드', 'guide-grades']]) {
  await step(`고객 ${path}`, async () => { await b.go(path); await b.has(text); if (out) await b.shot(`${out}/${name}.png`) })
}
await step('고객 배송 안내: 우편번호로 추가 배송비 확인', async () => {
  await b.go('/guide/shipping'); await b.fill('.guide-zip input', '63000'); await b.js(`document.querySelector('.guide-zip button').click()`); await b.has('추가')
})
await step('아래쪽 링크', async () => { await b.go('/'); await b.has('배송·반품 안내'); await b.has('개인정보처리방침') })
await step('화면 오류 없음', async () => { const e = b.errors; if (e.length) throw new Error(e.join(' | ')) })
result(); b.close()
