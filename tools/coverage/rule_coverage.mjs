// 규칙 커버리지 (2026-12-21): DB가 내는 오류 코드(-20xxx) 중 시험이 실제로 기대하는 코드가 몇 개인지 셈
// 사용법: node tools/coverage/rule_coverage.mjs   → docs/규칙_커버리지.md 를 다시 씀
//   규칙 = sql/mysql/03*.sql 트리거·프로시저가 SIGNAL로 내는 코드 (실제로 빌드되는 원본만, tests/ 아래 사본은 셈에서 뺌)
//   시험 = DB 시험(tests/mysql/negative_cases.sql · area/*/neg_*.sql), API 시험(tests/api/*.sh), 백엔드 단위 시험(backend/src/test)
import { existsSync, readFileSync, readdirSync, statSync, writeFileSync } from 'node:fs'
import { join } from 'node:path'

const root = new URL('../../', import.meta.url).pathname.replace(/^\/([A-Za-z]:)/, '$1')
const walk = (d, ok) => readdirSync(d).flatMap((f) => {
  const p = join(d, f)
  return statSync(p).isDirectory() ? walk(p, ok) : ok(p) ? [p] : []
})
const rd = (p) => readFileSync(p, 'utf8')

// 규칙: 코드 → 첫 메시지·어디서
const rules = new Map()
for (const f of readdirSync(join(root, 'sql/mysql')).filter((f) => /^03.*\.sql$/.test(f))) {
  let where = ''
  for (const line of rd(join(root, 'sql/mysql', f)).split('\n')) {
    const t = line.match(/CREATE (?:TRIGGER|PROCEDURE|FUNCTION) (\w+)/)
    if (t) where = t[1]
    for (const m of line.matchAll(/'(-20\d{3})(?: ([A-Z][A-Z0-9_]+))? ?'?(?: \|\| \()?'?([^']*)/g)) {
      const [, code, name, rest] = m
      const msg = rest.replace(/^\s*\(?/, '').trim()
      if (!rules.has(code)) rules.set(code, { code, where: name || where, msg: '', files: new Set() })
      const r = rules.get(code)
      if (!r.msg && msg && !msg.startsWith('(메시지에 빈 값')) r.msg = msg.slice(0, 70)
      r.files.add(f)
    }
  }
}

// 시험: 코드 → 어느 묶음에서 기대하나
const suites = {
  DB: [join(root, 'tests/mysql/negative_cases.sql'), ...walk(join(root, 'tests/mysql/area'), (p) => /[\\/]neg_[^\\/]*\.sql$/.test(p))],
  API: walk(join(root, 'tests/api'), (p) => /\.(sh|mjs)$/.test(p)),
  단위: walk(join(root, 'backend/src/test'), (p) => /\.java$/.test(p)),
}
const seen = new Map()
for (const [suite, files] of Object.entries(suites)) {
  for (const f of files) for (const m of rd(f).matchAll(/-20\d{3}/g)) {
    if (!seen.has(m[0])) seen.set(m[0], new Set())
    seen.get(m[0]).add(suite)
  }
}

const all = [...rules.values()].sort((a, b) => a.code.localeCompare(b.code))
const hit = all.filter((r) => seen.has(r.code))
const miss = all.filter((r) => !seen.has(r.code))
const by = (s) => hit.filter((r) => seen.get(r.code).has(s)).length
const pct = (n) => Math.round((n * 1000) / all.length) / 10
const stale = [...seen.keys()].filter((c) => !rules.has(c)).sort()

const out = [
  '# 규칙 커버리지',
  '',
  `> \`node tools/coverage/rule_coverage.mjs\`로 만든 파일 (${new Date().toISOString().slice(0, 10)}). 손으로 고치지 않음.`,
  '',
  'DB 트리거·프로시저가 막을 때 내는 오류 코드(`-20xxx`) 하나하나를 **시험이 일부러 일으켜서 그 코드가 나오는지 확인하는지** 셉니다.',
  '"규칙을 만들었다"가 아니라 "규칙이 실제로 막는 것을 봤다"의 비율입니다.',
  '',
  '| | 개수 | 비율 |',
  '|---|---:|---:|',
  `| DB가 내는 오류 코드 | ${all.length} | |`,
  `| **시험이 기대하는 코드** | **${hit.length}** | **${pct(hit.length)}%** |`,
  `| ㄴ DB 시험 (negative_cases · 영역별 neg_*) | ${by('DB')} | ${pct(by('DB'))}% |`,
  `| ㄴ API 시험 (tests/api) | ${by('API')} | ${pct(by('API'))}% |`,
  `| ㄴ 백엔드 단위 시험 | ${by('단위')} | ${pct(by('단위'))}% |`,
  `| 시험이 없는 코드 | ${miss.length} | ${pct(miss.length)}% |`,
  '',
  ...mutationSection(),
  '## 시험이 없는 코드',
  '',
  miss.length ? '| 코드 | 어디서 | 메시지 |' : '없음.',
  ...(miss.length ? ['|---|---|---|', ...miss.map((r) => `| ${r.code} | ${r.where} | ${r.msg.replace(/\|/g, '\\|')} |`)] : []),
  '',
  ...(stale.length ? ['## 시험에는 있는데 지금 SQL에는 없는 코드', '', '예전 규칙 번호이거나, 시험이 "이 코드가 안 나와야 함"으로 쓰는 것.', '', stale.join(' · '), ''] : []),
]
writeFileSync(join(root, 'docs/규칙_커버리지.md'), out.join('\n'))

function mutationSection() {
  const f = join(root, 'tools/coverage/mutation_result.json')
  if (!existsSync(f)) return []
  const m = JSON.parse(rd(f))
  return [
    '## 시험의 시험: 규칙을 하나씩 꺼 봄',
    '',
    `> \`node tools/coverage/mutation.mjs\` (${m.date}, 시험용 DB ${m.db}, ${m.seconds}초). 운영·데모 DB에서는 돌지 않음.`,
    '',
    '코드가 시험 파일에 적혀 있다고 시험이 그 규칙을 지키는 것은 아닙니다. 그래서 규칙 하나의 SIGNAL 줄만 `DO 0`으로 바꿔 **규칙을 끈 DB**를 만들고,',
    '그 코드를 기대하는 DB 시험 사례를 돌려 **시험이 실패하는지** 봅니다. 실패하면 시험이 규칙을 "잡은" 것, 그대로 통과하면 시험이 규칙 없이도 통과하는 것("놓침")입니다.',
    '끝나면 원래 정의로 되돌리고 전체 사례가 다시 다 맞는지 확인합니다.',
    '',
    '| | 개수 |',
    '|---|---:|',
    `| 꺼 본 규칙 (통합 DB 시험 negative_cases에 사례가 있는 코드. 나머지는 영역별 시험·API 시험에만 있어 아직 안 꺼 봄) | ${m.total} |`,
    `| **시험이 잡음** | **${m.killed}** |`,
    `| 앞 규칙이 먼저 막음 (2중 방어, 이 규칙만 꺼서는 뚫리지 않음) | ${(m.backstop ?? []).length} |`,
    `| 시험이 놓침 | ${m.survived.length} |`,
    `| 끌 수 없음 (SIGNAL이 다른 줄 등) | ${m.skipped.length} |`,
    `| 되돌린 뒤 전체 사례 | ${m.restoredOk ? '다 맞음' : '**다름 있음**'} |`,
    '',
    ...((m.backstop ?? []).length ? ['2중 방어: ' + m.backstop.join(' · ') + ' — 이 규칙을 기대하는 사례는 "앞 규칙 코드 또는 이 코드"를 받음. 앞 규칙이 늘 먼저 막아 이 규칙에 혼자 닿는 입력이 없음 (앞 규칙이 바뀌었을 때를 위한 두 번째 줄)', ''] : []),
    ...(m.survived.length ? ['놓친 규칙: ' + m.survived.join(' · '), ''] : []),
    ...(m.skipped.length ? ['끌 수 없던 규칙: ' + m.skipped.join(' · '), ''] : []),
  ]
}
console.log(`규칙 ${all.length} · 시험 ${hit.length} (${pct(hit.length)}%) · DB ${by('DB')} · API ${by('API')} · 단위 ${by('단위')} · 없음 ${miss.length}`)
