import { useState, type FormEvent } from 'react'
import { Link, useLocation, useNavigate } from 'react-router-dom'
import { ApiFailure } from '../api/client'
import { sendLookupCode, verifyLookup } from '../api/orders'

const msg = (e: unknown) => (e instanceof ApiFailure ? e.message : '서버에 연결하지 못했습니다.')

/** 비회원 주문 조회: 주문번호 + 주문할 때 인증한 휴대폰 → 인증번호 → 그 주문 상세 (이 브라우저에서 잠시 볼 수 있음) */
export default function GuestLookupPage() {
  const navigate = useNavigate()
  const state = useLocation().state as { orderNo?: string; expired?: boolean } | null
  const [orderNo, setOrderNo] = useState(state?.orderNo ?? '')
  const [phone, setPhone] = useState('')
  const [code, setCode] = useState('')
  const [sent, setSent] = useState<string | null>(null)
  const [note, setNote] = useState<string | null>(state?.expired ? '주문을 보려면 휴대폰 인증을 해 주세요. (인증하면 이 브라우저에서 잠시 볼 수 있습니다)' : null)
  const [error, setError] = useState<string | null>(null)
  const [busy, setBusy] = useState(false)
  const key = `${orderNo.trim()}|${phone}`

  async function send() {
    setBusy(true)
    setError(null)
    try {
      const r = await sendLookupCode(orderNo.trim(), phone)
      setSent(key)
      setCode('')
      setNote(r.devCode ? `인증번호를 보냈습니다. (개발 서버: ${r.devCode})` : '인증번호를 보냈습니다.')
    } catch (e) {
      setError(msg(e))
    } finally {
      setBusy(false)
    }
  }

  async function verify(e: FormEvent) {
    e.preventDefault()
    setBusy(true)
    setError(null)
    try {
      const r = await verifyLookup(orderNo.trim(), phone, code)
      navigate(`/guest/orders/${r.orderNo}`, { replace: true })
    } catch (err) {
      setError(msg(err))
      if (err instanceof ApiFailure && err.error.code === 'PHONE_CODE_EXPIRED') setSent(null)
    } finally {
      setBusy(false)
    }
  }

  return (
    <form className="form narrow" onSubmit={verify}>
      <h1>비회원 주문 조회</h1>
      {note && <p className="notice small">{note}</p>}
      <label>
        주문번호
        <input value={orderNo} onChange={(e) => setOrderNo(e.target.value)} placeholder="예: 20261208-000001" required />
      </label>
      <div className="row">
        <label>
          휴대폰
          <input value={phone} onChange={(e) => setPhone(e.target.value)} inputMode="tel" placeholder="주문할 때 인증한 번호" required />
        </label>
        <button type="button" className="line-btn" onClick={send} disabled={busy || !orderNo.trim() || !phone}>
          {sent ? '다시 받기' : '인증번호 받기'}
        </button>
      </div>
      {sent === key && (
        <label>
          인증번호
          <input value={code} onChange={(e) => setCode(e.target.value.replace(/\D/g, '').slice(0, 6))} inputMode="numeric" placeholder="6자리" autoFocus />
        </label>
      )}
      {error && <p className="error">{error}</p>}
      <button type="submit" disabled={busy || sent !== key || code.length !== 6}>
        {busy ? '확인 중…' : '주문 보기'}
      </button>
      <p className="sub">
        회원이면 <Link to="/login" state={{ from: '/mypage/orders' }}>로그인</Link>해서 주문내역을 보세요.
      </p>
    </form>
  )
}
