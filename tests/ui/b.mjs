// 브라우저 조작 도우미 (headless Edge + CDP)
import { spawn } from 'node:child_process'
import { mkdtempSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
// 브라우저: BROWSER로 바꿀 수 있음. 리눅스(CI)는 깔려 있는 Chrome
const EDGE = process.env.BROWSER ?? (process.platform === 'win32' ? 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe' : 'google-chrome')
export const sleep = (ms) => new Promise((r) => setTimeout(r, ms))
export const B = 'http://localhost:5173'
export async function open(port = 9334, width = 1400) {
  const prof = mkdtempSync(join(tmpdir(), 'edge-'))
  const edge = spawn(EDGE, ['--headless=new', `--remote-debugging-port=${port}`, `--user-data-dir=${prof}`, '--no-first-run', `--window-size=${width},900`, 'about:blank'], { stdio: 'ignore' })
  let tab
  for (let i = 0; i < 60 && !tab; i++) { await sleep(250); try { tab = (await (await fetch(`http://127.0.0.1:${port}/json`)).json()).find((t) => t.type === 'page') } catch {} }
  const ws = new WebSocket(tab.webSocketDebuggerUrl)
  await new Promise((r) => ws.addEventListener('open', r))
  let id = 0; const wait = new Map(); const errors = []
  ws.addEventListener('message', (e) => {
    const m = JSON.parse(e.data)
    if (m.id && wait.has(m.id)) { wait.get(m.id)(m); wait.delete(m.id) }
    if (m.method === 'Runtime.consoleAPICalled' && m.params.type === 'error') errors.push(m.params.args.map((a) => a.value ?? a.description).join(' ').slice(0, 300))
    if (m.method === 'Runtime.exceptionThrown') errors.push(String(m.params.exceptionDetails.exception?.description).slice(0, 300))
    if (m.method === 'Page.javascriptDialogOpening') cdp('Page.handleJavaScriptDialog', { accept: true, promptText: globalThis.PROMPT ?? '' })
  })
  const cdp = (method, params = {}) => new Promise((r) => { const i = ++id; wait.set(i, r); ws.send(JSON.stringify({ id: i, method, params })) })
  await cdp('Runtime.enable'); await cdp('Page.enable')
  await cdp('Emulation.setDeviceMetricsOverride', { width, height: 900, deviceScaleFactor: 1, mobile: false })
  const js = async (expr) => { const r = await cdp('Runtime.evaluate', { expression: expr, awaitPromise: true, returnByValue: true }); if (r.result?.exceptionDetails) throw new Error(expr.slice(0, 80) + ' → ' + r.result.exceptionDetails.exception?.description); return r.result?.result?.value }
  const until = async (expr, what, ms = 8000) => { for (let t = 0; t < ms; t += 200) { if (await js(expr)) return; await sleep(200) } throw new Error('기다림 실패: ' + what) }
  const b = {
    js, cdp, errors, until,
    async go(path) { await cdp('Page.navigate', { url: B + path }); await sleep(600); await until(`document.readyState==='complete'`, 'load') },
    text: (sel = 'main') => js(`(document.querySelector(${JSON.stringify(sel)})||document.body).innerText`),
    async has(s, ms = 8000) { await until(`document.body.innerText.includes(${JSON.stringify(s)})`, `"${s}" 보임`, ms) },
    // 보이는 글자로 버튼·링크 누르기 (scope 선택자 안에서)
    async click(label, scope = 'body', nth = 0) {
      // 아직 안 그려졌으면 (나눠 불러오는 관리자 화면 등) 4초까지 기다림
      let ok = 'none'
      for (let t = 0; t < 4000 && ok === 'none'; t += 200) {
        if (t) await sleep(200)
        ok = await js(`(()=>{const els=[...document.querySelectorAll(${JSON.stringify(scope)}+' button, '+${JSON.stringify(scope)}+' a, '+${JSON.stringify(scope)}+' [role=button]')].filter(e=>e.innerText.trim()===${JSON.stringify(label)}||e.innerText.trim().startsWith(${JSON.stringify(label)}));const e=els[${nth}];if(!e)return 'none';if(e.disabled)return 'disabled';e.scrollIntoView({block:'center'});e.click();return 'ok'})()`)
      }
      if (ok !== 'ok') throw new Error(`누르기 실패 "${label}": ${ok}`)
      await sleep(400)
    },
    // React input 값 넣기 (label 글자 또는 선택자)
    async fill(sel, value) {
      // 칸이 아직 없으면 (나눠 불러오는 관리자 화면 등) 4초까지 기다림
      let ok = 'none'
      for (let t = 0; t < 4000 && ok === 'none'; t += 200) {
        if (t) await sleep(200)
        ok = await js(`(()=>{let e=null;try{e=document.querySelector(${JSON.stringify(sel)})}catch{}if(!e){const l=[...document.querySelectorAll('label')].find(l=>l.innerText.trim().startsWith(${JSON.stringify(sel)}));e=l&&(l.control??l.querySelector('input,select,textarea'))}if(!e)return 'none';const p=e.tagName==='SELECT'?HTMLSelectElement.prototype:e.tagName==='TEXTAREA'?HTMLTextAreaElement.prototype:HTMLInputElement.prototype;Object.getOwnPropertyDescriptor(p,'value').set.call(e,${JSON.stringify(String(value))});e.dispatchEvent(new Event(e.tagName==='SELECT'?'change':'input',{bubbles:true}));e.dispatchEvent(new Event('change',{bubbles:true}));return 'ok'})()`)
      }
      if (ok !== 'ok') throw new Error(`입력 실패 ${sel}: ${ok}`)
      await sleep(250)
    },
    async shot(out, sel) {
      const h = await js('document.documentElement.scrollHeight')
      await cdp('Emulation.setDeviceMetricsOverride', { width, height: Math.min(h, 5000), deviceScaleFactor: 1, mobile: false }); await sleep(400)
      let clip
      if (sel) { const r = await js(`(()=>{const b=document.querySelector(${JSON.stringify(sel)}).getBoundingClientRect();return {x:0,y:Math.max(0,b.top+scrollY-20),width:${width},height:b.height+40}})()`); clip = { ...r, scale: 1 } }
      const s = await cdp('Page.captureScreenshot', { format: 'png', ...(clip ? { clip, captureBeyondViewport: true } : {}) })
      writeFileSync(out, Buffer.from(s.result.data, 'base64'))
      await cdp('Emulation.setDeviceMetricsOverride', { width, height: 900, deviceScaleFactor: 1, mobile: false })
    },
    // 보안 쿠키(XSRF)가 아직 없으면 먼저 받아 옴 (화면이 늦게 떠도 첫 요청이 거절되지 않게)
    async api(method, path, body) {
      return js(`(async()=>{if(!document.cookie.includes('XSRF-TOKEN='))await fetch('/api/auth/me');const x=decodeURIComponent((document.cookie.split('; ').find(c=>c.startsWith('XSRF-TOKEN='))||'=').split('=')[1]);const r=await fetch('/api'+${JSON.stringify(path)},{method:${JSON.stringify(method)},headers:{'Content-Type':'application/json','X-XSRF-TOKEN':x},body:${body ? JSON.stringify(JSON.stringify(body)) : 'undefined'}});const t=await r.text();return {status:r.status,body:t}})()`)
    },
    close() { ws.close(); edge.kill() },
  }
  return b
}
// 결과 기록
let ok = 0, ng = 0
export async function step(name, fn) {
  try { await fn(); ok++; console.log('OK  ' + name) } catch (e) { ng++; console.log('NG  ' + name + ' :: ' + e.message) }
}
export const result = () => console.log(`결과: 통과 ${ok}, 실패 ${ng}`)

/** 관리자 로그인 (화면): 비밀번호 → 2차 인증 (개발 서버는 화면에 지금 번호를 보여 줌, 처음이면 QR 등록 단계도 같은 칸) */
export async function adminLogin(b, id = 'admin02', pw = 'admin1234!') {
  await b.go('/admin/login'); await b.fill('input[autocomplete=username]', id); await b.fill('input[type=password]', pw)
  await b.js(`document.querySelector('form button[type=submit]').click()`)
  await b.until(`/지금 번호 \\d{6}/.test(document.body.innerText)`, '인증번호 단계')
  const code = await b.js(`document.body.innerText.match(/지금 번호 (\\d{6})/)[1]`)
  await b.fill('input[autocomplete=one-time-code]', code)
  await b.js(`document.querySelector('form button[type=submit]').click()`); await b.until(`!location.pathname.includes('login')`, '로그인 후 이동')
  // 2026-12-22: 위험 작업(환불·권한 등)은 6자리를 한 번 더 → 시험은 로그인하자마자 다시 인증해 둠 (화면 창은 tests/ui/stepup.mjs가 따로 봄)
  if (!globalThis.NO_STEPUP) {
    const dev = JSON.parse((await b.api('GET', '/admin/auth/step-up')).body).devCode
    await b.api('POST', '/admin/auth/step-up', { code: dev })
  }
}
