// 로그인 공격 시험 (2026-12-24): 고객·관리자 로그인에 SQL 삽입 문자열 + 소셜 로그인 뒤 다른 사이트로 보내기(오픈 리다이렉트)
//   시험용 회원 두 명(아이디·소셜)을 새로 만듦. local 프로필 서버만 상대로 (인증번호 devCode·가짜 소셜을 씀). 브라우저 XSS는 login_xss.mjs
// 사용법: node tests/security/login_attack.mjs [주소]
const B = process.argv[2] ?? 'http://localhost:8081'
const SITE = 'http://localhost:5173'
let ok = 0, ng = 0
const want = (name, cond, got) => { cond ? ok++ : ng++; console.log(`${cond ? 'OK ' : 'NG '} ${name}${cond ? '' : ' :: ' + JSON.stringify(got)?.slice(0, 300)}`) }

class Browser {
  jar = new Map()
  async call(method, path, body) {
    if (!this.jar.has('XSRF-TOKEN') && path !== '/api/auth/csrf') await this.call('GET', '/api/auth/csrf')
    const t = Date.now()
    const r = await fetch(new URL(path, B), { method, redirect: 'manual', body: body === undefined ? undefined : JSON.stringify(body), headers: { 'Content-Type': 'application/json',
      Cookie: [...this.jar].map(([k, v]) => `${k}=${v}`).join('; '), 'X-XSRF-TOKEN': this.jar.get('XSRF-TOKEN') ?? '' } })
    for (const c of r.headers.getSetCookie()) { const [k, v] = c.split(';')[0].split(/=(.*)/s); v ? this.jar.set(k, v) : this.jar.delete(k) }
    const text = await r.text(); let j = null; try { j = JSON.parse(text) } catch { /* 본문 없음 */ }
    return { status: r.status, body: j, text, ms: Date.now() - t, location: r.headers.get('location') }
  }
}
const run = Date.now(), tail = String(run).slice(-8)
const terms = (await new Browser().call('GET', '/api/terms/signup')).text.match(/"termsId":\d+/g).map((x) => Number(x.split(':')[1]))
async function verifiedPhone(b, first) {
  const phone = `010-${first}${tail.slice(1, 4)}-${tail.slice(4)}`
  const sent = await b.call('POST', '/api/auth/phone/send', { phone })
  await b.call('POST', '/api/auth/phone/verify', { phone, code: sent.body?.devCode })
  return phone
}

// ── 1. SQL 삽입
console.log('\n== SQL 삽입')
const id = `atk${run}`.slice(0, 20), PW = 'Login-attack-2026!'
{
  const b = new Browser(), memberPhone = await verifiedPhone(b, 3)
  const r = await b.call('POST', '/api/members', { loginId: id, password: PW, memberName: '공격시험', memberPhone, memberEmail: `${id}@example.com`, agreedTermsIds: terms })
  want('시험용 회원 가입', r.status === 201, r)
}
const LEAK = /sqlsyntax|sqlexception|mybatis|jdbc|java\.|com\.shop|select .* from|syntax error/i
// real = 진짜 있는 아이디. 삽입이 먹히면 비밀번호 없이 그 사람으로 들어가짐
const payloads = (real) => [
  ['항상 참', `' OR '1'='1`, `' OR '1'='1`],
  ['진짜 아이디 + 뒤쪽 주석(--)', `${real}' -- `, 'x'],
  ['진짜 아이디 + 뒤쪽 주석(#)', `${real}'#`, 'x'],
  ['진짜 아이디 + 항상 참', `${real}' OR 1=1 -- `, 'x'],
  ['UNION', `zz' UNION SELECT 1,2,3,4,5,6,7,8 -- `, 'x'],
  ['시간 지연(SLEEP)', `zz' OR SLEEP(3) -- `, 'x'],
  ['두 번째 문장', `zz'; SELECT SLEEP(3); -- `, 'x'],
  ['따옴표 하나(오류 유도)', `zz'`, 'x'],
  ['역슬래시', 'zz\\', ' OR 1=1 -- '],
]
for (const [who, path, key, real] of [['고객', '/api/auth/login', 'loginId', id], ['관리자', '/api/admin/auth/login', 'adminId', 'admin02']]) {
  for (const [name, i, p] of payloads(real)) {
    const r = await new Browser().call('POST', path, { [key]: i, password: p })
    want(`${who} ${name}: 로그인 거부 · DB 오류 안 보임 · 지연 없음`, r.status === 401 && !LEAK.test(r.text) && r.ms < 2500, { status: r.status, ms: r.ms, text: r.text })
  }
}
{
  const b = new Browser()
  want('고객 비밀번호 칸 삽입도 거부', (await b.call('POST', '/api/auth/login', { loginId: id, password: `' OR '1'='1` })).status === 401)
  const r = await b.call('POST', '/api/auth/login', { loginId: id, password: PW })
  want('맞는 비밀번호는 로그인됨 (시험이 헛돌지 않았는지)', r.status === 200, r)
  const a = new Browser(), first = await a.call('POST', '/api/admin/auth/login', { adminId: 'admin02', password: 'admin1234!' })
  want('관리자 비밀번호 단계 통과', first.status === 200, first)
  const o = await a.call('POST', '/api/admin/auth/otp', { code: `' OR '1'='1` })
  want('관리자 인증번호 칸 삽입 거부', o.status >= 400 && o.status < 500 && !LEAK.test(o.text), o)
}

// ── 2. 소셜 로그인 뒤 다른 사이트로 보내기
console.log('\n== 소셜 로그인 뒤 외부 이동')
const fakeId = `atk${run}`
const social = async (b, from) => {
  const s = await b.call('GET', `/api/auth/social/kakao/start?fakeId=${fakeId}&from=${encodeURIComponent(from)}`)
  const u = new URL(s.location, B)
  return b.call('GET', u.pathname + u.search)
}
// 브라우저가 읽는 대로 풀어서(탭·줄바꿈을 지움) 우리 사이트를 벗어나는지 봄. 서버가 붙인 우리 주소는 떼고 경로만 봄:
//   소셜 가입 뒤에는 화면이 이 경로만 받아 이동하므로(SignupPage), 경로 자체가 안전해야 함
const stays = (to) => { try { const p = String(to).replace(new URL(B).origin, ''); return new URL(p, SITE).origin === SITE } catch { return false } }
want('판정 자체 확인: 탭 주소는 외부로 읽힘', !stays('/\t/evil.example'))
{
  const b = new Browser(), r = await social(b, '/\t/evil.example')
  want('처음 보는 소셜 계정 → 가입 화면', r.location?.endsWith('/signup/social'), r)
  const memberPhone = await verifiedPhone(b, 4)
  const j = await b.call('POST', '/api/auth/social/signup', { memberName: '공격시험', memberPhone, agreedTermsIds: terms })
  want('소셜 가입 뒤 돌아갈 곳이 우리 사이트', j.status === 201 && stays(j.body?.from), j)
}
for (const [name, from] of [['//', '//evil.example'], ['https://', 'https://evil.example'], ['역슬래시', '/\\evil.example'], ['탭', '/\t/evil.example'], ['줄바꿈', '/\n/evil.example'],
  ['CR', '/\r/evil.example'], ['맨 앞 탭', '\t//evil.example'], ['javascript:', 'javascript:alert(1)'], ['헤더 끼워 넣기', '/x\r\nSet-Cookie: hacked=1']]) {
  const b = new Browser(), r = await social(b, from)
  want(`${name}: 우리 사이트에 머묾`, r.status === 302 && stays(r.location) && !b.jar.has('hacked'), { status: r.status, location: r.location })
}
{
  const r = await social(new Browser(), '/mypage/orders?x=1')
  want('정상 경로는 그대로 돌아감', r.location?.endsWith('/mypage/orders?x=1'), r)
}
console.log(`\n로그인 공격 시험: 통과 ${ok}, 실패 ${ng}`)
process.exit(ng ? 1 : 0)
