import { fmtAxis, n } from './adminFormat'
import { SERIES } from './chartColors'
import { CountText } from './dashMotion'
import { useWidth } from './useWidth'
import { useState, type ReactNode } from 'react'
import { Link, useNavigate } from 'react-router-dom'

/**
 * 통계 차트 (라이브러리 없이 SVG). 색은 역할로만: 계열1 파랑, 계열2 주황, 글자는 글자색(계열색 안 씀).
 * 막대 ≤24px·값 끝 4px 둥글게·기준선 쪽은 각지게, 선 2px, 격자 1px 실선, 마우스를 올리면 값 풍선.
 */
const C = SERIES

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

/** 전체 중 비율 글자: 늘 소수 한 자리 (반올림해도 합이 100%에서 크게 안 벗어나게), 0.1% 아래는 '<0.1%', 전부면 '100%' */
function shareOf(v: number, total: number) {
  if (total <= 0 || v <= 0) return '0%'
  const r = (v / total) * 100
  if (v >= total) return '100%'
  return r < 0.1 ? '<0.1%' : r > 99.9 ? '>99.9%' : `${r.toFixed(1)}%`
}
const share = shareOf

export type Point = { key: string; label: string; value: number; line?: number; tip: ReactNode }

/**
 * 세로 막대 (계열 하나, 선택으로 비교선 하나 — 같은 단위·같은 축).
 * points가 많으면 눈금 글자를 건너뜀. legend = [막대 이름, 선 이름]
 */
export function ColumnChart({ points, height = 220, format = fmtAxis, legend, ariaLabel, linkOf, hint }: {
  points: Point[]
  height?: number
  format?: (v: number) => string
  legend?: [string, string]
  ariaLabel: string
  /** 막대를 누르면 갈 곳 (없으면 안 눌림) */
  linkOf?: (p: Point) => string | null
  /** 그래프 아래 작은 안내 (예: 막대를 누르면 그날 주문) */
  hint?: string
}) {
  const nav = useNavigate()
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
            {hover === i && <rect x={padL + band * i} y={padT} width={band} height={plotH} fill="#f6f3ef" />}
            <path className="viz-col" style={{ transformOrigin: `0 ${y(0)}px`, animationDelay: `${(i / points.length) * 500}ms` }} d={barPath(padL + band * i + (band - bw) / 2, bw, y(0), y(p.value))} fill={C.s1} />
            {i % every === 0 && (
              <text x={padL + band * i + band / 2} y={height - 8} textAnchor="middle" className="viz-tick">{p.label}</text>
            )}
          </g>
        ))}
        {linePts.length > 1 && (
          <polyline className="viz-line" pathLength={1} points={linePts.join(' ')} fill="none" stroke={C.s2} strokeWidth={2} strokeLinejoin="round" strokeLinecap="round" />
        )}
        {hp?.line != null && hover != null && (
          <circle cx={padL + band * hover + band / 2} cy={y(hp.line)} r={4} fill={C.s2} stroke="#fff" strokeWidth={2} />
        )}
        {points.map((p, i) => {
          const to = linkOf?.(p)
          return (
            <rect key={p.key} x={padL + band * i} y={padT} width={band} height={plotH} fill="transparent" className={to ? 'viz-click' : undefined}
              onMouseEnter={() => setHover(i)} onFocus={() => setHover(i)} tabIndex={-1} onClick={to ? () => nav(to) : undefined} />
          )
        })}
      </svg>
      {hp && (
        <div className="viz-tip" style={tipRight ? { left: cx + bw / 2 + 10, top: padT } : { left: cx - bw / 2 - 10, top: padT, transform: 'translateX(-100%)' }}>
          {hp.tip}
          {linkOf?.(hp) && <div className="viz-tip-go">누르면 바로 보기 →</div>}
        </div>
      )}
      {hint && <p className="viz-hint">{hint}</p>}
    </div>
  )
}

/** 가로 막대 목록 (이름 · 막대 · 끝에 값 하나). 순위·나눠 보기에 씀 */
export function BarList({ rows, format, empty = '자료가 없습니다.', share }: {
  rows: { key: string; name: ReactNode; value: number; note?: string; to?: string }[]
  format: (v: number) => string
  empty?: string
  /** 전체 중 몇 %인지 값 옆에 같이 */
  share?: boolean
}) {
  if (rows.length === 0) return <p className="muted small">{empty}</p>
  const max = Math.max(1, ...rows.map((r) => Math.max(0, r.value)))
  const total = rows.reduce((a, r) => a + Math.max(0, r.value), 0)
  return (
    <ul className={`viz-bars${share ? ' with-pct' : ''}`}>
      {rows.map((r) => (
        <li key={r.key} title={r.note} className={r.to ? 'go' : undefined}>
          <span className="viz-bars-name">{r.to ? <Link to={r.to}>{r.name}</Link> : r.name}</span>
          <span className="viz-bars-track">
            {r.value > 0 && <span className="viz-bars-fill" style={{ width: `${(r.value / max) * 100}%`, background: C.s1 }} />}
          </span>
          <span className="viz-bars-val">
            {format(r.value)}
            {share && <span className="viz-bars-pct">{r.value > 0 ? shareOf(r.value, total) : '-'}</span>}
          </span>
        </li>
      ))}
    </ul>
  )
}

/** 숫자 칸 (이름 · 값 · 덧붙임) + 선택: 지난 기간 대비(▲▼) · 작은 추세선 */
export function Stat({ label, value, sub, hero, warn, delta, spark, to }: {
  label: string; value: ReactNode; sub?: ReactNode; hero?: boolean; warn?: boolean
  /** 누르면 갈 곳 (칸 전체가 링크) */
  to?: string
  delta?: { now: number; prev: number; upIsGood?: boolean; label?: string }
  spark?: number[]
}) {
  const cls = `stat${hero ? ' is-hero' : ''}${warn ? ' warn' : ''}`
  const body = (
    <>
      <span className="stat-label">{label}</span>
      <strong className="stat-value">{typeof value === 'string' ? <CountText text={value} /> : value}</strong>
      {delta && <Delta {...delta} />}
      {sub && <span className="stat-sub">{sub}</span>}
      {spark && spark.length > 1 && <Sparkline values={spark} />}
    </>
  )
  return to ? <Link to={to} className={cls} aria-label={`${label} 자세히 보기`}>{body}</Link> : <div className={cls}>{body}</div>
}

/** 지난 기간 대비 바뀐 비율. 색은 좋음/나쁨 뜻으로만 쓰고 화살표·글자를 같이 (색만으로 뜻을 전하지 않게) */
export function Delta({ now, prev, upIsGood = true, label = '지난 기간 대비' }: { now: number; prev: number; upIsGood?: boolean; label?: string }) {
  if (!prev) return <span className="stat-delta flat">{label} 비교 자료 없음</span>
  const r = (now - prev) / Math.abs(prev)
  if (Math.abs(r) < 0.0005) return <span className="stat-delta flat">— {label} 같음</span>
  const up = r > 0
  const good = up === upIsGood
  // 지난 기간이 아주 작으면 %가 수만으로 튀어 뜻이 없음 → 10배부터는 '몇 배'로
  const times = prev > 0 && now / prev >= 10 ? `${n(Math.round(now / prev))}배` : null
  return (
    <span className={`stat-delta ${good ? 'good' : 'bad'}`} title={`지난 기간 ${prev.toLocaleString('ko-KR')}`}>
      <b>{up ? '▲' : '▼'} {times ?? `${Math.abs(r * 100).toFixed(1)}%`}</b> {label}
    </span>
  )
}

/** 숫자 칸 아래 작은 추세선 (축 없음, 끝점만 점) — 값은 칸 숫자·표가 말함 */
export function Sparkline({ values, height = 28, color = C.s1 }: { values: number[]; height?: number; color?: string }) {
  const [ref, w] = useWidth<HTMLDivElement>(40)
  if (values.length < 2) return null
  const lo = Math.min(...values), hi = Math.max(...values)
  const x = (i: number) => 2 + (i / (values.length - 1)) * (w - 4)
  const y = (v: number) => 2 + (height - 4) * (1 - (v - lo) / (hi - lo || 1))
  const pts = values.map((v, i) => `${x(i)},${y(v)}`).join(' ')
  return (
    <div className="stat-spark" ref={ref} aria-hidden>
      <svg width={w} height={height}>
        <polygon points={`${x(0)},${height} ${pts} ${x(values.length - 1)},${height}`} fill={color} opacity={0.12} />
        <polyline points={pts} className="lb-draw" pathLength={1} fill="none" stroke={color} strokeWidth={2} strokeLinejoin="round" strokeLinecap="round" />
        <circle cx={x(values.length - 1)} cy={y(values[values.length - 1])} r={3} fill={color} stroke="#fff" strokeWidth={1.5} />
      </svg>
    </div>
  )
}

/**
 * 쌓은 세로 막대 (계열 2~3개, 같은 단위). 조각 사이 2px 틈, 맨 위 조각만 끝 4px 둥글게. 마우스를 올리면 값 풍선.
 * series = [{ name, color }], points[i].parts = 계열 순서대로 값
 */
export function StackedColumns({ points, series, height = 220, format = fmtAxis, ariaLabel }: {
  points: { key: string; label: string; parts: number[]; tip: ReactNode }[]
  series: { name: string; color: string }[]
  height?: number
  format?: (v: number) => string
  ariaLabel: string
}) {
  const [ref, width] = useWidth<HTMLDivElement>()
  const [hover, setHover] = useState<number | null>(null)
  const padL = 52, padR = 8, padT = 12, padB = 26
  const t = ticks(0, Math.max(0, ...points.map((p) => p.parts.reduce((a, b) => a + b, 0))))
  const hi = t[t.length - 1]
  const plotW = width - padL - padR, plotH = height - padT - padB
  const y = (v: number) => padT + plotH - (v / (hi || 1)) * plotH
  const band = plotW / Math.max(1, points.length)
  const bw = Math.max(4, Math.min(40, band * 0.56))
  const cx = hover == null ? 0 : padL + band * hover + band / 2
  return (
    <div className="viz" ref={ref}>
      <div className="viz-legend small">
        {series.map((s) => <span key={s.name}><i style={{ background: s.color }} />{s.name}</span>)}
      </div>
      <svg width={width} height={height} role="img" aria-label={ariaLabel} onMouseLeave={() => setHover(null)}>
        {t.map((v) => (
          <g key={v}>
            <line x1={padL} x2={width - padR} y1={y(v)} y2={y(v)} stroke={v === 0 ? C.axis : C.grid} strokeWidth={1} />
            <text x={padL - 6} y={y(v)} dy="0.32em" textAnchor="end" className="viz-tick">{format(v)}</text>
          </g>
        ))}
        {points.map((p, i) => {
          const x = padL + band * i + (band - bw) / 2
          let acc = 0
          const top = p.parts.reduce((last, v, k) => (v > 0 ? k : last), -1)
          return (
            <g key={p.key}>
              {hover === i && <rect x={padL + band * i} y={padT} width={band} height={plotH} fill="#f6f3ef" />}
              <g className="viz-col" style={{ transformOrigin: `0 ${y(0)}px`, animationDelay: `${i * 90}ms` }}>{p.parts.map((v, k) => {
                if (v <= 0) return null
                const y0 = y(acc) - (acc > 0 ? 2 : 0)
                acc += v
                const y1 = y(acc)
                if (y0 - y1 < 0.5) return null
                return k === top
                  ? <path key={k} d={barPath(x, bw, y0, y1)} fill={series[k].color} />
                  : <rect key={k} x={x} y={y1} width={bw} height={y0 - y1} fill={series[k].color} />
              })}</g>
              <text x={padL + band * i + band / 2} y={height - 8} textAnchor="middle" className="viz-tick">{p.label}</text>
            </g>
          )
        })}
        {points.map((p, i) => (
          <rect key={p.key} x={padL + band * i} y={padT} width={band} height={plotH} fill="transparent" onMouseEnter={() => setHover(i)} />
        ))}
      </svg>
      {hover != null && (
        <div className="viz-tip" style={cx < width - 230 ? { left: cx + bw / 2 + 10, top: padT } : { left: cx - bw / 2 - 10, top: padT, transform: 'translateX(-100%)' }}>
          {points[hover].tip}
        </div>
      )}
    </div>
  )
}

/**
 * 한 줄 100% 나눠 보기 (부분 → 전체, 6조각 이하). 조각 사이 2px 틈, 아래에 이름·건수·% 목록(색만으로 구분하지 않게).
 * 마우스를 올리면 그 조각과 목록 줄이 같이 진해짐
 */
export function SegmentBar({ parts, format, ariaLabel }: {
  parts: { key: string; name: string; value: number; color: string; note?: string; to?: string }[]
  format: (v: number) => string
  ariaLabel: string
}) {
  const nav = useNavigate()
  const [hover, setHover] = useState<string | null>(null)
  const total = parts.reduce((a, p) => a + Math.max(0, p.value), 0)
  if (total === 0) return <p className="muted small">자료가 없습니다.</p>
  const pct = (v: number) => share(v, total)
  return (
    <div className="viz-seg">
      <div className="viz-seg-bar" role="img" aria-label={ariaLabel}>
        {parts.filter((p) => p.value > 0).map((p) => (
          <span key={p.key} style={{ flexGrow: p.value, background: p.color, opacity: hover && hover !== p.key ? 0.35 : 1 }}
            className={p.to ? 'go' : undefined} onClick={p.to ? () => nav(p.to!) : undefined}
            title={`${p.name} ${format(p.value)} (${pct(p.value)})`} onMouseEnter={() => setHover(p.key)} onMouseLeave={() => setHover(null)} />
        ))}
      </div>
      <ul className="viz-seg-legend small">
        {parts.map((p) => (
          <li key={p.key} className={`${hover === p.key ? 'on' : ''}${p.to ? ' go' : ''}`} onMouseEnter={() => setHover(p.key)} onMouseLeave={() => setHover(null)}
            onClick={p.to ? () => nav(p.to!) : undefined}>
            <i style={{ background: p.color }} />
            <span className="viz-seg-name" title={p.note}>{p.to ? <Link to={p.to}>{p.name}</Link> : p.name}{p.note && <sup className="muted"> *</sup>}</span>
            <b>{format(p.value)}</b>
            <span className="muted">{pct(p.value)}</span>
          </li>
        ))}
      </ul>
      {parts.filter((p) => p.note).map((p) => <p key={p.key} className="viz-seg-note small muted">* {p.name}: {p.note}</p>)}
    </div>
  )
}
