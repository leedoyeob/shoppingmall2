import { useEffect, useState } from 'react'
import { Link, Navigate } from 'react-router-dom'
import { ApiFailure } from '../api/client'
import { fetchPoints, type Points } from '../api/mypage'
import { leftText, until, when } from '../api/orders'
import { useAuth } from '../auth/useAuth'
import MypageTabs from '../components/MypageTabs'

const won = (n: number) => `${n.toLocaleString('ko-KR')}원`

/** 마이페이지 적립금: 남은 금액 · 적립 예정 · 곧 사라질 금액 · 내역 (적립은 구매확정 때, 먼저 끝나는 적립 건부터 씀) */
export default function PointsPage() {
  const { member, ready } = useAuth()
  const [data, setData] = useState<Points | null>(null)
  const [error, setError] = useState<string | null>(null)

  useEffect(() => {
    if (!member) return
    fetchPoints()
      .then(setData)
      .catch((e) => setError(e instanceof ApiFailure ? e.message : '서버에 연결하지 못했습니다.'))
  }, [member])

  if (ready && !member) return <Navigate to="/login" replace state={{ from: '/mypage/points' }} />
  const s = data?.summary

  return (
    <section className="mypage">
      <div className="list-head">
        <h1>POINT</h1>
        <p>적립금</p>
      </div>
      <MypageTabs />
      {!data || !s ? (
        <p className="center muted">{error ?? '불러오는 중…'}</p>
      ) : (
        <>
          <dl className="point-summary">
            <div>
              <dt>쓸 수 있는 적립금</dt>
              <dd>{won(s.balance)}</dd>
            </div>
            <div>
              <dt>적립 예정</dt>
              <dd>{won(s.pending)}</dd>
              <small className="muted">구매확정하면 들어옵니다</small>
            </div>
            <div>
              <dt>{data.soonDays}일 안에 사라짐</dt>
              <dd className={s.expiringSoon > 0 ? 'sale' : ''}>{won(s.expiringSoon)}</dd>
              {s.nextExpireDate && <small className="muted">가장 빠른 만료 {when(s.nextExpireDate, false)}{leftText(s.nextExpireDate) && ` (${leftText(s.nextExpireDate)})`}</small>}
            </div>
          </dl>
          <p className="muted small">적립금은 구매확정한 날부터 1년 동안 쓸 수 있고, 쓸 때는 먼저 끝나는 적립금부터 빠집니다.</p>

          <h2 className="sec-title">HISTORY · 내역</h2>
          {data.history.length === 0 ? (
            <p className="empty">아직 적립금 내역이 없습니다.</p>
          ) : (
            <table className="notice-table point-table">
              <thead>
                <tr>
                  <th>날짜</th>
                  <th>내용</th>
                  <th className="num">금액</th>
                  <th className="num">남은 적립금</th>
                </tr>
              </thead>
              <tbody>
                {data.history.map((h) => (
                  <tr key={h.pointHistoryId}>
                    <td className="nowrap">{when(h.occurredAt)}</td>
                    <td>
                      <b>{h.pointType}</b> {h.reason}
                      {h.orderNo && (
                        <>
                          {' · '}
                          <Link to={`/mypage/orders/${h.orderNo}`}>{h.orderNo}</Link>
                        </>
                      )}
                      {h.expireDate && (
                        <span className="muted small">
                          {' '}
                          · {until(h.expireDate, false)}
                          {h.remain !== null && h.remain !== h.pointAmount && ` (남은 ${won(h.remain)})`}
                        </span>
                      )}
                    </td>
                    <td className={`num ${h.pointAmount < 0 ? 'sale' : ''}`}>
                      {h.pointAmount > 0 ? '+' : ''}
                      {won(h.pointAmount)}
                    </td>
                    <td className="num">{won(h.balanceAfter)}</td>
                  </tr>
                ))}
              </tbody>
            </table>
          )}
        </>
      )}
    </section>
  )
}
