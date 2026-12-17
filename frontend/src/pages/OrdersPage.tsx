import { useEffect, useState } from 'react'
import { Link, Navigate } from 'react-router-dom'
import { ApiFailure } from '../api/client'
import { fetchOrders, statusLabel, when, type OrderSummary } from '../api/orders'
import { krw } from '../api/products'
import { useAuth } from '../auth/useAuth'
import MypageTabs from '../components/MypageTabs'
import ProductImage from '../components/ProductImage'

/** 주문내역 (최근 100건) */
export default function OrdersPage() {
  const { member, ready } = useAuth()
  const [orders, setOrders] = useState<OrderSummary[] | null>(null)
  const [error, setError] = useState<string | null>(null)

  useEffect(() => {
    if (!member) return
    fetchOrders()
      .then(setOrders)
      .catch((e) => setError(e instanceof ApiFailure ? e.message : '불러오지 못했습니다.'))
  }, [member])

  if (ready && !member) return <Navigate to="/login" replace state={{ from: '/mypage/orders' }} />
  return (
    <section className="orders">
      <div className="list-head">
        <h1>ORDERS</h1>
        <p>주문내역</p>
      </div>
      <MypageTabs />
      {!orders ? (
        <p className="center muted">{error ?? '불러오는 중…'}</p>
      ) : orders.length === 0 ? (
        <div className="empty">
          <p>주문한 상품이 없습니다.</p>
          <Link to="/shop?sort=new" className="hero-link dark">
            SHOP NOW →
          </Link>
        </div>
      ) : (
        <ul className="order-list">
          {orders.map((o) => (
            <li key={o.orderNo}>
              <Link to={`/mypage/orders/${o.orderNo}`}>
                <span className="cart-thumb">
                  <ProductImage src={o.firstImageUrl} alt={o.firstProductName} />
                </span>
                <span className="cart-info">
                  <span className="muted small">
                    {when(o.orderedAt)} · {o.orderNo}
                  </span>
                  <span>
                    {o.firstProductName}
                    {o.lineCount > 1 && ` 외 ${o.lineCount - 1}건`}
                  </span>
                  <span className="muted small">총 {o.totalQuantity}개</span>
                </span>
                <span className="order-status">{statusLabel(o.orderStatus, o.payStatus)}</span>
                <b>{krw(o.finalAmount)}</b>
              </Link>
            </li>
          ))}
        </ul>
      )}
    </section>
  )
}
