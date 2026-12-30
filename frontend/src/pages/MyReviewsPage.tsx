import { Stars } from '../components/Stars'
import { useEffect, useState } from 'react'
import { Link, Navigate } from 'react-router-dom'
import { ApiFailure } from '../api/client'
import { when } from '../api/orders'
import { deleteReview, fetchMyReviews, photosOf, type MyReview, type WritableLine } from '../api/reviews'
import { useAuth } from '../auth/useAuth'
import MypageTabs from '../components/MypageTabs'
import ProductImage from '../components/ProductImage'
import ReviewModal, { type ReviewTarget } from '../components/ReviewModal'

const msg = (e: unknown) => (e instanceof ApiFailure ? e.message : '서버에 연결하지 못했습니다.')

/** 마이페이지 후기: 쓸 수 있는 상품(구매확정, 아직 안 씀) · 내가 쓴 후기 (고치기·지우기, 숨김·답변 보임) */
export default function MyReviewsPage() {
  const { member, ready } = useAuth()
  const [data, setData] = useState<{ writable: WritableLine[]; written: MyReview[] } | null>(null)
  const [version, setVersion] = useState(0)
  const [error, setError] = useState<string | null>(null)
  const [editing, setEditing] = useState<{ target: ReviewTarget; existing?: MyReview } | null>(null)
  const [done, setDone] = useState<string | null>(null)

  useEffect(() => {
    if (!member) return
    fetchMyReviews()
      .then(setData)
      .catch((e) => setError(msg(e)))
  }, [member, version])

  if (ready && !member) return <Navigate to="/login" replace state={{ from: '/mypage/reviews' }} />

  async function remove(r: MyReview) {
    if (!confirm(`${r.productName} 후기를 지울까요? 지우면 되돌릴 수 없습니다.`)) return
    setError(null)
    try {
      await deleteReview(r.reviewId)
      setDone('후기를 지웠습니다.')
      setVersion((v) => v + 1)
    } catch (e) {
      setError(msg(e))
    }
  }

  return (
    <section className="mypage">
      <div className="list-head">
        <h1>REVIEW</h1>
        <p>후기</p>
      </div>
      <MypageTabs />
      {done && <p className="notice small">{done}</p>}
      {error && <p className="error">{error}</p>}
      {!data ? (
        <p className="center muted">불러오는 중…</p>
      ) : (
        <>
          <h2 className="sec-title">WRITE · 후기를 쓸 수 있는 상품 {data.writable.length}</h2>
          {data.writable.length === 0 ? (
            <p className="muted small">구매확정한 상품에 후기를 쓸 수 있습니다.</p>
          ) : (
            <ul className="order-lines">
              {data.writable.map((w) => (
                <li key={`${w.orderNo}-${w.orderCode}`}>
                  <span className="cart-thumb">
                    <ProductImage src={w.imageUrl} alt={w.productName} />
                  </span>
                  <span className="cart-info">
                    <Link to={`/product/${w.productId}`}>{w.productName}</Link>
                    <span className="muted small">
                      {w.optionName} · {when(w.confirmedAt, false)} 구매확정 · 주문 {w.orderNo}
                    </span>
                  </span>
                  <button type="button" className="line-btn" onClick={() => setEditing({ target: w })}>
                    후기 쓰기
                  </button>
                </li>
              ))}
            </ul>
          )}

          <h2 className="sec-title">MY REVIEWS · 내가 쓴 후기 {data.written.length}</h2>
          {data.written.length === 0 ? (
            <p className="muted small">아직 쓴 후기가 없습니다.</p>
          ) : (
            <ul className="reviews my-reviews">
              {data.written.map((r) => (
                <li key={r.reviewId}>
                  <div className="my-review-head">
                    <Link to={`/product/${r.productId}`}>{r.productName}</Link>
                    <span className="muted small"> · {r.optionName}</span>
                    {r.displayStatus === '숨김' && <span className="tag warn-tag">숨김 (다른 고객에게 안 보임)</span>}
                  </div>
                  <p>
                    <Stars rating={r.rating} />
                    <span className="muted small"> {when(r.createdAt, false)}</span>
                  </p>
                  {(r.sizeFeedback || r.height) && (
                    <p className="muted small">{[r.sizeFeedback, r.height && `${r.height}cm`, r.weight && `${r.weight}kg`].filter(Boolean).join(' · ')}</p>
                  )}
                  <p className="review-text">{r.content}</p>
                  {photosOf(r).length > 0 && (
                    <div className="review-photos">
                      {photosOf(r).map((u) => (
                        <a key={u} href={u} target="_blank" rel="noreferrer" className="review-photo">
                          <img src={u} alt="후기 사진" />
                        </a>
                      ))}
                    </div>
                  )}
                  {r.adminReply && <p className="reply">└ 판매자 답변: {r.adminReply}</p>}
                  <div className="addr-actions left">
                    <button type="button" className="line-btn" onClick={() => setEditing({ target: r, existing: r })}>
                      고치기
                    </button>
                    <button type="button" className="line-btn" onClick={() => remove(r)}>
                      지우기
                    </button>
                  </div>
                </li>
              ))}
            </ul>
          )}
        </>
      )}

      {editing && (
        <ReviewModal
          target={editing.target}
          existing={editing.existing}
          onClose={() => setEditing(null)}
          onDone={() => {
            setDone(editing.existing ? '후기를 고쳤습니다.' : '후기를 올렸습니다. 고마워요!')
            setEditing(null)
            setVersion((v) => v + 1)
          }}
        />
      )}
    </section>
  )
}
