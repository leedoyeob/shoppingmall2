import { useEffect, useRef, useState } from 'react'
import { Link, useLocation, useNavigate, useSearchParams } from 'react-router-dom'
import { ApiFailure } from '../api/client'
import { detailPath, GUEST, MEMBER, payClaimFee, payOrder, savePlaced, type EasyPay } from '../api/orders'
import { TOSS_ORDER_PREFIX } from '../components/tossPay'
import { useCartCount } from '../cart/useCartCount'

/**
 * 결제사 결제창에서 돌아오는 화면. 카드 인증만 끝난 상태라 여기서 서버에 승인을 시켜야 결제됨.
 * 금액은 주소에 온 값을 쓰지 않음 (서버가 DB 금액으로 승인). 새로고침해도 같은 번호라 한 번만 결제됨
 */
export default function PayReturnPage() {
  const [q] = useSearchParams()
  const location = useLocation()
  const navigate = useNavigate()
  const { refresh } = useCartCount()
  const sent = useRef(false)
  const [error, setError] = useState<{ text: string; login?: boolean; retry?: boolean } | null>(null)
  const [tries, setTries] = useState(0)

  const orderNo = q.get('no') ?? ''
  const guest = q.get('guest') === '1'
  const base = guest ? GUEST : MEMBER
  const claim = q.get('claim')
  const paymentKey = q.get('paymentKey')
  const orderId = q.get('orderId') ?? ''
  const failMessage = q.get('message')

  useEffect(() => {
    if (sent.current || !paymentKey || !orderId.startsWith(TOSS_ORDER_PREFIX)) return
    sent.current = true
    const easy = q.get('easy') as EasyPay | null
    const body = {
      cardCompanyCode: easy ? null : q.get('card'), installmentMonths: Number(q.get('months') ?? 0) || 0, idempotencyKey: orderId.slice(TOSS_ORDER_PREFIX.length),
      simulateDecline: false, easyPayProvider: easy, windowToken: paymentKey,
    }
    const run = claim ? payClaimFee(base, orderNo, Number(claim), body).then((f) => ({ ...f, paid: f.paid >= f.fee })) : payOrder(base, orderNo, body)
    run
      .then((r) => {
        if (!r.paid && !r.checking) return setError({ text: r.message })
        savePlaced(null)
        refresh()
        navigate(detailPath(base, orderNo) + (r.paid && !claim ? '?done=1' : ''), { replace: true })
      })
      .catch((e) => {
        const f = e instanceof ApiFailure ? e : null
        if (f?.error.code === 'PAY_CHECKING') return navigate(detailPath(base, orderNo), { replace: true })
        if (f?.status === 401) return setError({ text: '로그인이 풀려 아직 결제하지 않았습니다. 주문은 저장돼 있습니다.', login: true })
        if (f && (f.status < 500 || f.error.code === 'PAY_PG_ERROR')) return setError({ text: f.message })
        setError({ text: '연결이 끊겨 결과를 확인하지 못했습니다. 다시 확인해도 두 번 결제되지 않습니다.', retry: true })
      })
  }, [q, paymentKey, orderId, orderNo, base, claim, navigate, refresh, tries])

  const shown = error ?? (paymentKey ? null : { text: failMessage ? `결제하지 않았습니다. ${failMessage}` : '결제를 마치지 않았습니다.' })
  if (!shown) return <p className="center muted">결제를 확인하고 있습니다. 창을 닫지 말아 주세요…</p>
  return (
    <div className="empty">
      <p>{shown.text}</p>
      {'retry' in shown && shown.retry ? (
        <button
          type="button"
          onClick={() => {
            sent.current = false
            setError(null)
            setTries((n) => n + 1)
          }}
        >
          결제 결과 확인
        </button>
      ) : 'login' in shown && shown.login && !guest ? (
        <Link to="/login" state={{ from: location.pathname + location.search }} className="hero-link dark">
          다시 로그인하고 결제 마치기 →
        </Link>
      ) : (
        <Link to={detailPath(base, orderNo)} className="hero-link dark">
          주문으로 돌아가기 →
        </Link>
      )}
    </div>
  )
}
