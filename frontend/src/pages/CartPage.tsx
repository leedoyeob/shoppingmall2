import { useEffect, useState } from 'react'
import { Link, useNavigate } from 'react-router-dom'
import { savePick } from '../api/orders'
import * as cartApi from '../api/cart'
import type { CartView } from '../api/cart'
import { ApiFailure } from '../api/client'
import { krw } from '../api/products'
import ProductImage from '../components/ProductImage'
import { useCartCount } from '../cart/useCartCount'
import { useAuth } from '../auth/useAuth'

const msg = (e: unknown) => (e instanceof ApiFailure ? e.message : '서버에 연결하지 못했습니다.')

/** 장바구니: 줄마다 선택·수량·삭제, 아래 금액 요약. 품절·재고 부족·가격 변동을 줄에 알림 */
export default function CartPage() {
  const [view, setView] = useState<CartView | null>(null)
  const [error, setError] = useState<string | null>(null)
  const [busy, setBusy] = useState(false)
  const { refresh } = useCartCount()
  const { member } = useAuth()
  const navigate = useNavigate()

  useEffect(() => {
    cartApi.fetchCart().then(setView).catch((e) => setError(msg(e)))
  }, [member?.memberId])

  async function run(f: () => Promise<CartView>) {
    setBusy(true)
    setError(null)
    try {
      setView(await f())
      refresh()
    } catch (e) {
      setError(msg(e))
    } finally {
      setBusy(false)
    }
  }

  if (!view) return <p className="center muted">{error ?? '불러오는 중…'}</p>
  const { items, summary } = view
  const allSelected = items.length > 0 && items.every((i) => i.selected)
  const selectedIds = items.filter((i) => i.selected).map((i) => i.cartId)
  const soldOutIds = items.filter((i) => !i.buyable).map((i) => i.cartId)
  const discount = summary.originalAmount - summary.productAmount
  const orderIds = items.filter((i) => i.selected && i.orderable).map((i) => i.cartId)

  // 주문서로: 선택했고 주문할 수 있는 줄만. 로그인 안 했으면 로그인 뒤 주문서로 (로그인하면 장바구니가 회원 것으로 합쳐져 번호가 바뀌므로 다시 고름)
  function order() {
    if (!member) {
      navigate('/login', { state: { from: '/cart' } })
      return
    }
    savePick({ cartIds: orderIds })
    navigate('/order')
  }

  // 비회원 주문: 지금 비회원 장바구니 줄 그대로 (쿠폰·적립금 없음)
  function guestOrder() {
    savePick({ cartIds: orderIds })
    navigate('/order', { state: { guest: true } })
  }

  return (
    <section className="cart">
      <div className="list-head">
        <h1>CART</h1>
        <p>장바구니</p>
      </div>

      {items.length === 0 ? (
        <div className="empty">
          <p>장바구니가 비어 있습니다.</p>
          <Link to="/shop?sort=new" className="hero-link dark">
            SHOP NOW →
          </Link>
        </div>
      ) : (
        <div className="cart-layout">
          <div>
            <div className="cart-tools">
              <label className="check">
                <input type="checkbox" checked={allSelected} disabled={busy} onChange={() => run(() => cartApi.selectAllCart(!allSelected))} />
                전체 선택 ({summary.selectedCount}/{summary.itemCount})
              </label>
              <span className="cart-tool-buttons">
                <button type="button" className="text-btn" disabled={busy || selectedIds.length === 0} onClick={() => run(() => cartApi.removeCartItems(selectedIds))}>
                  선택 삭제
                </button>
                {soldOutIds.length > 0 && (
                  <button type="button" className="text-btn" disabled={busy} onClick={() => run(() => cartApi.removeCartItems(soldOutIds))}>
                    품절 상품 삭제
                  </button>
                )}
              </span>
            </div>

            <ul className="cart-items">
              {items.map((i) => (
                <li key={i.cartId} className={i.buyable ? '' : 'is-off'}>
                  <input
                    type="checkbox"
                    aria-label={`${i.productName} 선택`}
                    checked={i.selected}
                    disabled={busy}
                    onChange={() => run(() => cartApi.changeCartItem(i.cartId, { selected: !i.selected }))}
                  />
                  <Link to={`/product/${i.productId}`} className="cart-thumb">
                    <ProductImage src={i.imageUrl} alt={i.productName} />
                  </Link>
                  <div className="cart-info">
                    <Link to={`/product/${i.productId}`} className="cart-name">
                      {i.productName}
                    </Link>
                    <p className="muted small">
                      {i.colorName} / {i.sizeName}
                      {i.promoLabel && <span className="tag promo-tag">{i.promoLabel}</span>}
                    </p>
                    {!i.buyable && <p className="warn">품절되었거나 판매가 중지되었습니다.</p>}
                    {i.stockShort && <p className="warn">{i.stockLeft !== null ? `재고가 ${i.stockLeft}개 남았습니다.` : '고른 수량만큼 재고가 없습니다.'} 수량을 줄여 주세요.</p>}
                    {i.buyable && i.priceChanged && i.priceWhenAdded !== null && (
                      <p className="warn">
                        담을 때보다 가격이 {i.unitPrice > i.priceWhenAdded ? '올랐습니다' : '내렸습니다'} ({krw(i.priceWhenAdded)} → {krw(i.unitPrice)})
                      </p>
                    )}
                  </div>
                  <span className="stepper">
                    <button type="button" aria-label="수량 줄이기" disabled={busy || i.quantity <= 1} onClick={() => run(() => cartApi.changeCartItem(i.cartId, { quantity: i.quantity - 1 }))}>
                      −
                    </button>
                    <input value={i.quantity} readOnly aria-label="수량" />
                    <button type="button" aria-label="수량 늘리기" disabled={busy || !i.buyable} onClick={() => run(() => cartApi.changeCartItem(i.cartId, { quantity: i.quantity + 1 }))}>
                      +
                    </button>
                  </span>
                  <span className="cart-price">
                    {i.originalUnitPrice > i.unitPrice && <s>{krw(i.originalUnitPrice * i.quantity)}</s>}
                    <b>{krw(i.unitPrice * i.quantity)}</b>
                  </span>
                  <button type="button" className="picked-del" aria-label="삭제" disabled={busy} onClick={() => run(() => cartApi.removeCartItems([i.cartId]))}>
                    ✕
                  </button>
                </li>
              ))}
            </ul>
            {error && <p className="error">{error}</p>}
          </div>

          <aside className="cart-summary">
            <h2>ORDER SUMMARY</h2>
            <dl>
              <dt>상품 금액</dt>
              <dd>{krw(summary.originalAmount)}</dd>
              {discount > 0 && (
                <>
                  <dt>상품 할인</dt>
                  <dd className="sale">− {krw(discount)}</dd>
                </>
              )}
              <dt>배송비</dt>
              <dd>{summary.deliveryFee > 0 ? krw(summary.deliveryFee) : summary.freeShippingReason ? `무료 (${summary.freeShippingReason})` : krw(0)}</dd>
            </dl>
            {summary.remainForFree > 0 && <p className="notice small">{summary.remainForFree.toLocaleString('ko-KR')}원 더 담으면 무료배송</p>}
            <p className="total">
              <span>TOTAL</span>
              <b>{krw(summary.productAmount + summary.deliveryFee)}</b>
            </p>
            <p className="muted small">쿠폰·적립금·등급 할인과 제주·도서산간 배송비는 주문서에서 계산됩니다.</p>
            {summary.hasProblem && <p className="warn">선택한 상품 중 주문할 수 없는 상품은 금액에서 빠졌습니다.</p>}
            <button type="button" className="btn-block" disabled={busy || orderIds.length === 0} onClick={order}>
              {member ? `ORDER (${orderIds.length})` : 'LOGIN & ORDER'}
            </button>
            {!member && (
              <>
                <button type="button" className="btn-block line" disabled={busy || orderIds.length === 0} onClick={guestOrder}>
                  GUEST ORDER · 비회원 주문
                </button>
                <p className="muted small center-text">
                  <Link to="/login" state={{ from: '/cart' }}>
                    로그인
                  </Link>
                  하면 지금 담은 상품이 회원 장바구니로 옮겨지고 쿠폰·적립금을 쓸 수 있습니다.
                </p>
              </>
            )}
          </aside>
        </div>
      )}
    </section>
  )
}
