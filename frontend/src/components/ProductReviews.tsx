import { useEffect, useState } from 'react'
import { fetchProductReviews, photosOf, type ProductReviews as Data, type PublicReview, type ReviewSort } from '../api/reviews'

const SORTS: { key: ReviewSort; label: string }[] = [
  { key: 'new', label: '최신순' },
  { key: 'high', label: '별점 높은순' },
  { key: 'low', label: '별점 낮은순' },
]

/** 상품 상세 후기: 평균·별점 분포·사이즈 느낌 · 정렬 · 사진 후기만 · 더 보기 (10개씩) */
export default function ProductReviews({ productId }: { productId: number }) {
  const [sort, setSort] = useState<ReviewSort>('new')
  const [photo, setPhoto] = useState(false)
  const [page, setPage] = useState(0)
  const key = `${productId}|${sort}|${photo}`
  const [loaded, setLoaded] = useState<{ key: string; data: Data; items: PublicReview[] } | null>(null)
  const [error, setError] = useState<string | null>(null)

  useEffect(() => {
    let stop = false
    fetchProductReviews(productId, sort, photo, page)
      .then((d) => {
        if (stop) return
        setLoaded((prev) => ({ key, data: d, items: page > 0 && prev?.key === key ? [...prev.items, ...d.items] : d.items }))
      })
      .catch(() => !stop && setError('후기를 불러오지 못했습니다.'))
    return () => {
      stop = true
    }
  }, [productId, sort, photo, page, key])

  const change = (s: ReviewSort, p: boolean) => {
    setSort(s)
    setPhoto(p)
    setPage(0)
  }
  const s = loaded?.data.summary
  const items = loaded?.key === key ? loaded.items : []

  return (
    <section className="detail-section" id="reviews">
      <h2>
        REVIEW <span className="muted">({s?.count ?? 0})</span>
      </h2>
      {error && <p className="error">{error}</p>}
      {s && s.count > 0 && (
        <div className="review-summary">
          <div className="review-avg">
            <b>{s.average?.toFixed(1)}</b>
            <span className="stars">{'★'.repeat(Math.round(s.average ?? 0))}</span>
          </div>
          <dl className="review-bars">
            {[5, 4, 3, 2, 1].map((n) => {
              const c = s[`star${n}` as 'star1']
              return (
                <div key={n}>
                  <dt>{n}점</dt>
                  <dd>
                    <span className="bar">
                      <span style={{ width: `${(c / s.count) * 100}%` }} />
                    </span>
                    <span className="muted small">{c}</span>
                  </dd>
                </div>
              )
            })}
          </dl>
          {s.small + s.fit + s.large > 0 && (
            <dl className="review-bars">
              {(
                [
                  ['작아요', s.small],
                  ['정사이즈', s.fit],
                  ['커요', s.large],
                ] as const
              ).map(([label, c]) => (
                <div key={label}>
                  <dt>{label}</dt>
                  <dd>
                    <span className="bar">
                      <span style={{ width: `${(c / (s.small + s.fit + s.large)) * 100}%` }} />
                    </span>
                    <span className="muted small">{c}</span>
                  </dd>
                </div>
              ))}
            </dl>
          )}
        </div>
      )}
      {s && s.count > 0 && (
        <div className="sorts review-tools">
          {SORTS.map((o) => (
            <button key={o.key} type="button" className={`text-btn ${sort === o.key ? 'on' : ''}`} onClick={() => change(o.key, photo)}>
              {o.label}
            </button>
          ))}
          <label className="check-line small">
            <input type="checkbox" checked={photo} onChange={(e) => change(sort, e.target.checked)} />
            사진 후기만 ({s.withPhoto})
          </label>
        </div>
      )}
      {!loaded ? (
        <p className="muted small">불러오는 중…</p>
      ) : items.length === 0 ? (
        <p className="empty">{photo ? '사진 후기가 없습니다.' : '아직 후기가 없습니다. 구매확정하면 후기를 쓸 수 있어요.'}</p>
      ) : (
        <ul className="reviews">
          {items.map((r) => (
            <li key={r.reviewId}>
              <p>
                <b className="stars">{'★'.repeat(r.rating)}</b>{' '}
                <span className="muted small">
                  {r.writer} · {r.createdAt.slice(0, 10).replaceAll('-', '.')} · {r.optionName} 구매
                </span>
              </p>
              {(r.sizeFeedback || r.height) && (
                <p className="muted small">{[r.sizeFeedback, r.height && `${r.height}cm`, r.weight && `${r.weight}kg`].filter(Boolean).join(' · ')}</p>
              )}
              <p className="review-text">{r.content}</p>
              {photosOf(r).length > 0 && (
                <div className="review-photos">
                  {photosOf(r).map((u) => (
                    <a key={u} href={u} target="_blank" rel="noreferrer" className="review-photo">
                      <img src={u} alt="후기 사진" loading="lazy" />
                    </a>
                  ))}
                </div>
              )}
              {r.adminReply && <p className="reply">└ 판매자 답변: {r.adminReply}</p>}
            </li>
          ))}
        </ul>
      )}
      {loaded?.key === key && loaded.data.hasMore && (
        <button type="button" className="btn-block line" onClick={() => setPage(page + 1)}>
          후기 더 보기
        </button>
      )}
    </section>
  )
}
