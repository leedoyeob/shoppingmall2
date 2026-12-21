import { useEffect, useRef, useState, type ReactNode } from 'react'
import { Link, NavLink, useLocation, useNavigate } from 'react-router-dom'
import { useAuth } from '../auth/useAuth'
import { useSite } from '../site/useSite'
import { useCartCount } from '../cart/useCartCount'
import DemoBar from './DemoBar'

/** 고객센터 운영 시간: DB에 칸이 없어 여기 둠 (정해지면 DB·설정으로 옮김) */
const CS_HOURS = '평일 10:00 – 17:00 (점심 12:00 – 13:00) · 주말·공휴일 휴무'
/** 검색창 추천 낱말 */
const KEYWORDS = ['와이드', '슬랙스', '니트', '패딩', '셔츠', '데님', '로퍼', '머플러']

/** 화면 틀: 위 안내 띠 · 머리(메뉴·로고·검색·계정) · 카테고리 줄 · 본문 · 아래 고객 안내 */
export default function Layout({ children }: { children: ReactNode }) {
  // 메뉴·검색창은 연 화면(location.key)에서만 열려 있음 → 다른 화면으로 가면 저절로 닫힘
  const location = useLocation()
  const [menuAt, setMenuAt] = useState<string | null>(null)
  const [searchAt, setSearchAt] = useState<string | null>(null)

  return (
    <>
      <DemoBar />
      <TopBanner />
      <Header onMenu={() => setMenuAt(location.key)} onSearch={() => setSearchAt(location.key)} />
      <Drawer open={menuAt === location.key} onClose={() => setMenuAt(null)} />
      {searchAt === location.key && <SearchLayer onClose={() => setSearchAt(null)} />}
      <main className="page">{children}</main>
      <Footer />
    </>
  )
}

/** 위 띠: 안내 문구가 몇 초마다 바뀜 */
function TopBanner() {
  const { shipping } = useSite()
  const [i, setI] = useState(0)
  useEffect(() => {
    const t = setInterval(() => setI((x) => x + 1), 4000)
    return () => clearInterval(t)
  }, [])
  if (!shipping) return null
  const lines = [
    `${shipping.freeThreshold.toLocaleString('ko-KR')}원 이상 구매 시 무료배송`,
    `${shipping.shippingGuide ?? '평일 오후 2시 이전 결제 시 당일 출고'}`,
    '교환·반품은 마이페이지 주문내역에서 바로 접수',
  ]
  return (
    <div className="top-banner" aria-live="polite">
      <span key={i} className="top-banner-line">
        {lines[i % lines.length]}
      </span>
    </div>
  )
}

/** 머리 한 줄 (2026-12-21): 로고 · 메뉴(한글) · 검색·계정·장바구니. 좁은 화면은 메뉴 단추로 서랍 */
function Header({ onMenu, onSearch }: { onMenu: () => void; onSearch: () => void }) {
  const { member, ready, logout } = useAuth()
  const { count } = useCartCount()
  return (
    <header className="header">
      <div className="header-left">
        <button type="button" className="icon-btn menu-btn" aria-label="메뉴 열기" onClick={onMenu}>
          <MenuIcon />
        </button>
        <Link to="/" className="logo">
          PORTFOLIO
        </Link>
      </div>
      <CategoryNav />
      <nav className="header-right">
        <button type="button" className="icon-btn" aria-label="검색" onClick={onSearch}>
          <SearchIcon />
        </button>
        {ready &&
          (member ? (
            <>
              <Link to="/mypage/orders" className="hide-sm" title={`${member.memberName}님`}>
                마이페이지
              </Link>
              <button type="button" className="text-btn hide-sm" onClick={logout}>
                로그아웃
              </button>
            </>
          ) : (
            <>
              <Link to="/login">로그인</Link>
              <Link to="/signup" className="hide-sm">
                회원가입
              </Link>
            </>
          ))}
        <Link to="/cart" className="cart-link" aria-label={`장바구니 ${count}개`}>
          <BagIcon />
          {count > 0 && <span className="cart-count">{count}</span>}
        </Link>
      </nav>
    </header>
  )
}

/** 메뉴: 대분류에 마우스를 올리면 소분류가 펼쳐짐 */
function CategoryNav() {
  const { categories, topCategories } = useSite()
  const { pathname, search } = useLocation()
  // NavLink는 ?sort를 보지 않음 → 정렬 메뉴는 직접 비교
  const sortOn = (s: string) => (pathname === '/shop' && new URLSearchParams(search).get('sort') === s ? 'active' : '')
  return (
    <nav className="category-bar" aria-label="상품 분류">
      <Link to="/shop?sort=new" className={sortOn('new')}>
        신상품
      </Link>
      <Link to="/shop?sort=best" className={sortOn('best')}>
        베스트
      </Link>
      {topCategories.map((c) => {
        const subs = categories.filter((s) => s.parentCategoryId === c.categoryId)
        return (
          <div key={c.categoryId} className="cat-item">
            <NavLink to={`/category/${c.categoryId}`}>{c.categoryName}</NavLink>
            {subs.length > 0 && (
              <div className="cat-drop">
                <Link to={`/category/${c.categoryId}`} className="all">
                  {c.categoryName} 전체
                </Link>
                {subs.map((s) => (
                  <Link key={s.categoryId} to={`/category/${s.categoryId}`}>
                    {s.categoryName}
                  </Link>
                ))}
              </div>
            )}
          </div>
        )
      })}
      <Link to="/shop?sort=sale" className={`sale-link ${sortOn('sale')}`}>
        세일
      </Link>
    </nav>
  )
}

/** 검색창: 위에서 내려오는 층 */
function SearchLayer({ onClose }: { onClose: () => void }) {
  const navigate = useNavigate()
  const [q, setQ] = useState('')
  const input = useRef<HTMLInputElement>(null)
  useEffect(() => {
    input.current?.focus()
    const esc = (e: KeyboardEvent) => e.key === 'Escape' && onClose()
    window.addEventListener('keydown', esc)
    return () => window.removeEventListener('keydown', esc)
  }, [onClose])
  const go = (word: string) => {
    if (!word.trim()) return
    navigate(`/search?q=${encodeURIComponent(word.trim())}`)
  }
  return (
    <div className="search-layer" role="dialog" aria-label="상품 검색">
      <div className="search-dim" onClick={onClose} />
      <div className="search-panel">
        <form
          className="search-form"
          onSubmit={(e) => {
            e.preventDefault()
            go(q)
          }}
        >
          <input ref={input} value={q} onChange={(e) => setQ(e.target.value)} placeholder="어떤 상품을 찾으세요?" aria-label="검색어" />
          <button type="submit" aria-label="검색하기">
            <SearchIcon />
          </button>
        </form>
        <div className="search-keywords">
          <span>추천 검색어</span>
          {KEYWORDS.map((k) => (
            <button key={k} type="button" onClick={() => go(k)}>
              #{k}
            </button>
          ))}
        </div>
        <button type="button" className="search-close" aria-label="검색 닫기" onClick={onClose}>
          ✕
        </button>
      </div>
    </div>
  )
}

function Drawer({ open, onClose }: { open: boolean; onClose: () => void }) {
  const { categories, topCategories } = useSite()
  const { member } = useAuth()
  return (
    <div className={`drawer ${open ? 'open' : ''}`} aria-hidden={!open}>
      <div className="drawer-dim" onClick={onClose} />
      <aside className="drawer-panel">
        <div className="drawer-head">
          <span className="logo small">PORTFOLIO</span>
          <button type="button" className="icon-btn" aria-label="메뉴 닫기" onClick={onClose}>
            ✕
          </button>
        </div>
        <div className="drawer-chips">
          <Link to="/shop?sort=new">
            <b>NEW</b>
            <span>이번 주 신상품</span>
          </Link>
          <Link to="/shop?sort=best">
            <b>BEST</b>
            <span>베스트 아이템</span>
          </Link>
          <Link to="/shop?sort=sale">
            <b>SALE</b>
            <span>할인 상품</span>
          </Link>
        </div>
        <section>
          <h3>CATEGORY SHOP</h3>
          {topCategories.map((c) => (
            <div key={c.categoryId} className="drawer-group">
              <Link to={`/category/${c.categoryId}`}>
                {c.categoryCode} · {c.categoryName}
              </Link>
              {categories
                .filter((s) => s.parentCategoryId === c.categoryId)
                .map((s) => (
                  <Link key={s.categoryId} to={`/category/${s.categoryId}`} className="sub">
                    {s.categoryName}
                  </Link>
                ))}
            </div>
          ))}
        </section>
        <section>
          <h3>ACCOUNT</h3>
          {member ? (
            <>
              <span className="muted">{member.memberName}님 · {member.gradeName}</span>
              <Link to="/mypage/orders">주문내역</Link>
              <Link to="/mypage/addresses">배송지</Link>
              <Link to="/mypage/wishes">찜</Link>
              <Link to="/mypage/points">적립금</Link>
              <Link to="/mypage/reviews">후기</Link>
              <Link to="/mypage/inquiries">1:1 문의</Link>
              <Link to="/mypage/notifications">알림</Link>
              <Link to="/mypage/profile">내 정보</Link>
            </>
          ) : (
            <>
              <Link to="/login">로그인</Link>
              <Link to="/signup">회원가입</Link>
              <Link to="/guest/orders">비회원 주문 조회</Link>
            <br />
            <Link to="/guide/shipping">배송·반품 안내</Link> · <Link to="/guide/grades">회원 등급</Link> · <Link to="/terms/이용약관">이용약관</Link> ·{" "}
            <Link to="/terms/개인정보">
              <b>개인정보처리방침</b>
            </Link>
            </>
          )}
        </section>
      </aside>
    </div>
  )
}

function Footer() {
  const { shipping } = useSite()
  return (
    <footer className="footer">
      <div className="footer-inner">
        <div>
          <p className="footer-logo">PORTFOLIO</p>
          <p className="muted">매일 입는 옷을 조금 더 좋게.</p>
          <p className="muted footer-links">
            <Link to="/shop?sort=new">신상품</Link> · <Link to="/shop?sort=best">베스트</Link> · <Link to="/guest/orders">비회원 주문 조회</Link>
          </p>
          <p className="muted small">포트폴리오용 예시 쇼핑몰입니다. 실제 주문·결제·배송은 이루어지지 않으며, 상품 사진은 Unsplash의 무료 사진(옷 종류별 예시)으로, 실제 판매 상품이 아닙니다.</p>
        </div>
        {shipping && (
          <div>
            <h4>CS CENTER</h4>
            <p className="footer-phone">{shipping.returnPhone}</p>
            <p className="muted">{CS_HOURS}</p>
            <p className="muted">교환·반품은 마이페이지 주문내역에서 접수해 주세요.</p>
          </div>
        )}
        {shipping && (
          <div>
            <h4>DELIVERY · RETURN</h4>
            <p className="muted">
              배송비 {shipping.baseFee.toLocaleString('ko-KR')}원 ({shipping.freeThreshold.toLocaleString('ko-KR')}원 이상 무료) ·{' '}
              {shipping.shippingGuide}
            </p>
            <p className="muted">
              {shipping.returnGuide} · 반품 배송비 {shipping.returnFee.toLocaleString('ko-KR')}원
            </p>
            <p className="muted">반품 주소: {shipping.returnAddress}</p>
          </div>
        )}
      </div>
      <p className="footer-copy">© 2026 PORTFOLIO. ALL RIGHTS RESERVED.</p>
    </footer>
  )
}

function BagIcon() {
  return (
    <svg width="22" height="22" viewBox="0 0 22 22" aria-hidden="true">
      <path d="M4 7h14l-1 12H5L4 7Z M8 7V5a3 3 0 0 1 6 0v2" fill="none" stroke="currentColor" strokeWidth="1.5" />
    </svg>
  )
}

function MenuIcon() {
  return (
    <svg width="22" height="22" viewBox="0 0 22 22" aria-hidden="true">
      <path d="M2 5h18M2 11h18M2 17h18" stroke="currentColor" strokeWidth="1.6" />
    </svg>
  )
}

function SearchIcon() {
  return (
    <svg width="21" height="21" viewBox="0 0 22 22" aria-hidden="true">
      <circle cx="9.5" cy="9.5" r="6.5" fill="none" stroke="currentColor" strokeWidth="1.6" />
      <path d="M14.5 14.5 20 20" stroke="currentColor" strokeWidth="1.6" />
    </svg>
  )
}
