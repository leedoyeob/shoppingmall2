// node tools/stylist/try.mjs "10만원 이하 블랙 오버핏 코트"
import { parse } from './rules.mjs'
const r = parse(process.argv.slice(2).join(' '))
console.log(Object.fromEntries(Object.entries(r).filter(([, v]) => v !== null && v !== false && !(Array.isArray(v) && !v.length))))
