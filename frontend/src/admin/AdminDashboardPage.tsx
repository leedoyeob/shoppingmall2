import { useCallback, useEffect, useMemo, useState } from 'react'
import { Link } from 'react-router-dom'
import {
  addDays, daysBetween, fetchCart, fetchOverview, fetchProfit, fetchSales, refreshStats, ymd,
  type Cart, type Overview, type ProfitPage, type Sales,
} from '../api/adminStats'
import { when } from '../api/orders'
import { msg, n, won, wonShort } from './adminFormat'
import { BarList, ColumnChart, Stat } from './statsCharts'
import { useAdmin } from './useAdmin'

/** 운영 이상 종류 → 설명 · 가서 처리할 화면. info = 참고만 (고객 쪽 실패라 관리자가 할 일이 없음 → 회색, 아래로) */
const ALERTS: Record<string, { text: string; to?: string; info?: boolean; hint?: string }> = {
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
    ])
      .then(([s, c, p]) => { if (!stop) { setSales(s); setCart(c); setProfit(p); setError(null) } })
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
        {!sales ? !error && <p className="muted">불러오는 중…</p> : <SalesSection sales={sales} sort={sort} setSort={setSort} />}
      </section>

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
        <Stat hero label="오늘 순매출" value={won(t.netSales)} sub={`결제 ${won(t.payAmount)} − 환불 ${won(t.refundAmount)}`} />
        <div className="stat-grid">
          <Stat label="결제 주문" value={`${n(t.payCount)}건`} />
          <Stat label="취소 신청" value={`${n(t.cancelRequests)}건`} />
          <Stat label="반품 · 교환 신청" value={`${n(t.returnRequests)} · ${n(t.exchangeRequests)}건`} />
          <Stat label="발송 · 배송완료" value={`${n(t.shippedCount)} · ${n(t.deliveredCount)}건`} />
          <Stat label="배송 문제 (새로 · 열림)" value={`${n(t.newProblems)} · ${n(t.openProblems)}건`}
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
            ariaLabel="오늘 시간대별 결제 건수와 지난 7일 평균" />
        </div>
      </div>
    </section>
  )
}

function SalesSection({ sales, sort, setSort }: { sales: Sales; sort: 'amount' | 'qty'; setSort: (s: 'amount' | 'qty') => void }) {
  const byDate = useMemo(() => new Map(sales.daily.map((d) => [d.salesDate, d])), [sales])
  const joins = useMemo(() => new Map(sales.members.map((d) => [d.actDate, d])), [sales])
  const all = daysBetween(sales.period.from, sales.period.to)
  const sum = sales.daily.reduce(
    (s, d) => ({ net: s.net + d.netSales, pay: s.pay + d.payAmount, refund: s.refund + d.refundAmount, cnt: s.cnt + d.payCount, ord: s.ord + d.orderCount, disc: s.disc + d.discountAmount }),
    { net: 0, pay: 0, refund: 0, cnt: 0, ord: 0, disc: 0 },
  )
  const joinSum = sales.members.reduce((s, d) => s + d.joinCount, 0)
  const points = all.map((day) => {
    const d = byDate.get(day)
    return {
      key: day,
      label: md(day),
      value: d?.netSales ?? 0,
      tip: (
        <>
          <b>{day}</b>
          <div>순매출 {won(d?.netSales ?? 0)}</div>
          <div className="muted">결제 {won(d?.payAmount ?? 0)} · 환불 {won(d?.refundAmount ?? 0)}</div>
          <div className="muted">결제 주문 {n(d?.payCount ?? 0)}건 · 가입 {n(joins.get(day)?.joinCount ?? 0)}명</div>
        </>
      ),
    }
  })
  const shareRows = (rows: { name: string; net: number; amount: number; refund: number }[]) =>
    rows.map((r) => ({ key: r.name, name: r.name, value: r.net, note: `결제 ${won(r.amount)} · 환불 ${won(r.refund)}` }))

  return (
    <>
      <div className="stat-grid five">
        <Stat label="순매출" value={wonShort(sum.net)} sub={`환불 ${wonShort(sum.refund)}`} />
        <Stat label="결제 주문" value={`${n(sum.cnt)}건`} sub={`주문 접수 ${n(sum.ord)}건 · 결제율 ${pct(sum.cnt, sum.ord)}`} />
        <Stat label="객단가" value={sum.cnt ? won(sum.pay / sum.cnt) : '-'} sub="결제금액 ÷ 결제 주문" />
        <Stat label="할인" value={wonShort(sum.disc)} sub="정가·쿠폰·등급 할인 합" />
        <Stat label="새 회원" value={`${n(joinSum)}명`} />
      </div>
      <div className="dash-card">
        <h3>일별 순매출 <span className="muted small">결제 − 환불</span></h3>
        <ColumnChart points={points} format={(v) => (v === 0 ? '0' : wonShort(v).replace('원', ''))} ariaLabel="일별 순매출" />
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
        <div className="dash-card"><h3>결제수단별</h3><BarList rows={shareRows(sales.byMethod)} format={wonShort} /></div>
        <div className="dash-card"><h3>판매경로별</h3><BarList rows={shareRows(sales.byChannel)} format={wonShort} /></div>
        <div className="dash-card">
          <h3>대분류별</h3>
          <BarList rows={sales.byCategory.map((c) => ({ key: c.topCategory, name: c.topCategory, value: c.netAmount, note: `순수량 ${n(c.netQty)}개` }))} format={wonShort} />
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
                  <td className="num"><b>{n(p.netAmount)}</b></td>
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

function CartSection({ cart }: { cart: Cart }) {
  return (
    <section className="dash-section">
      <div className="dash-section-head"><h2>장바구니</h2></div>
      <div className="dash-cols">
        <div className="dash-card">
          <h3>많이 담긴 상품 <span className="muted small">{cart.period.from} ~ {cart.period.to}</span></h3>
          <BarList
            rows={cart.top.map((c) => ({ key: String(c.productId), name: c.productName, value: c.addCount, note: `${n(c.addPeople)}명 · ${n(c.addQty)}개` }))}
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
                    <td>{c.productName}</td><td className="num">{n(c.addMembers)}</td><td className="num">{n(c.orderMembers)}</td>
                    <td className="num"><b>{c.conversionRate == null ? '-' : `${c.conversionRate}%`}</b></td>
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
  const points = daysBetween(page.period.from, page.period.to).map((day) => {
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
        <Stat label="순매출" value={wonShort(sum.net)} />
        <Stat label="판매원가" value={wonShort(sum.cost)} sub={`원가율 ${pct(sum.cost, sum.net)}`} />
        <Stat label="기타비용" value={wonShort(sum.other)} />
        <Stat label="이익" value={wonShort(sum.profit)} sub={`이익률 ${pct(sum.profit, sum.net)}`} warn={sum.profit < 0} />
      </div>
      <div className="dash-cols wide-left">
        <div className="dash-card">
          <h3>일별 이익</h3>
          <ColumnChart points={points} format={(v) => (v === 0 ? '0' : wonShort(v).replace('원', ''))} ariaLabel="일별 이익" />
        </div>
        <div className="dash-card">
          <h3>비용 종류별</h3>
          <BarList rows={page.costs.map((c) => ({ key: c.costType, name: c.costType, value: c.amount }))} format={wonShort} empty="이 기간에 등록된 비용이 없습니다." />
        </div>
      </div>
    </section>
  )
}
