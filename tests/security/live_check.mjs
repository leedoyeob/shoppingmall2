// 공개된 서버를 밖에서 본 보안 점검 (2026-12-23). 서버를 사서 올린 뒤 내 PC에서 한 번에 → 결과표
//   열린 포트 · TLS 버전·인증서 · https로 넘기기 · 보안 헤더 · 쿠키 · 권한·CSRF · 정보 노출 · 요청 제한
// 사용법: node tests/security/live_check.mjs https://<도메인> [--local] [--md 결과.md]
//   --local: 내 PC 임시 서버용 (자체 인증서라 인증서 검사·포트 검사를 건너뜀)
// 데이터는 안 바꿈. 마지막 요청 제한 검사 때문에 1분쯤 로그인이 막힐 수 있음 → 내 서버에만 돌리기
import https from 'node:https'
import http from 'node:http'
import net from 'node:net'
import tls from 'node:tls'
import { writeFileSync } from 'node:fs'

const args = process.argv.slice(2)
const local = args.includes('--local')
const md = args.includes('--md') ? args[args.indexOf('--md') + 1] : null
const minDays = args.includes('--min-cert-days') ? Number(args[args.indexOf('--min-cert-days') + 1]) : 14
const url = new URL(args.find((a) => a.startsWith('https://')) ?? (console.error('사용: node live_check.mjs https://<도메인>'), process.exit(2)))
const host = url.hostname
const port = Number(url.port || 443)
const rows = []
const t = (group, name, ok, got = '') => { rows.push([group, name, ok, got]); console.log(`${ok === null ? '--' : ok ? 'OK' : 'NG'}  [${group}] ${name}${got ? '  → ' + String(got).slice(0, 110) : ''}`) }

function req(path, { method = 'GET', headers = {}, body, plain } = {}) {
  return new Promise((done, fail) => {
    const mod = plain ? http : https
    const r = mod.request({ host, port: plain ?? port, path, method, headers: { ...(body ? { 'Content-Type': 'application/json', 'Content-Length': Buffer.byteLength(body) } : {}), ...headers }, rejectUnauthorized: false, timeout: 15000 }, (res) => {
      let b = ''
      res.on('data', (c) => (b += c)); res.on('end', () => done({ status: res.statusCode, h: res.headers, body: b }))
    })
    r.on('timeout', () => r.destroy(new Error('시간 초과'))); r.on('error', fail); r.end(body)
  })
}
const open = (p) => new Promise((done) => { const s = net.connect({ host, port: p, timeout: 3000 }); s.on('connect', () => { s.destroy(); done(true) }); s.on('timeout', () => { s.destroy(); done(false) }); s.on('error', () => done(false)) })
const hello = (v) => new Promise((done) => { const s = tls.connect({ host, port, servername: net.isIP(host) ? undefined : host, minVersion: v, maxVersion: v, ciphers: 'DEFAULT:@SECLEVEL=0', rejectUnauthorized: false, timeout: 8000 }, () => { const c = s.getPeerCertificate(); done({ ok: true, auth: s.authorized, why: s.authorizationError, cert: c }); s.destroy() }); s.on('error', () => done({ ok: false })); s.on('timeout', () => { s.destroy(); done({ ok: false }) }) })

process.on('uncaughtException', (e) => { console.log('NG  점검을 끝내지 못함: ' + (e.message || e.code)); console.log('----- 중단 (실패)'); process.exit(1) })

// 1. 포트
const closed = [21, 23, 25, 2375, 2376, 3306, 3307, 5432, 6379, 8080, 8081, 9000, 33060]
if (local) t('포트', '80·443(·22) 말고 닫힘', null, '--local이라 건너뜀')
else { const o = (await Promise.all(closed.map(async (p) => ((await open(p)) ? p : null)))).filter(Boolean); t('포트', `DB·백엔드·Docker 등 ${closed.length}개 닫힘`, o.length === 0, o.length ? '열림: ' + o : '') }

// 2. TLS
for (const v of ['TLSv1', 'TLSv1.1']) t('TLS', `${v} 거절`, !(await hello(v)).ok)
const t13 = await hello('TLSv1.3'); t('TLS', 'TLSv1.3 됨', t13.ok)
if (local) t('TLS', '인증서 유효', null, '--local이라 건너뜀')
else { const days = Math.floor((new Date(t13.cert?.valid_to) - Date.now()) / 864e5); t('TLS', '인증서 유효 (이름·발급자·남은 날)', t13.auth && days >= minDays, t13.auth ? `${days}일 남음` : t13.why) }
if (!local) { const r = await req('/', { plain: 80 }).catch((e) => ({ status: e.message, h: {} })); t('TLS', 'http → https로 넘김', r.status === 308 && r.h.location?.startsWith('https://'), r.status); t('정보 노출', 'http 응답에 서버 종류 없음', !r.h.server, r.h.server) }

// 3. 헤더
const page = await req('/'); const apiR = await req('/api/products?size=1')
for (const [where, r] of [['화면', page], ['API', apiR]]) {
  const h = r.h; const csp = h['content-security-policy'] ?? ''
  t('헤더', `${where}: HSTS 1년`, Number(/max-age=(\d+)/.exec(h['strict-transport-security'])?.[1]) >= 31536000)
  t('헤더', `${where}: CSP (unsafe-inline·eval 없음, 틀에 넣기 막음)`, csp.includes("default-src 'self'") && !/unsafe-/.test(csp) && csp.includes("frame-ancestors 'none'") && csp.includes("object-src 'none'"))
  t('헤더', `${where}: nosniff·X-Frame-Options·Referrer·Permissions`, h['x-content-type-options'] === 'nosniff' && /DENY/i.test(h['x-frame-options']) && !!h['referrer-policy'] && !!h['permissions-policy'])
  t('정보 노출', `${where}: Server·Via·X-Powered-By 없음`, !h.server && !h.via && !h['x-powered-by'], h.server ?? h.via)
}

// 4. 쿠키·CSRF·권한
const csrf = await req('/api/auth/csrf'); const set = csrf.h['set-cookie'] ?? []
const xsrf = set.find((c) => c.startsWith('XSRF-TOKEN=')) ?? ''
t('쿠키', 'CSRF 쿠키 Secure·SameSite', /; ?Secure/i.test(xsrf) && /SameSite=(Lax|Strict)/i.test(xsrf), xsrf.replace(/=[^;]+/, '=…'))
const token = decodeURIComponent(/XSRF-TOKEN=([^;]+)/.exec(xsrf)?.[1] ?? ''); const auth = { Cookie: `XSRF-TOKEN=${token}`, 'X-XSRF-TOKEN': token }
const bad = JSON.stringify({ loginId: 'no-such-user', password: 'Wrong-pass-1' })
t('권한', 'CSRF 토큰 없는 로그인 요청 → 403', (await req('/api/auth/login', { method: 'POST', body: bad })).status === 403)
const un = []; for (const p of ['/api/orders', '/api/admin/orders', '/api/admin/admins', '/api/admin/members', '/api/admin/stats/overview']) { const s = (await req(p)).status; if (s !== 401 && s !== 403) un.push(p + ' ' + s) }
t('권한', '로그인 없이 주문·관리자 API 5개 막힘', un.length === 0, un.join())
t('권한', '개발용 API 없음', [401, 403, 404].includes((await req('/api/dev/jobs/notify', { method: 'POST', headers: auth })).status))
const leak = []; for (const p of ['/actuator', '/actuator/env', '/api/actuator', '/swagger-ui/index.html', '/v3/api-docs', '/.env', '/.git/config', '/api/files/..%2f..%2fetc%2fpasswd', '/api/files/%2e%2e/%2e%2e/etc/passwd']) { const r = await req(p); if (/root:.*:0:0|\[core\]|MYSQL_|"_links"|"openapi"|swagger/i.test(r.body)) leak.push(p) }
t('정보 노출', '설정·소스·운영 주소 9개에서 새는 것 없음', leak.length === 0, leak.join())
const err = await req('/api/products/%27%20OR%201=1--'); const err2 = await req('/api/auth/login', { method: 'POST', headers: auth, body: '{bad json' })
t('정보 노출', '오류에 내부 정보 없음 (스택·SQL·클래스)', ![err, err2].some((r) => /Exception|at (com|org|java)\.|SQLSyntax|mapper|SELECT /i.test(r.body)) && err2.status < 500, `${err.status}·${err2.status}`)
t('권한', '다른 사이트에서 읽기 막음 (CORS)', !(await req('/api/products?size=1', { headers: { Origin: 'https://evil.example' } })).h['access-control-allow-origin'])
t('권한', 'TRACE 막음', ![200].includes((await req('/api/health', { method: 'TRACE' }).catch(() => ({ status: 405 }))).status))

// 5. 요청 제한 (맨 마지막). X-Forwarded-For를 매번 바꿔도 막혀야 함
let limited = 0; let n = 0
for (; n < 60 && !limited; n++) { const r = await req('/api/auth/login', { method: 'POST', headers: { ...auth, 'X-Forwarded-For': `198.51.100.${n}` }, body: bad }); if (r.status === 429) limited = n + 1 }
t('요청 제한', '로그인 반복 → 429 (IP를 속여도)', limited > 0, limited ? `${limited}번째에 막힘` : `${n}번 해도 안 막힘`)

const ng = rows.filter((r) => r[2] === false).length; const ok = rows.filter((r) => r[2]).length; const skip = rows.length - ng - ok
console.log(`----- 통과 ${ok} / 실패 ${ng}${skip ? ` / 건너뜀 ${skip}` : ''}`)
if (md) writeFileSync(md, `# 밖에서 본 보안 점검\n\n${new Date().toISOString().slice(0, 16).replace('T', ' ')} UTC · 통과 ${ok} · 실패 ${ng} · 건너뜀 ${skip}\n\n| 묶음 | 확인 | 결과 |\n|---|---|---|\n${rows.map(([g, a, o, x]) => `| ${g} | ${a} | ${o === null ? '건너뜀' : o ? '통과' : '**실패**'}${x ? ' (' + String(x).replace(/\|/g, '/') + ')' : ''} |`).join('\n')}\n`)
process.exit(ng ? 1 : 0)
