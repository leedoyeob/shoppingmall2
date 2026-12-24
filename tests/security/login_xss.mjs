// 로그인 화면 XSS 시험 (2026-12-24): 빌드한 화면을 운영과 같은 CSP로 띄우고 실제 브라우저에서 스크립트 문자열을 넣어 봄
//   서버는 필요 없음: /api는 여기서 흉내 (로그인 오류 문장에도 스크립트를 넣어 돌려줌 → 서버가 되돌려줘도 화면이 글자로만 보이는지)
// 준비: cd frontend && npm run build. 실행: node tests/security/login_xss.mjs   (브라우저: BROWSER=실행 파일, 화면: DIST=폴더)
import http from 'node:http'
import fs from 'node:fs'
import path from 'node:path'
import { fileURLToPath } from 'node:url'
import { open, sleep } from '../ui/b.mjs'

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..')
const dist = path.resolve(process.env.DIST ?? path.join(root, 'frontend/dist'))
if (!fs.existsSync(path.join(dist, 'index.html'))) { console.error('빌드한 화면이 없음: cd frontend && npm run build'); process.exit(1) }
const csp = fs.readFileSync(path.join(root, 'deploy/Caddyfile'), 'utf8').match(/Content-Security-Policy "([^"]+)"/)[1]
const X = `"><img src=x onerror=alert(1)><script>alert(2)</script>`, E = encodeURIComponent(X)
let ok = 0, ng = 0, logins = 0
const want = (name, cond, got) => { cond ? ok++ : ng++; console.log(`${cond ? 'OK ' : 'NG '} ${name}${cond ? '' : ' :: ' + JSON.stringify(got)?.slice(0, 300)}`) }

const TYPES = { '.html': 'text/html', '.js': 'text/javascript', '.css': 'text/css', '.svg': 'image/svg+xml' }
const server = http.createServer((req, res) => {
  const p = req.url.split('?')[0]
  if (p.startsWith('/api/')) {
    const send = (s, o) => { res.writeHead(s, { 'Content-Type': 'application/json' }); res.end(JSON.stringify(o)) }
    if (p === '/api/auth/session') return send(200, { member: null })
    if (p === '/api/auth/csrf') { res.setHeader('Set-Cookie', 'XSRF-TOKEN=t; Path=/'); return send(200, { headerName: 'X-XSRF-TOKEN' }) }
    if (p.endsWith('/auth/login')) { logins++; return send(401, { code: 'LOGIN_LOCKED', rule: null, message: X }) }
    return send(404, { code: 'NOT_FOUND', rule: null, message: '없음' })
  }
  let f = path.join(dist, p)
  if (!f.startsWith(dist) || !fs.existsSync(f) || fs.statSync(f).isDirectory()) f = path.join(dist, 'index.html')
  res.writeHead(200, { 'Content-Type': TYPES[path.extname(f)] ?? 'application/octet-stream', 'Content-Security-Policy': csp })
  fs.createReadStream(f).pipe(res)
})
await new Promise((r) => server.listen(0, r))
const S = `http://localhost:${server.address().port}`
const b = await open(9355)
try {
  await b.cdp('Page.addScriptToEvaluateOnNewDocument', { source: `window.__hit=[];window.alert=(x)=>window.__hit.push(x);window.__csp=[];document.addEventListener('securitypolicyviolation',e=>window.__csp.push(e.violatedDirective))` })
  const go = async (p, sel = 'form.form') => { await b.cdp('Page.navigate', { url: S + p }); await sleep(300); await b.until(`!!document.querySelector(${JSON.stringify(sel)})`, p + ' 화면', 10000).catch(() => {}); await sleep(300) }
  const safe = async (name, more = 'true') => {
    const r = await b.js(`({hit:window.__hit,tags:document.querySelectorAll('img[src="x"]').length,form:!!document.querySelector('form.form'),more:!!(${more}),text:document.body.innerText.slice(0,150)})`)
    want(name, r.hit.length === 0 && r.tags === 0 && r.form && r.more, r)
  }
  await go(`/login?joined=${E}&socialError=${E}`); await safe('주소값 joined·socialError')
  for (const k of ['__proto__', 'constructor']) { await go(`/login?socialError=${k}`); await safe(`주소값 socialError=${k}: 화면이 안 깨짐`) }
  await go(`/find-account?tab=pw&id=${E}`); await safe('비밀번호 찾기 id: 칸에 글자 그대로', `[...document.querySelectorAll('input')].some(i=>i.value===${JSON.stringify(X)})`)
  await go('/login'); await b.fill('아이디', X); await b.fill('비밀번호', X)
  await b.js(`document.querySelector('form.form button[type=submit]').click()`)
  await b.until(`!!document.querySelector('.error')`, '로그인 오류 문장').catch(() => {})
  want('로그인 요청이 실제로 감', logins === 1, logins)
  await safe('로그인 칸 입력 + 서버가 되돌려준 문장: 글자로만 보임', `document.querySelector('.error')?.innerText===${JSON.stringify(X)}`)
  // 화면에 구멍이 생겼다고 치고 인라인 스크립트를 억지로 넣음 → CSP가 막아야
  await b.js(`(()=>{const i=document.createElement('img');i.src='x';i.setAttribute('onerror','alert(9)');document.body.appendChild(i);const s=document.createElement('script');s.textContent='alert(8)';document.body.appendChild(s)})()`)
  await sleep(700)
  const c = await b.js(`({hit:window.__hit,csp:window.__csp})`)
  want('억지로 넣은 인라인 스크립트는 CSP가 막음', c.hit.length === 0 && c.csp.some((v) => v.startsWith('script-src')), c)
} finally { b.cdp('Browser.close'); await sleep(300); server.close() }
console.log(`\n로그인 화면 XSS 시험: 통과 ${ok}, 실패 ${ng}`)
process.exit(ng ? 1 : 0)
