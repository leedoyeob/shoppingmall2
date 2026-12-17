import { NavLink } from 'react-router-dom'

/** 마이페이지 안의 이동: 주문내역 · 배송지 · 찜 · 적립금 · 후기 · 1:1 문의 · 내 정보 */
export default function MypageTabs() {
  return (
    <nav className="mypage-tabs">
      <NavLink to="/mypage/orders" end>
        주문내역
      </NavLink>
      <NavLink to="/mypage/addresses">배송지</NavLink>
      <NavLink to="/mypage/wishes">찜</NavLink>
      <NavLink to="/mypage/points">적립금</NavLink>
      <NavLink to="/mypage/reviews">후기</NavLink>
      <NavLink to="/mypage/inquiries">1:1 문의</NavLink>
      <NavLink to="/mypage/notifications">알림</NavLink>
      <NavLink to="/mypage/social">소셜 연결</NavLink>
      <NavLink to="/mypage/profile">내 정보</NavLink>
    </nav>
  )
}
