import { useCallback, useEffect, useMemo, useState } from 'react'
import { Link } from 'react-router-dom'
import {
  addDays, daysBetween, fetchCart, fetchInsights, fetchOverview, fetchProfit, fetchSales, fetchStock, refreshStats, ymd,
  type Cart, type Insights, type Overview, type ProfitPage, type Sales, type Stock,
} from '../api/adminStats'
import { when } from '../api/orders'
import { msg, n, won, wonShort } from './adminFormat'
import { ORDINAL, OUTSIDE, SERIES } from './chartColors'
import { BarList, ColumnChart, SegmentBar, StackedColumns as Stacked, Stat } from './statsCharts'
import { useAdmin } from './useAdmin'

/** 운영 이상 종류 → 설명 · 가서 처리할 화면. info = 참고만 (고객 쪽 실패라 관리자가 할 일이 없음 → 회색, 아래로) */
const ALERTS: Record<string, { text: string; to?: string; info?: boolean; hint?: string }> = {
  관리자낯선곳로그인: { text: '24시간 안에 관리자가 90일간 안 쓰던 IP 대역에서 로그인', to: '/admin/logs?type=%EB%A1%9C%EA%B7%B8%EC%9D%B8&q=%EB%82%AF%EC%84%A0IP' },
  관리자기록어긋남: { text: '작업 기록이 고쳐졌거나 지워졌거나, 봉인이 밀려 있음', to: '/admin/logs' },
  결제승인응답없음: { text: '카드사 응답이 10분 넘게 없음', to: '/admin/payments?tab=recon' },
  결제실패: { text: '하루 안 결제 실패 (카드 거절 등)', info: true },
  PG알림처리실패: { text: '결제사 알림 처리 실패', to: '/admin/payments?tab=webhooks' },
  환불지연: { text: '환불이 3일 넘게 안 끝났거나 실패', to: '/admin/orders?view=환불지연' },
  배송누락: { text: '결제됐는데 배송이 안 만들어짐', to: '/admin/orders?view=발송대기' },
  출고지연: { text: '발송 약속일이 지났는데 안 보냄', to: '/admin/orders?view=발송지연' },
  클레임접수지연: { text: '반품·교환 신청을 2일 넘게 안 봄', to: '/admin/orders?view=반품교환' },
  회수기한초과: { text: '회수 기한이 지났는데 물건이 안 옴', to: '/admin/orders?view=반품교환' },
  계좌인증실패: { text: '하루 안 환불 계좌 인증 실패 (고객이 번호를 틀림 등)', info: true },
  통계갱신지연: { text: '통계 새로 고침이 2시간 넘게 안 됨', hint: "위 '지금 새로 고침'" },
  알림결과미확정: { text: '알림 발송 결과가 30분 넘게 안 옴', to: '/admin/notifications?status=접수' },
  알림최종실패: { text: '다시 보내도 실패한 알림', to: '/admin/notifications?status=실패' },
}

const RANGES = [7, 30, 90] as const
/** 주문 목록 바로 가기 (탭 + 날짜 범위 + 날짜 기준: 숫자를 센 기준과 같게 — 결제 숫자는 결제일, 취소 신청은 신청일 …) */
const ordersLink = (view: string, from?: string, to?: string, by: 'ordered' | 'paid' | 'cancel' | 'claim' | 'shipped' | 'delivered' = 'ordered') =>
  `/admin/orders?${new URLSearchParams({ view, ...(from ? { from } : {}), ...(to ? { to } : {}), ...(from && by !== 'ordered' ? { by } : {}) })}`
const md = (s: string) => s.slice(5).replace('-', '.')
const pct = (a: number, b: number) => (b ? `${((a / b) * 100).toFixed(1)}%` : '-')

/** 관리자 첫 화면: 오늘 숫자(지금) + 운영 확인 + 기간 통계(1시간마다 새로 고침한 요약 표) + 손익(권한 있을 때) */
export default function AdminDashboardPage() {
  const { admin } = useAdmin()
  const canRefresh = admin?.menus.통계 === '처리'
  const canProfit = !!admin?.menus.손익통계
  const [today] = useState(() => ymd(new Date()))
  const [range, setRange] = useState<{ from: string; to: string }>(() => ({ from: addDays(today, -29), to: today }))
  const [sort, setSort] = useState<'amount' | 'qty'>('amount')
  const [ov, setOv] = useState<Overview | null>(null)
  const [sales, setSales] = useState<Sales | null>(null)
  const [cart, setCart] = useState<Cart | null>(null)
  const [profit, setProfit] = useState<ProfitPage | null>(null)
  const [ins, setIns] = useState<Insights | null>(null)
  const [stock, setStock] = useState<Stock | null>(null)
  const [error, setError] = useState<string | null>(null)
  const [busy, setBusy] = useState(false)
  const [version, setVersion] = useState(0)

  useEffect(() => {
    let stop = false
    fetchOverview().then((o) => !stop && setOv(o)).catch((e) => !stop && setError(msg(e)))
    return () => { stop = true }
  }, [version])

  useEffect(() => {
    let stop = false
    Promise.all([
      fetchSales(range.from, range.to, sort),
      fetchCart(range.from, range.to),
      canProfit ? fetchProfit(range.from, range.to) : Promise.resolve(null),
      fetchInsights(range.from, range.to),
      fetchStock(range.from, range.to),
    ])
      .then(([s, c, p, i, k]) => { if (!stop) { setSales(s); setCart(c); setProfit(p); setIns(i); setStock(k); setError(null) } })
      .catch((e) => !stop && setError(msg(e)))
    return () => { stop = true }
  }, [range, sort, canProfit, version])

  const refresh = useCallback(() => {
    setBusy(true)
    refreshStats()
      .then(() => setVersion((v) => v + 1))
      .catch((e) => setError(msg(e)))
      .finally(() => setBusy(false))
  }, [])

  const days = Math.round((Date.parse(range.to) - Date.parse(range.from)) / 86_400_000) + 1
  const pick = (d: number) => setRange({ from: addDays(today, -(d - 1)), to: today })

  return (
    <>
      <div className="dash-head">
        <h1 className="admin-title">대시보드</h1>
        {ov && (
          <p className="muted small">
            오늘 숫자는 지금 기준 · 기간 통계는 {ov.refresh.dataAsOf ? when(ov.refresh.dataAsOf) : '아직 없음'} 기준 (1시간마다 새로 고침)
          </p>
        )}
        {canRefresh && (
          <button type="button" className="line-btn" disabled={busy} onClick={refresh}>
            {busy ? '새로 고치는 중…' : '지금 새로 고침'}
          </button>
        )}
      </div>
      {error && <p className="error">{error}</p>}
      {ov && (ov.refresh.delayedYn === 'Y' || ov.refresh.showingOldYn === 'Y') && (
        <p className="dash-warn small">
          ⚠ 기간 통계가 늦었습니다{ov.refresh.lastRunStatus === '실패' ? ` (마지막 새로 고침 실패: ${ov.refresh.lastErrorCode ?? '-'})` : ''}. 오늘 숫자는 정확합니다.
        </p>
      )}

      {ov && <TodaySection ov={ov} />}

      <section className="dash-section">
        <div className="dash-section-head">
          <h2>기간 통계</h2>
          <div className="dash-range">
            {RANGES.map((d) => (
              <button key={d} type="button" className={range.to === today && days === d ? 'on' : ''} onClick={() => pick(d)}>
                {d}일
              </button>
            ))}
            <input type="date" value={range.from} max={range.to} aria-label="시작일"
              onChange={(e) => e.target.value && setRange((r) => ({ ...r, from: e.target.value }))} />
            <span className="muted">~</span>
            <input type="date" value={range.to} min={range.from} max={today} aria-label="끝날"
              onChange={(e) => e.target.value && setRange((r) => ({ ...r, to: e.target.value }))} />
          </div>
        </div>
        {!sales ? !error && <p className="muted">불러오는 중…</p> : <SalesSection sales={sales} ins={ins} sort={sort} setSort={setSort} today={today} />}
      </section>

      {ins && <FlowSection ins={ins} />}
      {ins && <CustomerSection ins={ins} />}

      {stock && <StockSection stock={stock} />}
      {cart && <CartSection cart={cart} />}
      {profit && <ProfitSection page={profit} />}
    </>
  )
}

function TodaySection({ ov }: { ov: Overview }) {
  const t = ov.today
  // 처리할 것 먼저, 참고는 뒤로 (머리 숫자는 처리할 것만)
  const alerts = ov.alerts.filter((a) => a.alertCount > 0)
    .sort((a, b) => Number(!!ALERTS[a.alertType]?.info) - Number(!!ALERTS[b.alertType]?.info) || a.sortNo - b.sortNo)
  const todo = alerts.filter((a) => !ALERTS[a.alertType]?.info).length
  const hourly = ov.hourly.map((h) => ({
    key: String(h.hourOfDay),
    label: `${h.hourOfDay}시`,
    value: h.todayCount,
    line: h.avg7days,
    tip: (
      <>
        <b>{h.hourOfDay}시</b>
        <div>오늘 {n(h.todayCount)}건</div>
        <div className="muted">지난 7일 평균 {h.avg7days.toFixed(1)}건</div>
      </>
    ),
  }))
  return (
    <section className="dash-section">
      <div className="dash-section-head">
        <h2>오늘 <span className="muted small">{t.baseDate}</span></h2>
      </div>
      <div className="dash-today">
        <Stat hero label="오늘 순매출" value={won(t.netSales)} sub={`결제 ${won(t.payAmount)} − 환불 ${won(t.refundAmount)}`}
          to={ordersLink('전체', t.baseDate, t.baseDate, 'paid')} />
        <div className="stat-grid">
          <Stat label="결제 주문" value={`${n(t.payCount)}건`} to={ordersLink('전체', t.baseDate, t.baseDate, 'paid')} />
          <Stat label="취소 신청" value={`${n(t.cancelRequests)}건`} sub="신청 수 기준" to={ordersLink('전체', t.baseDate, t.baseDate, 'cancel')} />
          <Stat label="반품 · 교환 신청" value={`${n(t.returnRequests)} · ${n(t.exchangeRequests)}건`} sub="신청 수 기준" to={ordersLink('전체', t.baseDate, t.baseDate, 'claim')} />
          <Stat label="발송 · 배송완료" value={`${n(t.shippedCount)} · ${n(t.deliveredCount)}건`} sub="상자 수 기준" to={ordersLink('전체', t.baseDate, t.baseDate, 'shipped')} />
          <Stat label="배송 문제 (새로 · 열림)" value={`${n(t.newProblems)} · ${n(t.openProblems)}건`} to="/admin/delivery-problems"
            sub={t.overdueProblems > 0 ? `처리 기한 지남 ${n(t.overdueProblems)}건` : undefined} warn={t.overdueProblems > 0} />
        </div>
      </div>
      <div className="dash-cols">
        <div className="dash-card">
          <h3>운영 확인 {todo > 0 && <span className="admin-status hot">{todo}</span>}</h3>
          {alerts.length === 0 ? (
            <p className="ok small">✓ 확인할 일이 없습니다.</p>
          ) : (
            <ul className="dash-alerts">
              {alerts.map((a) => {
                const info = ALERTS[a.alertType] ?? { text: a.alertType }
                return (
                  <li key={a.alertType} className={info.info ? 'info' : undefined}>
                    <span className="dash-alert-icon" aria-hidden>{info.info ? 'i' : '!'}</span>
                    <span>
                      <b>{a.alertType}</b> {n(a.alertCount)}건
                      <span className="muted small"> · {info.text}{a.oldestAt ? ` · 가장 오래된 것 ${when(a.oldestAt, false)}` : ''}</span>
                    </span>
                    {info.to ? <Link className="small" to={info.to}>처리하러 가기 →</Link>
                      : <span className="muted small">{info.info ? '참고' : info.hint ?? ''}</span>}
                  </li>
                )
              })}
            </ul>
          )}
        </div>
        <div className="dash-card">
          <h3>시간대별 결제</h3>
          <ColumnChart points={hourly} height={180} legend={['오늘', '지난 7일 평균']} format={(v) => String(v)}
            ariaLabel="오늘 시간대별 결제 건수와 지난 7일 평균" linkOf={(p) => (p.value > 0 ? ordersLink('전체', t.baseDate, t.baseDate, 'paid') : null)} />
        </div>
      </div>
    </section>
  )
}

/** 날짜별 값 배열 (판매 없는 날 0) */
function series<T>(days: string[], rows: T[], dateOf: (r: T) => string, val: (r: T) => number) {
  const m = new Map(rows.map((r) => [dateOf(r), val(r)]))
  return days.map((d) => m.get(d) ?? 0)
}
/** 31일 넘는 기간 추세선은 7일 평균으로 덜 들쭉날쭉하게 (마지막 덜 찬 주도 하루 평균이라 끝이 꺼지지 않음) */
function smooth(v: number[]) {
  if (v.length <= 31) return v
  const out: number[] = []
  for (let i = v.length; i > 0; i -= 7) {
    const w = v.slice(Math.max(0, i - 7), i)
    out.unshift(w.reduce((a, b) => a + b, 0) / w.length)
  }
  return out
}

function SalesSection({ sales, ins, sort, setSort, today }: { sales: Sales; ins: Insights | null; sort: 'amount' | 'qty'; setSort: (s: 'amount' | 'qty') => void; today: string }) {
  const byDate = useMemo(() => new Map(sales.daily.map((d) => [d.salesDate, d])), [sales])
  const joins = useMemo(() => new Map(sales.members.map((d) => [d.actDate, d])), [sales])
  const all = daysBetween(sales.period.from, sales.period.to)
  const sum = sales.daily.reduce(
    (s, d) => ({ net: s.net + d.netSales, pay: s.pay + d.payAmount, refund: s.refund + d.refundAmount, cnt: s.cnt + d.payCount, ord: s.ord + d.orderCount, disc: s.disc + d.discountAmount }),
    { net: 0, pay: 0, refund: 0, cnt: 0, ord: 0, disc: 0 },
  )
  const joinSum = sales.members.reduce((s, d) => s + d.joinCount, 0)
  // 바로 앞 같은 길이 기간 (비교)
  const prevDays = ins ? daysBetween(ins.prevPeriod.from, ins.prevPeriod.to) : []
  const prevNet = ins ? series(prevDays, ins.prevDaily, (d) => d.salesDate, (d) => d.netSales) : []
  const prev = (ins?.prevDaily ?? []).reduce(
    (s, d) => ({ net: s.net + d.netSales, pay: s.pay + d.payAmount, cnt: s.cnt + d.payCount, disc: s.disc + d.discountAmount }),
    { net: 0, pay: 0, cnt: 0, disc: 0 },
  )
  const prevJoin = (ins?.prevMembers ?? []).reduce((s, d) => s + d.joinCount, 0)
  // 추세선: 오늘은 아직 하루가 안 끝나 값이 작으니 빼고 그림 (끝이 꺼져 보이지 않게)
  const done = all[all.length - 1] === today ? all.slice(0, -1) : all
  const sp = {
    net: smooth(series(done, sales.daily, (d) => d.salesDate, (d) => d.netSales)),
    cnt: smooth(series(done, sales.daily, (d) => d.salesDate, (d) => d.payCount)),
    disc: smooth(series(done, sales.daily, (d) => d.salesDate, (d) => d.discountAmount)),
    join: smooth(series(done, sales.members, (d) => d.actDate, (d) => d.joinCount)),
    aov: smooth(series(done, sales.daily, (d) => d.salesDate, (d) => (d.payCount ? d.payAmount / d.payCount : 0))),
  }
  const hasPrev = !!ins && prev.pay > 0
  const points = all.map((day, i) => {
    const d = byDate.get(day)
    return {
      key: day,
      label: md(day),
      value: d?.netSales ?? 0,
      line: hasPrev ? prevNet[i] : undefined,
      tip: (
        <>
          <b>{day}</b>
          <div>순매출 {won(d?.netSales ?? 0)}</div>
          {hasPrev && <div className="muted">지난 기간 같은 순서 날({prevDays[i]}) {won(prevNet[i])}</div>}
          <div className="muted">결제 {won(d?.payAmount ?? 0)} · 환불 {won(d?.refundAmount ?? 0)}</div>
          <div className="muted">결제 주문 {n(d?.payCount ?? 0)}건 · 가입 {n(joins.get(day)?.joinCount ?? 0)}명</div>
        </>
      ),
    }
  })
  const topVal = Math.max(1, ...sales.products.map((p) => (sort === 'qty' ? p.netQty : p.netAmount)))
  const shareRows = (rows: { name: string; net: number; amount: number; refund: number }[]) =>
    rows.map((r) => ({ key: r.name, name: r.name, value: r.net, note: `결제 ${won(r.amount)} · 환불 ${won(r.refund)}` }))

  return (
    <>
      <div className="stat-grid five">
        <Stat label="순매출" value={wonShort(sum.net)} sub={`환불 ${wonShort(sum.refund)}`} spark={sp.net} to={ordersLink('전체', sales.period.from, sales.period.to, 'paid')}
          delta={ins ? { now: sum.net, prev: prev.net } : undefined} />
        <Stat label="결제 주문" value={`${n(sum.cnt)}건`} sub={`주문 접수 ${n(sum.ord)}건 · 결제율 ${pct(sum.cnt, sum.ord)}`} spark={sp.cnt} to={ordersLink('전체', sales.period.from, sales.period.to, 'paid')}
          delta={ins ? { now: sum.cnt, prev: prev.cnt } : undefined} />
        <Stat label="객단가" value={sum.cnt ? won(sum.pay / sum.cnt) : '-'} sub="결제금액 ÷ 결제 주문" spark={sp.aov}
          delta={ins && sum.cnt && prev.cnt ? { now: sum.pay / sum.cnt, prev: prev.pay / prev.cnt } : undefined} />
        <Stat label="할인" value={wonShort(sum.disc)} sub="정가·쿠폰·등급 할인 합" spark={sp.disc} to="/admin/promotions"
          delta={ins ? { now: sum.disc, prev: prev.disc, upIsGood: false } : undefined} />
        <Stat label="새 회원" value={`${n(joinSum)}명`} spark={sp.join} to="/admin/members" delta={ins ? { now: joinSum, prev: prevJoin } : undefined} />
      </div>
      <div className="dash-card">
        <h3>일별 순매출 <span className="muted small">결제 − 환불</span></h3>
        <ColumnChart points={points} format={(v) => (v === 0 ? '0' : wonShort(v).replace('원', ''))} ariaLabel="일별 순매출"
          legend={hasPrev ? ['이번 기간', `지난 기간 (${md(ins!.prevPeriod.from)}~${md(ins!.prevPeriod.to)})`] : undefined}
          linkOf={(p) => ordersLink('전체', p.key, p.key, 'paid')} hint="막대를 누르면 그날 결제된 주문으로 갑니다." />
        <details className="dash-table">
          <summary className="small">표로 보기</summary>
          <table className="admin-table">
            <thead>
              <tr>
                <th>날짜</th><th className="num">결제</th><th className="num">환불</th><th className="num">순매출</th>
                <th className="num">결제 주문</th><th className="num">할인</th><th className="num">배송비</th><th className="num">적립금 사용</th>
              </tr>
            </thead>
            <tbody>
              {[...sales.daily].reverse().map((d) => (
                <tr key={d.salesDate}>
                  <td>{d.salesDate}</td><td className="num">{n(d.payAmount)}</td><td className="num">{n(d.refundAmount)}</td>
                  <td className="num"><b>{n(d.netSales)}</b></td><td className="num">{n(d.payCount)}</td><td className="num">{n(d.discountAmount)}</td>
                  <td className="num">{n(d.shippingFee)}</td><td className="num">{n(d.usedPoint)}</td>
                </tr>
              ))}
              {sales.daily.length === 0 && <tr><td colSpan={8} className="muted">이 기간에 매출이 없습니다.</td></tr>}
            </tbody>
          </table>
        </details>
      </div>
      <div className="dash-cols three">
        <div className="dash-card"><h3>결제수단별</h3><BarList share rows={shareRows(sales.byMethod)} format={wonShort} /></div>
        <div className="dash-card"><h3>판매경로별</h3><BarList share rows={shareRows(sales.byChannel)} format={wonShort} /></div>
        <div className="dash-card">
          <h3>대분류별</h3>
          <BarList rows={sales.byCategory.map((c) => ({ key: c.topCategory, name: c.topCategory, value: c.netAmount, note: `순수량 ${n(c.netQty)}개` }))} format={wonShort} share />
        </div>
      </div>
      <div className="dash-card">
        <div className="dash-card-head">
          <h3>상품 순위 TOP 10</h3>
          <div className="dash-range small">
            <button type="button" className={sort === 'amount' ? 'on' : ''} onClick={() => setSort('amount')}>금액순</button>
            <button type="button" className={sort === 'qty' ? 'on' : ''} onClick={() => setSort('qty')}>수량순</button>
          </div>
        </div>
        {sales.products.length === 0 ? (
          <p className="muted small">이 기간에 팔린 상품이 없습니다.</p>
        ) : (
          <table className="admin-table dash-rank">
            <thead>
              <tr>
                <th>#</th><th>상품</th><th>대분류</th><th className="num">순수량</th><th className="num">순매출</th>
                <th className="num">이익</th><th className="num">취소·반품</th>
              </tr>
            </thead>
            <tbody>
              {sales.products.map((p, i) => (
                <tr key={p.productId}>
                  <td>{i + 1}</td>
                  <td>
                    <Link to={`/admin/products/${p.productId}`} className="dash-prod">
                      {p.mainImage ? <img src={p.mainImage} alt="" loading="lazy" /> : <span className="dash-noimg" />}
                      <span>{p.productName}<span className="muted small"> {p.productCode}</span></span>
                    </Link>
                  </td>
                  <td>{p.topCategory}</td>
                  <td className="num">{n(p.netQty)}</td>
                  <td className="num">
                    <b>{n(p.netAmount)}</b>
                    <span className="dash-cell-track"><span className="dash-cell-bar" style={{ width: `${(Math.max(0, sort === 'qty' ? p.netQty : p.netAmount) / topVal) * 100}%` }} /></span>
                  </td>
                  <td className="num">{n(p.profit)}</td>
                  <td className="num">{p.refundQty ? n(p.refundQty) : '-'}</td>
                </tr>
              ))}
            </tbody>
          </table>
        )}
      </div>
    </>
  )
}

const FLOW = ['주문접수', '상품준비중', '배송중', '배송완료', '구매확정']
const hrs = (sum: number, cnt: number) => (cnt ? sum / cnt : 0)
const hText = (h: number) => (h >= 48 ? `${(h / 24).toFixed(1)}일` : `${h.toFixed(1)}시간`)

/** 주문 흐름 · 배송: 기간 안 주문이 지금 어디까지 왔는지 + 발송·배송 속도 + 택배사별 */
function FlowSection({ ins }: { ins: Insights }) {
  const st = new Map(ins.orderStatus.map((s) => [s.status, s.count]))
  const parts = [
    ...FLOW.map((name, i) => ({ key: name, name, value: st.get(name) ?? 0, color: ORDINAL[i], to: ordersLink(name, ins.period.from, ins.period.to) })),
    { key: '주문취소', name: '주문취소', value: st.get('주문취소') ?? 0, color: OUTSIDE, note: '입금 기한이 지나 취소된 것 포함', to: ordersLink('주문취소', ins.period.from, ins.period.to) },
  ]
  const d = ins.delivery.reduce(
    (a, r) => ({ ship: a.ship + r.shipCount, on: a.on + r.onTimeCount, sh: a.sh + r.shipHours, dlv: a.dlv + r.deliveredCount, dh: a.dh + r.deliveryHours }),
    { ship: 0, on: 0, sh: 0, dlv: 0, dh: 0 },
  )
  const problems = ins.carriers.reduce((a, c) => a + c.problems, 0)
  const days = daysBetween(ins.period.from, ins.period.to)
  const byDay = new Map(ins.delivery.map((r) => [r.statDate, r]))
  const points = days.map((day) => {
    const r = byDay.get(day)
    return {
      key: day, label: md(day), value: r?.shipCount ?? 0, line: r?.deliveredCount ?? 0,
      tip: (
        <>
          <b>{day}</b>
          <div>발송 {n(r?.shipCount ?? 0)}건 · 배송완료 {n(r?.deliveredCount ?? 0)}건</div>
          {r && r.shipCount > 0 && <div className="muted">결제→발송 평균 {hText(hrs(r.shipHours, r.shipCount))}</div>}
          {r && r.deliveredCount > 0 && <div className="muted">발송→도착 평균 {hText(hrs(r.deliveryHours, r.deliveredCount))}</div>}
        </>
      ),
    }
  })
  return (
    <section className="dash-section">
      <div className="dash-section-head"><h2>주문 흐름 · 배송 <span className="muted small">{ins.period.from} ~ {ins.period.to}</span></h2></div>
      <div className="dash-card">
        <h3>이 기간 주문은 지금 어디까지 왔나 <span className="muted small">주문 {n(parts.reduce((a, p) => a + p.value, 0))}건 · 지금 상태 기준</span></h3>
        <SegmentBar parts={parts} format={(v) => `${n(v)}건`} ariaLabel="기간 안 주문의 지금 상태 비율" />
        <p className="viz-hint">단계를 누르면 그 상태의 주문 목록으로 갑니다.</p>
      </div>
      <div className="stat-grid four">
        <Stat label="발송" value={`${n(d.ship)}건`} sub={`배송완료 ${n(d.dlv)}건`} to={ordersLink('전체', ins.period.from, ins.period.to, 'shipped')} />
        <Stat label="결제 → 발송 평균" value={d.ship ? hText(hrs(d.sh, d.ship)) : '-'} sub="결제부터 택배사에 넘길 때까지" />
        <Stat label="발송 → 도착 평균" value={d.dlv ? hText(hrs(d.dh, d.dlv)) : '-'} sub="택배사 넘김부터 배송완료까지" />
        <Stat label="발송 약속 지킴" value={d.ship ? pct(d.on, d.ship) : '-'} sub={`배송 문제 ${n(problems)}건`} warn={d.ship > 0 && d.on / d.ship < 0.95} to={ordersLink('발송지연')} />
      </div>
      <div className="dash-cols wide-left">
        <div className="dash-card">
          <h3>일별 발송 · 배송완료</h3>
          <ColumnChart points={points} legend={['발송', '배송완료']} format={(v) => String(v)} ariaLabel="일별 발송 건수와 배송완료 건수" />
        </div>
        <div className="dash-card">
          <h3>택배사별 <Link className="dash-more" to="/admin/carriers">택배계약 →</Link></h3>
          {ins.carriers.length === 0 ? <p className="muted small">이 기간에 발송이 없습니다.</p> : (
            <table className="admin-table dash-mini">
              <thead><tr><th>택배사</th><th className="num">발송</th><th className="num">도착까지</th><th className="num">약속 지킴</th><th className="num">문제</th></tr></thead>
              <tbody>
                {ins.carriers.map((c) => (
                  <tr key={c.carrierName}>
                    <td>
                      {c.carrierName}
                      <span className="dash-mini-bar" style={{ width: `${(c.shipCount / Math.max(1, ins.carriers[0].shipCount)) * 100}%`, background: SERIES.s1 }} />
                    </td>
                    <td className="num">{n(c.shipCount)}</td>
                    <td className="num">{c.deliveredCount ? hText(hrs(c.deliveryHours, c.deliveredCount)) : '-'}</td>
                    <td className="num">{pct(c.onTimeCount, c.shipCount)}</td>
                    <td className="num">{c.problems ? <Link className="hot-num" to="/admin/delivery-problems?status=">{n(c.problems)}</Link> : '-'}</td>
                  </tr>
                ))}
              </tbody>
            </table>
          )}
        </div>
      </div>
    </section>
  )
}

/** 고객: 달별 처음 산 회원 · 다시 산 회원 (쌓은 막대) + 재구매율 + 회원·비회원 매출 + 등급별 회원 */
function CustomerSection({ ins }: { ins: Insights }) {
  const ms = ins.monthly
  const last = ms[ms.length - 1]
  const before = ms[ms.length - 2]
  const mem = ms.reduce((a, m) => a + m.memberAmount, 0)
  const guest = ms.reduce((a, m) => a + m.guestAmount, 0)
  const ym = (s: string) => `${Number(s.slice(5, 7))}월`
  const open = !!last && last.month.slice(0, 7) === ins.period.to.slice(0, 7) && addDays(ins.period.to, 1).slice(8) !== '01'
  const points = ms.map((m) => ({
    key: m.month, label: ym(m.month), parts: [m.newBuyers, m.returningBuyers],
    tip: (
      <>
        <b>{m.month.slice(0, 7)}</b>
        <div>구매 회원 {n(m.buyers)}명</div>
        <div className="muted">처음 산 회원 {n(m.newBuyers)} · 다시 산 회원 {n(m.returningBuyers)}</div>
        <div className="muted">그 달 2번 이상 산 비율 {m.repeatRate}%</div>
      </>
    ),
  }))
  const gradeTotal = ins.grades.reduce((a, g) => a + g.members, 0)
  return (
    <section className="dash-section">
      <div className="dash-section-head"><h2>고객 <span className="muted small">최근 6달 · 회원 기준</span></h2></div>
      <div className="stat-grid four">
        <Stat label={`${last ? ym(last.month) : '이번 달'} 구매 회원`} value={last ? `${n(last.buyers)}명` : '-'}
          delta={last && before && !open ? { now: last.buyers, prev: before.buyers, label: '지난달 대비' } : undefined}
          sub={open ? `${Number(ins.period.to.slice(8))}일까지 (달이 안 끝나 지난달과 비교 안 함)` : undefined} />
        <Stat label="다시 산 회원 비율" value={last && last.buyers ? pct(last.returningBuyers, last.buyers) : '-'} sub="그 달 산 회원 중 전에도 산 적 있는 회원" />
        <Stat label="한 달에 2번 이상 산 비율" value={last ? `${last.repeatRate}%` : '-'} />
        <Stat label="회원 수" value={`${n(gradeTotal)}명`} sub="정상 · 휴면" to="/admin/members" />
      </div>
      <div className="dash-cols three">
        <div className="dash-card span2">
          <h3>달별 구매 회원</h3>
          {ms.length === 0 ? <p className="muted small">아직 자료가 없습니다.</p> : (
            <Stacked points={points} series={[{ name: '처음 산 회원', color: SERIES.s1 }, { name: '다시 산 회원', color: SERIES.s2 }]}
              format={(v) => String(v)} ariaLabel="달별 처음 산 회원과 다시 산 회원 수" />
          )}
          <details className="dash-table">
            <summary className="small">표로 보기</summary>
            <table className="admin-table">
              <thead><tr><th>달</th><th className="num">구매 회원</th><th className="num">처음</th><th className="num">다시</th><th className="num">2번 이상</th><th className="num">회원 주문</th><th className="num">비회원 주문</th></tr></thead>
              <tbody>
                {[...ms].reverse().map((m) => (
                  <tr key={m.month}>
                    <td>{m.month.slice(0, 7)}</td><td className="num"><b>{n(m.buyers)}</b></td><td className="num">{n(m.newBuyers)}</td>
                    <td className="num">{n(m.returningBuyers)}</td><td className="num">{m.repeatRate}%</td>
                    <td className="num">{n(m.memberAmount)}</td><td className="num">{n(m.guestAmount)}</td>
                  </tr>
                ))}
              </tbody>
            </table>
          </details>
        </div>
        <div className="dash-card">
          <h3>회원 · 비회원 주문 금액</h3>
          <SegmentBar ariaLabel="최근 6달 회원과 비회원 주문 금액 비율" format={wonShort}
            parts={[{ key: 'm', name: '회원', value: mem, color: SERIES.s1 }, { key: 'g', name: '비회원', value: guest, color: OUTSIDE }]} />
          <h3 className="dash-sub-h">등급별 회원 <Link className="dash-more" to="/admin/grades">등급 설정 →</Link></h3>
          <SegmentBar ariaLabel="등급별 회원 수 비율" format={(v) => `${n(v)}명`}
            parts={ins.grades.map((g, i) => ({ key: g.gradeName, name: g.gradeName, value: g.members, color: ORDINAL[Math.min(ORDINAL.length - 1, i * 2)] }))} />
        </div>
      </div>
    </section>
  )
}

/** 재고 (2026-12-29): 판매 가능 · 비판매 끝 재고 추이 + 일별 들어온 수 · 나간 수 + 지금 따로 둔 물건. 바뀌지 않은 날은 앞날 끝 재고 그대로 */
function StockSection({ stock }: { stock: Stock }) {
  const days = daysBetween(stock.period.from, stock.period.to)
  const byDay = new Map(stock.daily.map((r) => [r.statDate, r]))
  type Row = { day: string; r: Stock['daily'][number] | undefined; sal: number; ns: number }
  const rows = days.reduce<Row[]>((acc, day) => {
    const r = byDay.get(day)
    const prev = acc.length ? acc[acc.length - 1] : { sal: stock.before.saleable, ns: stock.before.nonsale }
    return [...acc, { day, r, sal: r ? r.saleableEnd : prev.sal, ns: r ? r.nonsaleEnd : prev.ns }]
  }, [])
  const sum = stock.daily.reduce(
    (a, r) => ({
      in: a.in + r.inQty, out: a.out + r.outQty, back: a.back + r.restoreQty, adj: a.adj + r.adjustQty,
      toNs: a.toNs + r.nonsaleInQty,
      gone: a.gone + r.disposeQty + r.refurbQty,
    }),
    { in: 0, out: 0, back: 0, adj: 0, toNs: 0, gone: 0 },
  )
  const last = rows[rows.length - 1]
  const points = rows.map(({ day, r, sal: s, ns: x }) => ({
    key: day, label: md(day), value: r?.inQty ?? 0, line: r?.outQty ?? 0,
    tip: (
      <>
        <b>{day}</b>
        <div>들어옴 {n(r?.inQty ?? 0)}개 · 나감 {n(r?.outQty ?? 0)}개</div>
        {r && r.restoreQty > 0 && <div className="muted">취소·반품으로 되돌아옴 {n(r.restoreQty)}개</div>}
        {r && r.adjustQty !== 0 && <div className="muted">실사·수동 조정 {r.adjustQty > 0 ? '+' : ''}{n(r.adjustQty)}개</div>}
        {r && (r.nonsaleInQty > 0 || r.releaseQty > 0 || r.disposeQty > 0 || r.refurbQty > 0) && (
          <div className="muted">비판매: 따로 둠 {n(r.nonsaleInQty)} · 정상으로 {n(r.releaseQty)} · 폐기·리퍼 {n(r.disposeQty + r.refurbQty)}</div>
        )}
        <div className="muted">그날 끝 판매 가능 {n(s)}개 · 비판매 {n(x)}개</div>
      </>
    ),
  }))
  const nsTotal = stock.nonsaleNow.reduce((a, x) => a + x.qty, 0)
  return (
    <section className="dash-section">
      <div className="dash-section-head"><h2>재고 <span className="muted small">{stock.period.from} ~ {stock.period.to} · 모든 옵션 합</span></h2></div>
      <div className="stat-grid four">
        <Stat label="판매 가능 재고" value={`${n(last.sal)}개`} to="/admin/stock"
          sub={`기간 시작 ${n(stock.before.saleable)}개`}
          spark={smooth(rows.map((x) => x.sal))} />
        <Stat label="비판매 재고" value={`${n(last.ns)}개`} sub={`기간 시작 ${n(stock.before.nonsale)}개`} to="/admin/nonsale"
          spark={smooth(rows.map((x) => x.ns))} />
        <Stat label="들어옴 (입고)" value={`${n(sum.in)}개`} sub={`취소·반품으로 되돌아옴 ${n(sum.back)}개`} />
        <Stat label="나감 (주문·교환)" value={`${n(sum.out)}개`}
          sub={`따로 둠 ${n(sum.toNs)} · 폐기·리퍼 ${n(sum.gone)}${sum.adj ? ` · 조정 ${sum.adj > 0 ? '+' : ''}${n(sum.adj)}` : ''}`} />
      </div>
      <div className="dash-cols wide-left">
        <div className="dash-card">
          <h3>일별 들어온 수 · 나간 수</h3>
          <ColumnChart points={points} legend={['들어옴 (입고)', '나감 (주문·교환)']} format={(v) => String(v)} ariaLabel="일별 입고 수량과 주문·교환으로 나간 수량" />
        </div>
        <div className="dash-card">
          <h3>지금 따로 둔 물건 <Link className="dash-more" to="/admin/nonsale">비판매재고 →</Link></h3>
          <BarList
            rows={stock.nonsaleNow.map((x) => ({ key: x.sourceType, name: x.sourceType, value: x.qty, note: `${n(x.batches)}묶음`, to: '/admin/nonsale' }))}
            format={(v) => `${n(v)}개`}
            empty="따로 둔 물건이 없습니다."
          />
          {nsTotal > 0 && <p className="viz-hint">지금 기준 (기간과 상관없이). 정상으로 돌리거나 폐기하면 줄어듭니다.</p>}
        </div>
      </div>
    </section>
  )
}

function CartSection({ cart }: { cart: Cart }) {
  return (
    <section className="dash-section">
      <div className="dash-section-head"><h2>장바구니</h2></div>
      <div className="dash-cols">
        <div className="dash-card">
          <h3>많이 담긴 상품 <span className="muted small">{cart.period.from} ~ {cart.period.to}</span></h3>
          <BarList
            rows={cart.top.map((c) => ({ key: String(c.productId), name: c.productName, value: c.addCount, note: `${n(c.addPeople)}명 · ${n(c.addQty)}개`, to: `/admin/products/${c.productId}` }))}
            format={(v) => `${n(v)}번`}
            empty="이 기간에 담긴 상품이 없습니다."
          />
        </div>
        <div className="dash-card">
          <h3>담고 7일 안에 산 비율 <span className="muted small">회원 · 37~7일 전에 담은 것</span></h3>
          {cart.conversion.length === 0 ? (
            <p className="muted small">아직 셀 자료가 없습니다 (담고 7일이 지나야 셈).</p>
          ) : (
            <table className="admin-table">
              <thead><tr><th>상품</th><th className="num">담은 회원</th><th className="num">산 회원</th><th className="num">비율</th></tr></thead>
              <tbody>
                {cart.conversion.map((c) => (
                  <tr key={c.productId}>
                    <td><Link to={`/admin/products/${c.productId}`}>{c.productName}</Link></td><td className="num">{n(c.addMembers)}</td><td className="num">{n(c.orderMembers)}</td>
                    <td className="num">
                      <b>{c.conversionRate == null ? '-' : `${Number(c.conversionRate).toFixed(1)}%`}</b>
                      <span className="dash-cell-track"><span className="dash-cell-bar" style={{ width: `${Math.min(100, c.conversionRate ?? 0)}%` }} /></span>
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          )}
        </div>
      </div>
    </section>
  )
}

function ProfitSection({ page }: { page: ProfitPage }) {
  const byDate = new Map(page.daily.map((d) => [d.salesDate, d]))
  const sum = page.daily.reduce(
    (s, d) => ({ net: s.net + d.netSales, cost: s.cost + d.salesCost, other: s.other + d.otherCost, profit: s.profit + d.profit }),
    { net: 0, cost: 0, other: 0, profit: 0 },
  )
  const allDays = daysBetween(page.period.from, page.period.to)
  const sp = (k: 'netSales' | 'salesCost' | 'otherCost' | 'profit') => smooth(series(allDays, page.daily, (d) => d.salesDate, (d) => d[k]))
  const points = allDays.map((day) => {
    const d = byDate.get(day)
    return {
      key: day,
      label: md(day),
      value: d?.profit ?? 0,
      tip: (
        <>
          <b>{day}</b>
          <div>이익 {won(d?.profit ?? 0)}</div>
          <div className="muted">순매출 {won(d?.netSales ?? 0)}</div>
          <div className="muted">판매원가 {won(d?.salesCost ?? 0)} · 기타비용 {won(d?.otherCost ?? 0)}</div>
        </>
      ),
    }
  })
  return (
    <section className="dash-section">
      <div className="dash-section-head"><h2>손익 <span className="muted small">순매출 − 판매원가 − 기타비용</span></h2></div>
      <div className="stat-grid four">
        <Stat label="순매출" value={wonShort(sum.net)} spark={sp('netSales')} />
        <Stat label="판매원가" value={wonShort(sum.cost)} sub={`원가율 ${pct(sum.cost, sum.net)}`} spark={sp('salesCost')} />
        <Stat label="기타비용" value={wonShort(sum.other)} spark={sp('otherCost')} to="/admin/costs" />
        <Stat label="이익" value={wonShort(sum.profit)} sub={`이익률 ${pct(sum.profit, sum.net)}`} warn={sum.profit < 0} spark={sp('profit')} />
      </div>
      <div className="dash-cols wide-left">
        <div className="dash-card">
          <h3>일별 이익</h3>
          <ColumnChart points={points} format={(v) => (v === 0 ? '0' : wonShort(v).replace('원', ''))} ariaLabel="일별 이익" />
        </div>
        <div className="dash-card">
          <h3>비용 종류별</h3>
          <BarList share rows={page.costs.map((c) => ({ key: c.costType, name: c.costType, value: c.amount, to: '/admin/costs' }))} format={wonShort} empty="이 기간에 등록된 비용이 없습니다." />
        </div>
      </div>
    </section>
  )
}
