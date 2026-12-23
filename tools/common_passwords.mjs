// 흔한 비밀번호 목록 만들기 (2026-12-23) → backend/src/main/resources/security/common-passwords.txt
//   원본: SecLists(MIT, github.com/danielmiessler/SecLists) Passwords/Common-Credentials 의
//         100k-most-used-passwords-NCSC.txt · xato-net-10-million-passwords-100000.txt 를 한 폴더에 받아 둠
//   사용법: node tools/common_passwords.mjs <받은 폴더>
//   우리 규칙(8~64자, 영문+숫자)을 통과하는 것만. 욕설 같은 원문을 저장소에 두지 않으려고 SHA-256 앞 10자리만 적음
import { createHash } from 'node:crypto'
import { readdirSync, readFileSync, writeFileSync, mkdirSync } from 'node:fs'
const dir = process.argv[2]
const set = new Set()
for (const f of readdirSync(dir).filter((f) => f.endsWith('.txt'))) {
  for (const line of readFileSync(`${dir}/${f}`, 'utf8').split(/\r?\n/)) {
    const p = line.toLowerCase()
    if (p.length >= 8 && p.length <= 64 && /[a-z]/.test(p) && /\d/.test(p)) set.add(createHash('sha256').update(p).digest('hex').slice(0, 10))
  }
}
const out = new URL('../backend/src/main/resources/security/', import.meta.url)
mkdirSync(out, { recursive: true })
writeFileSync(new URL('common-passwords.txt', out), '# tools/common_passwords.mjs가 만듦 (원본 SecLists, MIT License, Copyright (c) 2018 Daniel Miessler)\n' + [...set].sort().join('\n') + '\n')
console.log(set.size + '개')
