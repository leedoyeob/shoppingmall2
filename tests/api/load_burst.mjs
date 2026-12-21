// load_smoke.sh가 부름: 결제 요청 N건을 한 프로세스에서 진짜로 동시에 보냄 (bash에서 curl 100개를 띄우면 띄우는 시간이 재는 값을 덮음)
// 사용법: node load_burst.mjs 주소 작업폴더 N 실행키   (작업폴더/j번호 = curl 쿠키 파일, o번호 = 주문번호)
// 결과: 작업폴더/p번호 = '상태코드 걸린초', b번호 = 응답 본문, 마지막 줄에 전체 걸린 ms
import { readFileSync, writeFileSync } from 'node:fs'
const [, , base, dir, n, run] = process.argv
const cookies = (f) => {
  const all = {}
  for (const line of readFileSync(f, 'utf8').split('\n')) {
    const c = line.replace(/^#HttpOnly_/, '').split('\t')
    if (c.length >= 7) all[c[5]] = c[6].trim()
  }
  return all
}
const reqs = []
for (let i = 1; i <= Number(n); i++) {
  const c = cookies(`${dir}/j${i}`)
  const orderNo = readFileSync(`${dir}/o${i}`, 'utf8').trim()
  reqs.push({ i, orderNo, header: Object.entries(c).map(([k, v]) => `${k}=${v}`).join('; '), xsrf: c['XSRF-TOKEN'] })
}
const t0 = performance.now()
await Promise.all(reqs.map(async (r) => {
  const s = performance.now()
  const res = await fetch(`${base}/api/orders/${r.orderNo}/pay`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json; charset=UTF-8', Cookie: r.header, 'X-XSRF-TOKEN': r.xsrf },
    body: JSON.stringify({ cardCompanyCode: 'C03', installmentMonths: 0, idempotencyKey: `${run}-${r.i}`, simulateDecline: false }),
  })
  const body = await res.text()
  writeFileSync(`${dir}/p${r.i}`, `${res.status} ${((performance.now() - s) / 1000).toFixed(4)}\n`)
  writeFileSync(`${dir}/b${r.i}`, body)
}))
console.log(Math.round(performance.now() - t0))
