import { useEffect, useState, type FormEvent } from 'react'
import { Link, Navigate, useLocation, useNavigate } from 'react-router-dom'
import { ApiFailure } from '../api/client'
import AddressSearch from '../components/AddressSearch'
import {
  couponLabel,
  createGuestOrder,
  createOrder,
  detailPath,
  fetchGuestSheet,
  fetchSheet,
  GUEST,
  loadPick,
  loadPlaced,
  savePlaced,
  loadCheckout,
  MEMBER,
  sendGuestPhoneCode,
  verifyGuestPhone,
  type CouponChoice,
  type ReceiptMethod,
  type Receiver,
  type Sheet,
} from '../api/orders'
import { krw } from '../api/products'
import { useAuth } from '../auth/useAuth'
import { useCartCount } from '../cart/useCartCount'
import PayModal from '../components/PayModal'
import ProductImage from '../components/ProductImage'

const msg = (e: unknown) => (e instanceof ApiFailure ? e.message : '서버에 연결하지 못했습니다.')
const zipOk = (z: string) => /^\d{5}$/.test(z)

/**
 * 주문서: 받는 곳 · 쿠폰 · 적립금 · 금액 확인 · 주문 안내 동의 → 주문 접수 → 가짜 PG 결제창.
 * 로그인하지 않았으면 로그인 / 비회원 주문을 고름. 비회원: 주문자 휴대폰 인증, 쿠폰·적립금·저장 배송지·적립 없음
 */
export default function OrderSheetPage() {
  const { member, ready } = useAuth()
  const [pick] = useState(loadPick)
  // 장바구니의 비회원 주문 버튼으로 오면 바로 비회원 주문서
  const location = useLocation()
  const [guest, setGuest] = useState(() => (location.state as { guest?: boolean } | null)?.guest === true)
  const [placed] = useState(loadPlaced)
  if (!ready) return <p className="center muted">불러오는 중…</p>
  // 주문을 만든 뒤 새로고침함 → 새 주문서 대신 만든 주문으로 (같은 물건을 두 번 주문하지 않게)
  if (placed) return <Navigate to={placed} replace />
  if (!pick || (!pick.cartIds?.length && !pick.items?.length)) {
    return (
      <div className="empty">
        <p>주문할 상품이 없습니다.</p>
        <Link to="/cart" className="hero-link dark">
          CART →
        </Link>
      </div>
    )
  }
  if (!member && !guest) {
    return (
      <div className="form narrow guest-choice">
        <h1>주문하기</h1>
        <p className="muted small">회원으로 주문하면 쿠폰·적립금을 쓰고 구매확정 때 적립금을 받습니다.</p>
        <Link to="/login" state={{ from: '/order' }} className="btn-block as-button">
          로그인하고 주문하기
        </Link>
        <button type="button" className="line-btn" onClick={() => setGuest(true)}>
          비회원으로 주문하기
        </button>
        <p className="sub">
          아직 회원이 아니면 <Link to="/signup">회원가입</Link>
        </p>
      </div>
    )
  }
  return <SheetForm pick={pick} guest={!member} />
}

function SheetForm({ pick, guest }: { pick: NonNullable<ReturnType<typeof loadPick>>; guest: boolean }) {
  const navigate = useNavigate()
  const { refresh } = useCartCount()
  const [requestKey] = useState(() => crypto.randomUUID())
  const [loaded, setLoaded] = useState<{ key: string; sheet: Sheet } | null>(null)
  const [loadError, setLoadError] = useState<string | null>(null)
  const [receiver, setReceiver] = useState<Receiver | null>(null)
  const [pickup, setPickup] = useState(false)   // 방문수령 (창고에서 받음: 배송비·도서산간 없음, 주소 안 받음)
  const [pointText, setPointText] = useState('0')
  // 고른 쿠폰: 주문 쿠폰 1장 + 상품 줄('상품ID-옵션번호')마다 1장
  const [orderCoupon, setOrderCoupon] = useState<number | null>(null)
  const [lineCoupon, setLineCoupon] = useState<Record<string, number>>({})
  const [agreed, setAgreed] = useState(false)
  // 상품 화면에서 간편결제·선물하기로 왔으면 미리 골라 둠
  const [checkout] = useState(loadCheckout)
  const gift = checkout.gift === true
  const [memo, setMemo] = useState(() => (gift ? '[선물하기] 선물 포장해 주세요' : ''))
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const [paying, setPaying] = useState<{ orderNo: string; amount: number } | null>(null)
  // 비회원 주문자: 휴대폰 인증을 마친 번호(verified)로만 주문
  const [orderer, setOrderer] = useState({ name: '', phone: '', email: '' })
  const [code, setCode] = useState('')
  const [codeSent, setCodeSent] = useState<string | null>(null)
  const [verified, setVerified] = useState<string | null>(null)
  const [phoneMsg, setPhoneMsg] = useState<string | null>(null)

  const sheet = loaded?.sheet ?? null
  // 받는 곳: 고치기 전에는 기본 배송지(없으면 주문자) 값
  const firstAddr = sheet?.addresses[0]
  // 선물하기: 받는 분이 다른 사람이라 빈칸에서 시작
  const r: Receiver = receiver ?? (gift ? { name: '', phone: '', zipcode: '', roadAddress: '', addressDetail: '', message: '' } : {
    name: firstAddr?.receiverName ?? sheet?.buyer.name ?? '',
    phone: firstAddr?.receiverPhone ?? sheet?.buyer.phone ?? '',
    zipcode: firstAddr?.zipcode ?? '',
    roadAddress: firstAddr?.baseAddress ?? '',
    addressDetail: firstAddr?.detailAddress ?? '',
    message: '',
  })
  const setR = (k: keyof Receiver, v: string) => setReceiver({ ...r, [k]: v })
  const usePoint = Math.max(0, Math.floor(Number(pointText.replace(/\D/g, '')) || 0))
  const zip = !pickup && zipOk(r.zipcode) ? r.zipcode : ''
  const method: ReceiptMethod = pickup ? '방문수령' : '택배'
  const coupons: CouponChoice = {
    orderCouponId: orderCoupon,
    lineCoupons: Object.entries(lineCoupon).map(([k, id]) => {
      const [productId, optionSeq] = k.split('-').map(Number)
      return { productId, optionSeq, memberCouponId: id }
    }),
  }
  const couponKey = `${orderCoupon ?? ''}/${Object.entries(lineCoupon).sort().join(',')}`
  const key = `${method}|${zip}|${usePoint}|${couponKey}`

  // 배송지(제주·도서산간)·쿠폰·적립금이 바뀌면 서버에서 금액을 다시 받음 (계산은 서버 한 곳)
  useEffect(() => {
    let stop = false
    const t = setTimeout(() => {
      (guest ? fetchGuestSheet(pick, zip, method) : fetchSheet(pick, zip, usePoint, coupons, method))
        .then((s) => !stop && setLoaded({ key, sheet: s }))
        .catch((e) => !stop && setLoadError(msg(e)))
    }, 250)
    return () => {
      stop = true
      clearTimeout(t)
    }
    // coupons는 couponKey로 바뀜을 알아챔 (매번 새 객체라 직접 넣지 않음)
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [guest, pick, zip, usePoint, method, key])

  if (!sheet) return <p className="center muted">{loadError ?? '주문서를 준비하는 중…'}</p>
  const p = sheet.pricing
  const fresh = loaded?.key === key
  const pointOver = usePoint > p.maxUsablePoint
  const ordererOk = !guest || (verified !== null && verified === orderer.phone && orderer.name.trim() !== '')
  const canSubmit = fresh && sheet.orderable && agreed && !pointOver && !busy && sheet.notice !== null && !sheet.couponError && ordererOk
  const orderCoupons = sheet.coupons.filter((c) => c.forOrder)
  const chosenLineIds = new Set(Object.values(lineCoupon))

  async function submit(e: FormEvent) {
    e.preventDefault()
    if (!sheet?.notice) return
    setBusy(true)
    setError(null)
    try {
      const receiverOut = pickup ? { ...r, zipcode: '', roadAddress: '', addressDetail: '', receiptMethod: method } : { ...r, receiptMethod: method }
      const common = { ...pick, receiver: receiverOut, agreed, termsId: sheet.notice.termsId, requestKey, expectedFinalAmount: sheet.pricing.finalAmount, orderMemo: memo }
      const c = guest
        ? await createGuestOrder({ ...common, orderer: { ...orderer, name: orderer.name.trim(), email: orderer.email.trim() } })
        : await createOrder({ ...common, ...coupons, usePoint })
      if (c.paid) done(c.orderNo)
      else {
        savePlaced(detailPath(guest ? GUEST : MEMBER, c.orderNo))
        setPaying({ orderNo: c.orderNo, amount: c.finalAmount })
      }
    } catch (err) {
      setError(msg(err))
    } finally {
      setBusy(false)
    }
  }

  function done(orderNo: string) {
    savePlaced(null)
    refresh()
    navigate(`${detailPath(guest ? GUEST : MEMBER, orderNo)}?done=1`, { replace: true })
  }

  async function sendCode() {
    setPhoneMsg(null)
    try {
      const res = await sendGuestPhoneCode(orderer.phone)
      setCodeSent(orderer.phone)
      setVerified(null)
      setPhoneMsg(res.devCode ? `인증번호를 보냈습니다. (개발 서버: ${res.devCode})` : '인증번호를 보냈습니다.')
    } catch (e) {
      setPhoneMsg(msg(e))
    }
  }

  async function checkCode() {
    setPhoneMsg(null)
    try {
      await verifyGuestPhone(orderer.phone, code)
      setVerified(orderer.phone)
      setPhoneMsg('휴대폰 인증을 마쳤습니다.')
    } catch (e) {
      setPhoneMsg(msg(e))
    }
  }

  return (
    <section className="order">
      <div className="list-head">
        <h1>ORDER</h1>
        <p>주문서</p>
      </div>
      <form className="cart-layout" onSubmit={submit}>
        <div className="order-main">
          <h2 className="sec-title">ITEMS · 주문 상품 {sheet.lines.length}</h2>
          <ul className="order-lines">
            {sheet.lines.map((l) => (
              <li key={`${l.productId}-${l.optionSeq}`} className={l.problem ? 'is-off' : ''}>
                <span className="cart-thumb">
                  <ProductImage src={l.imageUrl} alt={l.productName} />
                </span>
                <span className="cart-info">
                  <span>{l.productName}</span>
                  <span className="muted small">
                    {l.optionName} · {l.quantity}개
                    {l.promoLabel && <span className="tag promo-tag">{l.promoLabel}</span>}
                  </span>
                  {l.problem && <span className="warn">{l.problem}</span>}
                </span>
                <b>{krw(l.itemAmount)}</b>
              </li>
            ))}
            {sheet.bonuses.map((b) => (
              <li key={`bonus-${b.kind}-${b.productId}-${b.optionSeq}`} className="is-bonus">
                <span className="cart-thumb">
                  <ProductImage src={b.imageUrl} alt={b.productName} />
                </span>
                <span className="cart-info">
                  <span>
                    <span className="tag promo-tag">{b.kind === '1+1' ? '1+1 증정' : '사은품'}</span> {b.productName}
                  </span>
                  <span className="muted small">
                    {b.optionName} · {b.quantity}개 · {b.promotionName}
                  </span>
                </span>
                <b>{krw(0)}</b>
              </li>
            ))}
          </ul>
          {sheet.bonuses.some((b) => b.kind === '사은품') && (
            <p className="muted small">사은품은 일부만 취소·반품해도 그대로 드리고, 모두 취소·반품하면 같이 돌려받습니다. 1+1 증정품은 원래 상품을 취소·반품하면 같은 수량이 같이 처리됩니다.</p>
          )}
          {!sheet.orderable && (
            <p className="warn">
              주문할 수 없는 상품이 있습니다. <Link to="/cart">장바구니</Link>에서 빼고 다시 주문해 주세요.
            </p>
          )}

          <h2 className="sec-title">ORDERER · 주문자</h2>
          {guest ? (
            <div className="form">
              <div className="row">
                <label>
                  <span>이름 <span className="req">*</span></span>
                  <input value={orderer.name} onChange={(e) => setOrderer({ ...orderer, name: e.target.value })} maxLength={50} required />
                </label>
                <label>
                  이메일
                  <input type="email" value={orderer.email} onChange={(e) => setOrderer({ ...orderer, email: e.target.value })} maxLength={100} placeholder="주문 확인 메일 (선택)" />
                </label>
              </div>
              <div className="row">
                <label>
                  <span>휴대폰 <span className="req">*</span></span>
                  <input
                    value={orderer.phone}
                    onChange={(e) => setOrderer({ ...orderer, phone: e.target.value })}
                    inputMode="tel"
                    placeholder="010-0000-0000"
                    readOnly={verified !== null && verified === orderer.phone}
                    required
                  />
                </label>
                <button type="button" className="line-btn" onClick={sendCode} disabled={!orderer.phone || (verified !== null && verified === orderer.phone)}>
                  {codeSent ? '다시 받기' : '인증번호 받기'}
                </button>
              </div>
              {codeSent && verified !== orderer.phone && (
                <div className="row">
                  <label>
                    인증번호
                    <input value={code} onChange={(e) => setCode(e.target.value.replace(/\D/g, '').slice(0, 6))} inputMode="numeric" placeholder="6자리" />
                  </label>
                  <button type="button" className="line-btn" onClick={checkCode} disabled={code.length !== 6}>
                    확인
                  </button>
                </div>
              )}
              {phoneMsg && <small className={verified === orderer.phone ? 'muted' : 'error'}>{phoneMsg}</small>}
              <small className="muted">주문 조회·취소는 주문번호와 이 휴대폰 번호로 합니다. 주문 안내 문자도 이 번호로 보냅니다.</small>
            </div>
          ) : (
            <p className="orderer">
              {sheet.buyer.name} · {sheet.buyer.phone}
              {sheet.buyer.email && ` · ${sheet.buyer.email}`}
              <span className="muted small"> (회원 정보 기준, 주문 안내 문자를 이 번호로 보냅니다)</span>
            </p>
          )}

          <h2 className="sec-title">SHIPPING · 받는 곳</h2>
          <div className="receipt-method" role="radiogroup" aria-label="받는 방법">
            <label><input type="radio" name="receipt" checked={!pickup} onChange={() => setPickup(false)} /> 택배로 받기</label>
            <label><input type="radio" name="receipt" checked={pickup} onChange={() => setPickup(true)} /> 창고에서 직접 받기 (방문수령 · 배송비 없음)</label>
          </div>
          {pickup && (
            <p className="notice small">
              준비되면 문자로 알려 드립니다. 받는 분 이름·휴대폰으로 확인한 뒤 건네 드려요.
              {sheet.policy.pickupPlace && <><br />받는 곳: <b>{sheet.policy.pickupPlace}</b>{sheet.policy.pickupPhone && ` (${sheet.policy.pickupPhone})`}</>}
            </p>
          )}
          {gift && <p className="notice gift-notice">🎁 선물하기 주문입니다. 받는 분의 이름·연락처·주소를 넣어 주세요. 가격표는 넣지 않고 보내 드립니다.</p>}
          <div className="form">
            {!pickup && sheet.addresses.length > 0 && (
              <label>
                배송지 목록
                <select
                  defaultValue={sheet.addresses[0].addressId}
                  onChange={(e) => {
                    const a = sheet.addresses.find((x) => x.addressId === Number(e.target.value))
                    if (a) setReceiver({ ...r, name: a.receiverName, phone: a.receiverPhone, zipcode: a.zipcode, roadAddress: a.baseAddress, addressDetail: a.detailAddress ?? '' })
                  }}
                >
                  {sheet.addresses.map((a) => (
                    <option key={a.addressId} value={a.addressId}>
                      {a.addressAlias ?? a.receiverName} — {a.baseAddress}
                      {a.defaultYn === 'Y' ? ' (기본)' : ''}
                    </option>
                  ))}
                </select>
              </label>
            )}
            <div className="row">
              <label>
                <span>받는 분 <span className="req">*</span></span>
                <input value={r.name} onChange={(e) => setR('name', e.target.value)} maxLength={50} required />
              </label>
              <label>
                <span>휴대폰 <span className="req">*</span></span>
                <input value={r.phone} onChange={(e) => setR('phone', e.target.value)} inputMode="tel" placeholder="010-0000-0000" required />
              </label>
            </div>
            {!pickup && (
              <>
                <div className="row">
                  <label>
                    <span>우편번호 <span className="req">*</span></span>
                    <input value={r.zipcode} onChange={(e) => setR('zipcode', e.target.value.replace(/\D/g, '').slice(0, 5))} inputMode="numeric" placeholder="5자리" required />
                  </label>
                  <span className="addr-find">
                    <AddressSearch onFound={(a) => setReceiver({ ...r, zipcode: a.zipcode, roadAddress: a.roadAddress, addressDetail: '' })} />
                  </span>
                </div>
                <label>
                  <span>주소 <span className="req">*</span></span>
                  <input value={r.roadAddress} onChange={(e) => setR('roadAddress', e.target.value)} maxLength={200} placeholder="도로명 주소" required />
                </label>
                <label>
                  상세주소
                  <input value={r.addressDetail} onChange={(e) => setR('addressDetail', e.target.value)} maxLength={200} placeholder="동·호수" />
                </label>
              </>
            )}
            <label>
              {pickup ? '요청 사항' : '배송 메모'}
              <input value={r.message} onChange={(e) => setR('message', e.target.value)} maxLength={300} placeholder={pickup ? '예: 토요일 오전에 갈게요' : '예: 문 앞에 두어 주세요'} />
            </label>
            {p.remoteAreaFee > 0 && <p className="notice small">제주·도서산간 지역이라 배송비 {krw(p.remoteAreaFee)}이 더해집니다.</p>}
          </div>

          {!guest && (
            <>
            <h2 className="sec-title">COUPON · 쿠폰</h2>
            <div className="form">
              {sheet.coupons.length === 0 && <small className="muted">쓸 수 있는 쿠폰이 없습니다.</small>}
              {orderCoupons.length > 0 && (
                <label>
                  주문 쿠폰 (주문 전체)
                  <select value={orderCoupon ?? ''} onChange={(e) => setOrderCoupon(e.target.value ? Number(e.target.value) : null)}>
                    <option value="">쓰지 않음</option>
                    {orderCoupons.map((c) => (
                      <option key={c.memberCouponId} value={c.memberCouponId} disabled={!c.minOk}>
                        {couponLabel(c)}
                        {c.minOk ? ` → − ${c.estimate.toLocaleString('ko-KR')}원` : ' (금액 부족)'}
                      </option>
                    ))}
                  </select>
                </label>
              )}
              {sheet.lines.map((l) => {
                const k = `${l.productId}-${l.optionSeq}`
                const mine = sheet.coupons.filter((c) => !c.forOrder && c.lineKeys.includes(k))
                if (mine.length === 0) return null
                return (
                  <label key={k}>
                    상품 쿠폰 — {l.productName} ({l.optionName})
                    <select
                      value={lineCoupon[k] ?? ''}
                      onChange={(e) => {
                        const next = { ...lineCoupon }
                        if (e.target.value) next[k] = Number(e.target.value)
                        else delete next[k]
                        setLineCoupon(next)
                      }}
                    >
                      <option value="">쓰지 않음</option>
                      {mine.map((c) => (
                        <option key={c.memberCouponId} value={c.memberCouponId} disabled={!c.minOk || (chosenLineIds.has(c.memberCouponId) && lineCoupon[k] !== c.memberCouponId)}>
                          {couponLabel(c)}
                          {c.minOk ? '' : ' (금액 부족)'}
                        </option>
                      ))}
                    </select>
                  </label>
                )
              })}
              {sheet.couponError && fresh && <small className="error">{sheet.couponError} 쿠폰 없이 계산한 금액입니다.</small>}
            </div>
  
            <h2 className="sec-title">POINT · 적립금</h2>
            <div className="form">
              <div className="row">
                <label>
                  사용할 적립금 (보유 {sheet.buyer.pointBalance.toLocaleString('ko-KR')}원)
                  <input value={pointText} onChange={(e) => setPointText(e.target.value.replace(/\D/g, ''))} inputMode="numeric" />
                </label>
                <button type="button" className="line-btn" onClick={() => setPointText(String(p.maxUsablePoint))}>
                  모두 사용
                </button>
              </div>
              {pointOver && <small className="error">{p.maxUsablePoint.toLocaleString('ko-KR')}원까지 쓸 수 있습니다.</small>}
            </div>
  
            </>
          )}

          <h2 className="sec-title">MEMO · 요청 사항</h2>
          <div className="form">
            <input value={memo} onChange={(e) => setMemo(e.target.value)} maxLength={500} placeholder="판매자에게 남길 말 (선택)" />
          </div>
        </div>

        <aside className="cart-summary">
          <h2>PAYMENT</h2>
          <dl>
            <dt>상품 금액</dt>
            <dd>{krw(p.productAmount)}</dd>
            {p.couponDiscount > 0 && (
              <>
                <dt>쿠폰 할인</dt>
                <dd className="sale">− {krw(p.couponDiscount)}</dd>
              </>
            )}
            {p.gradeDiscount > 0 && (
              <>
                <dt>등급 할인 ({sheet.buyer.gradeName})</dt>
                <dd className="sale">− {krw(p.gradeDiscount)}</dd>
              </>
            )}
            {p.usedPoint > 0 && (
              <>
                <dt>적립금</dt>
                <dd className="sale">− {krw(p.usedPoint)}</dd>
              </>
            )}
            <dt>배송비</dt>
            <dd>{p.deliveryFee > 0 ? krw(p.deliveryFee) : `무료 (${p.freeShippingReason ?? '-'})`}</dd>
            {p.remoteAreaFee > 0 && (
              <>
                <dt>제주·도서산간</dt>
                <dd>{krw(p.remoteAreaFee)}</dd>
              </>
            )}
          </dl>
          <p className="total">
            <span>TOTAL</span>
            <b>{krw(p.finalAmount)}</b>
          </p>
          {checkout.payWith && <p className="muted small">결제수단: <b>{checkout.payWith}</b> (결제창에서 바꿀 수 있음)</p>}
          {guest ? (
            <p className="muted small">비회원 주문은 쿠폰·적립금을 쓸 수 없고 적립도 없습니다.</p>
          ) : (
            <p className="muted small">
              구매확정 후 적립 예정 {p.expectedPoint.toLocaleString('ko-KR')}원 · {sheet.buyer.gradeName} 등급
            </p>
          )}
          <p className="muted small">
            결제 후 {sheet.policy.shipWithinDays}일 안에 발송합니다. 주문 후 {sheet.policy.paymentDueHours}시간 안에 결제하지 않으면 주문이 자동으로 취소됩니다.
          </p>
          {sheet.buyer.minor && <p className="warn">만 19세 미만 회원의 주문은 법정대리인이 동의하지 않으면 취소될 수 있습니다.</p>}
          {sheet.notice && (
            <details className="notice-box">
              <summary>주문 안내 보기</summary>
              <p className="terms-body">{sheet.notice.termsContent}</p>
            </details>
          )}
          <label className="check">
            <input type="checkbox" checked={agreed} onChange={(e) => setAgreed(e.target.checked)} />
            <span>주문 상품·금액·안내를 확인했고 결제에 동의합니다. <span className="req">(필수)</span></span>
          </label>
          {error && <p className="error">{error}</p>}
          <button type="submit" className="btn-block" disabled={!canSubmit}>
            {busy ? '주문 접수 중…' : !fresh ? '금액 계산 중…' : p.finalAmount === 0 ? '적립금으로 주문하기' : `${krw(p.finalAmount)} 결제하기`}
          </button>
        </aside>
      </form>

      {paying && (
        <PayModal
          base={guest ? GUEST : MEMBER}
          orderNo={paying.orderNo}
          amount={paying.amount}
          initialMethod={checkout.payWith}
          depositorName={guest ? orderer.name.trim() : (sheet.buyer.name ?? '')}
          onPaid={() => done(paying.orderNo)}
          onClose={() => {
            savePlaced(null)
            navigate(detailPath(guest ? GUEST : MEMBER, paying.orderNo), { replace: true })
          }}
        />
      )}
    </section>
  )
}
