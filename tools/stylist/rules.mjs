// 말로 찾기: 손님 문장 → 검색 조건 (규칙 + 사전, 모델 없음). 상품·가격·재고는 여기서 정하지 않음
import { readFileSync } from 'node:fs'
export const D = JSON.parse(readFileSync(new URL('./dictionary.json', import.meta.url), 'utf8'))

/** 한 글자 낱말(티)은 따로 서 있을 때만: 파티·시티에 걸리지 않게 */
const esc = (w) => w.length === 1 ? `(?<![가-힣a-z])${w}(?=\\s|$|[?!.,]|[를는도랑나])` : w.replace(/[.*+?^${}()|[\]\\]/g, '\\$&').replace(/ /g, '\\s*')
/** 긴 낱말부터 찾고, 찾은 자리는 다시 안 봄 (후드집업을 후드로 또 세지 않게) */
function finder(entries) {
  // 정규식은 dictionary.json 낱말로만 만들고 특수문자는 esc가 막음. 손님 문장은 정규식이 되지 않고 200자로 자름
  // nosemgrep: javascript.lang.security.audit.detect-non-literal-regexp.detect-non-literal-regexp
  const list = entries.flatMap(([value, words]) => words.map((w) => ({ value, w, re: new RegExp(esc(w), 'g') })))
    .sort((a, b) => b.w.length - a.w.length)
  return (text) => {
    let rest = text
    const hits = []
    for (const { value, re } of list) {
      for (const m of text.matchAll(re)) {
        const end = m.index + m[0].length
        if (rest.slice(m.index, end) !== m[0]) continue
        rest = rest.slice(0, m.index) + '\0'.repeat(m[0].length) + rest.slice(end)
        hits.push({ value, at: m.index, end })
      }
    }
    return hits.sort((a, b) => a.at - b.at)
  }
}
const values = (o) => Object.entries(o)
const findCategory = finder([[null, D.종류아님], ...values(D.종류).map(([k, w]) => [[k], w]), ...values(D.종류묶음).map(([k, v]) => [v, [k]])])
const findColor = finder([...values(D.색).map(([k, w]) => [[k], w]), ...values(D.색묶음).map(([k, v]) => [v, [k]])])
const findFit = finder(values(D.핏))
const findStyle = finder(values(D.스타일))
// words는 dictionary.json 낱말 (위와 같음)
// nosemgrep: javascript.lang.security.audit.detect-non-literal-regexp.detect-non-literal-regexp
const has = (text, words) => words.some((w) => new RegExp(esc(w)).test(text))

const NOT = /^[가-힣]{0,2}?\s*(?:색상|색|컬러|핏|스타일|느낌|룩)?\s*(?:거|건|것|걸)?\s*(?:은|는|이|가|도|만)?\s*(?:너무\s*)?(?:말고|빼고|빼줘|제외|싫|아닌|아니고|아니면\s*좋|별로|않|안\s*좋아)/
const NOT_BEFORE = /(?:^|\s)(?:안|덜)\s*$/
const JOIN = /^\s*(?:색|핏)?\s*(?:이나|나|이랑|랑|하고|와|과|,|\/)\s*$/
/** 찾은 낱말을 원하는 것 / 빼는 것으로 나눔. "블랙이나 네이비 말고"는 둘 다 뺌 */
function split(text, hits) {
  let nextOut = null
  for (let i = hits.length - 1; i >= 0; i--) {
    const h = hits[i]
    h.out = NOT.test(text.slice(h.end)) || NOT_BEFORE.test(text.slice(0, h.at))
      || (nextOut !== null && nextOut.out && JOIN.test(text.slice(h.end, nextOut.at)))
    nextOut = h
  }
  return { want: hits.filter((h) => !h.out), out: hits.filter((h) => h.out) }
}

const WITH = /^\s*(?:에다가|에다|에|이랑|랑|와|과|하고|위에|안에|속에)\s*(?:같이|함께|잘|무난하게)?\s*(?:어울|입을|입기|맞는|맞춰|매치|받쳐|걸칠|신을|맬|멜|코디)/
const uniq = (a) => [...new Set(a)]

const DIGIT = { 일: 1, 이: 2, 삼: 3, 사: 4, 오: 5, 육: 6, 칠: 7, 팔: 8, 구: 9 }
function num(s) {
  if (!s) return 1
  if (/^\d/.test(s)) return Number(s.replace(/,/g, ''))
  let total = 0, cur = 0
  for (const c of s) {
    if (c === '십' || c === '백') { total += (cur || 1) * (c === '십' ? 10 : 100); cur = 0 } else cur = DIGIT[c]
  }
  return total + cur
}
const N = '\\d+(?:\\.\\d+)?', K = '[일이삼사오육칠팔구십백]+'
const MONEY = new RegExp([
  `(?<![\\d가-힣])(?<a>${N})\\s*만\\s*(?:(?<b>${N})\\s*천)?\\s*원?`,
  `(?<![가-힣])(?<c>${K})?\\s*만\\s*(?:(?<d>${K})\\s*천)?\\s*원`,
  `(?<![\\d가-힣])(?<e>${N}|${K})\\s*천\\s*원`,
  '(?<f>\\d{1,3}(?:,\\d{3})+|\\d{4,})\\s*(?:원|(?=\\s*(?:이하|미만|이상|까지|아래)))',
].join('|'), 'g')
/** "대"의 폭 = 0이 아닌 가장 낮은 자리: 5만원대 5만~59,999 · 10만원대 10만~199,999 · 15만원대 15만~159,999 */
function band(v) { let u = 1; while (v % (u * 10) === 0) u *= 10; return u }

function price(raw) {
  // "3~5만원"·"3,4만원대": 앞 숫자에도 만을 붙임
  const text = raw.replace(/(?<![\d,.])(\d{1,3})\s*(~|-|에서|,)\s*(?=\d{1,3}\s*만)/g, '$1만원$2')
  const found = [...text.matchAll(MONEY)].map((m) => {
    const g = m.groups
    const v = g.a ? num(g.a) * 10000 + (g.b ? num(g.b) * 1000 : 0)
      : g.e ? num(g.e) * 1000 : g.f ? num(g.f) : num(g.c) * 10000 + (g.d ? num(g.d) * 1000 : 0)
    return { v: Math.round(v), end: m.index + m[0].length, at: m.index }
  }).filter((x) => x.v > 0)
  if (!found.length) return { min: null, max: null }
  let min = null, max = null
  if (found.length >= 2 && /^\s*(?:대)?\s*(?:~|-|에서|부터|,)\s*$/.test(text.slice(found[0].end, found[1].at))) {
    const last = found[1]
    return { min: found[0].v, max: /^\s*대/.test(text.slice(last.end)) ? last.v + band(last.v) - 1 : last.v }
  }
  for (const f of found) {
    const after = text.slice(f.end)
    const part = /^\s*대?\s*(초반|중반|후반)/.exec(after)
    if (part) {   // 20만원 초반 = 20만~239,999
      const [lo, hi] = { 초반: [0, 0.4], 중반: [0.3, 0.7], 후반: [0.6, 1] }[part[1]]
      min = f.v + Math.round(band(f.v) * lo); max = f.v + Math.round(band(f.v) * hi) - 1
    } else if (/^\s*대/.test(after)) {
      if (/^\s*대\s*(?:이하|까지|안)/.test(after)) max = f.v + band(f.v) - 1
      else { min = f.v; max = f.v + band(f.v) - 1 }
    } else if (/^\s*(?:은|는|을|를)?\s*(?:이상|부터|넘는|넘어도|초과)/.test(after)) min = f.v
    else if (/^\s*(?:정도|쯤|내외|전후|언저리|안팎|가량)/.test(after)) { min = Math.round(f.v * 0.8); max = Math.round(f.v * 1.2) }
    else if (/^\s*미만/.test(after)) max = f.v - 1
    else max = f.v   // 이하·까지·안으로·안 넘는·아무 말 없음 = 예산으로 봄
  }
  return { min, max }
}

export function parse(sentence) {
  const text = String(sentence).normalize('NFC').toLowerCase().replace(/\s+/g, ' ').trim().slice(0, 200)

  const cat = split(text, findCategory(text).filter((h) => h.value))
  const main = cat.want.filter((h) => !WITH.test(text.slice(h.end)))   // "니트에 어울리는 바지" → 바지만
  const outCat = uniq(cat.out.flatMap((h) => h.value))
  // 좁은 낱말이 있으면 넓은 묶음은 안 씀 (바지 중에 슬랙스 → 팬츠)
  const narrow = main.filter((h) => h.value.length === 1)
  let categories = uniq((narrow.length ? narrow : main).flatMap((h) => h.value)).filter((c) => !outCat.includes(c))

  const col = split(text, findColor(text))
  const excludeColors = uniq(col.out.flatMap((h) => h.value))
  const colors = uniq(col.want.flatMap((h) => h.value)).filter((c) => !excludeColors.includes(c))

  const sty = split(text, findStyle(text))
  const count = {}
  for (const h of sty.want) count[h.value] = (count[h.value] ?? 0) + 1
  const style = sty.want.map((h) => h.value).sort((a, b) => count[b] - count[a])[0] ?? null
  const excludeStyle = sty.out[0]?.value ?? null
  const bottoms = D.하의종류
  if (style === '스포티' && categories.length === bottoms.length && bottoms.every((c) => categories.includes(c))) categories = ['트레이닝·조거']

  // 같은 "넉넉한"도 하의는 와이드(통), 상의는 오버(품). 신발·가방·잡화는 핏 없음
  const allIn = (set) => categories.length > 0 && categories.every((c) => set.includes(c))
  const toFit = (f) => !f || allIn(D.핏없는종류) ? null
    : f === '오버' && allIn(bottoms) ? '와이드'
      : f === '와이드' && categories.length > 0 && !categories.some((c) => bottoms.includes(c)) ? '오버' : f
  const fits = split(text, findFit(text))
  // "테이퍼드 와이드 슬랙스"는 와이드
  const fit = toFit((fits.want.find((h) => h.value === '와이드') ?? fits.want[0])?.value)
  const excludeFit = toFit(fits.out[0]?.value)

  const { min, max } = price(text)
  const r = {
    intent: 'search', categories, excludeCategories: outCat, colors, excludeColors, fit, excludeFit, style, excludeStyle,
    minPrice: min, maxPrice: max, women: has(text, D.여성), sort: has(text, D.싼순) ? 'price_asc' : null,
  }
  const some = categories.length || outCat.length || colors.length || excludeColors.length || fit || excludeFit || style || excludeStyle || min || max
  if (has(text, D.도움말.항상) || (!some && has(text, D.도움말.조건없을때))) r.intent = 'help'
  else if (!some) r.intent = 'ask'
  return r
}
