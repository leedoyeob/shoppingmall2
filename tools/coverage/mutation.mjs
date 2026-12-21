// 시험의 시험 (2026-12-21): DB 규칙을 하나씩 꺼 보고, 그 규칙을 기대하는 시험이 정말 실패하는지 봄 (뮤테이션 시험)
// 사용법: DB=shopmut bash tests/mysql/run.sh   (한 번, 시험용 DB를 따로 만듦)
//         node tools/coverage/mutation.mjs [DB=shopmut] [코드 ...]   → tools/coverage/mutation_result.json
//         node tools/coverage/rule_coverage.mjs                       → docs/규칙_커버리지.md 에 결과 반영
// 규칙 하나 = 오류 코드 하나. 그 코드를 내는 트리거·프로시저의 SIGNAL 줄만 'DO 0'으로 바꿔 다시 만들고 (나머지 규칙은 그대로)
//   tests/mysql/negative_cases.sql 중 그 코드를 기대하는 사례만 돌림 → 하나라도 '다름'이면 잡힘(시험이 제 몫을 함), 다 통과하면 놓침
//   끝나면 원래 정의로 되돌리고, 마지막에 전체 사례가 다시 다 맞는지 확인
import { execFileSync } from 'node:child_process'
import { readFileSync, writeFileSync, mkdtempSync } from 'node:fs'
import { join } from 'node:path'
import { tmpdir } from 'node:os'

const root = new URL('../../', import.meta.url).pathname.replace(/^\/([A-Za-z]:)/, '$1')
const args = process.argv.slice(2)
const DB = (args.find((a) => a.startsWith('DB=')) ?? 'DB=shopmut').slice(3)
const only = args.filter((a) => /^-20\d{3}$/.test(a))
if (DB === 'shop' || DB === 'shopdemo') throw new Error('운영·데모 DB에서는 돌리지 않음')
const tmp = mkdtempSync(join(tmpdir(), 'mut-'))

const mysql = (sql) => {
  try {
    return execFileSync('docker', ['exec', '-i', 'mysql84', 'mysql', '-uroot', '-proot', '--default-character-set=utf8mb4',
      '--init-command=SET NAMES utf8mb4 COLLATE utf8mb4_0900_as_cs', DB], { input: sql, encoding: 'utf8', stdio: ['pipe', 'pipe', 'pipe'], maxBuffer: 64 << 20 })
  } catch (e) {
    return (e.stdout ?? '') + (e.stderr ?? '')
  }
}
const HEAD = "SET SESSION sql_mode = CONCAT(@@SESSION.sql_mode, ',PIPES_AS_CONCAT');\nDELIMITER //\n"

// 1) 지금 DB에 있는 정의 = 빌드 순서대로 읽고 같은 이름은 뒤의 것 (tools/mysql_build.sh)
const defs = new Map()
for (const f of ['03_triggers', '03_auto', '03b_manual', '03c_rules']) {
  const text = readFileSync(join(root, 'sql/mysql', f + '.sql'), 'utf8')
  for (const block of text.split(/^DELIMITER \/\/\s*$/m).slice(1)) {
    const body = block.split(/^DELIMITER ;\s*$/m)[0]
    for (const stmt of body.split(/\/\/\s*$/m)) {
      const m = stmt.match(/CREATE\s+(TRIGGER|PROCEDURE|FUNCTION)\s+(\w+)/)
      if (m) defs.set(m[2], { kind: m[1], name: m[2], text: stmt.slice(stmt.indexOf(m[0])).trim() })
    }
  }
}
const apply = (d, text) => mysql(`${HEAD}DROP ${d.kind} IF EXISTS ${d.name}//\n${text}//\nDELIMITER ;\n`)
const mutate = (text, code) => {   // 코드가 있는 줄의 SIGNAL, 그 줄이 @err_msg만 채우면 바로 다음 줄의 SIGNAL
  const lines = text.split('\n')
  const off = (l) => l.replace(/SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = [^;]*;/g, 'DO 0;')
  return lines.map((l, i) => {
    if (l.includes(`'${code}`)) return off(l)
    const prev = lines[i - 1] ?? ''
    if (prev.includes(`'${code}`) && /SET @err_msg/.test(prev) && !/SIGNAL/.test(prev)) return off(l)
    return l
  }).join('\n')
}

// 2) 사례: 코드 → 그 코드를 기대하는 사례들
const casesText = readFileSync(join(root, 'tests/mysql/negative_cases.sql'), 'utf8')
const header = casesText.split('\n').slice(0, 3).join('\n')
const blocks = casesText.split(/^(?=-- 사례 )/m).slice(1)
const byCode = new Map()
const altOnly = new Map()   // 코드 → 그 코드의 사례가 모두 "다른 코드도 됨"(-20528|-20542)인지
for (const b of blocks) {
  const expect = b.split('\n')[0].split(' | ').slice(2).join(' | ').trim()
  const codes = expect.split('|').map((c) => c.trim()).filter((c) => /^-20\d{3}$/.test(c))
  for (const c of codes) {
    byCode.set(c, [...(byCode.get(c) ?? []), b])
    altOnly.set(c, (altOnly.get(c) ?? true) && codes.length > 1)
  }
}
const runCases = (list) => {
  const f = join(tmp, 'cases.sql')
  writeFileSync(f, header + '\n\n' + list.join('\n'))
  const sql = execFileSync('perl', [join(root, 'tools/neg_build.pl'), f], { encoding: 'utf8', stdio: ['pipe', 'pipe', 'pipe'] })
  return mysql(sql).split('\n').filter((l) => l.startsWith('RES|'))
}

// 3) 코드마다 꺼 보기
const codes = (only.length ? only : [...byCode.keys()]).sort()
const results = []
const t0 = Date.now()
for (const code of codes) {
  const cases = byCode.get(code) ?? []
  const targets = [...defs.values()].filter((d) => d.text.includes(`'${code} `) || d.text.includes(`'${code}'`))
  const changed = targets.map((d) => ({ d, m: mutate(d.text, code) })).filter((x) => x.m !== x.d.text)
  let r
  if (!cases.length) r = { code, result: '사례없음' }
  else if (!changed.length) r = { code, result: '못끔', note: '같은 줄에 SIGNAL이 없음' }
  else {
    try {
      const errs = changed.map(({ d, m }) => apply(d, m)).filter((o) => /ERROR/.test(o))
      if (errs.length) r = { code, result: '못끔', note: errs[0].slice(0, 160) }
      else {
        const res = runCases(cases)
        const fail = res.filter((l) => l.endsWith('|N'))
        r = { code, result: fail.length ? '잡힘' : altOnly.get(code) ? '2중방어' : '놓침', cases: res.length, failed: fail.length,
              where: changed.map((x) => x.d.name), ...(fail.length ? { got: fail[0].split('|')[4]?.slice(0, 80) } : {}) }
      }
    } finally {
      for (const { d } of changed) apply(d, d.text)
    }
  }
  results.push(r)
  process.stdout.write(`${code} ${r.result}${r.note ? ' ' + r.note : ''}\n`)
}

// 4) 되돌린 뒤 전체 사례가 다 맞는지
const full = runCases(blocks)
const restoredOk = full.length > 0 && full.every((l) => l.endsWith('|Y'))
const summary = {
  date: new Date().toISOString().slice(0, 10), db: DB, seconds: Math.round((Date.now() - t0) / 1000),
  total: results.length, killed: results.filter((r) => r.result === '잡힘').length,
  survived: results.filter((r) => r.result === '놓침').map((r) => r.code),
  backstop: results.filter((r) => r.result === '2중방어').map((r) => r.code),
  skipped: results.filter((r) => r.result === '못끔' || r.result === '사례없음').map((r) => `${r.code} ${r.result}${r.note ? ': ' + r.note : ''}`),
  restoredOk, results,
}
if (!only.length) writeFileSync(join(root, 'tools/coverage/mutation_result.json'), JSON.stringify(summary, null, 1))
console.log(`꺼 본 규칙 ${summary.total} · 잡힘 ${summary.killed} · 2중 방어 ${summary.backstop.length} · 놓침 ${summary.survived.length} · 못 끔 ${summary.skipped.length} · ${summary.seconds}초 · 되돌림 확인 ${restoredOk ? 'OK' : '실패!'}`)
if (!restoredOk) process.exit(1)
