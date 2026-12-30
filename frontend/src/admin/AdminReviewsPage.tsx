import { Stars } from '../components/Stars'
import { useEffect, useState, type FormEvent } from 'react'
import { Link, useSearchParams } from 'react-router-dom'
import { ApiFailure } from '../api/client'
import { when } from '../api/orders'
import { fetchAdminReviews, photosOf, setReviewReply, setReviewStatus, type AdminReview, type AdminReviewPage } from '../api/reviews'
import { useAdmin } from './useAdmin'
import { Loading } from './adminKit'

const msg = (e: unknown) => (e instanceof ApiFailure ? e.message : '서버에 연결하지 못했습니다.')
const TABS = [
  { label: '전체', status: '', reply: '' },
  { label: '답변 전', status: '', reply: 'none' },
  { label: '답변함', status: '', reply: 'done' },
  { label: '보임', status: '노출', reply: '' },
  { label: '숨김', status: '숨김', reply: '' },
]

/** 후기 관리 (메뉴 '상품'): 숨김·보임, 답변 달기·고치기·지우기. 고객 글은 고치지 않음 */
export default function AdminReviewsPage() {
  const { admin } = useAdmin()
  const canDo = admin?.menus.상품 === '처리'
  const [params, setParams] = useSearchParams()
  const tab = TABS.find((t) => t.label === params.get('tab')) ?? TABS[0]
  const rating = params.get('rating') ?? ''
  const q = params.get('q') ?? ''
  const page = Number(params.get('page') ?? '1') || 1
  const key = `${tab.label}|${rating}|${q}|${page}`
  const [data, setData] = useState<{ key: string; page: AdminReviewPage } | null>(null)
  const [version, setVersion] = useState(0)
  const [error, setError] = useState<string | null>(null)
  const [input, setInput] = useState(q)

  useEffect(() => {
    let stop = false
    fetchAdminReviews({ status: tab.status, reply: tab.reply, rating, q, page })
      .then((p) => !stop && (setData({ key, page: p }), setError(null)))
      .catch((e) => !stop && setError(msg(e)))
    return () => {
      stop = true
    }
  }, [key, tab.status, tab.reply, rating, q, page, version])

  const go = (t: string, r = rating, query = q, p = 1) =>
    setParams({ tab: t, ...(r ? { rating: r } : {}), ...(query ? { q: query } : {}), ...(p > 1 ? { page: String(p) } : {}) })
  const search = (e: FormEvent) => {
    e.preventDefault()
    go(tab.label, rating, input.trim())
  }
  const d = data?.key === key ? data.page : null
  const pages = d ? Math.max(1, Math.ceil(d.total / d.size)) : 1

  return (
    <>
      <h1 className="admin-title">후기 관리</h1>
      <div className="admin-tabs" role="tablist">
        {TABS.map((t) => (
          <button key={t.label} type="button" role="tab" aria-selected={t === tab} className={t === tab ? 'on' : ''} onClick={() => go(t.label)}>
            {t.label}
          </button>
        ))}
      </div>
      <form className="admin-search" onSubmit={search}>
        <select value={rating} onChange={(e) => go(tab.label, e.target.value)} aria-label="별점">
          <option value="">별점 전체</option>
          {[5, 4, 3, 2, 1].map((n) => (
            <option key={n} value={n}>
              {n}점
            </option>
          ))}
        </select>
        <input value={input} onChange={(e) => setInput(e.target.value)} placeholder="상품 이름 · 주문번호 · 회원 아이디" aria-label="후기 찾기" />
        <button type="submit">찾기</button>
      </form>
      {!canDo && <p className="muted small">상품 메뉴 조회 권한만 있어 숨김·답변은 할 수 없습니다.</p>}
      {error && <p className="error">{error}</p>}
      {!d ? (
        !error && <Loading />
      ) : d.rows.length === 0 ? (
        <p className="empty">후기가 없습니다.</p>
      ) : (
        <>
          <p className="muted small">{d.total.toLocaleString('ko-KR')}건</p>
          <ul className="admin-reviews">
            {d.rows.map((r) => (
              <ReviewRow key={r.reviewId} r={r} canDo={canDo} onChanged={() => setVersion((v) => v + 1)} />
            ))}
          </ul>
          {pages > 1 && (
            <div className="admin-pages">
              <button type="button" className="line-btn" disabled={page <= 1} onClick={() => go(tab.label, rating, q, page - 1)}>
                이전
              </button>
              <span className="small">
                {page} / {pages}
              </span>
              <button type="button" className="line-btn" disabled={page >= pages} onClick={() => go(tab.label, rating, q, page + 1)}>
                다음
              </button>
            </div>
          )}
        </>
      )}
    </>
  )
}

function ReviewRow({ r, canDo, onChanged }: { r: AdminReview; canDo: boolean; onChanged: () => void }) {
  const [reply, setReply] = useState(r.adminReply ?? '')
  const [open, setOpen] = useState(false)
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<string | null>(null)

  async function run(job: () => Promise<void>) {
    setBusy(true)
    setError(null)
    try {
      await job()
      setOpen(false)
      onChanged()
    } catch (e) {
      setError(msg(e))
    } finally {
      setBusy(false)
    }
  }

  return (
    <li className={r.displayStatus === '숨김' ? 'is-off' : ''}>
      <div className="admin-review-head">
        <Stars rating={r.rating} />
        <span>
          {r.productName} <span className="muted small">· {r.optionName}</span>
        </span>
        <span className="muted small">
          {r.loginId} ·{' '}
          <Link to={`/admin/orders/${r.orderNo}`} className="underline">
            {r.orderNo}
          </Link>{' '}
          · {when(r.createdAt)}
        </span>
        <span className={`admin-status ${r.displayStatus === '숨김' ? 'hot' : ''}`}>{r.displayStatus}</span>
      </div>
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
      {r.adminReply && !open && (
        <p className="reply">
          └ 답변 ({r.replyAdminId}): {r.adminReply}
        </p>
      )}
      {open && (
        <div className="form">
          <textarea value={reply} onChange={(e) => setReply(e.target.value)} maxLength={1000} rows={3} placeholder="고객에게 보일 답변 (1,000자까지)" />
        </div>
      )}
      {error && <p className="error small">{error}</p>}
      {canDo && (
        <div className="addr-actions left">
          {open ? (
            <>
              <button type="button" disabled={busy || !reply.trim()} onClick={() => run(() => setReviewReply(r.reviewId, reply))}>
                답변 저장
              </button>
              <button type="button" className="line-btn" disabled={busy} onClick={() => (setOpen(false), setReply(r.adminReply ?? ''))}>
                그만두기
              </button>
            </>
          ) : (
            <button type="button" className="line-btn" onClick={() => setOpen(true)}>
              {r.adminReply ? '답변 고치기' : '답변 달기'}
            </button>
          )}
          {r.adminReply && !open && (
            <button type="button" className="line-btn" disabled={busy} onClick={() => confirm('답변을 지울까요?') && run(() => setReviewReply(r.reviewId, ''))}>
              답변 지우기
            </button>
          )}
          <button
            type="button"
            className="line-btn"
            disabled={busy}
            onClick={() => run(() => setReviewStatus(r.reviewId, r.displayStatus === '숨김' ? '노출' : '숨김'))}
          >
            {r.displayStatus === '숨김' ? '다시 보이기' : '숨기기'}
          </button>
        </div>
      )}
    </li>
  )
}
