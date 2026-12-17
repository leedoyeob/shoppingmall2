import { useEffect, useState } from 'react'
import { ApiFailure } from '../api/client'
import { MEMBER, previewCancel, requestCancel, type CancelPick, type CancelQuote, type OrderBase, type OrderView } from '../api/orders'
import { krw } from '../api/products'

const msg = (e: unknown) => (e instanceof ApiFailure ? e.message : '서버에 연결하지 못했습니다.')

/**
 * 결제 뒤 발송 전 취소 신청. 상품·수량을 고르면 서버가 환불 금액을 계산해 보여 줌 (계산은 서버 한 곳).
 * 발송 전 취소는 승인 없이 바로 완료되고 카드 승인이 취소됨.
 */
export default function CancelModal({ view, onDone, onClose, base = MEMBER }: { view: OrderView; onDone: (message: string) => void; onClose: () => void; base?: OrderBase }) {
  const lines = view.lines.filter((l) => (view.cancelable[l.orderCode] ?? 0) > 0)
  // 처음에는 취소할 수 있는 수량 전부를 고른 상태 (주문 전체 취소가 가장 흔함)
  const [qty, setQty] = useState<Record<number, number>>(() => Object.fromEntries(lines.map((l) => [l.orderCode, view.cancelable[l.orderCode]])))
  const [reason, setReason] = useState('')
  const [quote, setQuote] = useState<{ key: string; q: CancelQuote | null; error: string | null } | null>(null)
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<string | null>(null)

  const picks: CancelPick[] = Object.entries(qty)
    .filter(([, q]) => q > 0)
    .map(([code, q]) => ({ orderCode: Number(code), qty: q }))
  const key = JSON.stringify(picks)

  useEffect(() => {
    if (picks.length === 0) return
    let stop = false
    const t = setTimeout(() => {
      previewCancel(base, view.head.orderNo, picks)
        .then((q) => !stop && setQuote({ key, q, error: null }))
        .catch((e) => !stop && setQuote({ key, q: null, error: msg(e) }))
    }, 200)
    return () => {
      stop = true
      clearTimeout(t)
    }
    // picks는 key로 바뀜을 알아챔
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [key, view.head.orderNo])

  const fresh = quote?.key === key && picks.length > 0
  const q = fresh ? quote?.q : null

  async function submit() {
    setBusy(true)
    setError(null)
    try {
      const r = await requestCancel(base, view.head.orderNo, picks, reason)
      onDone(r.message)
    } catch (e) {
      setError(msg(e))
    } finally {
      setBusy(false)
    }
  }

  return (
    <div className="modal-back" role="dialog" aria-modal="true" aria-label="취소 신청">
      <div className="modal modal-wide">
        <div className="modal-head">
          <b>CANCEL · 주문 취소</b>
          <button type="button" className="text-btn" aria-label="닫기" onClick={onClose} disabled={busy}>
            ✕
          </button>
        </div>
        <p className="notice small">
          발송 전이라 신청하면 바로 취소됩니다.{' '}
          {view.head.payMethod === '가상계좌' || view.head.payMethod === '무통장입금'
            ? '입금하신 돈은 환불 받을 계좌를 1원 인증으로 확인한 뒤 보내 드려요.'
            : view.head.cardName
              ? '카드 승인이 취소됩니다.'
              : '결제가 취소됩니다.'}{' '}
          취소한 뒤에는 되돌릴 수 없어요.
        </p>

        <ul className="cancel-picks">
          {lines.map((l) => {
            const max = view.cancelable[l.orderCode]
            const v = qty[l.orderCode] ?? 0
            return (
              <li key={l.orderCode}>
                <label className="check">
                  <input type="checkbox" checked={v > 0} onChange={(e) => setQty({ ...qty, [l.orderCode]: e.target.checked ? max : 0 })} />
                  <span>
                    {l.productName}
                    <span className="muted small"> {l.optionName}</span>
                  </span>
                </label>
                <select
                  aria-label={`${l.productName} 취소 수량`}
                  value={v}
                  disabled={v === 0}
                  onChange={(e) => setQty({ ...qty, [l.orderCode]: Number(e.target.value) })}
                >
                  {v === 0 && <option value={0}>-</option>}
                  {Array.from({ length: max }, (_, i) => i + 1).map((n) => (
                    <option key={n} value={n}>
                      {n}개{n === max && max < l.quantity ? ' (남은 전부)' : ''}
                    </option>
                  ))}
                </select>
              </li>
            )
          })}
        </ul>

        {view.lines.some((l) => l.bonus && l.itemStatus !== '취소') && (
          <p className="muted small">1+1 증정품은 원래 상품을 취소한 수량만큼 같이 취소됩니다. 사은품은 남은 상품을 모두 취소할 때만 같이 취소됩니다.</p>
        )}
        <label className="form">
          <span className="small">취소 이유 (선택)</span>
          <input value={reason} onChange={(e) => setReason(e.target.value)} maxLength={1000} placeholder="예: 다른 옵션으로 다시 주문할게요" />
        </label>

        {picks.length === 0 ? (
          <p className="muted small">취소할 상품을 골라 주세요.</p>
        ) : quote?.error && quote.key === key ? (
          <p className="error">{quote.error}</p>
        ) : (
          <dl className="pay-info">
            {q && q.lines.some((x) => view.lines.find((l) => l.orderCode === x.orderCode)?.bonus) && (
              <>
                <dt>같이 취소되는 증정품</dt>
                <dd>
                  {q.lines
                    .filter((x) => view.lines.find((l) => l.orderCode === x.orderCode)?.bonus)
                    .map((x) => `${x.productName.replace(' (증정)', '')} ${x.qty}개`)
                    .join(', ')}
                </dd>
              </>
            )}
            <dt>상품 환불</dt>
            <dd>{q ? krw(q.lines.reduce((s, l) => s + l.refund, 0)) : '…'}</dd>
            {q && q.shippingRefund > 0 && (
              <>
                <dt>배송비 환불</dt>
                <dd>{krw(q.shippingRefund)}</dd>
              </>
            )}
            {q && q.shippingDeduction > 0 && (
              <>
                <dt>배송비 차감</dt>
                <dd className="sale">− {krw(q.shippingDeduction)}</dd>
              </>
            )}
            <dt>
              <b>환불 금액</b>
            </dt>
            <dd>
              <b>{q ? krw(q.refundAmount) : '…'}</b>
            </dd>
            {q && q.restoredPoint > 0 && (
              <>
                <dt>적립금 복원</dt>
                <dd>{q.restoredPoint.toLocaleString('ko-KR')}원</dd>
              </>
            )}
            {q && q.couponBack > 0 && (
              <>
                <dt>쿠폰</dt>
                <dd>{q.couponBack}장 돌려드림 (기간이 지났으면 돌려드리지 못함)</dd>
              </>
            )}
          </dl>
        )}
        {q && q.shippingDeduction > 0 && (
          <p className="muted small">
            남은 상품이 무료배송 기준 금액보다 적어져서 처음에 무료였던 배송비를 환불금에서 뺍니다. 나머지도 모두 취소하면 돌려드려요.
          </p>
        )}
        {q && q.refundToCard && <p className="muted small">카드사에 따라 3~7영업일 안에 결제 취소가 반영됩니다.</p>}

        {error && <p className="error">{error}</p>}
        <button type="button" className="btn-block" disabled={busy || !q} onClick={submit}>
          {busy ? '취소하는 중…' : q?.fullCancel ? '주문 전체 취소하기' : '선택한 상품 취소하기'}
        </button>
      </div>
    </div>
  )
}
