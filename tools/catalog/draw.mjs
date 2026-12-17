// 상품 그림 (SVG): 실제 사진이 아니라 평면 일러스트. 옷 모양(shape)·색·무늬(pattern)·보기(view)로 그림
//   view: front(앞) · back(뒤) · zoom(가까이)   캔버스 600×800 (상품 카드와 같은 3:4)
export const BG = '#f1efeb'

// ── 색 계산
const hex2rgb = (h) => [1, 3, 5].map((i) => parseInt(h.slice(i, i + 2), 16))
const rgb2hex = (r) => '#' + r.map((v) => Math.max(0, Math.min(255, Math.round(v))).toString(16).padStart(2, '0')).join('')
export const mix = (a, b, t) => {
  const x = hex2rgb(a), y = hex2rgb(b)
  return rgb2hex(x.map((v, i) => v + (y[i] - v) * t))
}
const lum = (h) => {
  const [r, g, b] = hex2rgb(h)
  return (0.299 * r + 0.587 * g + 0.114 * b) / 255
}
const dark = (h, t) => mix(h, '#000000', t)
const light = (h, t) => mix(h, '#ffffff', t)
/** 윤곽선: 밝은 색은 조금 진하게, 어두운 색은 조금 더 어둡게 */
const edge = (h) => (lum(h) > 0.8 ? dark(h, 0.28) : dark(h, 0.35))
/** 바느질·주름 같은 안쪽 선 */
const seam = (h) => (lum(h) > 0.55 ? dark(h, 0.22) : light(h, 0.16))

// ── 좌우 대칭 윤곽: 가운데(x=300)에서 시작해 왼쪽을 따라 내려가 가운데로 끝나는 점 목록 → 오른쪽은 거울
//   점은 [x, y] (직선) 또는 [cx, cy, x, y] (곡선)
function sym(start, segs) {
  const m = (x) => 600 - x
  const to = (s) => (s.length === 4 ? [s[2], s[3]] : s)
  let d = `M${start[0]},${start[1]}`
  for (const s of segs) d += s.length === 4 ? ` Q${s[0]},${s[1]} ${s[2]},${s[3]}` : ` L${s[0]},${s[1]}`
  for (let i = segs.length - 1; i >= 0; i--) {
    const t = i > 0 ? to(segs[i - 1]) : start
    const s = segs[i]
    d += s.length === 4 ? ` Q${m(s[0])},${s[1]} ${m(t[0])},${t[1]}` : ` L${m(t[0])},${t[1]}`
  }
  return d + ' Z'
}
const mirrorPts = (pts) => pts.map(([x, y]) => [600 - x, y])
const poly = (pts) => 'M' + pts.map((p) => p.join(',')).join(' L') + ' Z'
const line = (pts, stroke, w = 2, extra = '') =>
  `<path d="M${pts.map((p) => p.join(',')).join(' L')}" fill="none" stroke="${stroke}" stroke-width="${w}" stroke-linecap="round" stroke-linejoin="round" ${extra}/>`
const dash = 'stroke-dasharray="5 5"'

// ── 무늬 (원단 채우기)
function fabricDefs(color, pattern) {
  const s = seam(color)
  let fab
  switch (pattern) {
    case 'stripe':
      fab = `<pattern id="fab" width="40" height="26" patternUnits="userSpaceOnUse"><rect width="40" height="26" fill="${color}"/><rect width="40" height="8" fill="${lum(color) > 0.6 ? '#2b3a5c' : '#f4f2ec'}"/></pattern>`
      break
    case 'check':
      fab = `<pattern id="fab" width="56" height="56" patternUnits="userSpaceOnUse"><rect width="56" height="56" fill="${color}"/><rect width="22" height="56" fill="${dark(color, 0.35)}" opacity=".55"/><rect width="56" height="22" fill="${dark(color, 0.35)}" opacity=".55"/><rect x="34" width="3" height="56" fill="${light(color, 0.5)}" opacity=".7"/><rect y="34" width="56" height="3" fill="${light(color, 0.5)}" opacity=".7"/></pattern>`
      break
    case 'knit':
      fab = `<pattern id="fab" width="12" height="12" patternUnits="userSpaceOnUse"><rect width="12" height="12" fill="${color}"/><path d="M3,0 V12 M9,0 V12" stroke="${s}" stroke-width="1.2" opacity=".45"/></pattern>`
      break
    case 'denim':
      fab = `<pattern id="fab" width="10" height="10" patternUnits="userSpaceOnUse"><rect width="10" height="10" fill="${color}"/><path d="M0,10 L10,0 M-5,5 L5,-5 M5,15 L15,5" stroke="${light(color, 0.18)}" stroke-width="1.4" opacity=".55"/></pattern>`
      break
    case 'corduroy':
      fab = `<pattern id="fab" width="8" height="8" patternUnits="userSpaceOnUse"><rect width="8" height="8" fill="${color}"/><rect width="3" height="8" fill="${dark(color, 0.12)}"/></pattern>`
      break
    case 'herringbone':
      fab = `<pattern id="fab" width="16" height="16" patternUnits="userSpaceOnUse"><rect width="16" height="16" fill="${color}"/><path d="M0,16 L8,0 M8,0 L16,16" stroke="${light(color, 0.14)}" stroke-width="1.2" opacity=".6"/></pattern>`
      break
    case 'fleece':
      fab = `<pattern id="fab" width="14" height="14" patternUnits="userSpaceOnUse"><rect width="14" height="14" fill="${color}"/><circle cx="4" cy="4" r="2.2" fill="${light(color, 0.12)}"/><circle cx="11" cy="10" r="2.2" fill="${dark(color, 0.08)}"/></pattern>`
      break
    default:
      fab = `<pattern id="fab" width="4" height="4" patternUnits="userSpaceOnUse"><rect width="4" height="4" fill="${color}"/></pattern>`
  }
  return `<defs>${fab}
<linearGradient id="vol" x1="0" x2="1" y1="0" y2="0"><stop offset="0" stop-color="#fff" stop-opacity=".12"/><stop offset=".42" stop-color="#fff" stop-opacity="0"/><stop offset="1" stop-color="#000" stop-opacity=".16"/></linearGradient>
<linearGradient id="vol2" x1="0" x2="0" y1="0" y2="1"><stop offset="0" stop-color="#fff" stop-opacity=".08"/><stop offset="1" stop-color="#000" stop-opacity=".10"/></linearGradient>
<filter id="sh" x="-20%" y="-20%" width="140%" height="140%"><feDropShadow dx="0" dy="10" stdDeviation="12" flood-color="#000" flood-opacity=".14"/></filter>
</defs>`
}

/** 몸판: 원단 + 입체감 + 윤곽 */
function body(d, color) {
  return `<path d="${d}" fill="url(#fab)" stroke="${edge(color)}" stroke-width="2.4" stroke-linejoin="round" filter="url(#sh)"/>
<path d="${d}" fill="url(#vol)"/><path d="${d}" fill="url(#vol2)"/>`
}
const plain = (d, fill, stroke, w = 2) => `<path d="${d}" fill="${fill}" stroke="${stroke}" stroke-width="${w}" stroke-linejoin="round"/>`
const rib = (pts, color, n = 10) => {
  // 고무단: 네 점 사각형 안에 세로 줄
  const [a, b, c, d] = pts
  let s = plain(poly(pts), dark(color, 0.1), edge(color), 1.6)
  for (let i = 1; i < n; i++) {
    const t = i / n
    const p = [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t]
    const q = [d[0] + (c[0] - d[0]) * t, d[1] + (c[1] - d[1]) * t]
    s += line([p, q], seam(color), 1.2, 'opacity=".7"')
  }
  return s
}
const button = (x, y, color, r = 6) =>
  `<circle cx="${x}" cy="${y}" r="${r}" fill="${lum(color) > 0.5 ? dark(color, 0.45) : light(color, 0.55)}" stroke="${edge(color)}" stroke-width="1"/>`

// ── 윗옷 윤곽
const TOP = {
  tee: (back) => sym([300, back ? 178 : 198], [[back ? 276 : 270, back ? 178 : 196, 258, 166], [212, 182], [130, 220], [96, 332], [170, 354], [182, 300], [182, 652], [240, 660, 300, 660]]),
  long: (back) => sym([300, back ? 178 : 198], [[back ? 276 : 270, back ? 178 : 196, 258, 166], [210, 182], [142, 212], [116, 236, 106, 300], [82, 590], [138, 602], [172, 360], [176, 652], [240, 660, 300, 660]]),
  shirt: (back) => sym([300, back ? 176 : 196], [[back ? 276 : 272, back ? 176 : 194, 258, 166], [206, 180], [140, 208], [114, 232, 104, 300], [82, 596], [140, 606], [172, 360], [176, 640], [232, 680, 300, 664]]),
  jacket: (back) => sym([300, back ? 176 : 200], [[back ? 276 : 270, back ? 176 : 196, 258, 164], [198, 176], [134, 200], [110, 226, 102, 292], [84, 606], [142, 614], [168, 360], [170, 676], [240, 680, 300, 680]]),
  coat: (back) => sym([300, back ? 176 : 200], [[back ? 276 : 270, back ? 176 : 196, 258, 162], [196, 174], [132, 198], [106, 226, 98, 292], [82, 620], [142, 628], [164, 370], [156, 756], [240, 762, 300, 762]]),
  padding: () => sym([300, 150], [[262, 150], [258, 182], [194, 190], [128, 218], [98, 250, 94, 320], [76, 596], [148, 610], [166, 390], [164, 646], [240, 662, 300, 662]]),
}

function neckBack(color) {
  // 앞에서 보이는 뒤판 안쪽 (목둘레 안)
  return plain('M258,166 Q300,150 342,166 Q300,200 258,166 Z', dark(color, 0.3), edge(color), 1.6)
}
function crewRib(color) {
  return `<path d="M258,166 Q300,214 342,166" fill="none" stroke="${dark(color, 0.12)}" stroke-width="12"/><path d="M258,166 Q300,214 342,166" fill="none" stroke="${edge(color)}" stroke-width="1.4"/>`
}

function drawTop(shape, color, opt, back) {
  const s = seam(color)
  let out = ''
  const base = { tee: 'tee', long: 'long', sweat: 'long', hoodie: 'long', knit: 'long', cardigan: 'long', zipup: 'long', shirt: 'shirt', jacket: 'jacket', workjacket: 'jacket', blouson: 'jacket', coat: 'coat', padding: 'padding' }[shape]
  if (shape === 'hoodie' || (shape === 'zipup' && opt.hood)) {
    // 모자: 뒤쪽에 깔림
    out += plain('M240,176 Q232,92 300,84 Q368,92 360,176 Q300,150 240,176 Z', dark(color, back ? 0 : 0.06), edge(color), 2.2)
  }
  out += body(TOP[base](back), color)
  // 소매 연결선
  if (base !== 'padding') out += line([[base === 'tee' ? 212 : 206, 182], [base === 'tee' ? 182 : 174, 330]], s, 1.6, 'opacity=".8"') + line([[600 - (base === 'tee' ? 212 : 206), 182], [600 - (base === 'tee' ? 182 : 174), 330]], s, 1.6, 'opacity=".8"')
  if (base === 'tee') {
    out += line([[104, 318], [172, 340]], s, 1.4, dash) + line([[496, 318], [428, 340]], s, 1.4, dash)
    out += line([[186, 640], [414, 640]], s, 1.4, dash)
  }
  const cuff = (y1, y2) => rib([[86, y1], [140, y1 + 12], [138, y2 + 12], [82, y2]], color, 6) + rib(mirrorPts([[86, y1], [140, y1 + 12], [138, y2 + 12], [82, y2]]), color, 6)
  if (['sweat', 'hoodie', 'knit', 'cardigan', 'zipup'].includes(shape)) {
    out += cuff(556, 590)
    out += rib([[176, 612], [424, 612], [424, 652], [176, 652]], color, 24)
  } else if (base === 'long' && !back) {
    out += line([[84, 570], [140, 582]], s, 1.4, dash) + line([[516, 570], [460, 582]], s, 1.4, dash) + line([[178, 640], [422, 640]], s, 1.4, dash)
  }
  if (back) {
    if (shape === 'shirt') out += line([[214, 210], [386, 210]], s, 1.4, 'opacity=".7"') + line([[300, 210], [300, 236]], s, 1.4, 'opacity=".7"')
    if (base === 'coat' && opt.belt) out += plain('M168,430 L432,430 L432,456 L168,456 Z', dark(color, 0.08), edge(color), 1.6)
    if (base === 'coat' || base === 'jacket') out += line([[300, base === 'coat' ? 600 : 560], [300, base === 'coat' ? 760 : 678]], s, 1.6)
    return out
  }
  // ── 앞쪽 디테일
  switch (shape) {
    case 'tee':
    case 'long':
    case 'sweat':
      out += neckBack(color)
      if (opt.neck === 'turtle') out += plain('M256,168 L256,120 Q300,112 344,120 L344,168 Q300,190 256,168 Z', dark(color, 0.08), edge(color), 2) + line([[270, 126], [270, 176]], s, 1) + line([[300, 118], [300, 182]], s, 1) + line([[330, 126], [330, 176]], s, 1)
      else if (opt.neck === 'henley') {
        out += crewRib(color) + plain('M292,196 L308,196 L308,280 L292,280 Z', dark(color, 0.06), edge(color), 1.4)
        out += button(300, 222, color, 4.5) + button(300, 254, color, 4.5)
      } else if (opt.halfzip) {
        out += crewRib(color) + line([[300, 198], [300, 320]], '#9b9b9b', 3) + `<rect x="295" y="198" width="10" height="16" rx="2" fill="#c9c9c9" stroke="#777"/>`
      } else out += crewRib(color)
      if (opt.pocket) out += plain('M340,262 L392,262 L392,322 Q366,332 340,322 Z', 'none', s, 1.6)
      if (opt.print) out += `<text x="300" y="318" text-anchor="middle" font-family="Arial Black,Arial,sans-serif" font-size="30" font-weight="900" fill="${lum(color) > 0.5 ? '#222' : '#f3f1ea'}" letter-spacing="2">${opt.print}</text>`
      if (shape === 'sweat' && !opt.halfzip) out += plain('M282,196 L300,232 L318,196 Z', dark(color, 0.12), edge(color), 1)
      break
    case 'hoodie':
      out += plain('M252,170 Q300,250 348,170 Q300,196 252,170 Z', dark(color, 0.32), edge(color), 1.6)
      out += line([[284, 214], [280, 300]], light(color, 0.6), 3) + line([[316, 214], [320, 300]], light(color, 0.6), 3)
      out += plain('M206,470 L394,470 L414,600 L186,600 Z', 'none', s, 2) + line([[206, 470], [186, 560]], s, 2) + line([[394, 470], [414, 560]], s, 2)
      if (opt.print) out += `<text x="300" y="380" text-anchor="middle" font-family="Arial Black,Arial,sans-serif" font-size="26" font-weight="900" fill="${lum(color) > 0.5 ? '#222' : '#f3f1ea'}" letter-spacing="2">${opt.print}</text>`
      break
    case 'knit':
      out += neckBack(color)
      if (opt.neck === 'turtle') out += rib([[254, 172], [346, 172], [346, 112], [254, 112]], color, 14)
      else if (opt.neck === 'v') out += `<path d="M258,166 L300,290 L342,166" fill="none" stroke="${dark(color, 0.12)}" stroke-width="14"/>` + plain('M266,166 L300,272 L334,166 Q300,150 266,166 Z', dark(color, 0.3), edge(color), 1.4)
      else out += crewRib(color)
      if (opt.halfzip) out += line([[300, 196], [300, 330]], '#9b9b9b', 3) + `<rect x="295" y="196" width="10" height="16" rx="2" fill="#c9c9c9" stroke="#777"/>`
      if (opt.cable) for (const x of [250, 300, 350]) for (let y = 240; y < 600; y += 36) out += `<path d="M${x - 12},${y} Q${x},${y + 18} ${x + 12},${y + 36} M${x + 12},${y} Q${x},${y + 18} ${x - 12},${y + 36}" fill="none" stroke="${s}" stroke-width="3" opacity=".75"/>`
      break
    case 'cardigan':
      out += plain('M258,166 Q300,150 342,166 L300,420 Z', dark(color, 0.3), edge(color), 1.6)
      out += `<path d="M258,166 L300,420 L342,166" fill="none" stroke="${dark(color, 0.12)}" stroke-width="14"/>`
      out += line([[300, 420], [300, 652]], edge(color), 2)
      out += `<path d="M300,420 L300,652" stroke="${dark(color, 0.12)}" stroke-width="14"/>`
      for (const y of [300, 360, 420, 480, 540, 600]) out += button(y < 420 ? 300 - (420 - y) * 0.16 : 300, y, color, 5.5)
      if (opt.pocket) out += plain('M196,470 L262,470 L262,540 L196,540 Z', 'none', s, 2) + plain('M338,470 L404,470 L404,540 L338,540 Z', 'none', s, 2)
      break
    case 'zipup':
      if (!opt.hood) out += rib([[252, 176], [348, 176], [348, 126], [252, 126]], color, 14)
      else out += plain('M252,170 Q300,240 348,170 Q300,190 252,170 Z', dark(color, 0.32), edge(color), 1.6)
      out += line([[300, opt.hood ? 196 : 128], [300, 652]], '#8e8e8e', 3.2) + `<rect x="294" y="${opt.hood ? 210 : 140}" width="12" height="20" rx="2" fill="#cfcfcf" stroke="#777"/>`
      out += line([[214, 470], [234, 580]], s, 2) + line([[386, 470], [366, 580]], s, 2)
      break
    case 'shirt': {
      const placket = opt.denim ? '#c98a3d' : s
      out += neckBack(color)
      out += plain('M258,166 L300,206 L268,232 L236,176 Z', light(color, 0.04), edge(color), 1.8) + plain(poly(mirrorPts([[258, 166], [300, 206], [268, 232], [236, 176]])), light(color, 0.04), edge(color), 1.8)
      out += line([[292, 206], [292, 664]], placket, 1.4) + line([[308, 206], [308, 664]], placket, 1.4)
      for (let y = 236; y < 640; y += 62) out += button(300, y, color, 5)
      out += plain('M332,262 L386,262 L386,326 L359,336 L332,326 Z', 'none', placket, 1.8)
      if (opt.twoPocket) out += plain(poly(mirrorPts([[332, 262], [386, 262], [386, 326], [359, 336], [332, 326]])), 'none', placket, 1.8)
      out += line([[84, 566], [142, 578]], s, 1.6) + line([[516, 566], [458, 578]], s, 1.6)
      break
    }
    case 'jacket':
      // 라펠 재킷
      out += plain('M258,164 Q300,150 342,164 L300,226 Z', dark(color, 0.35), edge(color), 1.4)
      out += plain('M258,164 L300,420 L292,424 L226,262 L248,236 L224,206 Z', light(color, 0.03), edge(color), 2)
      out += plain(poly(mirrorPts([[258, 164], [300, 420], [292, 424], [226, 262], [248, 236], [224, 206]])), light(color, 0.03), edge(color), 2)
      out += line([[300, 420], [300, 680]], edge(color), 2)
      for (const y of opt.double ? [452, 520] : [462, 540]) {
        if (opt.double) out += button(268, y, color, 7) + button(332, y, color, 7)
        else out += button(310, y, color, 7)
      }
      out += line([[196, 540], [262, 540]], s, 2.2) + plain('M194,540 L264,540 L264,560 L194,560 Z', 'none', s, 1.4)
      out += plain('M336,540 L406,540 L406,560 L336,560 Z', 'none', s, 1.4) + line([[340, 300], [392, 296]], s, 2.2)
      break
    case 'workjacket':
      out += neckBack(color)
      out += plain('M254,166 L300,210 L262,240 L224,180 Z', opt.collar ?? dark(color, 0.12), edge(color), 1.8) + plain(poly(mirrorPts([[254, 166], [300, 210], [262, 240], [224, 180]])), opt.collar ?? dark(color, 0.12), edge(color), 1.8)
      out += line([[300, 210], [300, 676]], edge(color), 2)
      for (let y = 250; y < 660; y += 70) out += button(312, y, color, 6)
      out += plain('M196,290 L262,290 L262,350 L196,350 Z', 'none', opt.denim ? '#c98a3d' : s, 1.8) + plain('M338,290 L404,290 L404,350 L338,350 Z', 'none', opt.denim ? '#c98a3d' : s, 1.8)
      out += plain('M190,470 L268,470 L268,560 L190,560 Z', 'none', opt.denim ? '#c98a3d' : s, 1.8) + plain('M332,470 L410,470 L410,560 L332,560 Z', 'none', opt.denim ? '#c98a3d' : s, 1.8)
      if (opt.denim) out += line([[172, 410], [428, 410]], '#c98a3d', 1.6, dash)
      break
    case 'blouson':
      out += rib([[250, 176], [350, 176], [350, 128], [250, 128]], color, 14)
      out += line([[300, 130], [300, 636]], '#8e8e8e', 3.2) + `<rect x="294" y="140" width="12" height="20" rx="2" fill="#cfcfcf" stroke="#777"/>`
      out += rib([[172, 636], [428, 636], [428, 680], [172, 680]], color, 26)
      out += rib([[86, 576], [142, 588], [142, 616], [84, 606]], color, 6) + rib(mirrorPts([[86, 576], [142, 588], [142, 616], [84, 606]]), color, 6)
      out += line([[206, 470], [226, 580]], s, 2.4) + line([[394, 470], [374, 580]], s, 2.4)
      if (opt.patch) out += `<rect x="100" y="250" width="40" height="22" rx="3" fill="#c9693b" opacity=".85" transform="rotate(12 120 261)"/>`
      if (opt.letter) out += `<text x="230" y="330" text-anchor="middle" font-family="Georgia,serif" font-size="70" font-weight="700" fill="${lum(color) > 0.5 ? '#6a2632' : '#efe4c8'}">${opt.letter}</text>`
      break
    case 'coat':
      out += plain('M258,162 Q300,148 342,162 L300,230 Z', dark(color, 0.35), edge(color), 1.4)
      out += plain('M258,162 L300,440 L290,446 L214,282 L240,250 L210,210 Z', light(color, 0.03), edge(color), 2)
      out += plain(poly(mirrorPts([[258, 162], [300, 440], [290, 446], [214, 282], [240, 250], [210, 210]])), light(color, 0.03), edge(color), 2)
      out += line([[opt.double ? 330 : 300, 440], [opt.double ? 330 : 300, 760]], edge(color), 2)
      if (opt.double) for (const y of [470, 540, 610]) out += button(272, y, color, 7.5) + button(352, y, color, 7.5)
      else if (!opt.hidden) for (const y of [470, 550, 630]) out += button(312, y, color, 7.5)
      out += line([[186, 560], [210, 650]], s, 2.4) + line([[414, 560], [390, 650]], s, 2.4)
      if (opt.belt) out += plain('M166,470 L434,470 L434,498 L166,498 Z', dark(color, 0.08), edge(color), 1.6) + `<rect x="282" y="466" width="36" height="36" fill="none" stroke="${dark(color, 0.5)}" stroke-width="3"/>`
      break
    case 'padding': {
      out += rib([[258, 150], [342, 150], [342, 190], [258, 190]], color, 1)
      out += line([[300, 150], [300, 662]], '#8e8e8e', 3.4) + `<rect x="293" y="160" width="14" height="22" rx="2" fill="#cfcfcf" stroke="#777"/>`
      for (let y = 250; y < 660; y += 68) out += `<path d="M168,${y} Q234,${y + 14} 298,${y} M302,${y} Q366,${y + 14} 432,${y}" fill="none" stroke="${seam(color)}" stroke-width="2"/>`
      for (let i = 0; i < 5; i++) {
        const y = 300 + i * 58
        out += line([[110 - i * 5, y], [166 - i * 1, y + 18]], seam(color), 1.8) + line([[490 + i * 5, y], [434 + i, y + 18]], seam(color), 1.8)
      }
      if (opt.hood) out = plain('M246,156 Q236,74 300,66 Q364,74 354,156 Q300,132 246,156 Z', dark(color, 0.04), edge(color), 2.2) + out
      if (opt.glossy) out += `<path d="M190,240 Q200,420 186,600" fill="none" stroke="#fff" stroke-width="10" opacity=".18"/><path d="M370,240 Q380,420 366,600" fill="none" stroke="#fff" stroke-width="8" opacity=".14"/>`
      break
    }
  }
  return out
}

// ── 바지
function drawBottom(shape, color, opt, back) {
  const s = opt.denim ? '#c98a3d' : seam(color)
  const legs = {
    slacks: [[300, 138], [[190, 138], [178, 320], [170, 744], [284, 744], [300, 318]]],
    wide: [[300, 138], [[188, 138], [172, 320], [146, 744], [290, 744], [300, 318]]],
    straight: [[300, 138], [[190, 138], [176, 320], [170, 744], [286, 744], [300, 318]]],
    bootcut: [[300, 138], [[192, 138], [180, 320], [184, 560], [160, 744], [290, 744], [286, 560], [300, 318]]],
    tapered: [[300, 138], [[190, 138], [176, 320], [198, 744], [280, 744], [300, 318]]],
    jogger: [[300, 138], [[192, 138], [176, 320], [194, 700], [198, 744], [280, 744], [278, 700], [300, 318]]],
  }[opt.cut ?? 'slacks']
  let out = body(sym(legs[0], legs[1]), color)
  if (opt.elastic) {
    out += plain('M190,138 L410,138 L410,178 L190,178 Z', dark(color, 0.08), edge(color), 1.8)
    for (let x = 200; x < 410; x += 12) out += line([[x, 140], [x + 2, 176]], seam(color), 1, 'opacity=".6"')
    if (!back) out += line([[292, 178], [286, 250]], light(color, 0.6), 3) + line([[308, 178], [314, 250]], light(color, 0.6), 3)
  } else {
    out += plain('M190,138 L410,138 L410,170 L190,170 Z', dark(color, 0.06), edge(color), 1.8)
    for (const x of [214, 270, 330, 386]) out += plain(`M${x - 4},134 L${x + 4},134 L${x + 4},178 L${x - 4},178 Z`, dark(color, 0.1), edge(color), 1.2)
    if (!back) out += button(300, 154, color, 5)
  }
  if (opt.cut === 'jogger') out += rib([[194, 704], [280, 704], [282, 744], [196, 744]], color, 8) + rib(mirrorPts([[194, 704], [280, 704], [282, 744], [196, 744]]), color, 8)
  if (opt.sideLine) out += line([[184, 180], [170, 740]], opt.sideLine, 10) + line([[416, 180], [430, 740]], opt.sideLine, 10)
  if (back) {
    out += line([[300, 170], [300, 318]], s, 1.8)
    out += plain('M206,214 L274,214 L272,290 L240,300 L208,290 Z', 'none', s, 1.8) + plain(poly(mirrorPts([[206, 214], [274, 214], [272, 290], [240, 300], [208, 290]])), 'none', s, 1.8)
    return out
  }
  out += `<path d="M300,170 L300,290 Q300,300 314,296 L318,178" fill="none" stroke="${s}" stroke-width="1.8" ${opt.denim ? dash : ''}/>`
  if (opt.denim) {
    out += `<path d="M196,178 Q238,214 254,176" fill="none" stroke="${s}" stroke-width="1.8" ${dash}/><path d="M404,178 Q362,214 346,176" fill="none" stroke="${s}" stroke-width="1.8" ${dash}/>`
    out += plain('M358,182 L392,182 L390,214 L360,214 Z', 'none', s, 1.4)
    out += `<circle cx="256" cy="180" r="3" fill="#b88a44"/><circle cx="344" cy="180" r="3" fill="#b88a44"/>`
    out += `<path d="M210,300 Q240,420 222,600" fill="none" stroke="#fff" stroke-width="22" opacity="${opt.wash ?? 0.12}"/><path d="M390,300 Q360,420 378,600" fill="none" stroke="#fff" stroke-width="22" opacity="${opt.wash ?? 0.12}"/>`
    out += line([[200, 300], [196, 740]], s, 1.4, dash) + line([[400, 300], [404, 740]], s, 1.4, dash)
  } else {
    out += line([[200, 176], [232, 250]], s, 1.8) + line([[400, 176], [368, 250]], s, 1.8)
    if (opt.crease) {
      const legX = opt.cut === 'wide' ? 226 : 236
      out += line([[legX, 200], [legX - 6, 740]], s, 1.2, 'opacity=".7"') + line([[600 - legX, 200], [600 - legX + 6, 740]], s, 1.2, 'opacity=".7"')
    }
    if (opt.pleat) out += line([[250, 172], [254, 230]], s, 1.6) + line([[350, 172], [346, 230]], s, 1.6)
  }
  if (opt.cargo) {
    out += plain('M168,400 L230,400 L230,490 L170,490 Z', dark(color, 0.04), s, 1.8) + plain('M168,400 L230,400 L230,420 L168,420 Z', dark(color, 0.08), s, 1.4)
    out += plain(poly(mirrorPts([[168, 400], [230, 400], [230, 490], [170, 490]])), dark(color, 0.04), s, 1.8) + plain(poly(mirrorPts([[168, 400], [230, 400], [230, 420], [168, 420]])), dark(color, 0.08), s, 1.4)
  }
  return out
}

// ── 신발 (옆모습 한 켤레)
function shoe(shape, color, opt, dx = 0, dy = 0, behind = false) {
  // 옆모습 (앞코가 오른쪽). 뒤에 놓인 한 짝은 조금 어둡게
  const s = seam(color)
  const dressy = ['loafer', 'derby'].includes(shape)
  const solo = opt.sole ?? (dressy || ((shape === 'chelsea' || shape === 'worker') && lum(color) < 0.35) ? '#2a2725' : '#f3f1ea')
  let up, sole, extra = ''
  switch (shape) {
    case 'sneaker':
    case 'runner':
    case 'slipon':
      up = 'M78,512 C66,450 82,398 128,388 L196,388 Q232,404 262,392 L336,352 Q356,342 372,356 L432,412 Q520,428 548,474 Q562,500 552,514 Z'
      sole = 'M66,506 L558,506 Q570,532 552,552 L84,552 Q60,540 66,506 Z'
      if (shape !== 'slipon') {
        for (let i = 0; i < 5; i++) extra += line([[312 + i * 20, 368 + i * 9], [336 + i * 20, 384 + i * 9]], light(color, 0.7), 4.4) + `<circle cx="${310 + i * 20}" cy="${366 + i * 9}" r="2.6" fill="${dark(color, 0.4)}"/>`
        extra += plain('M200,500 Q260,430 380,440 Q330,470 290,500 Z', dark(color, 0.09), edge(color), 1.4)   // 옆 패널
      } else extra += plain('M300,380 Q350,360 420,410 Q360,426 300,380 Z', dark(color, 0.12), edge(color), 1.4)
      extra += plain('M132,392 Q200,372 262,392 Q200,404 132,398 Z', dark(color, 0.55), edge(color), 1.2)
      extra += plain('M78,512 C66,450 82,398 128,388 L140,388 Q120,450 132,512 Z', dark(color, 0.12), edge(color), 1.4)   // 뒤꿈치
      extra += `<path d="M460,420 Q500,470 494,506" fill="none" stroke="${s}" stroke-width="1.8" ${dash}/>`
      if (shape === 'runner') extra += `<path d="M150,470 Q300,390 470,452" fill="none" stroke="${lum(color) > 0.5 ? '#3f62a0' : '#e7e4dc'}" stroke-width="12" stroke-linecap="round"/>` + line([[70, 528], [556, 528]], '#c9c6bf', 2)
      break
    case 'hightop':
      up = 'M96,512 L102,250 Q170,232 246,248 L268,356 L330,372 L432,414 Q520,430 548,474 Q562,500 552,514 Z'
      sole = 'M84,506 L558,506 Q570,532 552,552 L100,552 Q78,540 84,506 Z'
      for (let i = 0; i < 8; i++) extra += line([[182 + i * 16, 262 + i * 18], [222 + i * 16, 272 + i * 17]], light(color, 0.7), 4.4)
      extra += plain('M106,252 Q170,238 244,250 Q170,262 106,262 Z', dark(color, 0.55), edge(color), 1.2)
      extra += `<circle cx="160" cy="400" r="22" fill="#f3f1ea" stroke="${edge(color)}" stroke-width="1.4"/>`
      extra += plain('M432,414 Q520,430 548,474 Q562,500 552,514 L470,514 Q480,450 432,414 Z', light(color, 0.1), edge(color), 1.4)
      break
    case 'loafer':
      up = 'M74,514 C62,460 86,438 140,436 L300,428 Q440,426 520,462 Q560,482 556,514 Z'
      sole = 'M68,510 L560,510 Q566,528 548,536 L86,536 Q64,528 68,510 Z'
      extra += plain('M96,446 Q200,420 320,432 Q210,452 100,458 Z', dark(color, 0.6), edge(color), 1.2)
      extra += plain('M318,432 Q420,412 500,450 L494,470 Q420,436 324,454 Z', dark(color, 0.14), edge(color), 1.6)   // 페니 스트랩
      extra += plain('M396,440 Q414,434 434,442 L432,452 Q414,446 398,450 Z', dark(color, 0.5), edge(color), 1)
      extra += `<path d="M330,454 Q440,436 528,480" fill="none" stroke="${s}" stroke-width="1.8" ${dash}/>`
      if (opt.tassel) extra += line([[410, 452], [398, 498]], dark(color, 0.35), 3.4) + line([[424, 452], [426, 500]], dark(color, 0.35), 3.4) + `<circle cx="398" cy="500" r="5" fill="${dark(color, 0.35)}"/><circle cx="426" cy="502" r="5" fill="${dark(color, 0.35)}"/>`
      extra += `<path d="M80,536 L80,556 L170,556 L170,536 Z" fill="${solo}"/>`
      break
    case 'derby':
      up = 'M74,514 C60,452 84,420 140,416 L280,404 Q360,396 430,430 Q536,462 556,514 Z'
      sole = 'M68,510 L560,510 Q566,528 548,536 L86,536 Q64,528 68,510 Z'
      extra += plain('M96,428 Q160,404 232,410 Q170,434 100,440 Z', dark(color, 0.6), edge(color), 1.2)
      extra += `<path d="M230,412 Q262,470 318,474 Q360,470 380,420" fill="none" stroke="${edge(color)}" stroke-width="2"/>`
      if (opt.strap) extra += plain('M232,440 L372,414 L378,444 L240,470 Z', dark(color, 0.14), edge(color), 1.4) + `<rect x="350" y="418" width="18" height="18" fill="#c3c5c8" stroke="#777"/>`
      else for (let i = 0; i < 4; i++) extra += line([[262 + i * 26, 430 - i * 4], [286 + i * 26, 444 - i * 4]], light(color, 0.6), 3.4)
      extra += `<path d="M440,440 Q500,452 548,496" fill="none" stroke="${s}" stroke-width="1.6" ${dash}/>`
      extra += `<path d="M80,536 L80,556 L170,556 L170,536 Z" fill="${solo}"/>`
      break
    case 'chelsea':
    case 'worker':
      up = 'M92,514 L100,226 Q180,212 262,226 L278,392 Q430,410 520,456 Q560,480 556,514 Z'
      sole = opt.chunky ? 'M80,506 L562,506 Q574,540 552,566 L100,566 Q72,548 80,506 Z' : 'M82,508 L560,508 Q566,528 548,540 L100,540 Q78,530 82,508 Z'
      extra += plain('M104,228 Q180,214 258,228 Q180,240 104,240 Z', dark(color, 0.55), edge(color), 1.2)
      if (shape === 'chelsea') extra += plain('M160,232 Q196,320 186,420 L232,420 Q236,320 214,232 Z', dark(color, 0.32), edge(color), 1.4) + plain('M100,226 L120,176 L142,224 Z', dark(color, 0.2), edge(color), 1.4)
      else for (let i = 0; i < 9; i++) extra += line([[196 + i * 6, 246 + i * 18], [252 + i * 6, 240 + i * 18]], light(color, 0.6), 3.6) + `<circle cx="${194 + i * 6}" cy="${246 + i * 18}" r="3" fill="#b9bcc0"/>`
      extra += `<path d="M278,392 Q300,460 290,508" fill="none" stroke="${s}" stroke-width="1.6" ${dash}/>`
      if (opt.side) extra += line([[112, 250], [114, 490]], '#a3a5a8', 3.4)
      if (opt.chunky) for (let x = 110; x < 550; x += 26) extra += `<rect x="${x}" y="552" width="14" height="14" fill="${dark(solo, 0.25)}"/>`
      break
  }
  const tint = behind ? `<path d="${up}" fill="#000" opacity=".16"/>` : ''
  return `<g transform="translate(${dx} ${dy})${behind ? ' scale(.96)' : ''}"><path d="${up}" fill="url(#fab)" stroke="${edge(color)}" stroke-width="2.4" stroke-linejoin="round"/><path d="${up}" fill="url(#vol2)"/>${extra}${tint}<path d="${sole}" fill="${solo}" stroke="${dark(solo, 0.3)}" stroke-width="2"/>${line([[90, 522], [548, 522]], dark(solo, 0.2), 1.2, 'opacity=".6"')}</g>`
}

// ── 잡화
function drawAcc(shape, color, opt, back) {
  const s = seam(color)
  switch (shape) {
    case 'cap':
      // 정면에서 본 볼캡: 둥근 크라운 + 앞으로 나온 챙
      return `<ellipse cx="300" cy="610" rx="190" ry="18" fill="#000" opacity=".08"/>
${body('M150,470 Q146,282 300,270 Q454,282 450,470 Q300,452 150,470 Z', color)}
<path d="M300,272 L300,458 M226,290 Q196,380 204,462 M374,290 Q404,380 396,462" fill="none" stroke="${s}" stroke-width="1.6"/>
<circle cx="300" cy="273" r="10" fill="${dark(color, 0.1)}" stroke="${edge(color)}"/>
${back ? plain('M256,420 Q300,400 344,420 L344,466 L256,466 Z', BG, edge(color), 1.6) + line([[262, 444], [338, 444]], dark(color, 0.3), 5) : `<text x="300" y="400" text-anchor="middle" font-family="Georgia,serif" font-size="40" font-weight="700" fill="${lum(color) > 0.5 ? '#222' : '#f1efe8'}">${opt.mark ?? 'PF'}</text>`}
${back ? '' : plain('M136,474 Q300,438 464,474 Q470,540 300,572 Q130,540 136,474 Z', dark(color, 0.1), edge(color), 2.2) + `<path d="M160,492 Q300,462 440,492" fill="none" stroke="${s}" stroke-width="1.4" ${dash}/><path d="M156,508 Q300,478 444,508" fill="none" stroke="${s}" stroke-width="1.4" ${dash}/>`}`
    case 'beanie':
      return `${body('M180,560 Q172,300 300,286 Q428,300 420,560 Z', color)}
${rib([[176, 470], [424, 470], [426, 570], [174, 570]], color, 34)}
${opt.pompom ? `<circle cx="300" cy="270" r="36" fill="url(#fab)" stroke="${edge(color)}"/>` : ''}
${back ? '' : `<rect x="276" y="500" width="48" height="30" fill="${lum(color) > 0.5 ? '#222' : '#f1efe8'}"/>`}`
    case 'bucket':
      return `<ellipse cx="300" cy="590" rx="190" ry="16" fill="#000" opacity=".08"/>
${body('M200,470 L216,330 Q300,300 384,330 L400,470 Z', color)}
${plain('M130,480 Q300,430 470,480 Q480,520 440,536 Q300,500 160,536 Q120,520 130,480 Z', dark(color, 0.06), edge(color), 2)}
${line([[210, 450], [390, 450]], s, 1.4, dash)}${line([[150, 500], [450, 500]], s, 1.4, dash)}`
    case 'socks': {
      const sock = 'M238,226 L330,226 L330,500 Q330,548 372,566 L440,592 Q474,608 462,648 Q448,684 404,672 L298,638 Q238,616 238,556 Z'
      const one = (tx, op) => `<g transform="translate(${tx} 0)" opacity="${op}">${body(sock, color)}${rib([[238, 226], [330, 226], [330, 286], [238, 286]], color, 10)}
${plain('M404,672 Q448,684 462,648 Q474,608 440,592 L420,586 Q438,630 404,672 Z', opt.toe ?? dark(color, 0.14), edge(color), 1.4)}
${opt.line ? `<rect x="238" y="300" width="92" height="12" fill="${opt.line}"/><rect x="238" y="320" width="92" height="6" fill="${opt.line}"/>` : ''}</g>`
      return one(-70, 1) + one(50, 0.95)
    }
    case 'tote':
      return `<ellipse cx="300" cy="680" rx="190" ry="16" fill="#000" opacity=".08"/>
<path d="M226,340 Q226,200 300,200 Q374,200 374,340" fill="none" stroke="${dark(color, 0.18)}" stroke-width="16"/>
${body('M168,330 L432,330 L452,670 L148,670 Z', color)}
${line([[168, 352], [432, 352]], s, 1.6, dash)}
${back ? '' : opt.print ? `<text x="300" y="520" text-anchor="middle" font-family="Georgia,serif" font-size="40" font-weight="700" fill="${lum(color) > 0.5 ? '#222' : '#f1efe8'}">${opt.print}</text>` : plain('M240,420 L360,420 L360,520 L240,520 Z', 'none', s, 1.8)}`
    case 'backpack':
      return `<ellipse cx="300" cy="690" rx="180" ry="16" fill="#000" opacity=".08"/>
<path d="M262,230 Q262,190 300,190 Q338,190 338,230" fill="none" stroke="${dark(color, 0.2)}" stroke-width="12"/>
${body('M176,320 Q176,226 300,222 Q424,226 424,320 L432,660 Q432,684 404,684 L196,684 Q168,684 168,660 Z', color)}
${back ? plain('M220,260 L250,260 L240,640 L214,640 Z', dark(color, 0.15), edge(color), 1.6) + plain(poly(mirrorPts([[220, 260], [250, 260], [240, 640], [214, 640]])), dark(color, 0.15), edge(color), 1.6) : `${plain('M210,470 L390,470 L396,640 Q396,656 380,656 L220,656 Q204,656 204,640 Z', dark(color, 0.06), edge(color), 2)}
${line([[180, 320], [420, 320]], '#8e8e8e', 3)}${line([[212, 496], [388, 496]], '#8e8e8e', 3)}<rect x="356" y="488" width="10" height="20" rx="2" fill="#cfcfcf" stroke="#777"/>`}`
    case 'cross':
      return `<ellipse cx="300" cy="640" rx="160" ry="14" fill="#000" opacity=".08"/>
<path d="M190,450 Q160,180 300,150 Q440,180 410,450" fill="none" stroke="${dark(color, 0.18)}" stroke-width="12"/>
${body('M180,440 L420,440 Q430,440 430,452 L430,620 Q430,632 418,632 L182,632 Q170,632 170,620 L170,452 Q170,440 180,440 Z', color)}
${back ? '' : `${plain('M172,442 L428,442 L428,540 Q300,560 172,540 Z', dark(color, 0.08), edge(color), 2)}<rect x="286" y="530" width="28" height="22" rx="3" fill="#c4c6c9" stroke="#777"/>`}`
    case 'belt':
      return `<g transform="rotate(-18 300 420)"><ellipse cx="300" cy="470" rx="230" ry="14" fill="#000" opacity=".06"/>
${body('M150,398 L520,398 Q540,418 520,438 L150,438 Z', color)}
${line([[150, 404], [516, 404]], s, 1.2, dash)}${line([[150, 432], [516, 432]], s, 1.2, dash)}
${[400, 428, 456, 484].map((x) => `<circle cx="${x}" cy="418" r="4" fill="${dark(color, 0.5)}"/>`).join('')}
<rect x="96" y="386" width="64" height="64" rx="6" fill="none" stroke="${opt.buckle ?? '#b9bcc0'}" stroke-width="9"/>
<line x1="128" y1="390" x2="128" y2="446" stroke="${opt.buckle ?? '#b9bcc0'}" stroke-width="5"/>
<rect x="160" y="394" width="22" height="48" fill="${dark(color, 0.1)}" stroke="${edge(color)}"/></g>`
    case 'muffler': {
      let fr = ''
      for (let x = 236; x <= 364; x += 9) fr += line([[x, 650], [x + 1, 700]], dark(color, 0.05), 4)
      return `${body('M236,160 L364,160 L364,650 L236,650 Z', color)}${fr}
${plain('M236,160 L364,160 L372,236 L228,236 Z', dark(color, 0.08), edge(color), 1.6)}
${line([[300, 236], [300, 650]], s, 1, 'opacity=".4"')}`
    }
  }
  return ''
}

/** 그림 한 장의 안쪽 (배경 없이) */
export function drawItem(item, color, view = 'front') {
  const back = view === 'back'
  const { shape, opt = {} } = item
  const tops = ['tee', 'long', 'sweat', 'hoodie', 'knit', 'cardigan', 'zipup', 'shirt', 'jacket', 'workjacket', 'blouson', 'coat', 'padding']
  const shoes = ['sneaker', 'runner', 'slipon', 'hightop', 'loafer', 'derby', 'chelsea', 'worker']
  let inner
  if (tops.includes(shape)) inner = drawTop(shape, color, opt, back)
  else if (shape === 'pants') inner = drawBottom(shape, color, opt, back)
  else if (shoes.includes(shape)) {
    inner = `<ellipse cx="300" cy="650" rx="270" ry="16" fill="#000" opacity=".1"/>` + shoe(shape, color, opt, 36, -10, true) + shoe(shape, color, opt, -12, 92)
    if (back) inner = `<g transform="translate(600 0) scale(-1 1)">${inner}</g>`
  } else inner = drawAcc(shape, color, opt, back)
  return fabricDefs(color, opt.pattern ?? 'solid') + inner
}

/** 가까이 보기: 옷 종류마다 볼 곳 */
function focus(shape) {
  if (['sneaker', 'runner', 'slipon', 'hightop', 'loafer', 'derby'].includes(shape)) return [330, 450, 2.2]
  if (['chelsea', 'worker'].includes(shape)) return [260, 420, 2.0]
  if (shape === 'pants') return [300, 210, 2.3]
  if (['cap', 'beanie', 'bucket'].includes(shape)) return [300, 420, 2.0]
  if (['socks'].includes(shape)) return [290, 300, 2.0]
  if (['tote', 'backpack', 'cross'].includes(shape)) return [300, 480, 2.0]
  if (shape === 'belt') return [170, 430, 2.4]
  if (shape === 'muffler') return [300, 620, 2.2]
  return [300, 250, 2.3]
}

const esc = (t) => String(t).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;')
const FONT = "Pretendard, 'Apple SD Gothic Neo', 'Malgun Gothic', sans-serif"

/** 상품 사진 자리 (600×800) */
export function productSvg(item, color, view) {
  let inner = drawItem(item, color, view === 'zoom' ? 'front' : view)
  if (view === 'zoom') {
    const [x, y, k] = focus(item.shape)
    inner = `<g transform="translate(300 400) scale(${k}) translate(${-x} ${-y})">${inner}</g>`
  }
  return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 600 800" width="600" height="800"><rect width="600" height="800" fill="${BG}"/>${inner}</svg>`
}

/** 상세 1: 이름 + 큰 그림 + 한 줄 (900×1100) */
export function introSvg(p) {
  const c = p.colors[0].hex
  return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 900 1100" width="900" height="1100"><rect width="900" height="1100" fill="#faf9f7"/>
<text x="450" y="96" text-anchor="middle" font-family="${FONT}" font-size="15" letter-spacing="6" fill="#999">${esc(p.kicker)}</text>
<text x="450" y="160" text-anchor="middle" font-family="${FONT}" font-size="38" font-weight="800" fill="#111">${esc(p.baseName)}</text>
<text x="450" y="208" text-anchor="middle" font-family="${FONT}" font-size="18" fill="#666">${esc(p.tagline)}</text>
<rect x="150" y="250" width="600" height="800" fill="${BG}"/>
<g transform="translate(150 250)">${drawItem(p.item, c, 'front')}</g>
</svg>`
}

/** 상세 2: 원단 정보 (900×560) */
export function fabricSvg(p) {
  const rows = [
    ['두께감', ['얇음', '보통', '도톰', '두꺼움'], p.fabric.thick],
    ['비침', ['없음', '약간', '있음'], p.fabric.sheer],
    ['신축성', ['없음', '약간', '좋음'], p.fabric.stretch],
    ['안감', ['없음', '부분', '전체'], p.fabric.lining],
    ['촉감', ['부드러움', '보통', '탄탄함'], p.fabric.touch],
  ]
  const seasons = ['봄', '여름', '가을', '겨울']
  let y = 170
  let s = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 900 600" width="900" height="600"><rect width="900" height="600" fill="#fff"/>
<text x="450" y="80" text-anchor="middle" font-family="${FONT}" font-size="26" font-weight="800" letter-spacing="6" fill="#111">FABRIC INFO</text>
<text x="450" y="114" text-anchor="middle" font-family="${FONT}" font-size="16" fill="#888">${esc(p.material)}</text>`
  for (const [label, opts, v] of rows) {
    s += `<text x="120" y="${y + 6}" font-family="${FONT}" font-size="18" font-weight="700" fill="#333">${label}</text>`
    const w = 520 / opts.length
    opts.forEach((o, i) => {
      const on = i === v
      s += `<rect x="${260 + i * w}" y="${y - 22}" width="${w - 8}" height="40" rx="20" fill="${on ? '#111' : '#f1f1f1'}"/>
<text x="${260 + i * w + (w - 8) / 2}" y="${y + 5}" text-anchor="middle" font-family="${FONT}" font-size="16" fill="${on ? '#fff' : '#999'}">${o}</text>`
    })
    y += 66
  }
  s += `<text x="120" y="${y + 6}" font-family="${FONT}" font-size="18" font-weight="700" fill="#333">계절</text>`
  seasons.forEach((o, i) => {
    const on = p.fabric.seasons.includes(o)
    s += `<rect x="${260 + i * 130}" y="${y - 22}" width="122" height="40" rx="20" fill="${on ? '#111' : '#f1f1f1'}"/><text x="${321 + i * 130}" y="${y + 5}" text-anchor="middle" font-family="${FONT}" font-size="16" fill="${on ? '#fff' : '#999'}">${o}</text>`
  })
  return s + '</svg>'
}

/** 상세 3: 색상 모음 (900×?) */
export function colorsSvg(p) {
  const n = p.colors.length
  const per = Math.min(3, n)
  const rows = Math.ceil(n / per)
  const cw = 260, ch = 347
  const H = 140 + rows * (ch + 70)
  let s = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 900 ${H}" width="900" height="${H}"><rect width="900" height="${H}" fill="#faf9f7"/>
<text x="450" y="80" text-anchor="middle" font-family="${FONT}" font-size="26" font-weight="800" letter-spacing="6" fill="#111">COLOR</text>
<text x="450" y="112" text-anchor="middle" font-family="${FONT}" font-size="16" fill="#888">${n}가지 색상</text>`
  p.colors.forEach((c, i) => {
    const r = Math.floor(i / per), k = i % per
    const inRow = Math.min(per, n - r * per)
    const x0 = (900 - inRow * cw - (inRow - 1) * 20) / 2 + k * (cw + 20)
    const y0 = 140 + r * (ch + 70)
    s += `<svg x="${x0}" y="${y0}" width="${cw}" height="${ch}" viewBox="0 0 600 800"><rect width="600" height="800" fill="${BG}"/>${drawItem(p.item, c.hex, 'front').replace(/id="(fab|vol|vol2|sh)"/g, `id="$1${i}"`).replace(/url\(#(fab|vol|vol2|sh)\)/g, `url(#$1${i})`)}</svg>
<text x="${x0 + cw / 2}" y="${y0 + ch + 36}" text-anchor="middle" font-family="${FONT}" font-size="18" fill="#333">${esc(c.name)}</text>`
  })
  return s + '</svg>'
}
