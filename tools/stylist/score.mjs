// 채점: 사용자가 직접 쓴 문장으로 규칙(나중에는 모델도)을 잼. 어떤 문장이 틀렸는지는 --틀린것 을 붙여야만 보임
//   node tools/stylist/score.mjs 채점문장.txt              스타일·핏 점수 + 속도
//   node tools/stylist/score.mjs 채점문장.txt --모델 예측.tsv   규칙 / 모델 / 규칙+모델 비교 (예측.tsv는 predict.py가 만듦)
//   node tools/stylist/score.mjs 채점문장.txt --확인표      종류·색·가격을 사람이 O/X로 매길 표(확인표.txt)를 만듦
//   node tools/stylist/score.mjs --확인결과 확인표.txt       O/X를 셈
import { existsSync, readFileSync, writeFileSync } from 'node:fs'
import { D, parse } from './rules.mjs'

const args = process.argv.slice(2)
const flag = (f) => args.includes(f)
const predFile = flag('--모델') ? args[args.indexOf('--모델') + 1] : null
const file = args.find((a) => !a.startsWith('--') && a !== predFile)
if (!file) { console.error('파일 이름을 적어 주세요. 예: node tools/stylist/score.mjs 채점문장.txt'); process.exit(2) }
const fail = (m) => { console.error(m); process.exit(2) }
const lines = readFileSync(file, 'utf8').replace(/^\uFEFF/, '').split(/\r?\n/)
  .map((l, i) => ({ no: i + 1, l: l.trim() })).filter(({ l }) => l && !l.startsWith('#'))
const pct = (a, n) => `${a}/${n} (${n ? Math.round(a * 1000 / n) / 10 : 0}%)`

if (flag('--확인결과')) {
  const marks = lines.map(({ no, l }) => ({ no, m: l.split('|')[0].trim().toUpperCase() }))
  const blank = marks.filter(({ m }) => m !== 'O' && m !== 'X')
  if (blank.length) fail(`O나 X가 없는 줄: ${blank.map((b) => b.no).join(', ')}`)
  const ok = marks.filter(({ m }) => m === 'O').length
  console.log(`종류·색·가격: ${pct(ok, marks.length)}  기준 95% → ${marks.length && ok / marks.length >= 0.95 ? '통과' : '미달'}`)
  process.exit(0)
}

const FITS = Object.keys(D.핏), STYLES = Object.keys(D.스타일)
/** 정답 칸: 비어 있으면 없음, "!슬림"은 빼는 것, "미니멀/캐주얼"은 둘 다 정답 */
const answers = (s, names, no) => {
  const list = (s ?? '').trim() ? s.split('/').map((x) => x.trim().replace(/\s/g, '')) : ['']
  for (const a of list) if (a && !names.includes(a.replace(/^!/, ''))) fail(`${no}번째 줄: "${a}"는 목록에 없습니다. 쓸 수 있는 값: ${names.join(', ')} (빼는 것은 앞에 !)`)
  return list
}
const seen = new Map()
const cases = lines.map(({ no, l }) => {
  const [text, fit, style] = l.split('|')
  const key = text.replace(/\s/g, '')
  if (seen.has(key)) fail(`${no}번째 줄: ${seen.get(key)}번째 줄과 같은 문장입니다.`)
  seen.set(key, no)
  return { no, text: text.trim(), fit: answers(fit, FITS, no), style: answers(style, STYLES, no) }
})
if (!cases.length) fail('채점할 문장이 없습니다.')

if (flag('--확인표')) {
  const out = '확인표.txt'
  if (existsSync(out)) fail(`${out}가 이미 있습니다. 매긴 표를 덮어쓰지 않으려고 멈춥니다.`)
  const won = (n) => n.toLocaleString('ko-KR')
  const list = (want, no) => [...want, ...no.map((x) => `!${x}`)].join(', ') || '-'
  writeFileSync(out, '# 맨 앞에 O(종류·색·가격이 모두 맞음) 또는 X를 적어 주세요. !는 빼는 것, -는 없음\n' + cases.map(({ text }) => {
    const r = parse(text)
    const price = r.minPrice || r.maxPrice ? `${r.minPrice ? won(r.minPrice) : ''}~${r.maxPrice ? won(r.maxPrice) : ''}` : '-'
    return `  | ${text} | 종류 ${list(r.categories, r.excludeCategories)} | 색 ${list(r.colors, r.excludeColors)} | 가격 ${price}`
  }).join('\n') + '\n')
  console.log(`${out}에 ${cases.length}줄을 썼습니다.`)
  process.exit(0)
}

const say = (want, no) => want ?? (no ? `!${no}` : '')
const n = cases.length
const rules = cases.map((c) => { const r = parse(c.text); return { f: say(r.fit, r.excludeFit), s: say(r.style, r.excludeStyle) } })
/** 규칙·모델 가운데 하나의 답 묶음을 채점 */
function grade(name, got) {
  const ok = got.map((g, i) => ({ f: cases[i].fit.includes(g.f), s: cases[i].style.includes(g.s) }))
  const both = ok.map((o) => o.f && o.s)
  console.log(`${name}: 핏 ${pct(ok.filter((o) => o.f).length, n)} · 스타일 ${pct(ok.filter((o) => o.s).length, n)} · 둘 다 ${pct(both.filter(Boolean).length, n)}`)
  return both
}
const t0 = performance.now()
for (const c of cases) parse(c.text)
const ms = (performance.now() - t0) / n
let answer = rules, both = grade('규칙', rules)
if (predFile) {
  const pred = readFileSync(predFile, 'utf8').trim().split(/\r?\n/).map((l) => l.split('\t'))
  if (pred.length !== n) fail(`예측 ${pred.length}줄, 문장 ${n}줄: 서로 다른 파일입니다.`)
  const know = (x) => (x === '모름' ? '' : x)
  grade('모델', pred.map(([s, , f]) => ({ f: know(f), s: know(s) })))
  // 규칙이 찾은 것은 규칙대로, 규칙이 모르는 것만 모델
  answer = rules.map((r, i) => ({ f: r.f || know(pred[i][2]), s: r.s || know(pred[i][0]) }))
  const mixed = grade('규칙+모델', answer)
  const gain = mixed.filter((b, i) => b && !both[i]).length, loss = mixed.filter((b, i) => !b && both[i]).length
  console.log(`모델을 붙여서 새로 맞힘 ${gain} · 새로 틀림 ${loss} → ${gain - loss >= 0 ? '+' : ''}${gain - loss}문장`)
  both = mixed
}
// 다 "없음"이라고만 해도 나오는 점수. 이보다 높아야 의미가 있음
const none = cases.filter((c) => c.fit.includes('') && c.style.includes('')).length
console.log(`참고: 전부 "없음"이라고만 답하면 둘 다 ${pct(none, n)}`)
console.log(`규칙 한 문장 ${ms.toFixed(2)}ms`)
const wrong = cases.filter((_, i) => !both[i]).map((c) => { const g = answer[cases.indexOf(c)]; return `  ${c.no}줄 ${c.text} | 핏 ${g.f || '-'} / 정답 ${c.fit.join(',') || '-'} | 스타일 ${g.s || '-'} / 정답 ${c.style.join(',') || '-'}` })
if (n < 100) console.log(`문장이 ${n}개입니다. 100개 이상이어야 믿을 만합니다.`)
if (flag('--틀린것')) console.log(wrong.join('\n') || '  틀린 것 없음')
