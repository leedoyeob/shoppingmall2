import { useEffect, useRef } from 'react'
import { NavLink, useLocation } from 'react-router-dom'

/** 마이페이지 안의 이동: 주문내역 · 배송지 · 찜 · 적립금 · 후기 · 1:1 문의 · 내 정보 */
export default function MypageTabs() {
  const ref = useRef<HTMLElement>(null)
  const { pathname } = useLocation()
  // 휴대폰: 탭이 옆으로 넘치면 지금 탭이 가운데 보이게 (화면 전체는 안 움직임)
  useEffect(() => {
    const nav = ref.current
    const on = nav?.querySelector<HTMLElement>('a.active')
    if (nav && on) nav.scrollLeft = on.offsetLeft - nav.offsetLeft - (nav.clientWidth - on.offsetWidth) / 2
  }, [pathname])
  return (
    <nav className="mypage-tabs" ref={ref}>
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
