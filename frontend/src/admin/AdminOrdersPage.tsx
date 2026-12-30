import { useEffect, useState, type FormEvent } from 'react'
import { Link, useSearchParams } from 'react-router-dom'
import { DATE_BY, fetchAdminOrders, VIEWS, type DateBy, type OrderPage, type View } from '../api/admin'
import { ApiFailure } from '../api/client'
import { when } from '../api/orders'
import { krw } from '../api/products'
import { Icon } from './AdminLayout'
import { Avatar, Chip, Count, Loading } from './adminKit'

/** 위 카드 = 할 일이 있는 묶음, 아래 탭 = 주문상태별 */
const FLOW = [
  { v: '발송대기', icon: 'box' },
  { v: '발송지연', icon: 'clock', hot: true },
  { v: '배송중', icon: 'truck' },
  { v: '반품교환', icon: 'return', hot: true },
  { v: '환불지연', icon: 'alert', hot: true },
] as const
const isFlow = (v: View) => FLOW.some((f) => f.v === v)

/** 탭마다 무엇을 센 숫자인지 (탭끼리 겹치거나 더 많을 수 있어서) */
const VIEW_HINT: Partial<Record<View, string>> = {
  발송대기: '결제됐는데 아직 상자에 다 담지 않은 주문입니다.',
  발송지연: '발송 약속일이 지났는데 택배사에 넘기지 않은 주문입니다. 상자에 담아 둔 주문도 들어가서 발송대기보다 많을 수 있습니다.',
  반품교환: '처리가 안 끝난 반품·교환 신청이 있는 주문입니다. 신청이 여러 건이어도 주문 1건으로 셉니다.',
  환불지연: '환불이 실패했거나 3일 넘게 끝나지 않은 주문입니다.',
}

/**
 * 주문 목록. 위 탭 = 할 일 (발송대기·발송지연·배송중·반품교환·환불지연) + 주문상태별.
 * 찾기: 주문번호 · 주문자 이름 · 회원 아이디 · 휴대폰 번호 (휴대폰은 암호문이라 검색값으로 같은지만 봄)
 */
export default function AdminOrdersPage() {
  const [params, setParams] = useSearchParams()
  const view = (VIEWS.includes(params.get('view') as View) ? params.get('view') : '발송대기') as View
  const q = params.get('q') ?? ''
  const page = Number(params.get('page') ?? '1') || 1
  const DATE = /^\d{4}-\d{2}-\d{2}$/
  const from = DATE.test(params.get('from') ?? '') ? params.get('from')! : ''
  const to = DATE.test(params.get('to') ?? '') ? params.get('to')! : ''
  const by = (params.get('by') ?? 'ordered') in DATE_BY && (from || to) ? (params.get('by') ?? 'ordered') as DateBy : 'ordered'
  const key = `${view}|${q}|${page}|${from}|${to}|${by}`
  const [data, setData] = useState<{ key: string; page: OrderPage } | null>(null)
  const [error, setError] = useState<string | null>(null)
  const [input, setInput] = useState(q)

  useEffect(() => {
    let stop = false
    fetchAdminOrders(view, q, page, from, to, by)
      .then((p) => !stop && (setData({ key, page: p }), setError(null)))
      .catch((e) => !stop && setError(e instanceof ApiFailure ? e.message : '서버에 연결하지 못했습니다.'))
    return () => {
      stop = true
    }
  }, [key, view, q, page, from, to, by])

  const go = (v: View, query = q, p = 1, range = { from, to }) =>
    setParams({
      view: v, ...(query ? { q: query } : {}), ...(p > 1 ? { page: String(p) } : {}),
      ...(range.from ? { from: range.from } : {}), ...(range.to ? { to: range.to } : {}),
      ...((range.from || range.to) && by !== 'ordered' ? { by } : {}),
    })
  const search = (e: FormEvent) => {
    e.preventDefault()
    go(view, input.trim())
  }
  const d = data?.key === key ? data.page : null
  const c = data?.page.counts
  const count: Partial<Record<View, number>> = c ? { 발송대기: c.toShip, 발송지연: c.overdue, 배송중: c.shipping, 환불지연: c.refundFailed, 반품교환: c.openClaims } : {}
  const pages = d ? Math.max(1, Math.ceil(d.total / d.size)) : 1

  return (
    <>
      <h1 className="admin-title">주문관리</h1>
      <div className="a-flow">
        {FLOW.map((f) => {
          const num = count[f.v]
          return (
            <button key={f.v} type="button" aria-pressed={f.v === view} className={`a-flow-card${f.v === view ? ' on' : ''}${'hot' in f && !!num ? ' hot' : ''}`} onClick={() => go(f.v)}>
              <span className="a-flow-ico">
                <Icon name={f.icon} />
              </span>
              <span className="a-flow-name">{f.v}</span>
              <b>{num === undefined ? '–' : <Count value={num} />}</b>
            </button>
          )
        })}
      </div>
      <div className="admin-tabs">
        {VIEWS.filter((v) => !isFlow(v)).map((v) => (
          <button key={v} type="button" aria-pressed={v === view} className={v === view ? 'on' : ''} onClick={() => go(v)}>
            {v}
          </button>
        ))}
      </div>
      {VIEW_HINT[view] && <p className="muted small admin-tab-hint">{VIEW_HINT[view]}</p>}
      <form className="admin-search" onSubmit={search}>
        <input value={input} onChange={(e) => setInput(e.target.value)} placeholder="주문번호 · 주문자 이름 · 회원 아이디 · 휴대폰 번호" aria-label="주문 찾기" />
        <button type="submit">찾기</button>
        {q && (
          <button type="button" className="line-btn" onClick={() => (setInput(''), go(view, ''))}>
            지우기
          </button>
        )}
      </form>
      {(from || to) && (
        <p className="admin-filter-chip">
          {DATE_BY[by]} <b>{from === to ? from : `${from || '처음'} ~ ${to || '오늘'}`}</b> 인 주문만 보는 중{by === 'cancel' || by === 'claim' || by === 'shipped' || by === 'delivered' ? ' (신청·상자가 여러 개여도 주문 1줄)' : ''}
          <button type="button" aria-label="날짜 조건 지우기" onClick={() => go(view, q, 1, { from: '', to: '' })}>✕</button>
        </p>
      )}
      {error && <p className="error">{error}</p>}
      {!d ? (
        !error && <Loading />
      ) : d.rows.length === 0 ? (
        <p className="empty">{view === '발송대기' ? '보낼 주문이 없습니다.' : '주문이 없습니다.'}</p>
      ) : (
        <>
          <p className="muted small">{d.total.toLocaleString('ko-KR')}건</p>
          <table className="admin-table">
            <thead>
              <tr>
                <th>주문번호</th>
                <th>주문일시</th>
                <th>주문자</th>
                <th>상품</th>
                <th className="num">결제금액</th>
                <th>상태</th>
                <th>발송 약속일</th>
                <th>할 일</th>
              </tr>
            </thead>
            <tbody>
              {d.rows.map((r) => {
                const late = r.unsentQty > 0 && r.promisedShipDate && r.promisedShipDate.slice(0, 10) < today()
                return (
                  <tr key={r.orderNo}>
                    <td>
                      <Link to={`/admin/orders/${r.orderNo}`} className="underline">
                        {r.orderNo}
                      </Link>
                    </td>
                    <td>{when(r.orderedAt)}</td>
                    <td>
                      <div className="a-who">
                        <Avatar name={r.ordererName} />
                        <span>
                          {r.ordererName}
                          <br />
                          <span className="muted small">{r.loginId ?? '비회원'}</span>
                        </span>
                      </div>
                    </td>
                    <td>
                      {r.firstProductName}
                      {r.lineCount > 1 && <span className="muted"> 외 {r.lineCount - 1}건</span>}
                    </td>
                    <td className="num">{krw(r.finalAmount)}</td>
                    <td>
                      <Chip s={r.orderStatus} />
                      <br />
                      <Chip s={r.payStatus} sub />
                    </td>
                    <td className={late ? 'error' : ''}>{r.promisedShipDate ? when(r.promisedShipDate, false) : '-'}</td>
                    <td className="small">
                      {r.unsentQty > 0 && <span className="todo">{r.unsentQty}개 보낼 것</span>}
                      {r.refundFailCount > 0 && <span className="todo hot">환불 실패 {r.refundFailCount}건</span>}
                      {r.refundStuckCount > 0 && <span className="todo hot">환불 3일 넘게 대기 {r.refundStuckCount}건</span>}
                      {r.openClaimCount > 0 && <span className="todo hot">반품·교환 {r.openClaimCount}건</span>}
                    </td>
                  </tr>
                )
              })}
            </tbody>
          </table>
          {pages > 1 && (
            <div className="admin-pages">
              <button type="button" className="line-btn" disabled={page <= 1} onClick={() => go(view, q, page - 1)}>
                이전
              </button>
              <span className="small">
                {page} / {pages}
              </span>
              <button type="button" className="line-btn" disabled={page >= pages} onClick={() => go(view, q, page + 1)}>
                다음
              </button>
            </div>
          )}
        </>
      )}
    </>
  )
}

function today() {
  const d = new Date()
  return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`
}
