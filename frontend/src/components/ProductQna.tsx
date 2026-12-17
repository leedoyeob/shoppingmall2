import { useEffect, useState, type FormEvent } from 'react'
import { Link, useLocation } from 'react-router-dom'
import { ApiFailure } from '../api/client'
import { deleteInquiry, fetchQna, STATUS_LABEL, writeInquiry, type Qna, type QnaPage } from '../api/inquiries'
import { when } from '../api/orders'
import { useAuth } from '../auth/useAuth'

const msg = (e: unknown) => (e instanceof ApiFailure ? e.message : '서버에 연결하지 못했습니다.')

/** 상품 상세 Q&A: 목록(비밀글은 본인만) · 쓰기(회원) · 답변 전이면 지우기. 고치기는 마이페이지 1:1 문의에서 */
export default function ProductQna({ productId }: { productId: number }) {
  const { member } = useAuth()
  const loc = useLocation()
  const [page, setPage] = useState(0)
  const [data, setData] = useState<{ key: string; page: QnaPage } | null>(null)
  const [error, setError] = useState<string | null>(null)
  const [version, setVersion] = useState(0)
  const [open, setOpen] = useState<number | null>(null)
  const [writing, setWriting] = useState(false)
  const [content, setContent] = useState('')
  const [secret, setSecret] = useState(false)
  const [busy, setBusy] = useState(false)
  const key = `${productId}|${page}|${member?.memberId ?? ''}|${version}`

  useEffect(() => {
    let stop = false
    fetchQna(productId, page)
      .then((p) => !stop && setData({ key, page: p }))
      .catch((e) => !stop && setError(msg(e)))
    return () => {
      stop = true
    }
  }, [key, productId, page])

  async function submit(e: FormEvent) {
    e.preventDefault()
    setBusy(true)
    setError(null)
    try {
      await writeInquiry({ consultType: '상품문의', productId, secret, content })
      setContent('')
      setSecret(false)
      setWriting(false)
      setPage(0)
      setVersion((v) => v + 1)
    } catch (err) {
      setError(msg(err))
    } finally {
      setBusy(false)
    }
  }

  async function remove(q: Qna) {
    if (!confirm('이 문의를 지울까요?')) return
    try {
      await deleteInquiry(q.consultId)
      setVersion((v) => v + 1)
    } catch (err) {
      setError(msg(err))
    }
  }

  const d = data?.page
  const pages = d ? Math.max(1, Math.ceil(d.total / d.size)) : 1
  return (
    <section className="detail-section" id="qna">
      <h2>
        Q&amp;A <span className="muted">({d?.total ?? 0})</span>
      </h2>
      <div className="qna-head">
        <p className="muted small">사이즈·소재·재입고처럼 상품에 대해 물어보세요. 주문·배송 문의는 마이페이지 1:1 문의에서 할 수 있어요.</p>
        {member ? (
          !writing && (
            <button type="button" className="line-btn" onClick={() => setWriting(true)}>
              문의하기
            </button>
          )
        ) : (
          <Link className="line-btn" to="/login" state={{ from: loc.pathname + '#qna' }}>
            로그인하고 문의하기
          </Link>
        )}
      </div>
      {writing && (
        <form className="qna-form" onSubmit={submit}>
          <textarea value={content} onChange={(e) => setContent(e.target.value)} rows={4} maxLength={2000}
            placeholder="궁금한 점을 10자 이상 써 주세요. 개인정보(전화번호·주소)는 쓰지 마세요." aria-label="문의 내용" />
          <div className="qna-form-foot">
            <label className="check-line small">
              <input type="checkbox" checked={secret} onChange={(e) => setSecret(e.target.checked)} /> 비밀글 (나와 판매자만 봄)
            </label>
            <span className="muted small">{content.trim().length} / 2,000</span>
            <button type="button" className="line-btn" onClick={() => setWriting(false)}>
              취소
            </button>
            <button type="submit" disabled={busy || content.trim().length < 10}>
              등록
            </button>
          </div>
        </form>
      )}
      {error && <p className="error">{error}</p>}
      {!d ? (
        !error && <p className="muted small">불러오는 중…</p>
      ) : d.rows.length === 0 ? (
        <p className="empty">아직 문의가 없습니다.</p>
      ) : (
        <ul className="qna-list">
          {d.rows.map((q) => {
            const hidden = q.inquiryContent == null
            const isOpen = open === q.consultId && !hidden
            return (
              <li key={q.consultId} className={isOpen ? 'open' : ''}>
                <button type="button" className="qna-row" disabled={hidden} aria-expanded={isOpen}
                  onClick={() => setOpen(isOpen ? null : q.consultId)}>
                  <span className={`qna-status${q.consultStatus === '완료' ? ' done' : ''}`}>{STATUS_LABEL[q.consultStatus]}</span>
                  <span className="qna-title">
                    {hidden ? <span className="muted">🔒 비밀글입니다.</span> : (q.secretYn === 'Y' ? '🔒 ' : '') + q.inquiryContent}
                  </span>
                  <span className="muted small">{q.writer}{q.mine && ' (나)'}</span>
                  <span className="muted small">{when(q.startedAt, false)}</span>
                </button>
                {isOpen && (
                  <div className="qna-body">
                    <p className="pre"><b>Q.</b> {q.inquiryContent}</p>
                    {q.answerContent ? (
                      <p className="pre reply"><b>A.</b> {q.answerContent} <span className="muted small">{q.endedAt && when(q.endedAt, false)}</span></p>
                    ) : (
                      <p className="muted small">판매자가 확인 후 답변드릴게요.</p>
                    )}
                    {q.mine && q.consultStatus === '대기' && (
                      <p className="small">
                        <Link to="/mypage/inquiries" className="underline">고치기</Link>{' · '}
                        <button type="button" className="text-btn underline" onClick={() => remove(q)}>지우기</button>
                      </p>
                    )}
                  </div>
                )}
              </li>
            )
          })}
        </ul>
      )}
      {pages > 1 && (
        <div className="admin-pages">
          <button type="button" className="line-btn" disabled={page <= 0} onClick={() => setPage(page - 1)}>이전</button>
          <span className="small">{page + 1} / {pages}</span>
          <button type="button" className="line-btn" disabled={page >= pages - 1} onClick={() => setPage(page + 1)}>다음</button>
        </div>
      )}
    </section>
  )
}
