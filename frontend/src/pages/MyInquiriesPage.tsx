import { useEffect, useState, type FormEvent } from 'react'
import { Link, Navigate, useSearchParams } from 'react-router-dom'
import { ApiFailure } from '../api/client'
import {
  deleteInquiry, fetchMyInquiries, INQUIRY_TYPES, STATUS_LABEL, TYPE_LABEL, updateInquiry, writeInquiry,
  type InquiryType, type MyInquiry,
} from '../api/inquiries'
import { fetchOrders, when, type OrderSummary } from '../api/orders'
import { useAuth } from '../auth/useAuth'
import MypageTabs from '../components/MypageTabs'

const msg = (e: unknown) => (e instanceof ApiFailure ? e.message : '서버에 연결하지 못했습니다.')

/**
 * 마이페이지 1:1 문의: 쓰기(종류 · 주문 고르기) · 내 문의 목록(상품 Q&A 포함) · 답변 전이면 고치기·지우기.
 * 주문 상세의 '문의하기'는 ?orderNo=… 로 와서 그 주문을 골라 둔 채 쓰기 칸을 엶
 */
export default function MyInquiriesPage() {
  const { member, ready } = useAuth()
  const [params, setParams] = useSearchParams()
  const presetOrder = params.get('orderNo') ?? ''
  const [rows, setRows] = useState<MyInquiry[] | null>(null)
  const [orders, setOrders] = useState<OrderSummary[]>([])
  const [version, setVersion] = useState(0)
  const [error, setError] = useState<string | null>(null)
  const [done, setDone] = useState<string | null>(null)
  const [open, setOpen] = useState<number | null>(null)
  const [writing, setWriting] = useState(!!presetOrder)
  const [editing, setEditing] = useState<MyInquiry | null>(null)

  useEffect(() => {
    if (!member) return
    fetchMyInquiries().then(setRows).catch((e) => setError(msg(e)))
  }, [member, version])
  useEffect(() => {
    if (!member) return
    fetchOrders().then(setOrders).catch(() => setOrders([]))
  }, [member])

  if (ready && !member) return <Navigate to="/login" replace state={{ from: '/mypage/inquiries' }} />

  async function remove(r: MyInquiry) {
    if (!confirm('이 문의를 지울까요?')) return
    setError(null)
    try {
      await deleteInquiry(r.consultId)
      setDone('문의를 지웠습니다.')
      setVersion((v) => v + 1)
    } catch (e) {
      setError(msg(e))
    }
  }

  const saved = (text: string) => {
    setDone(text)
    setWriting(false)
    setEditing(null)
    if (presetOrder) setParams({}, { replace: true })
    setVersion((v) => v + 1)
  }

  return (
    <section className="mypage">
      <div className="list-head">
        <h1>INQUIRY</h1>
        <p>1:1 문의</p>
      </div>
      <MypageTabs />
      {done && <p className="notice small">{done}</p>}
      {error && <p className="error">{error}</p>}

      {writing || editing ? (
        <InquiryForm
          key={editing?.consultId ?? 'new'}
          orders={orders}
          presetOrder={presetOrder}
          existing={editing}
          onCancel={() => { setWriting(false); setEditing(null) }}
          onSaved={saved}
        />
      ) : (
        <div className="qna-head">
          <p className="muted small">보통 하루 안에 답변드려요 (주말·공휴일 제외). 답변이 시작되면 고치거나 지울 수 없어요.</p>
          <button type="button" className="line-btn" onClick={() => { setDone(null); setWriting(true) }}>
            문의하기
          </button>
        </div>
      )}

      <h2 className="sec-title">MY INQUIRY · 내 문의 {rows?.length ?? 0}</h2>
      {!rows ? (
        <p className="center muted">불러오는 중…</p>
      ) : rows.length === 0 ? (
        <p className="empty">아직 문의가 없습니다.</p>
      ) : (
        <ul className="qna-list">
          {rows.map((r) => {
            const isOpen = open === r.consultId
            return (
              <li key={r.consultId} className={isOpen ? 'open' : ''}>
                <button type="button" className="qna-row mine" aria-expanded={isOpen} onClick={() => setOpen(isOpen ? null : r.consultId)}>
                  <span className={`qna-status${r.consultStatus === '완료' ? ' done' : ''}`}>{STATUS_LABEL[r.consultStatus]}</span>
                  <span className="qna-kind small">{TYPE_LABEL[r.consultType]}</span>
                  <span className="qna-title">{(r.secretYn === 'Y' && r.consultType === '상품문의' ? '🔒 ' : '') + r.inquiryContent}</span>
                  <span className="muted small">{when(r.startedAt, false)}</span>
                </button>
                {isOpen && (
                  <div className="qna-body">
                    <p className="muted small">
                      {r.orderNo && <>주문 <Link to={`/mypage/orders/${r.orderNo}`} className="underline">{r.orderNo}</Link> · </>}
                      {r.productName && <>상품 <Link to={`/product/${r.productId}#qna`} className="underline">{r.productName}</Link></>}
                    </p>
                    <p className="pre"><b>Q.</b> {r.inquiryContent}</p>
                    {r.answerContent ? (
                      <p className="pre reply"><b>A.</b> {r.answerContent} <span className="muted small">{r.endedAt && when(r.endedAt)}</span></p>
                    ) : (
                      <p className="muted small">{r.consultStatus === '진행중' ? '담당자가 확인하고 있어요.' : '답변을 기다리고 있어요.'}</p>
                    )}
                    {r.consultStatus === '대기' && (
                      <p className="small">
                        <button type="button" className="text-btn underline" onClick={() => { setDone(null); setEditing(r) }}>고치기</button>{' · '}
                        <button type="button" className="text-btn underline" onClick={() => remove(r)}>지우기</button>
                      </p>
                    )}
                  </div>
                )}
              </li>
            )
          })}
        </ul>
      )}
    </section>
  )
}

function InquiryForm({ orders, presetOrder, existing, onCancel, onSaved }: {
  orders: OrderSummary[]
  presetOrder: string
  existing: MyInquiry | null
  onCancel: () => void
  onSaved: (text: string) => void
}) {
  const [type, setType] = useState<InquiryType>(existing?.consultType ?? (presetOrder ? '배송' : '주문'))
  const [orderNo, setOrderNo] = useState(existing?.orderNo ?? presetOrder)
  const [content, setContent] = useState(existing?.inquiryContent ?? '')
  const [secret, setSecret] = useState(existing ? existing.secretYn === 'Y' : true)
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<string | null>(null)
  // 상품문의는 상품 상세 Q&A에서 (어떤 상품인지 필요). 여기선 주문을 골랐을 때 그 주문 상품으로 묻지 않음 → 종류 3개만
  const types = existing ? [existing.consultType] : INQUIRY_TYPES.filter((t) => t !== '상품문의')

  async function submit(e: FormEvent) {
    e.preventDefault()
    setBusy(true)
    setError(null)
    try {
      if (existing) {
        await updateInquiry(existing.consultId, { secret, content })
        onSaved('문의를 고쳤습니다.')
      } else {
        await writeInquiry({ consultType: type, orderNo: orderNo || null, secret: true, content })
        onSaved('문의를 남겼습니다. 답변이 오면 여기서 볼 수 있어요.')
      }
    } catch (err) {
      setError(msg(err))
    } finally {
      setBusy(false)
    }
  }

  return (
    <form className="qna-form inquiry-form" onSubmit={submit}>
      <div className="inquiry-fields">
        <label>
          <span className="small">문의 종류</span>
          <select value={type} disabled={!!existing} onChange={(e) => setType(e.target.value as InquiryType)}>
            {types.map((t) => <option key={t} value={t}>{TYPE_LABEL[t]}</option>)}
          </select>
        </label>
        {!existing && (
          <label>
            <span className="small">주문 {type === '취소교환반품' ? '(필수)' : '(선택)'}</span>
            <select value={orderNo} onChange={(e) => setOrderNo(e.target.value)}>
              <option value="">{type === '취소교환반품' ? '주문을 골라 주세요' : '주문 없이 문의'}</option>
              {orders.map((o) => (
                <option key={o.orderNo} value={o.orderNo}>
                  {o.orderNo} · {o.firstProductName}{o.lineCount > 1 ? ` 외 ${o.lineCount - 1}` : ''} · {o.orderStatus}
                </option>
              ))}
            </select>
          </label>
        )}
      </div>
      {!existing && <p className="muted small">상품의 사이즈·소재 문의는 상품 화면의 Q&amp;A에 남기면 다른 분들도 볼 수 있어요.</p>}
      <textarea value={content} onChange={(e) => setContent(e.target.value)} rows={6} maxLength={2000}
        placeholder="문의 내용을 10자 이상 써 주세요." aria-label="문의 내용" />
      {error && <p className="error small">{error}</p>}
      <div className="qna-form-foot">
        {existing?.consultType === '상품문의' && (
          <label className="check-line small">
            <input type="checkbox" checked={secret} onChange={(e) => setSecret(e.target.checked)} /> 비밀글
          </label>
        )}
        <span className="muted small">{content.trim().length} / 2,000</span>
        <button type="button" className="line-btn" onClick={onCancel}>취소</button>
        <button type="submit" disabled={busy || content.trim().length < 10 || (type === '취소교환반품' && !orderNo && !existing)}>
          {existing ? '고치기' : '등록'}
        </button>
      </div>
    </form>
  )
}
