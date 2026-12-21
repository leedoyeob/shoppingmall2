import type { ReactNode } from 'react'
import { Link, NavLink, Navigate, useLocation } from 'react-router-dom'
import { useAdmin } from './useAdmin'

/** 관리자 첫 화면: 통계를 볼 수 있으면 대시보드, 아니면 주문관리 */
export function AdminHome() {
  const { admin } = useAdmin()
  return <Navigate to={admin?.menus.통계 ? '/admin/dashboard' : '/admin/orders'} replace />
}

/** 관리자 화면 틀: 왼쪽 메뉴(권한 있는 메뉴만) + 위 이름·로그아웃. 로그인 전이면 로그인 화면으로 */
export default function AdminLayout({ children }: { children: ReactNode }) {
  const { admin, ready, logout } = useAdmin()
  const loc = useLocation()
  if (!ready) return <p className="center muted">불러오는 중…</p>
  if (!admin) return <Navigate to={`/admin/login?next=${encodeURIComponent(loc.pathname + loc.search)}`} replace />
  const menus = admin.menus
  return (
    <div className="admin">
      <aside className="admin-nav">
        <Link to="/admin" className="logo small">
          포트폴리오 <span className="admin-badge">ADMIN</span>
        </Link>
        <nav>
          {menus.통계 && <NavLink to="/admin/dashboard">대시보드</NavLink>}
          {menus.주문 && <NavLink to="/admin/orders">주문관리</NavLink>}
          {menus.주문 && <Link to="/admin/orders?view=반품교환">반품·교환</Link>}
          {menus.상품 && <NavLink to="/admin/products">상품</NavLink>}
          {menus.상품 && <NavLink to="/admin/stock">재고</NavLink>}
          {menus.상품 && <NavLink to="/admin/promotions">프로모션</NavLink>}
          {menus.상품 && <NavLink to="/admin/reviews">후기</NavLink>}
          {(menus.주문 || menus.상품) && <NavLink to="/admin/inquiries">문의</NavLink>}
          {menus.회원 && <NavLink to="/admin/members">회원</NavLink>}
          {menus.회원 && <NavLink to="/admin/coupons">쿠폰</NavLink>}
          {menus.회원 && <NavLink to="/admin/grades">회원 등급</NavLink>}
          {menus.회원 && <NavLink to="/admin/terms">약관</NavLink>}
          {menus.배송 && <NavLink to="/admin/delivery-problems">배송 문제</NavLink>}
          {menus.배송 && <NavLink to="/admin/shipping">배송비 정책</NavLink>}
          {menus.배송 && <NavLink to="/admin/carriers">택배계약</NavLink>}
          {menus.결제 && <NavLink to="/admin/payments">결제</NavLink>}
          {menus.비용관리 && <NavLink to="/admin/costs">비용</NavLink>}
          {menus.알림 && <NavLink to="/admin/notifications">알림</NavLink>}
          {menus.관리자 && <NavLink to="/admin/admins">관리자 계정</NavLink>}
          {menus.관리자 && <NavLink to="/admin/logs">작업 기록</NavLink>}
        </nav>
        <dl className="admin-perm small">
          {Object.entries(menus).map(([m, lv]) => (
            <div key={m}>
              <dt>{m}</dt>
              <dd className={lv === '처리' ? '' : 'muted'}>{lv}</dd>
            </div>
          ))}
        </dl>
      </aside>
      <div className="admin-main">
        <header className="admin-top">
          <Link to="/" className="muted small" target="_blank">
            쇼핑몰 보기 ↗
          </Link>
          <Link to="/admin/my-password" title="내 비밀번호 바꾸기">
            {admin.adminName} <span className="muted small">({admin.adminId})</span>
          </Link>
          <button type="button" className="line-btn" onClick={() => logout()}>
            로그아웃
          </button>
        </header>
        <main className="admin-body">{children}</main>
      </div>
    </div>
  )
}
