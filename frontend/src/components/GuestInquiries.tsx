import { useEffect, useState, type FormEvent } from 'react'
import { ApiFailure } from '../api/client'
import { deleteGuestInquiry, fetchGuestInquiries, INQUIRY_TYPES, STATUS_LABEL, TYPE_LABEL, writeGuestInquiry, type InquiryType, type MyInquiry } from '../api/inquiries'
import { when } from '../api/orders'

type Line = { productId: number; productName: string }

/** 비회원 주문 상세의 1:1 문의: 이 주문에 대해 묻고 답변을 봄 (늘 비밀글, 대기면 지우기) */
export default function GuestInquiries({ orderNo, lines }: { orderNo: string; lines: Line[] }) {
  const [rows, setRows] = useState<MyInquiry[] | null>(null)
  const [open, setOpen] = useState(false)
  const [type, setType] = useState<InquiryType>('주문')
  const [productId, setProductId] = useState('')
  const [content, setContent] = useState('')
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const [version, setVersion] = useState(0)

  useEffect(() => {
    fetchGuestInquiries(orderNo).then(setRows).catch(() => setRows([]))
  }, [orderNo, version])

  const products = [...new Map(lines.map((l) => [l.productId, l])).values()]

  async function submit(e: FormEvent) {
    e.preventDefault()
    setBusy(true)
    setError(null)
    try {
      await writeGuestInquiry(orderNo, { consultType: type, productId: productId ? Number(productId) : null, content })
      setContent('')
      setOpen(false)
      setVersion((v) => v + 1)
    } catch (err) {
      setError(err instanceof ApiFailure ? err.message : '서버에 연결하지 못했습니다.')
    } finally {
      setBusy(false)
    }
  }

  async function remove(id: number) {
    if (!confirm('이 문의를 지울까요?')) return
    try {
      await deleteGuestInquiry(orderNo, id)
      setVersion((v) => v + 1)
    } catch (err) {
      alert(err instanceof ApiFailure ? err.message : '서버에 연결하지 못했습니다.')
    }
  }

  return (
    <section className="guest-inquiries">
      <h2 className="sec-title">
        1:1 문의
        {!open && (
          <button type="button" className="text-btn underline small" onClick={() => setOpen(true)}>
            이 주문 문의하기
          </button>
        )}
      </h2>
      {open && (
        <form onSubmit={submit} className="qna-form inquiry-form">
          <div className="inquiry-fields">
            <select value={type} onChange={(e) => setType(e.target.value as InquiryType)} aria-label="문의 종류">
              {INQUIRY_TYPES.map((t) => (
                <option key={t} value={t}>{TYPE_LABEL[t]}</option>
              ))}
            </select>
            <select value={productId} onChange={(e) => setProductId(e.target.value)} aria-label="상품" required={type === '상품문의'}>
              <option value="">{type === '상품문의' ? '상품을 골라 주세요' : '상품 (고르지 않아도 됨)'}</option>
              {products.map((p) => (
                <option key={p.productId} value={p.productId}>{p.productName}</option>
              ))}
            </select>
          </div>
          <textarea value={content} onChange={(e) => setContent(e.target.value)} rows={5} minLength={10} maxLength={2000}
            placeholder="문의 내용을 10자 이상 써 주세요. 답변은 이 화면(비회원 주문 조회)에서 볼 수 있습니다." required />
          {error && <p className="error">{error}</p>}
          <div className="qna-form-foot">
            <button type="submit" disabled={busy}>{busy ? '보내는 중…' : '문의 보내기'}</button>
            <button type="button" className="line-btn" onClick={() => setOpen(false)}>닫기</button>
          </div>
        </form>
      )}
      {rows && rows.length === 0 && !open && <p className="muted small">이 주문으로 남긴 문의가 없습니다.</p>}
      {rows && rows.length > 0 && (
        <ul className="qna-list">
          {rows.map((r) => (
            <li key={r.consultId}>
              <p className="small muted">
                {TYPE_LABEL[r.consultType]}
                {r.productName && ` · ${r.productName}`} · {when(r.startedAt)} · <b>{STATUS_LABEL[r.consultStatus]}</b>
                {r.consultStatus === '대기' && (
                  <>
                    {' '}
                    <button type="button" className="text-btn underline" onClick={() => remove(r.consultId)}>지우기</button>
                  </>
                )}
              </p>
              <p className="pre">{r.inquiryContent}</p>
              {r.answerContent && (
                <p className="pre reply">
                  <b>답변</b> {r.endedAt && <span className="muted small">{when(r.endedAt)}</span>}
                  <br />
                  {r.answerContent}
                </p>
              )}
            </li>
          ))}
        </ul>
      )}
    </section>
  )
}
