import { useEffect, useState, type ReactNode } from 'react'
import { Link } from 'react-router-dom'
import { addDays, fetchBoard, type Board, type BoardHour } from '../api/adminStats'
import { Icon } from './AdminLayout'
import { fmtAxis, msg, n, rate, won, wonShort } from './adminFormat'
import { CATEGORY_COLORS, ORDINAL, OUTSIDE, SERIES } from './chartColors'
import { Delta, Sparkline } from './statsCharts'
import { useWidth } from './useWidth'
import { Count, Loading } from './adminKit'

const EVERY = 30_000
/** 이만큼 손대지 않으면 자동 새로고침을 멈춤 (켜 둔 화면이 로그인 시간을 계속 늘리지 않게) */
const IDLE = 10 * 60_000
const HOURS = Array.from({ length: 24 }, (_, i) => i)
const orders = (view: string, day: string, by?: string) => `/admin/orders?${new URLSearchParams({ view, from: day, to: day, ...(by ? { by } : {}) })}`

function Kpi({ icon, label, value, unit, now, prev, upIsGood, versus, spark, to, hero, live }: {
  icon: Parameters<typeof Icon>[0]['name']; label: string; value: number; unit: string; now: number; prev: number
  upIsGood?: boolean; versus: string; spark: number[]; to?: string; hero?: boolean
  /** 새로고침 때 늘어난 만큼 "+42,000원"을 잠깐 띄움 */
  live?: boolean
}) {
  const [last, setLast] = useState(value)
  const [gain, setGain] = useState(0)
  if (value !== last) {
    setGain(value - last)
    setLast(value)
  }
  const body = (
    <>
      <span className="lb-kpi-icon"><Icon name={icon} size={20} /></span>
      <span className="lb-kpi-text">
        <span className="stat-label">{label}</span>
        <strong><Count value={value} /><small>{unit}</small></strong>
        {prev ? <Delta now={now} prev={prev} upIsGood={upIsGood} label={`${versus}보다`} /> : <span className="stat-delta flat">{versus} 자료 없음</span>}
      </span>
      {live && gain > 0 && <span key={value} className="lb-gain">+{n(gain)}{unit}</span>}
      <span className="lb-kpi-spark"><Sparkline values={spark} height={44} color={hero ? '#e8b08c' : undefined} /></span>
    </>
  )
  const cls = `lb-card lb-kpi${hero ? ' is-hero' : ''}`
  return to ? <Link to={to} className={cls}>{body}</Link> : <div className={cls}>{body}</div>
}

/** 부드러운 선 (값보다 위아래로 튀지 않게 가로 방향으로만 휨) */
const curve = (p: [number, number][]) =>
  p.map(([x, y], i) => (i === 0 ? `M${x},${y}` : `C${(p[i - 1][0] + x) / 2},${p[i - 1][1]} ${(p[i - 1][0] + x) / 2},${y} ${x},${y}`)).join('')
/** 축 맨 위 값: 1·2·4·6·8 × 10^n */
function top(v: number) {
  const p = 10 ** Math.floor(Math.log10(Math.max(1, v)))
  return [1, 2, 4, 6, 8, 10].map((m) => m * p).find((x) => x >= v) ?? v
}

/** 시간대별 결제 금액(위)과 주문 수(아래). 단위가 달라 축을 겹치지 않고 위아래로 나눔 */
function HourChart({ hours, prev, until, live, prevName }: { hours: BoardHour[]; prev: BoardHour[]; until: number; live: boolean; prevName: string }) {
  const [ref, width] = useWidth<HTMLDivElement>()
  const [hover, setHover] = useState<number | null>(null)
  // 하루 재생: 0시부터 한 시간씩 그려 나감 (null = 다 보임)
  const [play, setPlay] = useState<number | null>(null)
  useEffect(() => {
    if (play == null) return
    const t = setTimeout(() => setPlay(play >= until ? null : play + 1), play >= until ? 1200 : 260)
    return () => clearTimeout(t)
  }, [play, until])
  const soFar = hours.filter((r) => play != null && r.hour <= play)
  const L = 52, R = 14, T = 12, AH = 196, GAP = 30, BH = 70, H = T + AH + GAP + BH + 24
  const band = (width - L - R) / 24
  const cx = (h: number) => L + band * h + band / 2
  const at = (rows: BoardHour[], h: number) => rows.find((r) => r.hour === h)
  const maxA = top(Math.max(10_000, ...hours.map((r) => r.amount), ...prev.map((r) => r.amount)))
  const maxC = top(Math.max(1, ...hours.map((r) => r.count)))
  const y = (v: number) => T + AH * (1 - v / maxA)
  const base = T + AH + GAP + BH
  const pts = HOURS.filter((h) => h <= until).map((h): [number, number] => [cx(h), y(at(hours, h)?.amount ?? 0)])
  const line = curve(pts)
  const old = curve(HOURS.map((h): [number, number] => [cx(h), y(at(prev, h)?.amount ?? 0)]))
  const last = pts[pts.length - 1]
  const step = band < 26 ? 4 : 2
  const h = hover == null ? null : at(hours, hover)
  return (
    <div className="viz" ref={ref}>
      <div className="viz-legend small">
        <span><i className="line" style={{ background: SERIES.s1 }} />결제 금액</span>
        <span><i className="line" style={{ background: OUTSIDE }} />{prevName} 결제 금액</span>
        <span><i style={{ background: SERIES.s2 }} />결제 주문 수</span>
        <span className="lb-play">
          {play != null && <b>{play}시까지 {won(soFar.reduce((a, r) => a + r.amount, 0))} · {n(soFar.reduce((a, r) => a + r.count, 0))}건</b>}
          <button type="button" className="line-btn" onClick={() => (setHover(null), setPlay(play == null ? 0 : null))}>{play == null ? '▶ 하루 재생' : '■ 멈춤'}</button>
        </span>
      </div>
      <svg width={width} height={H} role="img" aria-label="시간대별 결제 금액과 결제 주문 수" onMouseLeave={() => setHover(null)}>
        <defs>
          <linearGradient id="lb-area" x1="0" x2="0" y1="0" y2="1">
            <stop offset="0" stopColor={SERIES.s1} stopOpacity="0.28" /><stop offset="1" stopColor={SERIES.s1} stopOpacity="0" />
          </linearGradient>
          <clipPath id="lb-clip"><rect className={play == null ? undefined : 'lb-clip'} x="0" y="0" height={H} style={{ width: play == null ? width : cx(play) + 1 }} /></clipPath>
        </defs>
        {[0, 0.5, 1].map((r) => (
          <g key={r}>
            <line x1={L} x2={width - R} y1={y(maxA * r)} y2={y(maxA * r)} stroke={r ? SERIES.grid : SERIES.axis} />
            <text x={L - 8} y={y(maxA * r)} dy="0.32em" textAnchor="end" className="viz-tick">{fmtAxis(maxA * r)}</text>
          </g>
        ))}
        <line x1={L} x2={width - R} y1={base} y2={base} stroke={SERIES.axis} />
        <text x={L - 8} y={base - BH} dy="0.32em" textAnchor="end" className="viz-tick">{n(maxC)}건</text>
        {hover != null && <rect x={L + band * hover} y={T} width={band} height={base - T} fill="#f6f3ef" />}
        {prev.length > 0 && <path d={old} fill="none" stroke={OUTSIDE} strokeWidth={2} />}
        <g clipPath="url(#lb-clip)">
        <path className="lb-fade" d={`${line}L${last[0]},${T + AH}L${pts[0][0]},${T + AH}Z`} fill="url(#lb-area)" />
        <path className="lb-draw" pathLength={1} d={line} fill="none" stroke={SERIES.s1} strokeWidth={2.5} strokeLinecap="round" />
        </g>
        {HOURS.map((k) => {
          const c = at(hours, k)?.count ?? 0
          const bh = (c / maxC) * BH, bw = Math.min(20, band - 3)
          return c > 0 && (play == null || k <= play) && (
            <rect key={k} className="lb-grow" style={{ animationDelay: play == null ? `${k * 25}ms` : '0ms', transformOrigin: `0 ${base}px` }}
              x={cx(k) - bw / 2} y={base - bh} width={bw} height={bh} rx={Math.min(4, bh / 2)} fill={SERIES.s2} />
          )
        })}
        {HOURS.filter((k) => k % step === 0).map((k) => <text key={k} x={cx(k)} y={H - 6} textAnchor="middle" className="viz-tick">{String(k).padStart(2, '0')}</text>)}
        {play != null && <circle className="lb-head-dot" r={6} fill={SERIES.s1} stroke="#fff" strokeWidth={2} style={{ transform: `translate(${cx(play)}px, ${pts[Math.min(play, until)][1]}px)` }} />}
        {live && play == null && hover == null && (
          <g><circle className="lb-ping" cx={last[0]} cy={last[1]} r={5} fill={SERIES.s1} /><circle cx={last[0]} cy={last[1]} r={5} fill={SERIES.s1} stroke="#fff" strokeWidth={2} /></g>
        )}
        {hover != null && (
          <g>
            <line x1={cx(hover)} x2={cx(hover)} y1={T} y2={base} stroke="#8b8680" strokeDasharray="3 3" />
            {hover <= until && <circle cx={cx(hover)} cy={y(h?.amount ?? 0)} r={5} fill={SERIES.s1} stroke="#fff" strokeWidth={2} />}
          </g>
        )}
        {HOURS.map((k) => <rect key={k} x={L + band * k} y={T} width={band} height={base - T} fill="transparent" onMouseEnter={() => play == null && setHover(k)} onClick={() => play == null && setHover(k)} />)}
      </svg>
      {hover != null && (
        <div className="viz-tip" style={cx(hover) < width / 2 ? { left: cx(hover) + 14, top: T } : { left: cx(hover) - 14, top: T, transform: 'translateX(-100%)' }}>
          <b>{hover}시</b>
          {hover > until ? <div className="muted">아직 지나지 않은 시간</div> : <><div>결제 금액 {won(h?.amount ?? 0)}</div><div>결제 주문 {n(h?.count ?? 0)}건</div></>}
          <div className="muted">{prevName} {won(at(prev, hover)?.amount ?? 0)}</div>
        </div>
      )}
    </div>
  )
}

type Slice = { name: string; value: number; color: string; to?: string }
/** 도넛 + 이름·값·비율 목록 (색만으로 구분하지 않게) */
function Donut({ slices, center, sub, format, label }: { slices: Slice[]; center: ReactNode; sub: string; format: (v: number) => string; label: string }) {
  const [on, setOn] = useState<string | null>(null)
  const total = slices.reduce((a, s) => a + s.value, 0)
  if (!total) return <p className="lb-none">이날 자료가 없습니다.</p>
  const R = 60, C = 2 * Math.PI * R
  const starts = slices.map((_, i) => slices.slice(0, i).reduce((a, s) => a + s.value, 0) / total)
  return (
    <div className="lb-donut">
      <div className="lb-donut-ring">
        <svg viewBox="0 0 160 160" role="img" aria-label={label}>
          <circle cx="80" cy="80" r={R} fill="none" stroke="#f1ede7" strokeWidth="20" />
          <g className="lb-spin">
            {slices.map((s, i) => {
              const len = (s.value / total) * C
              return s.value > 0 && (
                <circle key={s.name} cx="80" cy="80" r={R} fill="none" stroke={s.color} strokeWidth={on === s.name ? 25 : 20} opacity={on && on !== s.name ? 0.35 : 1}
                  strokeDasharray={`${Math.max(1, len - (len < C ? 2 : 0))} ${C}`} strokeDashoffset={-starts[i] * C} transform="rotate(-90 80 80)"
                  onMouseEnter={() => setOn(s.name)} onMouseLeave={() => setOn(null)}>
                  <title>{`${s.name} ${format(s.value)}`}</title>
                </circle>
              )
            })}
          </g>
        </svg>
        <div className="lb-donut-mid"><strong>{center}</strong><span>{sub}</span></div>
      </div>
      <ul>
        {slices.map((s) => (
          <li key={s.name} className={on === s.name ? 'on' : undefined} onMouseEnter={() => setOn(s.name)} onMouseLeave={() => setOn(null)}>
            <i style={{ background: s.color }} />
            <span>{s.to ? <Link to={s.to}>{s.name}</Link> : s.name}</span>
            <b>{format(s.value)}</b>
            <em>{rate((s.value / total) * 100)}</em>
          </li>
        ))}
      </ul>
    </div>
  )
}

const ACT: Record<string, { text: string; icon: Parameters<typeof Icon>[0]['name']; tone: string }> = {
  상품준비중: { text: '결제 완료', icon: 'card', tone: 'blue' },
  배송중: { text: '발송', icon: 'truck', tone: 'blue' },
  배송완료: { text: '배송 완료', icon: 'box', tone: 'green' },
  구매확정: { text: '구매 확정', icon: 'star', tone: 'green' },
  주문취소: { text: '주문 취소', icon: 'return', tone: 'red' },
}

function ActivityLog({ rows, live }: { rows: Board['activity']; live: boolean }) {
  return (
    <div className="lb-card lb-log">
      <h3>활동 로그 {live && <span className="lb-live">LIVE</span>}</h3>
      {rows.length === 0 ? <p className="lb-none">이날 활동이 없습니다.</p> : (
        <ul tabIndex={0} aria-label="활동 로그">
          {rows.map((a) => {
            const k = a.kind === '주문상태' ? ACT[a.status] ?? { text: a.status, icon: 'order' as const, tone: 'grey' }
              : { text: `${a.claimType ?? '취소·교환·반품'} ${a.status}`, icon: 'return' as const, tone: a.status === '거절' ? 'red' : 'amber' }
            return (
              <li key={a.id}>
                <span className={`lb-log-icon chip-${k.tone}`}><Icon name={k.icon} size={16} /></span>
                <span><b>{k.text}</b><Link to={`/admin/orders/${a.orderNo}`}>{a.orderNo}</Link> <small>{won(a.amount)} · {a.actor}</small></span>
                <time>{a.at.slice(11, 19)}</time>
              </li>
            )
          })}
        </ul>
      )}
    </div>
  )
}

/** 현황판 숫자에서 규칙으로 뽑은 문장 (많아야 4개) */
function insights(b: Board, versus: string) {
  const out: { icon: Parameters<typeof Icon>[0]['name']; warn?: boolean; title: string; text: string }[] = []
  const { now, prev } = b
  if (now.payAmount && prev.payAmount) {
    const r = (now.payAmount - prev.payAmount) / prev.payAmount
    const how = Math.abs(r) < 0.0005 ? '같습니다' : now.payAmount / prev.payAmount >= 10 ? `${n(Math.round(now.payAmount / prev.payAmount))}배입니다` : `${rate(Math.abs(r) * 100)} ${r > 0 ? '늘었습니다' : '줄었습니다'}`
    out.push({ icon: 'spark', title: `결제 금액이 ${versus}보다 ${how}`.replace('보다 같습니다', '와 같습니다'), text: `${wonShort(prev.payAmount)} → ${wonShort(now.payAmount)}` })
  }
  const peak = b.hours.reduce<BoardHour | null>((a, h) => (h.amount > (a?.amount ?? 0) ? h : a), null)
  if (peak) out.push({ icon: 'clock', title: `${peak.hour}시에 결제가 가장 많았습니다`, text: `${n(peak.count)}건 · ${wonShort(peak.amount)}, 하루의 ${rate((peak.amount / now.payAmount) * 100)}` })
  const all = b.statuses.reduce((a, s) => a + s.count, 0), off = b.statuses.find((s) => s.status === '주문취소')?.count ?? 0
  if (all && off / all >= 0.2) out.push({ icon: 'alert', warn: true, title: `이날 주문의 ${rate((off / all) * 100)}가 취소됐습니다`, text: `${n(all)}건 중 ${n(off)}건 (입금 기한이 지난 주문 포함)` })
  const cat = b.categories[0], sum = b.categories.reduce((a, c) => a + c.amount, 0)
  if (cat) out.push({ icon: 'tag', title: `${cat.name} 비중이 가장 큽니다`, text: `상품 결제의 ${rate((cat.amount / sum) * 100)} · 1위 상품 ${b.products[0]?.productName ?? '-'}` })
  return out
}

/** 하루 현황판: 오늘(30초마다 새로고침)이나 고른 날. 오늘 결제가 없으면 처음 한 번 마지막 결제일을 보여 줌 */
export default function LiveBoard({ today, version }: { today: string; version: number }) {
  const [picked, setPicked] = useState<string | null>(null)
  const [moved, setMoved] = useState(false)
  const [auto, setAuto] = useState(true)
  const [b, setB] = useState<Board | null>(null)
  const [error, setError] = useState<string | null>(null)
  const day = picked ?? today
  const live = day === today

  useEffect(() => {
    let stop = false, touched = Date.now()
    const touch = () => { touched = Date.now() }
    const load = () => fetchBoard(day)
      .then((r) => {
        if (stop) return
        if (picked === null && r.now.payCount === 0 && r.lastPaidDate && r.lastPaidDate < today) {
          setMoved(true)
          setPicked(r.lastPaidDate)
          return
        }
        setB(r)
        setError(null)
      })
      .catch((e) => !stop && setError(msg(e)))
    load()
    if (!live || !auto) return () => { stop = true }
    window.addEventListener('pointermove', touch)
    window.addEventListener('keydown', touch)
    const t = setInterval(() => { if (!document.hidden && Date.now() - touched < IDLE) load() }, EVERY)
    return () => {
      stop = true
      clearInterval(t)
      window.removeEventListener('pointermove', touch)
      window.removeEventListener('keydown', touch)
    }
  }, [day, picked, today, live, auto, version])

  const go = (d: string) => { setMoved(false); setPicked(d) }
  const versus = live ? '어제 같은 시각' : '전날'
  const last = b?.lastPaidDate
  const hourOf = (k: 'amount' | 'count' | 'logins') => HOURS.filter((h) => !b || b.date !== today || h <= Number(b.asOf.slice(11, 13))).map((h) => b?.hours.find((r) => r.hour === h)?.[k] ?? 0)
  const aov = (s: Board['now']) => (s.payCount ? s.payAmount / s.payCount : 0)
  const max = Math.max(1, ...(b?.products ?? []).map((p) => p.amount))
  const st = new Map(b?.statuses.map((s) => [s.status, s.count]))
  const flow: Slice[] = b ? [
    ...['주문접수', '상품준비중', '배송중', '배송완료', '구매확정'].map((name, i) => ({ name, value: st.get(name) ?? 0, color: ORDINAL[i], to: orders(name, day) })),
    { name: '주문취소', value: st.get('주문취소') ?? 0, color: OUTSIDE, to: orders('주문취소', day) },
  ].filter((s) => s.value > 0) : []
  const logins = hourOf('logins')
  const tips = b ? insights(b, versus) : []

  return (
    <section className="lb" aria-label="하루 현황판">
      <div className="lb-head">
        <div className="lb-seg" role="group" aria-label="볼 날짜">
          <button type="button" className={live ? 'on' : ''} onClick={() => go(today)}>오늘</button>
          <button type="button" className={day === addDays(today, -1) ? 'on' : ''} onClick={() => go(addDays(today, -1))}>어제</button>
          {last && last < addDays(today, -1) && <button type="button" className={day === last ? 'on' : ''} onClick={() => go(last)}>마지막 결제일</button>}
        </div>
        <input type="date" value={day} max={today} aria-label="현황판 날짜" onChange={(e) => e.target.value && go(e.target.value)} />
        {live && (
          <button type="button" className={`lb-auto${auto ? ' on' : ''}`} aria-pressed={auto} onClick={() => setAuto((v) => !v)}>
            <i />{auto ? '실시간 · 30초마다' : '자동 새로고침 꺼짐'}
            {auto && b && <span key={b.asOf} className="lb-auto-bar" aria-hidden="true" />}
          </button>
        )}
        {moved && <span className="muted small">오늘은 아직 결제가 없어 마지막 결제일({day})을 보여 줍니다.</span>}
      </div>
      {error && <p className="error">{error}</p>}
      {!b ? !error && <Loading /> : (
        <div className="lb-grid" key={b.date}>
          <Kpi hero icon="coin" label="결제 금액" value={b.now.payAmount} unit="원" now={b.now.payAmount} prev={b.prev.payAmount} versus={versus} live={live} spark={hourOf('amount')} to={orders('전체', b.date, 'paid')} />
          <Kpi icon="order" label="결제 주문" value={b.now.payCount} unit="건" now={b.now.payCount} prev={b.prev.payCount} versus={versus} live={live} spark={hourOf('count')} to={orders('전체', b.date, 'paid')} />
          <Kpi icon="stack" label="객단가" value={aov(b.now)} unit="원" now={aov(b.now)} prev={aov(b.prev)} versus={versus}
            spark={b.hours.filter((h) => h.count > 0).map((h) => h.amount / h.count)} />
          <Kpi icon="return" label="환불 금액" value={b.now.refundAmount} unit="원" now={b.now.refundAmount} prev={b.prev.refundAmount} upIsGood={false} versus={versus} spark={[]} />

          <div className="lb-card lb-w6">
            <h3>시간대별 결제</h3>
            <HourChart hours={b.hours} prev={b.prevHours} live={b.date === today} until={b.date === today ? Number(b.asOf.slice(11, 13)) : 23} prevName={b.date === today ? '어제' : '전날'} />
          </div>
          <div className="lb-card lb-w3">
            <h3>이날 주문의 지금 상태</h3>
            <Donut slices={flow} center={<><Count value={flow.reduce((a, s) => a + s.value, 0)} />건</>} sub="들어온 주문" format={(v) => `${n(v)}건`} label="이날 주문의 지금 상태" />
          </div>
          <ActivityLog rows={b.activity} live={b.date === today && auto} />

          <div className="lb-card lb-w4">
            <h3>판매 구성 <span className="muted small">상품 결제 금액 · 취소 전</span></h3>
            <Donut slices={b.categories.map((c) => ({ name: c.name, value: c.amount, color: CATEGORY_COLORS[c.name] ?? OUTSIDE }))}
              center={wonShort(b.categories.reduce((a, c) => a + c.amount, 0))} sub="합계" format={wonShort} label="대분류별 상품 결제 금액" />
          </div>
          <div className="lb-card lb-w4">
            <h3>많이 팔린 상품 TOP 5</h3>
            {b.products.length === 0 ? <p className="lb-none">이날 팔린 상품이 없습니다.</p> : (
              <ol className="lb-top">
                {b.products.map((p, i) => (
                  <li key={p.productId}>
                    <em>{i + 1}</em>
                    {p.mainImage ? <img src={p.mainImage} alt="" loading="lazy" /> : <span className="dash-noimg" />}
                    <span className="lb-top-name">
                      <Link to={`/admin/products/${p.productId}`}>{p.productName}</Link>
                      <span className="lb-top-track"><i className="lb-wide" style={{ width: `${(p.amount / max) * 100}%`, animationDelay: `${i * 80}ms` }} /></span>
                    </span>
                    <span className="lb-top-val"><b>{wonShort(p.amount)}</b><small>{n(p.qty)}개</small></span>
                  </li>
                ))}
              </ol>
            )}
          </div>
          <div className="lb-card lb-w4 lb-tips">
            <h3>이날의 요약 <span className="muted small">숫자에서 자동으로 뽑음</span></h3>
            {tips.length === 0 && <p className="lb-none">아직 요약할 결제가 없습니다.</p>}
            <ul>
              {tips.map((t) => (
                <li key={t.title}><span className={`lb-log-icon chip-${t.warn ? 'red' : 'blue'}`}><Icon name={t.icon} size={16} /></span><span><b>{t.title}</b><small>{t.text}</small></span></li>
              ))}
            </ul>
            <div className="lb-login">
              <span><small>로그인 회원이 가장 많은 시간</small><b>{Math.max(...logins) ? `${logins.indexOf(Math.max(...logins))}시 · ${n(Math.max(...logins))}명` : '-'}</b></span>
              <Sparkline values={logins} height={40} />
            </div>
          </div>
        </div>
      )}
    </section>
  )
}
