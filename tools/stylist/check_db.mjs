// 사전이 DB와 맞는지 (읽기만): 색·소분류 이름이 다 있는지, 상품명을 넣으면 제 소분류가 나오는지
// node tools/stylist/check_db.mjs   (컨테이너 mysql84, DB shop)
import { execFileSync } from 'node:child_process'
import { D, parse } from './rules.mjs'
const SQL = `
SELECT 'COLOR', O.COLOR_NAME, '' FROM PRODUCT_OPTION O JOIN PRODUCT P USING (PRODUCT_ID) WHERE P.SALE_TYPE='판매' AND P.PRODUCT_STATUS IN ('판매중','품절') GROUP BY O.COLOR_NAME
UNION ALL SELECT 'PRODUCT', C.CATEGORY_NAME, P.PRODUCT_NAME FROM PRODUCT P JOIN CATEGORY C USING (CATEGORY_ID) WHERE P.SALE_TYPE='판매' AND P.PRODUCT_STATUS IN ('판매중','품절')`
const rows = execFileSync('docker', ['exec', '-e', 'MYSQL_PWD=root', 'mysql84', 'mysql', '-uroot', '--default-character-set=utf8mb4', '-N', 'shop', '-e', SQL], { encoding: 'utf8' })
  .trim().split(/\r?\n/).map((l) => l.split('\t'))
const colors = rows.filter((r) => r[0] === 'COLOR').map((r) => r[1])
const products = rows.filter((r) => r[0] === 'PRODUCT')
if (!colors.length || !products.length) throw new Error('DB에서 읽은 것이 없음')
const noColor = colors.filter((x) => !(x in D.색))
const noCat = [...new Set(products.map((p) => p[1]))].filter((x) => !(x in D.종류))
const wrong = products.filter(([, cat, name]) => !parse(name).categories.includes(cat))
console.log(`색 ${colors.length}종 중 사전에 없음: ${noColor.join(', ') || '없음'}`)
console.log(`소분류 중 사전에 없음: ${noCat.join(', ') || '없음'}`)
console.log(`상품명 → 소분류: ${products.length - wrong.length}/${products.length}`)
for (const [, cat, name] of wrong) console.log(`  X ${name} (${cat}) → ${parse(name).categories.join(', ') || '못 찾음'}`)
process.exit(noColor.length || noCat.length || wrong.length ? 1 : 0)
