import { useEffect, useState } from 'react'
import { Link, Navigate } from 'react-router-dom'
import { ApiFailure } from '../api/client'
import { cancelRestock, fetchMyNotifications, fetchMyRestocks, sentLabel, type MyNotification, type MyRestock } from '../api/notify'
import { when } from '../api/orders'
import { useAuth } from '../auth/useAuth'
import MypageTabs from '../components/MypageTabs'
import ProductImage from '../components/ProductImage'

const msg = (e: unknown) => (e instanceof ApiFailure ? e.message : '서버에 연결하지 못했습니다.')

/** 마이페이지 알림: 재입고 알림 신청 목록(기다림·보냄, 취소) + 받은 알림 (최근 50건, 다시 보낸 건 마지막 것만) */
export default function MyNotificationsPage() {
  const { member, ready } = useAuth()
  const [restocks, setRestocks] = useState<MyRestock[] | null>(null)
  const [notes, setNotes] = useState<MyNotification[] | null>(null)
  const [error, setError] = useState<string | null>(null)

  useEffect(() => {
    if (!member) return
    fetchMyRestocks().then(setRestocks).catch((e) => setError(msg(e)))
    fetchMyNotifications().then(setNotes).catch((e) => setError(msg(e)))
  }, [member])

  if (ready && !member) return <Navigate to="/login" replace state={{ from: '/mypage/notifications' }} />

  const cancel = async (r: MyRestock) => {
    try {
      await cancelRestock(r.interestId)
      setRestocks((l) => l && l.filter((x) => x.interestId !== r.interestId))
    } catch (e) {
      setError(msg(e))
    }
  }
  const waiting = restocks?.filter((r) => r.alertStatus === '대기') ?? []
  const sent = restocks?.filter((r) => r.alertStatus === '발송완료') ?? []

  return (
    <section className="mypage">
      <div className="list-head">
        <h1>NOTICE</h1>
        <p>알림</p>
      </div>
      <MypageTabs />
      {error && <p className="error">{error}</p>}

      <div className="mp-block">
        <h2 className="mp-h">재입고 알림 <span className="muted small">{restocks && `기다리는 중 ${waiting.length}개`}</span></h2>
        {!restocks ? <p className="muted">불러오는 중…</p> : restocks.length === 0 ? (
          <p className="empty small">신청한 재입고 알림이 없습니다. 상품 상세에서 품절된 사이즈를 누르면 신청할 수 있어요.</p>
        ) : (
          <ul className="restock-list">
            {[...waiting, ...sent].map((r) => (
              <li key={r.interestId} className={r.alertStatus === '발송완료' && !r.buyable ? 'is-off' : ''}>
                <Link to={`/product/${r.productId}`}><ProductImage src={r.imageUrl} alt={r.productName} className="restock-thumb" /></Link>
                <div className="restock-info">
                  <Link to={`/product/${r.productId}`}>{r.productName}</Link>
                  <span className="muted small">{r.colorName} / {r.sizeName}</span>
                  <span className="small">
                    {r.alertStatus === '대기'
                      ? `${when(r.createdAt, false)} 신청 · 들어오면 알림톡으로 알려 드려요`
                      : `${r.sentAt ? when(r.sentAt) : ''} 알림 보냄 · ${r.buyable ? '지금 살 수 있어요' : '다시 품절됐어요'}`}
                  </span>
                </div>
                {r.alertStatus === '대기' ? (
                  <button type="button" className="line-btn small-btn" onClick={() => cancel(r)}>취소</button>
                ) : r.buyable ? (
                  <Link to={`/product/${r.productId}`} className="line-btn small-btn">보러 가기</Link>
                ) : <span />}
              </li>
            ))}
          </ul>
        )}
      </div>

      <div className="mp-block">
        <h2 className="mp-h">받은 알림 <span className="muted small">알림톡·문자로 보낸 내용 (최근 50건)</span></h2>
        {!notes ? <p className="muted">불러오는 중…</p> : notes.length === 0 ? (
          <p className="empty small">받은 알림이 없습니다.</p>
        ) : (
          <ul className="note-list">
            {notes.map((n) => (
              <li key={n.notificationId}>
                <div className="note-head">
                  <b>{n.eventType}</b>
                  <span className="muted small">{n.channel} · {when(n.requestedAt)}</span>
                  <span className={`small ${n.sendStatus === '실패' ? 'error' : 'muted'}`}>{sentLabel(n.sendStatus)}</span>
                </div>
                <p>{n.sentBody}</p>
                {n.orderNo && <Link to={`/mypage/orders/${n.orderNo}`} className="underline small">주문 {n.orderNo}</Link>}
              </li>
            ))}
          </ul>
        )}
      </div>
    </section>
  )
}
