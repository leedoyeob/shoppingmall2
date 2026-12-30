import { useEffect, useState } from 'react'
import { Link, Navigate, useNavigate, useParams, useSearchParams } from 'react-router-dom'
import { ApiFailure } from '../api/client'
import {
  boxLabel,
  cancelOrder,
  changePayMethod,
  claimLabel,
  confirmOrder,
  endLookup,
  fakeDeposit,
  fetchOrder,
  GUEST,
  MEMBER,
  statusLabel,
  until,
  when,
  withdrawClaim,
  type Claim,
  type OrderView,
} from '../api/orders'
import { krw } from '../api/products'
import { useAuth } from '../auth/useAuth'
import { useCartCount } from '../cart/useCartCount'
import CancelModal from '../components/CancelModal'
import PayModal from '../components/PayModal'
import RefundAccountBox from '../components/RefundAccountBox'
import ReturnModal from '../components/ReturnModal'
import PickupForm from '../components/PickupForm'
import GuestInquiries from '../components/GuestInquiries'
import ReviewModal from '../components/ReviewModal'
import ProductImage from '../components/ProductImage'
import { useSite } from '../site/useSite'

const msg = (e: unknown) => (e instanceof ApiFailure ? e.message : '서버에 연결하지 못했습니다.')

/**
 * 주문 상세 (주문 완료 화면 겸용: ?done=1). 결제 전이면 결제하기·주문 취소, 결제 뒤 발송 전이면 취소 신청.
 * guest: 비회원 주문 (/guest/orders/번호) — 이 브라우저가 조회 인증한 주문만, 인증이 끝나면 조회 화면으로. 적립금 줄은 없음
 */
export default function OrderDetailPage({ guest = false }: { guest?: boolean }) {
  const base = guest ? GUEST : MEMBER
  const navigate = useNavigate()
  const orderNo = useParams().orderNo ?? ''
  const [params] = useSearchParams()
  const { member, ready } = useAuth()
  const { shipping } = useSite()
  const { refresh } = useCartCount()
  const [loaded, setLoaded] = useState<{ no: string; view: OrderView; v: number } | null>(null)
  const [version, setVersion] = useState(0)
  const [error, setError] = useState<string | null>(null)
  const [paying, setPaying] = useState(false)
  const [busy, setBusy] = useState(false)
  const [canceling, setCanceling] = useState(false)
  const [returning, setReturning] = useState(false)
  const [feeClaim, setFeeClaim] = useState<Claim | null>(null)
  const [pickupClaim, setPickupClaim] = useState<number | null>(null)
  const [done, setDone] = useState<string | null>(null)
  const [reviewing, setReviewing] = useState<OrderView['lines'][number] | null>(null)

  const [expired, setExpired] = useState(false)

  useEffect(() => {
    if (!guest && !member) return
    fetchOrder(base, orderNo)
      .then((view) => setLoaded({ no: orderNo, view, v: version }))
      .catch((e) => {
        if (guest && e instanceof ApiFailure && e.status === 401) setExpired(true)
        else setError(msg(e))
      })
  }, [guest, base, member, orderNo, version])

  // 비회원: 조회 인증이 없거나 끝났으면 주문번호를 채운 조회 화면으로
  if (expired) return <Navigate to="/guest/orders" replace state={{ orderNo, expired: true }} />
  if (!guest && ready && !member) return <Navigate to="/login" replace state={{ from: `/mypage/orders/${orderNo}` }} />
  const view = loaded?.no === orderNo ? loaded.view : null
  if (!view) return <p className="center muted">{error ?? '불러오는 중…'}</p>
  const h = view.head
  const unpaid = h.orderStatus === '주문접수' && h.payStatus === '미결제'
  const justDone = params.get('done') === '1' && h.payStatus === '결제완료'
  const canCancel = Object.values(view.cancelable).some((n) => n > 0)
  const canReturn = Object.values(view.returns.returnable).some((n) => n > 0)
  // 운송장이 나온 상자부터 고객에게 보여 줌 (포장 중인 상자·취소한 상자는 창고 안의 일)
  const sentBoxes = view.boxes.filter((b) => ['배송대기', '배송중', '배송완료', '배송실패'].includes(b.shipmentStatus))
  const paidBy = ['결제완료', '부분취소', '결제취소'].includes(h.payStatus ?? '')
  /** 돈을 돌려주는 길: 입금형은 계좌로 보냄, 카드는 승인취소, 간편결제는 결제 취소 */
  const depositPaid = view.head.payMethod === '가상계좌' || view.head.payMethod === '무통장입금'
  const refundWay = depositPaid ? '계좌 환불' : view.head.cardName ? '카드 승인취소' : '결제 취소'
  const refunded = view.claims.filter((c) => c.refundStatus === '완료').reduce((s, c) => s + c.refundAmount, 0)
  const refunding = view.claims.some((c) => c.refundStatus === '요청' || c.refundStatus === '처리중' || c.refundStatus === '실패')

  async function withdraw(c: Claim) {
    if (!confirm(`${c.productName} ${c.claimType} 신청을 철회할까요?`)) return
    setBusy(true)
    setError(null)
    try {
      await withdrawClaim(base, orderNo, c.claimId)
      setDone('신청을 철회했습니다.')
      setVersion((v) => v + 1)
    } catch (e) {
      setError(msg(e))
    } finally {
      setBusy(false)
    }
  }

  async function confirmPurchase() {
    const point = view?.confirm.earnPoint ?? 0
    const ask =
      '구매확정할까요?\n구매확정하면 반품·교환을 신청할 수 없어요.' + (point > 0 ? `\n적립금 ${point.toLocaleString('ko-KR')}원이 바로 들어옵니다.` : '')
    if (!confirm(ask)) return
    setBusy(true)
    setError(null)
    try {
      const r = await confirmOrder(base, orderNo)
      setDone(r.message)
      setVersion((v) => v + 1)
    } catch (e) {
      setError(msg(e))
      setVersion((v) => v + 1)
    } finally {
      setBusy(false)
    }
  }

  async function depositAction(kind: 'deposit' | 'change') {
    if (kind === 'change' && !confirm('입금 계좌를 접고 다른 결제수단으로 바꿀까요? (이 계좌로는 더 입금하지 마세요)')) return
    setBusy(true)
    setError(null)
    try {
      if (kind === 'deposit') {
        const r = await fakeDeposit(base, orderNo)
        setDone(r.message)
        refresh()
      } else {
        await changePayMethod(base, orderNo)
        setDone('입금 계좌를 접었습니다. 다른 결제수단으로 결제해 주세요.')
      }
      setVersion((v) => v + 1)
    } catch (e) {
      setError(msg(e))
      setVersion((v) => v + 1)
    } finally {
      setBusy(false)
    }
  }

  async function cancel() {
    if (!confirm('이 주문을 취소할까요?')) return
    setBusy(true)
    setError(null)
    try {
      await cancelOrder(base, orderNo)
      setVersion((v) => v + 1)
    } catch (e) {
      setError(msg(e))
    } finally {
      setBusy(false)
    }
  }

  return (
    <section className="order-detail">
      {justDone ? (
        <div className="done-box">
          <h1>THANK YOU</h1>
          <p>주문이 완료되었습니다.</p>
          <p className="muted small">
            주문번호 <b>{h.orderNo}</b>
            {h.promisedShipDate && ` · ${until(h.promisedShipDate, false)} 발송 예정`}
          </p>
        </div>
      ) : (
        <div className="list-head">
          <h1>ORDER</h1>
          <p>주문 상세</p>
        </div>
      )}

      <div className="order-head-line">
        <span>
          {when(h.orderedAt)} · 주문번호 {h.orderNo}
        </span>
        <b className="order-status">{statusLabel(h.orderStatus, h.payStatus)}</b>
        {!guest && (
          <Link to={`/mypage/inquiries?orderNo=${h.orderNo}`} className="small underline">
            이 주문 문의하기
          </Link>
        )}
      </div>

      {unpaid && view.deposit?.overpaid && (
        <div className="notice deposit-box">
          <p>
            <b>결제 금액보다 많이 입금되었습니다.</b> 결제할 금액은 {krw(view.deposit.amount)}입니다. 관리자에게 문의가 자동으로 접수되었고, 확인한 뒤 안내해 드립니다. 다시 입금하지 마세요.
          </p>
        </div>
      )}
      {unpaid && view.deposit && !view.deposit.overpaid && (
        <div className="notice deposit-box">
          <p>
            <b>{view.deposit.payMethod} 입금을 기다리고 있습니다.</b> {until(view.deposit.dueAt)} 입금하지 않으면 주문이 자동으로 취소됩니다.
          </p>
          <dl className="pay-info">
            <dt>입금할 곳</dt>
            <dd>
              <b>
                {view.deposit.bankName} {view.deposit.accountNo}
              </b>
            </dd>
            <dt>예금주</dt>
            <dd>{view.deposit.holder}</dd>
            <dt>입금할 금액</dt>
            <dd>
              <b>{krw(view.deposit.amount)}</b>
            </dd>
            <dt>입금자 이름</dt>
            <dd>{view.deposit.depositorName}</dd>
          </dl>
          <p className="muted small">
            {view.deposit.payMethod === '가상계좌'
              ? '이 주문 전용 계좌입니다. 금액이 모자라면 결제가 끝나지 않아요.'
              : '판매자가 통장에서 입금을 확인하면 결제가 끝납니다 (보통 1영업일). 입금자 이름이 다르면 고객센터로 알려 주세요.'}
          </p>
          <div className="pay-wait-buttons">
            {view.deposit.payMethod === '가상계좌' && (
              <button type="button" onClick={() => depositAction('deposit')} disabled={busy}>
                시험 입금 (가짜 은행)
              </button>
            )}
            <button type="button" className="line-btn" onClick={() => depositAction('change')} disabled={busy}>
              결제수단 바꾸기
            </button>
            <button type="button" className="line-btn" onClick={cancel} disabled={busy}>
              주문 취소
            </button>
          </div>
        </div>
      )}
      {unpaid && view.payChecking && (
        <div className="notice pay-wait">
          <p>
            <b>결제 결과를 확인하고 있습니다.</b> 두 번 결제되지 않게 잠시 새 결제를 막았습니다. 보통 몇 분 안에 끝나고, 결제되지 않았으면 다시 결제할 수 있습니다.
          </p>
          <div className="pay-wait-buttons">
            <button type="button" onClick={() => setVersion((v) => v + 1)} disabled={busy}>
              결과 새로 보기
            </button>
          </div>
        </div>
      )}
      {unpaid && !view.deposit && !view.payChecking && (
        <div className="notice pay-wait">
          <p>
            아직 결제하지 않은 주문입니다. <b>{until(h.paymentDueAt)}</b> 결제하지 않으면 자동으로 취소됩니다.
            {h.failReason && <span className="warn"> 마지막 결제 실패: {h.failReason}</span>}
          </p>
          <div className="pay-wait-buttons">
            <button type="button" onClick={() => setPaying(true)} disabled={busy}>
              {krw(h.finalAmount)} 결제하기
            </button>
            <button type="button" className="line-btn" onClick={cancel} disabled={busy}>
              주문 취소
            </button>
          </div>
        </div>
      )}
      {h.orderStatus === '주문취소' && (
        <p className="notice">
          {when(h.canceledAt)} 주문이 취소되었습니다 ({h.cancelType}).
        </p>
      )}
      {done && <p className="notice">{done}</p>}
      {view.refund && (
        <RefundAccountBox
          base={base}
          orderNo={h.orderNo}
          info={view.refund}
          ordererName={h.ordererName ?? ''}
          onChanged={(m) => {
            setDone(m || null)
            setVersion((v) => v + 1)
          }}
        />
      )}
      {error && <p className="error">{error}</p>}

      <h2 className="sec-title">ITEMS</h2>
      <ul className="order-lines">
        {view.lines.map((l) => (
          <li key={l.orderCode} className={l.itemStatus === '취소' ? 'is-off' : ''}>
            <Link to={`/product/${l.productId}`} className="cart-thumb">
              <ProductImage src={l.imageUrl} alt={l.productName} />
            </Link>
            <span className="cart-info">
              <Link to={`/product/${l.productId}`}>{l.productName}</Link>
              <span className="muted small">
                {l.optionName} · {l.quantity}개 · {krw(l.salePrice)}
                {l.promoType && (
                  <span className="tag promo-tag" title={l.promoName ?? ''}>
                    {l.bonus ? (l.promoType === '1+1' ? `1+1 증정 (${l.parentOrderCode}번 상품)` : '사은품') : l.promoType}
                  </span>
                )}
              </span>
              {l.itemStatus && l.itemStatus !== '정상' && (
                <span className="warn small">
                  {({ 취소: '취소됨', 부분취소: '일부 취소됨', 반품: '반품됨', 부분반품: '일부 반품됨', 교환: '교환됨' } as Record<string, string>)[l.itemStatus] ??
                    l.itemStatus}
                </span>
              )}
              {!guest && l.confirmed && !l.bonus && (
                <span className="small">
                  {l.reviewId ? (
                    <Link to="/mypage/reviews" className="underline">
                      내 후기 보기
                    </Link>
                  ) : (
                    <button type="button" className="text-btn underline" onClick={() => setReviewing(l)}>
                      후기 쓰기
                    </button>
                  )}
                </span>
              )}
            </span>
            <b>{krw(l.itemAmount)}</b>
          </li>
        ))}
      </ul>
      {canCancel && (
        <div className="cancel-line">
          <span className="muted small">발송 전이라 바로 취소할 수 있어요. 발송된 뒤에는 받으신 다음 반품을 신청해 주세요.</span>
          <button type="button" className="line-btn" onClick={() => setCanceling(true)}>
            취소 신청
          </button>
        </div>
      )}

      {canReturn && (
        <div className="cancel-line">
          <span className="muted small">
            받은 날부터 {view.returns.days}일 안에 반품·교환을 신청할 수 있어요 (단순 변심 반품 배송비 {krw(view.returns.returnFee)}, 교환 왕복{' '}
            {krw(view.returns.exchangeFee)} · 불량·오배송은 무료).
          </span>
          <button type="button" className="line-btn" onClick={() => setReturning(true)}>
            반품·교환 신청
          </button>
        </div>
      )}

      {view.confirm.confirmable && (
        <div className="cancel-line">
          <span className="muted small">
            상품을 잘 받으셨다면 구매확정해 주세요
            {view.confirm.earnPoint > 0 && ` (적립금 ${view.confirm.earnPoint.toLocaleString('ko-KR')}원)`}.
            {view.confirm.autoAt && ` ${when(view.confirm.autoAt)}이 지나면 자동으로 구매확정돼요.`}
          </span>
          <button type="button" onClick={confirmPurchase} disabled={busy}>
            구매확정
          </button>
        </div>
      )}
      {!view.confirm.confirmable && h.orderStatus === '배송완료' && view.confirm.why && (
        <p className="muted small cancel-line">{view.confirm.why}</p>
      )}
      {h.orderStatus === '구매확정' && (
        <p className="notice">
          {when(view.confirm.confirmedAt)} 구매확정했습니다
          {view.confirm.earnedPoint > 0 && ` · 적립금 ${view.confirm.earnedPoint.toLocaleString('ko-KR')}원 적립`}.
        </p>
      )}

      {view.claims.length > 0 && (
        <>
          <h2 className="sec-title">CLAIMS · 취소·반품·교환 내역</h2>
          <table className="notice-table claim-table">
            <tbody>
              {view.claims.map((c) => (
                <tr key={c.claimId}>
                  <th>
                    {when(c.requestedAt)}
                    <br />
                    {claimLabel(c)}
                  </th>
                  <td>
                    {c.productName} <span className="muted small">{c.optionName}</span> · {c.claimQty}개
                    {c.exchangeOptionName && <span className="small"> → {c.exchangeOptionName}로 교환</span>}
                    {c.reasonType && c.claimType !== '취소' && (
                      <span className="muted small">
                        {' '}
                        · {c.reasonType}
                        {c.reasonDetail && ` (${c.reasonDetail})`}
                      </span>
                    )}
                    <br />
                    {c.claimStatus === '거절' && c.rejectReason && <span className="warn small">거절 사유: {c.rejectReason}<br /></span>}
                    {c.claimStatus === '승인' && c.returnDueDate && (
                      <span className="small">
                        {until(c.returnDueDate, false)} 회수 기사가 방문해요. 상품을 받은 상태 그대로 포장해 주세요.
                        {c.feeMethod === '동봉' && c.returnFee + c.remoteReturnFee > 0 && ` 배송비 ${krw(c.returnFee + c.remoteReturnFee)}을 상자에 넣어 주세요.`}
                        <br />
                      </span>
                    )}
                    <span className="small">
                      {c.claimType === '교환'
                        ? c.returnFee + c.remoteReturnFee > 0
                          ? `교환 배송비 ${krw(c.returnFee + c.remoteReturnFee)} (${c.feeMethod === '별도결제' ? '카드로 따로 결제' : '상자에 동봉'})`
                          : '교환 배송비 없음'
                        : c.claimStatus === '완료' || c.claimType === '취소'
                          ? c.refundAmount > 0
                            ? `환불 ${krw(c.refundAmount)}`
                            : '환불할 돈 없음'
                          : ['철회', '거절'].includes(c.claimStatus)
                            ? ''
                            : `환불 예상 ${krw(c.refundAmount)}`}
                      {c.claimType === '반품' && c.returnFee + c.remoteReturnFee > 0 && c.claimStatus !== '철회' && c.claimStatus !== '거절' &&
                        ` (반품 배송비 ${krw(c.returnFee + c.remoteReturnFee)} ${c.feeMethod === '동봉' ? '동봉' : c.feeMethod === '별도결제' ? '따로 결제' : '차감'})`}
                      {c.restoredPoint > 0 && ` · 적립금 ${c.restoredPoint.toLocaleString('ko-KR')}원 복원`}
                      {c.refundStatus === '완료' && ` · ${refundWay} 완료 ${when(c.refundedAt)}`}
                      {(c.refundStatus === '요청' || c.refundStatus === '처리중') && ` · ${refundWay} ${!depositPaid ? '처리 중' : view.refund?.needAccount ? '대기 (환불 받을 계좌를 알려 주시면 보내 드려요)' : '대기 (확인된 계좌로 3영업일 안에 보내 드려요)'}`}
                      {c.refundStatus === '실패' && ` · ${refundWay} 지연 (3영업일 안에 처리해 드려요)`}
                    </span>
                    <ClaimExtras c={c} busy={busy} onPay={() => setFeeClaim(c)} onPickup={() => setPickupClaim(pickupClaim === c.claimId ? null : c.claimId)} />
                    {pickupClaim === c.claimId && (
                      <PickupForm base={base} orderNo={orderNo} claimId={c.claimId} onCancel={() => setPickupClaim(null)}
                        onSaved={() => { setPickupClaim(null); setDone('회수지를 바꿨습니다.'); setVersion((v) => v + 1) }} />
                    )}
                    {c.claimType !== '취소' && ['접수', '승인'].includes(c.claimStatus) && (
                      <>
                        {' '}
                        <button type="button" className="text-btn underline small" disabled={busy} onClick={() => withdraw(c)}>
                          신청 철회
                        </button>
                      </>
                    )}
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </>
      )}

      {sentBoxes.length > 0 && (
        <>
          <h2 className="sec-title">DELIVERY · 배송 조회</h2>
          <table className="notice-table claim-table">
            <tbody>
              {sentBoxes.map((b) => (
                <tr key={b.dispatchId}>
                  <th>
                    {b.shipmentType !== '출고' && <span className="small">{b.shipmentType === '회수' ? '[반품·교환 회수] ' : '[교환 상품] '}</span>}
                    {b.shipmentType === '회수' ? ({ 배송대기: '회수 접수', 배송중: '회수 중', 배송완료: '창고 도착' } as Record<string, string>)[b.shipmentStatus] ?? boxLabel(b.shipmentStatus) : boxLabel(b.shipmentStatus)}
                    <br />
                    <span className="small">
                      {b.deliveredAt ? `${when(b.deliveredAt)} 받음` : b.shippedAt ? `${when(b.shippedAt)} 발송` : ''}
                    </span>
                  </th>
                  <td>
                    {b.items.map((i) => (
                      <div key={i.dispatchItemId}>
                        {i.productName} <span className="muted small">{i.optionName}</span> · {i.quantity}개
                      </div>
                    ))}
                    {b.deliveryMethod === '방문수령' ? (
                      <span className="small">창고 방문수령</span>
                    ) : b.trackingNo ? (
                      <span className="small">
                        {b.carrierName} {b.trackingNo}
                        {b.trackingUrl && (
                          <>
                            {' · '}
                            <a href={b.trackingUrl} target="_blank" rel="noreferrer" className="underline">
                              배송 조회
                            </a>
                          </>
                        )}
                        {b.carrierPhone && <span className="muted"> · 택배사 {b.carrierPhone}</span>}
                      </span>
                    ) : null}
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </>
      )}

      <div className="detail-cols">
        <div>
          <h2 className="sec-title">SHIPPING · 받는 곳</h2>
          <table className="notice-table">
            <tbody>
              <tr>
                <th>받는 분</th>
                <td>
                  {h.receiverName} · {h.receiverPhone}
                </td>
              </tr>
              <tr>
                <th>{h.zipcode ? '주소' : '받는 방법'}</th>
                <td>
                  {h.zipcode ? `(${h.zipcode}) ${h.roadAddress} ${h.addressDetail ?? ''}` : '창고 방문수령 (준비되면 문자로 알려 드림)'}
                </td>
              </tr>
              {h.deliveryMessage && (
                <tr>
                  <th>배송 메모</th>
                  <td>{h.deliveryMessage}</td>
                </tr>
              )}
              {h.promisedShipDate && h.orderStatus === '상품준비중' && (
                <tr>
                  <th>발송 예정</th>
                  <td>{until(h.promisedShipDate, false)}</td>
                </tr>
              )}
            </tbody>
          </table>
        </div>
        <div>
          <h2 className="sec-title">PAYMENT · 결제</h2>
          <table className="notice-table">
            <tbody>
              <tr>
                <th>상품 금액</th>
                <td>{krw(h.productAmount)}</td>
              </tr>
              {h.couponDiscount > 0 && (
                <tr>
                  <th>쿠폰 할인</th>
                  <td>− {krw(h.couponDiscount)}</td>
                </tr>
              )}
              {h.gradeDiscount > 0 && (
                <tr>
                  <th>등급 할인</th>
                  <td>− {krw(h.gradeDiscount)}</td>
                </tr>
              )}
              {h.usedPoint > 0 && (
                <tr>
                  <th>적립금</th>
                  <td>− {krw(h.usedPoint)}</td>
                </tr>
              )}
              <tr>
                <th>배송비</th>
                <td>
                  {h.deliveryFee > 0 ? krw(h.deliveryFee) : `무료 (${h.freeShippingReason})`}
                  {h.remoteAreaFee > 0 && ` + 제주·도서산간 ${krw(h.remoteAreaFee)}`}
                </td>
              </tr>
              <tr>
                <th>결제 금액</th>
                <td>
                  <b>{krw(h.finalAmount)}</b>
                </td>
              </tr>
              {(refunded > 0 || refunding) && (
                <tr>
                  <th>환불</th>
                  <td>
                    {krw(refunded)} 환불 완료{refunding && ' · 처리 중인 환불 있음'}
                  </td>
                </tr>
              )}
              {paidBy && h.payMethod && (
                <tr>
                  <th>결제 수단</th>
                  <td>
                    {h.payMethod === '간편결제'
                      ? `간편결제 · ${h.cardName}`
                      : h.payMethod === '카드'
                        ? `${h.cardName} ${h.maskedCardNo ?? ''} · ${h.installmentMonths ? `${h.installmentMonths}개월` : '일시불'}`
                        : h.payMethod}
                    <br />
                    <span className="muted small">
                      {h.approvalNo && `승인번호 ${h.approvalNo} · `}
                      {when(h.paidAt)}
                    </span>
                  </td>
                </tr>
              )}
              {paidBy && h.finalAmount === 0 && (
                <tr>
                  <th>결제 수단</th>
                  <td>적립금 전액 사용</td>
                </tr>
              )}
              {!guest && h.orderStatus === '구매확정' && (
                <tr>
                  <th>적립금</th>
                  <td>{view.confirm.earnedPoint.toLocaleString('ko-KR')}원 적립 완료</td>
                </tr>
              )}
              {!guest && h.orderStatus !== '주문취소' && h.orderStatus !== '구매확정' && (
                <tr>
                  <th>적립 예정</th>
                  <td>
                    {h.remainingPoint.toLocaleString('ko-KR')}원 (구매확정 후)
                    {h.remainingPoint !== h.expectedPoint && <span className="muted small"> · 취소한 상품 몫은 빠짐</span>}
                  </td>
                </tr>
              )}
            </tbody>
          </table>
        </div>
      </div>

      {guest && <GuestInquiries orderNo={h.orderNo} lines={view.lines} />}

      <p className="muted small cs-line">
        주문·배송 문의: 고객센터 {shipping?.returnPhone ?? ''}
        {shipping?.returnGuide && ` · ${shipping.returnGuide}`}
      </p>
      <p className="center-text">
        {guest ? (
          <button
            type="button"
            className="line-btn"
            onClick={() => {
              endLookup().finally(() => navigate('/guest/orders', { replace: true }))
            }}
          >
            조회 끝내기
          </button>
        ) : (
          <Link to="/mypage/orders" className="hero-link dark">
            ORDERS →
          </Link>
        )}
      </p>

      {reviewing && (
        <ReviewModal
          target={{ orderNo: h.orderNo, ...reviewing }}
          onClose={() => setReviewing(null)}
          onDone={() => {
            setReviewing(null)
            setDone('후기를 올렸습니다. 고마워요!')
            setVersion((v) => v + 1)
          }}
        />
      )}

      {returning && (
        <ReturnModal
          base={base}
          view={view}
          onDone={(m) => {
            setReturning(false)
            setDone(m)
            setVersion((v) => v + 1)
          }}
          onClose={() => setReturning(false)}
        />
      )}

      {canceling && (
        <CancelModal
          base={base}
          view={view}
          onDone={(m) => {
            setCanceling(false)
            setDone(m)
            setVersion((v) => v + 1)
          }}
          onClose={() => setCanceling(false)}
        />
      )}

      {feeClaim && (
        <PayModal
          base={base}
          orderNo={h.orderNo}
          claimId={feeClaim.claimId}
          amount={feeClaim.returnFee + feeClaim.remoteReturnFee - feeClaim.feePaid}
          onPaid={() => {
            setFeeClaim(null)
            setDone('배송비를 결제했습니다. 판매자가 확인하고 승인합니다.')
            setVersion((v) => v + 1)
          }}
          onClose={() => {
            setFeeClaim(null)
            setVersion((v) => v + 1)
          }}
        />
      )}

      {paying && (
        <PayModal
          base={base}
          orderNo={h.orderNo}
          amount={h.finalAmount}
          depositorName={h.ordererName ?? ''}
          onWaiting={(m) => {
            setPaying(false)
            setDone(m)
            setVersion((v) => v + 1)
          }}
          onPaid={() => {
            setPaying(false)
            refresh()
            setVersion((v) => v + 1)
          }}
          onClose={() => {
            setPaying(false)
            setVersion((v) => v + 1)
          }}
        />
      )}
    </section>
  )
}

/** 신청 한 줄 더 보기: 첨부 사진 · 배송비 따로 결제 · 회수지 (2026-12-12) */
function ClaimExtras({ c, busy, onPay, onPickup }: { c: Claim; busy: boolean; onPay: () => void; onPickup: () => void }) {
  const photos = [c.photo1, c.photo2, c.photo3].filter((u): u is string => !!u)
  const fee = c.returnFee + c.remoteReturnFee
  const open = ['접수', '승인', '회수중'].includes(c.claimStatus)
  const needPay = c.feeMethod === '별도결제' && fee > c.feePaid && open
  const canPickup = c.claimStatus === '승인' && ['배송준비중', '배송실패', '배송취소'].includes(c.pickupStatus ?? '')
  if (photos.length === 0 && c.feeMethod !== '별도결제' && !c.pickupAddress && !canPickup && c.pickupStatus !== '배송실패') return null
  return (
    <div className="claim-extras small">
      {photos.length > 0 && (
        <span className="claim-photos">
          {photos.map((u) => (
            <a key={u} href={u} target="_blank" rel="noreferrer">
              <img src={u} alt="첨부 사진" />
            </a>
          ))}
        </span>
      )}
      {c.feeMethod === '별도결제' && fee > 0 && (
        <span>
          배송비 {krw(fee)}{' '}
          {c.feePaid >= fee ? '결제함' : c.feePaid > 0 ? `중 ${krw(c.feePaid)} 결제함` : open ? '결제 전 (결제해야 승인돼요)' : ''}
          {needPay && (
            <>
              {' '}
              <button type="button" className="text-btn underline small" disabled={busy} onClick={onPay}>
                배송비 결제
              </button>
            </>
          )}
        </span>
      )}
      {c.pickupStatus === '배송실패' && c.claimStatus === '승인' && <span className="warn">회수 기사가 상품을 가져가지 못했어요. 회수지를 확인해 주시면 다시 방문합니다.</span>}
      {c.pickupAddress && <span>회수지: {c.pickupAddress}</span>}
      {canPickup && (
        <button type="button" className="text-btn underline small" disabled={busy} onClick={onPickup}>
          회수지 바꾸기
        </button>
      )}
    </div>
  )
}
