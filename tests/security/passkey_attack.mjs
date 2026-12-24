// 관리자 패스키 공격 시험 (2026-12-24): 소프트웨어로 만든 기기(ES256)로 정상 로그인이 되는지 + 가짜 사이트·재사용·남의 패스키·DB 바꿔치기가 막히는지
//   시험용 관리자 두 명을 새로 만들고 끝나면 퇴사 처리함. local 프로필 서버만 상대로 (인증번호 devCode를 씀)
// 사용법: node tests/security/passkey_attack.mjs [주소]     DB: SQL_DB(기본 shop) · MYSQL_C(기본 mysql84)
import { createHash, createSign, generateKeyPairSync, randomBytes } from 'node:crypto'
import { execFileSync } from 'node:child_process'
const B = process.argv[2] ?? 'http://localhost:8081'
const ORIGIN = 'http://localhost:5173', RP = 'localhost'
const sha = (b) => createHash('sha256').update(b).digest()
const u = (b) => Buffer.from(b).toString('base64url')
let ok = 0, ng = 0
const want = (name, cond, got) => { cond ? ok++ : ng++; console.log(`${cond ? 'OK ' : 'NG '} ${name}${cond ? '' : ' :: ' + JSON.stringify(got)?.slice(0, 300)}`) }

// ── 브라우저 흉내 (쿠키 + CSRF)
class Browser {
  jar = new Map()
  async call(method, path, body) {
    if (!this.jar.has('XSRF-TOKEN')) await this.raw('GET', '/api/auth/csrf')
    return this.raw(method, path, body)
  }
  async raw(method, path, body) {
    const r = await fetch(B + path, { method, body: body === undefined ? undefined : JSON.stringify(body), headers: { 'Content-Type': 'application/json',
      Cookie: [...this.jar].map(([k, v]) => `${k}=${v}`).join('; '), 'X-XSRF-TOKEN': this.jar.get('XSRF-TOKEN') ?? '' } })
    for (const c of r.headers.getSetCookie()) { const [k, v] = c.split(';')[0].split(/=(.*)/s); v ? this.jar.set(k, v) : this.jar.delete(k) }
    const t = await r.text(); let j = null; try { j = JSON.parse(t) } catch { /* 본문 없음 */ }
    return { status: r.status, body: j }
  }
}

// ── 기기 흉내: 브라우저가 하는 일(origin 넣기) + 기기가 하는 일(서명)
const head = (major, n) => n < 24 ? Buffer.from([major << 5 | n]) : n < 256 ? Buffer.from([major << 5 | 24, n]) : Buffer.from([major << 5 | 25, n >> 8, n & 255])
const cbor = (v) => typeof v === 'number' ? (v >= 0 ? head(0, v) : head(1, -1 - v)) : typeof v === 'string' ? Buffer.concat([head(3, Buffer.byteLength(v)), Buffer.from(v)])
  : Buffer.isBuffer(v) ? Buffer.concat([head(2, v.length), v]) : Buffer.concat([head(5, v.size), ...[...v].flatMap(([k, x]) => [cbor(k), cbor(x)])])
class Device {
  id = randomBytes(32); count = 0
  keys = generateKeyPairSync('ec', { namedCurve: 'P-256' })
  data(flags, rp, extra = Buffer.alloc(0)) { const c = Buffer.alloc(4); c.writeUInt32BE(++this.count); return Buffer.concat([sha(rp), Buffer.from([flags]), c, extra]) }
  create(o, origin = ORIGIN) {
    const k = this.keys.publicKey.export({ format: 'jwk' })
    const cose = cbor(new Map([[1, 2], [3, -7], [-1, 1], [-2, Buffer.from(k.x, 'base64url')], [-3, Buffer.from(k.y, 'base64url')]]))
    const auth = this.data(0x45, o.rp.id, Buffer.concat([Buffer.alloc(16), Buffer.from([0, this.id.length]), this.id, cose]))
    const att = cbor(new Map([['fmt', 'none'], ['attStmt', new Map()], ['authData', auth]]))
    const client = Buffer.from(JSON.stringify({ type: 'webauthn.create', challenge: o.challenge, origin, crossOrigin: false }))
    return JSON.stringify({ id: u(this.id), rawId: u(this.id), type: 'public-key', clientExtensionResults: {}, response: { clientDataJSON: u(client), attestationObject: u(att), transports: ['internal'] } })
  }
  get(o, { origin = ORIGIN, rp = RP, uv = true } = {}) {
    const auth = this.data(uv ? 0x05 : 0x01, rp), client = Buffer.from(JSON.stringify({ type: 'webauthn.get', challenge: o.challenge, origin, crossOrigin: false }))
    const sig = createSign('SHA256').update(Buffer.concat([auth, sha(client)])).sign(this.keys.privateKey)
    return JSON.stringify({ id: u(this.id), rawId: u(this.id), type: 'public-key', clientExtensionResults: {}, response: { clientDataJSON: u(client), authenticatorData: u(auth), signature: u(sig) } })
  }
}
const sql = (q) => execFileSync('docker', ['exec', process.env.MYSQL_C ?? 'mysql84', 'mysql', '-uroot', '-proot', '-N', '--default-character-set=utf8mb4', process.env.SQL_DB ?? 'shop', '-e', q], { encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'] }).trim()

const A = '/api/admin/auth'
const PW = 'Passkey-test-2026!'
const code = async (b) => (await b.call('GET', `${A}/step-up`)).body.devCode
async function boss() {
  const b = new Browser(); const r = await b.call('POST', `${A}/login`, { adminId: 'admin02', password: 'admin1234!' })
  await b.call('POST', `${A}/otp`, { code: r.body.devCode }); await b.call('POST', `${A}/step-up`, { code: await code(b) }); return b
}
const password = (b, id, pw = PW) => b.call('POST', `${A}/login`, { adminId: id, password: pw })
async function newAdmin(m, id) {   // 임시 비밀번호 → 인증 앱 등록 → 새 비밀번호 → 로그인 → 다시 인증
  const c = await m.call('POST', '/api/admin/admins', { adminId: id, name: '패스키시험', phone: '010-0000-1234', password: 'Temp-pass-1234', menus: { 주문: '조회' } })
  if (c.status !== 201) throw new Error('관리자 만들기 실패 ' + JSON.stringify(c))
  const b = new Browser(); const r = await password(b, id, 'Temp-pass-1234')
  await b.call('POST', `${A}/otp`, { code: r.body.devCode })
  const d = await b.call('POST', `${A}/password`, { password: PW })
  if (d.body?.step !== 'DONE') throw new Error('첫 로그인 실패 ' + JSON.stringify(d))
  await b.call('POST', `${A}/step-up`, { code: await code(b) })
  return b
}
async function register(b, dev, name = '시험기기', origin) {
  const o = await b.call('POST', `${A}/passkeys/options`)
  return o.status !== 200 ? o : b.call('POST', `${A}/passkeys`, { name, credential: dev.create(o.body, origin) })
}
/** 비밀번호까지 맞힌 새 브라우저 + 서버가 낸 문제 */
async function atPasskey(id) { const b = new Browser(); const r = await password(b, id); const o = await b.call('POST', `${A}/passkey/options`); return { b, step: r.body.step, o: o.body } }

const tag = 'pk' + Date.now().toString(36).slice(-6), V = tag + 'a', X = tag + 'b'
const m = await boss()
try {
  const v = await newAdmin(m, V), x = await newAdmin(m, X)
  const mine = new Device(), evil = new Device()
  let r = await register(v, mine)
  want('복구 코드 없이 등록 → 막음 (기기를 잃으면 못 들어옴)', r.body?.code === 'RECOVERY_FIRST', r)
  const recovery = (await v.call('POST', `${A}/recovery-code`)).body.code
  await x.call('POST', `${A}/recovery-code`)
  r = await register(v, mine, '가짜', 'https://localhost.evil.example')
  want('가짜 사이트에서 만든 패스키 등록 → 막음', r.body?.code === 'PASSKEY_INVALID', r)
  want('정상 등록', (await register(v, mine)).status === 201)
  want('공격자(다른 관리자)도 자기 패스키 등록', (await register(x, evil)).status === 201)
  want('같은 기기 다시 등록 → 막음', (await register(v, mine)).body?.code === 'PASSKEY_EXISTS')

  let s = await atPasskey(V)
  want('비밀번호 다음 단계가 6자리가 아니라 패스키', s.step === 'PASSKEY', s.step)
  const otp = await s.b.call('POST', `${A}/otp`, { code: '000000' })
  want('6자리로 우회 → 막음', otp.status === 401 && otp.body.code === 'ADMIN_LOGIN_EXPIRED', otp)

  const tryLogin = async (name, make) => { const t = await atPasskey(V); const q = await t.b.call('POST', `${A}/passkey`, { credential: make(t.o) }); want(name + ' → 막음', q.status === 401 && q.body.code === 'ADMIN_LOGIN_FAILED', q); return t }
  await tryLogin('피싱: 가짜 사이트가 진짜 문제를 받아 와 내 기기에 서명시킴', (o) => mine.get(o, { origin: 'http://localhost.evil.example:5173' }))
  await tryLogin('다른 사이트용 서명', (o) => mine.get(o, { rp: 'evil.example' }))
  await tryLogin('본인 확인(지문·PIN) 없이 한 서명', (o) => mine.get(o, { uv: false }))
  await tryLogin('다른 관리자의 패스키로', (o) => evil.get(o))
  s = await atPasskey(V)
  const good = mine.get(s.o); r = await s.b.call('POST', `${A}/passkey`, { credential: good })
  want('정상 로그인 (앞의 실패 횟수도 초기화)', r.body?.step === 'DONE', r)
  await tryLogin('앞서 쓴 서명을 새 로그인에 다시 씀', () => good)
  s = await atPasskey(V); mine.count = 0
  r = await s.b.call('POST', `${A}/passkey`, { credential: mine.get(s.o) })
  want('서명 횟수가 줄어든 복제 기기 → 막음', r.status === 401, r); mine.count = 100

  // DB를 고칠 수 있는 공격자: 자기 패스키 줄을 피해자 것으로 바꿔 넣음 (원래 줄은 되돌림)
  const evilId = u(evil.id)
  sql(`UPDATE ADMIN_PASSKEY SET ADMIN_ID = '${V}' WHERE CREDENTIAL_ID = '${evilId}'`)
  want('  (전제: DB에서는 피해자의 패스키로 바뀜)', sql(`SELECT ADMIN_ID FROM ADMIN_PASSKEY WHERE CREDENTIAL_ID = '${evilId}'`) === V)
  await tryLogin('DB에서 공격자 패스키의 주인을 피해자로 바꿈', (o) => evil.get(o))
  sql(`UPDATE ADMIN_PASSKEY SET ADMIN_ID = '${X}' WHERE CREDENTIAL_ID = '${evilId}'`)

  // 다시 인증도 패스키로만
  s = await atPasskey(V); r = await s.b.call('POST', `${A}/passkey`, { credential: mine.get(s.o) })
  want('되돌린 뒤 정상 로그인', r.body?.step === 'DONE', r)
  want('다시 인증 전 위험 작업 → 막음', (await s.b.call('POST', `${A}/passkeys/options`)).body?.code === 'STEP_UP_REQUIRED')
  r = await s.b.call('POST', `${A}/step-up`, { code: await code(s.b) })
  want('다시 인증을 6자리로 → 막음 (맞는 번호여도)', r.body?.code === 'STEP_UP_PASSKEY', r)
  let o = (await s.b.call('POST', `${A}/step-up/passkey/options`)).body
  r = await s.b.call('POST', `${A}/step-up/passkey`, { credential: mine.get(o) })
  want('다시 인증을 패스키로', r.status === 200, r)

  // 복구
  const t = await atPasskey(V)
  r = await t.b.call('POST', `${A}/recovery`, { code: recovery })
  want('기기를 잃어버림: 복구 코드 → 새 인증 앱 등록', r.body?.step === 'OTP_SETUP', r)
  want('복구하면 예전 패스키는 모두 지워짐', sql(`SELECT COUNT(*) FROM ADMIN_PASSKEY WHERE ADMIN_ID = '${V}'`) === '0')
  want('등록·초기화가 작업 기록에 남음', Number(sql(`SELECT COUNT(*) FROM ADMIN_LOG WHERE ADMIN_ID = '${V}' AND TARGET_TYPE IN ('패스키', '2차인증')`)) >= 3)
} finally {
  for (const id of [V, X]) await m.call('POST', `/api/admin/admins/${id}/status`, { status: '퇴사', reason: '시험 끝' })
}
console.log(`패스키 공격 시험: 통과 ${ok}, 실패 ${ng}`)
process.exit(ng ? 1 : 0)
