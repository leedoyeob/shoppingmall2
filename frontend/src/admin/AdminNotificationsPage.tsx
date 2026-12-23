import { useEffect, useState, type FormEvent } from 'react'
import { Link, useSearchParams } from 'react-router-dom'
import {
  EVENTS, fetchNotifications, fetchNotifySummary, fetchTemplates, resendNotification, SEND_STATUSES,
  type AdminNotification, type NotifySummary, type Template,
} from '../api/notify'
import { when } from '../api/orders'
import { msg, n } from './adminFormat'
import { Pager } from './adminKit'
import { useAdmin } from './useAdmin'

/**
 * 알림 (메뉴 '알림'): 상태별 숫자 · 발송 내역(찾기·거르기, 실패 다시 보내기) · 재입고 대기 · 문구 틀.
 * 보내기는 10초마다 자동 (결제·발송·배송완료·취소·환불·교환반품 승인·재입고). 일시 실패는 자동으로 2번 더, 마지막 한 번은 관리자가
 */
export default function AdminNotificationsPage() {
  const { admin } = useAdmin()
  const canDo = admin?.menus.알림 === '처리'
  const [params, setParams] = useSearchParams()
  const tab = params.get('tab') ?? 'log'
  const status = params.get('status') ?? ''
  const event = params.get('event') ?? ''
  const q = params.get('q') ?? ''
  const page = Number(params.get('page') ?? '1') || 1
  const [summary, setSummary] = useState<NotifySummary | null>(null)
  const [version, setVersion] = useState(0)

  useEffect(() => {
    fetchNotifySummary().then(setSummary).catch(() => setSummary(null))
  }, [version])

  const go = (o: Record<string, string | number>) => {
    const next: Record<string, string | number> = { tab, status, event, q, page: 1, ...o }
    setParams(Object.fromEntries(Object.entries(next).filter(([k, v]) => v !== '' && !(k === 'page' && v === 1) && !(k === 'tab' && v === 'log')).map(([k, v]) => [k, String(v)])))
  }
  const count = (s: string) => summary?.counts.find((c) => c.sendStatus === s)
  const waiting = summary?.restock.reduce((s, r) => s + r.waiting, 0) ?? 0

  return (
    <>
      <h1 className="admin-title">알림</h1>
      <p className="muted small">결제완료·발송·배송완료·주문취소·환불완료·교환반품 승인·재입고 알림은 10초마다 자동으로 보냅니다. 일시 실패는 1분 뒤 자동으로 2번 더 보내고, 마지막 한 번은 여기서 다시 보낼 수 있어요.</p>
      <div className="stat-grid five noti-stats">
        {(['성공', '실패', '요청', '접수'] as const).map((s) => (
          <button key={s} type="button" className={`stat noti-stat${status === s && tab === 'log' ? ' on' : ''}`} onClick={() => go({ tab: 'log', status: status === s ? '' : s })}>
            <span className="stat-label">{s === '요청' ? '보내기 전' : s === '접수' ? '업체 접수' : s}</span>
            <b className={`stat-value${s === '실패' && (count(s)?.today ?? 0) > 0 ? ' error' : ''}`}>{n(count(s)?.today ?? 0)}</b>
            <span className="stat-sub">오늘 · 전체 {n(count(s)?.all ?? 0)}</span>
          </button>
        ))}
        <button type="button" className={`stat noti-stat${tab === 'restock' ? ' on' : ''}`} onClick={() => go({ tab: 'restock' })}>
          <span className="stat-label">재입고 대기</span>
          <b className="stat-value">{n(waiting)}</b>
          <span className="stat-sub">명 · 옵션 {n(summary?.restock.length ?? 0)}개</span>
        </button>
      </div>
      <nav className="admin-tabs">
        {[['log', '발송 내역'], ['restock', '재입고 대기'], ['templates', '문구 틀']].map(([k, label]) => (
          <a key={k} href="#" className={tab === k ? 'active' : ''} onClick={(e) => { e.preventDefault(); go({ tab: k, status: '', event: '', q: '' }) }}>{label}</a>
        ))}
      </nav>
      {tab === 'log' && <Log status={status} event={event} q={q} page={page} go={go} canDo={canDo} onResent={() => setVersion((v) => v + 1)} />}
      {tab === 'restock' && <RestockTable summary={summary} />}
      {tab === 'templates' && <Templates />}
    </>
  )
}

function Log({ status, event, q, page, go, canDo, onResent }: {
  status: string; event: string; q: string; page: number; go: (o: Record<string, string | number>) => void; canDo: boolean; onResent: () => void
}) {
  const key = `${status}|${event}|${q}|${page}`
  const [data, setData] = useState<{ key: string; rows: AdminNotification[]; total: number; size: number } | null>(null)
  const [error, setError] = useState<string | null>(null)
  const [done, setDone] = useState<string | null>(null)
  const [input, setInput] = useState(q)
  const [version, setVersion] = useState(0)

  useEffect(() => {
    let stop = false
    fetchNotifications({ status, event, q, page })
      .then((p) => !stop && (setData({ key, ...p }), setError(null)))
      .catch((e) => !stop && setError(msg(e)))
    return () => {
      stop = true
    }
  }, [key, status, event, q, page, version])

  const resend = async (r: AdminNotification) => {
    if (!confirm(`알림 #${r.notificationId}을(를) 지금 번호로 다시 보낼까요? (${r.retryNo + 1}번째 다시 보내기, 최대 3번)`)) return
    setError(null)
    setDone(null)
    try {
      await resendNotification(r.notificationId)
      setDone(`다시 보내기를 요청했습니다. 10초 안에 보냅니다.`)
      setVersion((v) => v + 1)
      onResent()
    } catch (e) {
      setError(msg(e))
    }
  }
  const d = data?.key === key ? data : null
  return (
    <>
      <form className="admin-search" onSubmit={(e: FormEvent) => { e.preventDefault(); go({ q: input.trim() }) }}>
        <select value={status} onChange={(e) => go({ status: e.target.value })} aria-label="상태">
          <option value="">상태 전체</option>
          {SEND_STATUSES.map((s) => <option key={s} value={s}>{s}</option>)}
        </select>
        <select value={event} onChange={(e) => go({ event: e.target.value })} aria-label="종류">
          <option value="">종류 전체</option>
          {EVENTS.map((s) => <option key={s} value={s}>{s}</option>)}
        </select>
        <input value={input} onChange={(e) => setInput(e.target.value)} placeholder="주문번호 · 받는 번호(010-0000-0000) · 회원·관리자 아이디" aria-label="알림 찾기" />
        <button type="submit">찾기</button>
      </form>
      {done && <p className="notice small">{done}</p>}
      {error && <p className="error">{error}</p>}
      {!d ? !error && <p className="muted">불러오는 중…</p> : d.rows.length === 0 ? <p className="empty">알림이 없습니다.</p> : (
        <table className="admin-table">
          <thead>
            <tr><th>보낸 때</th><th>종류</th><th>받는 사람</th><th>내용</th><th>상태</th><th /></tr>
          </thead>
          <tbody>
            {d.rows.map((r) => (
              <tr key={r.notificationId}>
                <td className="small">{when(r.requestedAt)}<div className="muted">#{r.notificationId}</div></td>
                <td>{r.eventType}<div className="muted small">{r.channel}{r.retryNo > 0 && ` · ${r.retryNo}번째 다시`}{r.adminId && ` · ${r.adminId}`}</div></td>
                <td className="small">
                  {r.receiverAdminId ? `관리자 ${r.receiverAdminId}` : r.memberId ? <Link to={`/admin/members/${r.memberId}`} className="underline">{r.loginId ?? `회원 #${r.memberId}`}</Link> : `비회원 #${r.guestId}`}
                  <div className="muted">{r.phoneMasked ?? '-'}</div>
                </td>
                <td className="small noti-body">
                  {r.sentBody}
                  {r.orderNo && <div><Link to={`/admin/orders/${r.orderNo}`} className="underline muted">주문 {r.orderNo}</Link></div>}
                </td>
                <td>
                  <span className={`admin-status${r.sendStatus === '성공' ? ' line' : r.sendStatus === '실패' ? ' hot' : ''}`}>{r.sendStatus}</span>
                  {r.sendStatus === '실패' && <div className="small error">{r.failKind} · {r.failReason}</div>}
                  {r.completedAt && r.sendStatus === '성공' && <div className="muted small">{when(r.completedAt)}</div>}
                </td>
                <td>
                  {r.sendStatus === '실패' && (r.retried ? <span className="muted small">다시 보냄</span>
                    : r.retryNo >= 3 ? <span className="muted small">3번 다 씀</span>
                    : canDo && <button type="button" className="line-btn" onClick={() => resend(r)}>다시 보내기</button>)}
                </td>
              </tr>
            ))}
          </tbody>
        </table>
      )}
      {d && <Pager page={page} pages={Math.max(1, Math.ceil(d.total / d.size))} go={(p) => go({ page: p })} />}
    </>
  )
}

function RestockTable({ summary }: { summary: NotifySummary | null }) {
  if (!summary) return <p className="muted">불러오는 중…</p>
  if (summary.restock.length === 0) return <p className="empty">재입고 알림을 기다리는 옵션이 없습니다.</p>
  return (
    <>
      <p className="muted small">많이 기다리는 순. 재고가 들어오고 판매상태가 판매중이면 10초 안에 신청한 회원 모두에게 한 번 보냅니다 (옵션을 '품절'로 둔 채면 재고가 들어와도 보내지 않으니 상품 화면에서 판매중으로 바꿔 주세요).</p>
      <table className="admin-table">
        <thead>
          <tr><th>상품 · 옵션</th><th>판매상태</th><th className="num">지금 재고</th><th className="num">기다리는 회원</th><th>가장 오래된 신청</th><th /></tr>
        </thead>
        <tbody>
          {summary.restock.map((r) => (
            <tr key={`${r.productId}-${r.optionSeq}`}>
              <td><Link to={`/admin/products/${r.productId}`} className="underline">{r.productName}</Link><div className="muted small">{r.colorName} / {r.sizeName}</div></td>
              <td>{r.optionStatus}</td>
              <td className="num">{n(r.stockQty)}</td>
              <td className="num"><b>{n(r.waiting)}</b></td>
              <td className="small">{when(r.oldest)}</td>
              <td><Link to="/admin/receipts" className="line-btn">입고 화면</Link></td>
            </tr>
          ))}
        </tbody>
      </table>
    </>
  )
}

function Templates() {
  const [rows, setRows] = useState<Template[] | null>(null)
  const [error, setError] = useState<string | null>(null)
  useEffect(() => {
    fetchTemplates().then(setRows).catch((e) => setError(msg(e)))
  }, [])
  if (error) return <p className="error">{error}</p>
  if (!rows) return <p className="muted">불러오는 중…</p>
  return (
    <>
      <p className="muted small">알림톡 문구는 카카오 승인을 받은 것만 보낼 수 있어 여기서 고치지 않습니다. #{'{'}…{'}'} 자리에 주문번호 등이 들어갑니다.</p>
      <table className="admin-table">
        <thead>
          <tr><th>언제</th><th>채널</th><th>문구</th><th className="num">30일 발송</th><th className="num">실패</th></tr>
        </thead>
        <tbody>
          {rows.map((t) => (
            <tr key={t.templateCode} className={t.useYn === 'Y' ? '' : 'is-off'}>
              <td>{t.eventType}<div className="muted small">{t.templateCode}{t.useYn === 'N' && ' · 안 씀'}</div></td>
              <td className="small">{t.channel}<div className="muted">{t.messageKind}</div></td>
              <td className="small noti-body">{t.title && <b>{t.title}<br /></b>}{t.body}</td>
              <td className="num">{n(t.sent30d)}</td>
              <td className={`num${t.failed30d > 0 ? ' error' : ''}`}>{n(t.failed30d)}</td>
            </tr>
          ))}
        </tbody>
      </table>
    </>
  )
}
