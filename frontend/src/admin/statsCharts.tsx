import { fmtAxis } from './adminFormat'
import { useLayoutEffect, useRef, useState, type ReactNode } from 'react'

/**
 * 통계 차트 (라이브러리 없이 SVG). 색은 역할로만: 계열1 파랑, 계열2 주황, 글자는 글자색(계열색 안 씀).
 * 막대 ≤24px·값 끝 4px 둥글게·기준선 쪽은 각지게, 선 2px, 격자 1px 실선, 마우스를 올리면 값 풍선.
 */
const C = { s1: '#257de0', s2: '#f47230', grid: '#e5e5e5', axis: '#888' }

/** 0을 포함하는 깔끔한 눈금 (1·2·5 × 10^n) */
function ticks(min: number, max: number, want = 4) {
  const lo = Math.min(0, min)
  const hi = Math.max(0, max, lo === 0 && max === 0 ? 1 : 0)
  const raw = (hi - lo) / want
  const p = 10 ** Math.floor(Math.log10(raw || 1))
  const step = [1, 2, 5, 10].map((m) => m * p).find((s) => s >= raw) ?? raw
  const t: number[] = []
  for (let v = Math.floor(lo / step) * step; v <= hi + step * 0.001; v += step) t.push(Math.round(v * 1e6) / 1e6)
  if (t[t.length - 1] < hi) t.push(t[t.length - 1] + step)
  return t
}

function useWidth<T extends HTMLElement>() {
  const ref = useRef<T>(null)
  const [w, setW] = useState(600)
  useLayoutEffect(() => {
    const el = ref.current
    if (!el) return
    const ro = new ResizeObserver(([e]) => setW(Math.max(280, Math.floor(e.contentRect.width))))
    ro.observe(el)
    return () => ro.disconnect()
  }, [])
  return [ref, w] as const
}

/** 막대 한 개 (값 끝 4px 둥글게, 기준선 쪽 각지게). 음수면 아래로 */
function barPath(x: number, w: number, y0: number, y1: number) {
  const h = Math.abs(y1 - y0)
  if (h < 0.5) return ''
  const r = Math.min(4, h, w / 2)
  if (y1 < y0) {
    // 위로
    return `M${x},${y0}V${y1 + r}Q${x},${y1} ${x + r},${y1}H${x + w - r}Q${x + w},${y1} ${x + w},${y1 + r}V${y0}Z`
  }
  return `M${x},${y0}V${y1 - r}Q${x},${y1} ${x + r},${y1}H${x + w - r}Q${x + w},${y1} ${x + w},${y1 - r}V${y0}Z`
}

export type Point = { key: string; label: string; value: number; line?: number; tip: ReactNode }

/**
 * 세로 막대 (계열 하나, 선택으로 비교선 하나 — 같은 단위·같은 축).
 * points가 많으면 눈금 글자를 건너뜀. legend = [막대 이름, 선 이름]
 */
export function ColumnChart({ points, height = 220, format = fmtAxis, legend, ariaLabel }: {
  points: Point[]
  height?: number
  format?: (v: number) => string
  legend?: [string, string]
  ariaLabel: string
}) {
  const [ref, width] = useWidth<HTMLDivElement>()
  const [hover, setHover] = useState<number | null>(null)
  const padL = 52, padR = 8, padT = 12, padB = 26
  const vals = points.flatMap((p) => (p.line == null ? [p.value] : [p.value, p.line]))
  const t = ticks(Math.min(0, ...vals), Math.max(0, ...vals))
  const lo = t[0], hi = t[t.length - 1]
  const plotW = width - padL - padR, plotH = height - padT - padB
  const y = (v: number) => padT + plotH - ((v - lo) / (hi - lo || 1)) * plotH
  const band = plotW / Math.max(1, points.length)
  const bw = Math.max(2, Math.min(24, band - 2))
  const every = Math.ceil(points.length / Math.max(1, Math.floor(plotW / 56)))
  const linePts = points.map((p, i) => (p.line == null ? null : `${padL + band * i + band / 2},${y(p.line)}`)).filter(Boolean)
  const hp = hover == null ? null : points[hover]
  // 풍선은 막대 옆에 (오른쪽 자리가 모자라면 왼쪽) — 막대를 가리지 않게
  const cx = hover == null ? 0 : padL + band * hover + band / 2
  const tipRight = cx < width - 230

  return (
    <div className="viz" ref={ref}>
      {legend && (
        <div className="viz-legend small">
          <span><i style={{ background: C.s1 }} />{legend[0]}</span>
          <span><i className="line" style={{ background: C.s2 }} />{legend[1]}</span>
        </div>
      )}
      <svg width={width} height={height} role="img" aria-label={ariaLabel} onMouseLeave={() => setHover(null)}>
        {t.map((v) => (
          <g key={v}>
            <line x1={padL} x2={width - padR} y1={y(v)} y2={y(v)} stroke={v === 0 ? C.axis : C.grid} strokeWidth={1} />
            <text x={padL - 6} y={y(v)} dy="0.32em" textAnchor="end" className="viz-tick">{format(v)}</text>
          </g>
        ))}
        {points.map((p, i) => (
          <g key={p.key}>
            {hover === i && <rect x={padL + band * i} y={padT} width={band} height={plotH} fill="#f3f3f3" />}
            <path d={barPath(padL + band * i + (band - bw) / 2, bw, y(0), y(p.value))} fill={C.s1} />
            {i % every === 0 && (
              <text x={padL + band * i + band / 2} y={height - 8} textAnchor="middle" className="viz-tick">{p.label}</text>
            )}
          </g>
        ))}
        {linePts.length > 1 && (
          <polyline points={linePts.join(' ')} fill="none" stroke={C.s2} strokeWidth={2} strokeLinejoin="round" strokeLinecap="round" />
        )}
        {hp?.line != null && hover != null && (
          <circle cx={padL + band * hover + band / 2} cy={y(hp.line)} r={4} fill={C.s2} stroke="#fff" strokeWidth={2} />
        )}
        {points.map((p, i) => (
          <rect key={p.key} x={padL + band * i} y={padT} width={band} height={plotH} fill="transparent"
            onMouseEnter={() => setHover(i)} onFocus={() => setHover(i)} tabIndex={-1} />
        ))}
      </svg>
      {hp && (
        <div className="viz-tip" style={tipRight ? { left: cx + bw / 2 + 10, top: padT } : { left: cx - bw / 2 - 10, top: padT, transform: 'translateX(-100%)' }}>
          {hp.tip}
        </div>
      )}
    </div>
  )
}

/** 가로 막대 목록 (이름 · 막대 · 끝에 값 하나). 순위·나눠 보기에 씀 */
export function BarList({ rows, format, empty = '자료가 없습니다.' }: {
  rows: { key: string; name: ReactNode; value: number; note?: string }[]
  format: (v: number) => string
  empty?: string
}) {
  if (rows.length === 0) return <p className="muted small">{empty}</p>
  const max = Math.max(1, ...rows.map((r) => Math.max(0, r.value)))
  return (
    <ul className="viz-bars">
      {rows.map((r) => (
        <li key={r.key} title={r.note}>
          <span className="viz-bars-name">{r.name}</span>
          <span className="viz-bars-track">
            <span className="viz-bars-fill" style={{ width: `${(Math.max(0, r.value) / max) * 100}%`, background: C.s1 }} />
          </span>
          <span className="viz-bars-val">{format(r.value)}</span>
        </li>
      ))}
    </ul>
  )
}

/** 숫자 칸 (이름 · 값 · 덧붙임) */
export function Stat({ label, value, sub, hero, warn }: { label: string; value: ReactNode; sub?: ReactNode; hero?: boolean; warn?: boolean }) {
  return (
    <div className={`stat${hero ? ' is-hero' : ''}${warn ? ' warn' : ''}`}>
      <span className="stat-label">{label}</span>
      <strong className="stat-value">{value}</strong>
      {sub && <span className="stat-sub">{sub}</span>}
    </div>
  )
}
