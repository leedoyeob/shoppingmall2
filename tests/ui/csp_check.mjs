// 보안 헤더(CSP) 시험 (2026-12-21): deploy/Caddyfile의 Content-Security-Policy를 붙여 빌드 화면을 띄우고
// 주요 화면을 열어 CSP 위반(막힌 글꼴·사진·스크립트)이 없는지 봄
// 준비: 백엔드(8081, local) + cd frontend && npm run build. 실행: node tests/ui/csp_check.mjs
import http from 'node:http'
import fs from 'node:fs'
import path from 'node:path'
import { fileURLToPath } from 'node:url'
import { open, sleep } from './b.mjs'

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..')
const dist = path.join(root, 'frontend/dist')
const caddy = fs.readFileSync(path.join(root, 'deploy/Caddyfile'), 'utf8')
const csp = process.env.CSP ?? caddy.match(/Content-Security-Policy "([^"]+)"/)[1]   // CSP=… 로 바꿔 시험해 볼 수 있음
const TYPES = { '.html': 'text/html', '.js': 'text/javascript', '.css': 'text/css', '.svg': 'image/svg+xml', '.png': 'image/png', '.jpg': 'image/jpeg', '.webp': 'image/webp', '.ico': 'image/x-icon', '.json': 'application/json' }
const PORT = 4180

// 빌드 화면 + /api는 8081로 (Caddy와 같은 모양)
const server = http.createServer((req, res) => {
  if (req.url.startsWith('/api/')) {
    const p = http.request({ host: 'localhost', port: 8081, path: req.url, method: req.method, headers: req.headers }, (r) => { res.writeHead(r.statusCode, r.headers); r.pipe(res) })
    req.pipe(p); p.on('error', () => { res.writeHead(502); res.end() })
    return
  }
  let f = path.join(dist, decodeURIComponent(req.url.split('?')[0]))
  if (!f.startsWith(dist) || !fs.existsSync(f) || fs.statSync(f).isDirectory()) f = path.join(dist, 'index.html')
  res.writeHead(200, { 'Content-Type': TYPES[path.extname(f)] ?? 'application/octet-stream', 'Content-Security-Policy': csp })
  fs.createReadStream(f).pipe(res)
})
await new Promise((r) => server.listen(PORT, r))

const b = await open(9343)
await b.cdp('Page.addScriptToEvaluateOnNewDocument', { source: `window.__csp=[];document.addEventListener('securitypolicyviolation',e=>window.__csp.push(e.violatedDirective+' '+e.blockedURI))` })
const pages = ['/', '/shop', '/product/105', '/product/1010', '/login', '/join', '/guest/order', '/admin/login']
let ng = 0
for (const p of pages) {
  await b.cdp('Page.navigate', { url: `http://localhost:${PORT}${p}` }); await sleep(3500)
  const v = await b.js(`[...new Set(window.__csp)]`)
  const fonts = await b.js(`[...document.fonts].filter(f=>f.status==='loaded').map(f=>f.family).filter((x,i,a)=>a.indexOf(x)===i).join(',')`)
  if (v.length) { ng++; console.log(`NG  ${p} 위반: ${v.join(' | ')}`) } else console.log(`OK  ${p} (글꼴 ${fonts || '없음'})`)
}
// 로그인해야 보이는 화면도 (2026-12-22: style-src에서 'unsafe-inline'을 뺀 뒤 그래프·표·마이페이지까지 확인)
const call = (m, u, body) => b.js(`(async()=>{const x=document.cookie.match(/XSRF-TOKEN=([^;]+)/);const r=await fetch(${JSON.stringify(u)},{method:'${m}',headers:{'Content-Type':'application/json','X-XSRF-TOKEN':x?decodeURIComponent(x[1]):''}${body ? ',body:' + JSON.stringify(JSON.stringify(body)) : ''}});return r.status+' '+(await r.text())})()`)
await call('GET', '/api/auth/csrf')
// 고객: 시험용 회원을 새로 만들어 로그인 (휴대폰 인증 → 약관 → 가입)
const uid = ('c' + Date.now()).slice(0, 20), phone = `010-${String(Date.now()).slice(-8, -4)}-${String(Date.now()).slice(-4)}`
const sent = await call('POST', '/api/auth/phone/send', { phone })
await call('POST', '/api/auth/phone/verify', { phone, code: (sent.match(/"devCode":"(\d{6})"/) ?? [])[1] })
const terms = [...(await call('GET', '/api/terms/signup')).matchAll(/"termsId":(\d+)/g)].map((m) => Number(m[1]))
await call('POST', '/api/members', { loginId: uid, password: 'shop-test-77', memberName: 'CSP시험', memberPhone: phone, memberEmail: uid + '@example.com', agreedTermsIds: terms })
const user = await call('POST', '/api/auth/login', { loginId: uid, password: 'shop-test-77' })
if (!user.startsWith('200')) { ng++; console.log(`NG  고객 로그인 못 함: ${user.slice(0, 80)}`) }
const visit = async (p) => {
  await b.cdp('Page.navigate', { url: `http://localhost:${PORT}${p}` }); await sleep(3500)
  const v = await b.js(`[...new Set(window.__csp)]`)
  const here = await b.js('location.pathname')
  if (v.length) { ng++; console.log(`NG  ${p} 위반: ${v.join(' | ')}`) } else if (here.includes('login')) { ng++; console.log(`NG  ${p} 로그인 화면으로 감`) } else console.log(`OK  ${p}`)
}
for (const p of ['/cart', '/order', '/mypage/orders', '/mypage/points', '/mypage/profile']) await visit(p)
// 관리자 (같은 세션이라 고객 로그인은 이때 바뀜 → 고객 화면을 먼저 봄)
const adm = await call('POST', '/api/admin/auth/login', { adminId: 'admin02', password: 'admin1234!' })
const code = (adm.match(/"devCode":"(\d{6})"/) ?? [])[1]
const otp = code ? await call('POST', '/api/admin/auth/otp', { code }) : 'no code'
if (!otp.startsWith('200')) { ng++; console.log(`NG  관리자 로그인 못 함: ${otp.slice(0, 80)}`) }
const inner = ['/admin/dashboard', '/admin/orders', '/admin/products', '/admin/stock', '/admin/members', '/admin/payments', '/admin/costs', '/admin/promotions', '/admin/logs', '/admin/carriers']
for (const p of inner) await visit(p)
// 우편번호 찾기 스크립트(Daum)도 불러와지는지
const daum = await b.js(`new Promise(r=>{const s=document.createElement('script');s.src='https://t1.daumcdn.net/mapjsapi/bundle/postcode/prod/postcode.v2.js';s.onload=()=>r('ok');s.onerror=()=>r('fail');document.head.appendChild(s);setTimeout(()=>r('timeout'),8000)})`)
const dv = await b.js(`[...new Set(window.__csp)]`)
if (daum !== 'ok' || dv.length) { ng++; console.log(`NG  우편번호 스크립트 ${daum} ${dv.join(' | ')}`) } else console.log('OK  우편번호 스크립트 불러옴')
console.log(`결과: 실패 ${ng}`)
b.close(); server.close()
process.exit(ng ? 1 : 0)
