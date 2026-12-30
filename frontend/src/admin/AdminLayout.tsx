import { useEffect, useLayoutEffect, useRef, useState, type ReactNode } from 'react'
import { Link, NavLink, Navigate, useLocation, useNavigate } from 'react-router-dom'
import { useAdmin } from './useAdmin'
import { useBadges } from './useBadges'
import StepUpDialog from './StepUpDialog'
import NewPlaceNotice from './NewPlaceNotice'
import ErrorGuard from '../components/ErrorGuard'
import QuickFind from './QuickFind'
import type { AdminBadges } from '../api/adminPayments'

/** 관리자 첫 화면: 통계를 볼 수 있으면 대시보드, 아니면 주문관리 */
export function AdminHome() {
  const { admin } = useAdmin()
  return <Navigate to={admin?.menus.통계 ? '/admin/dashboard' : '/admin/orders'} replace />
}

type Menus = Record<string, string>
/** badge = 처리 대기 숫자 (/api/admin/badges 이름) */
type Item = { to: string; label: string; icon: keyof typeof ICONS; show: (m: Menus) => boolean; view?: string; badge?: keyof AdminBadges }
type Group = { title: string; items: Item[] }

/** 왼쪽 메뉴: 하는 일끼리 묶음 (권한 있는 메뉴만, 비어 있는 묶음은 숨김) */
const GROUPS: Group[] = [
  { title: '', items: [{ to: '/admin/dashboard', label: '대시보드', icon: 'home', show: (m) => !!m.통계 }] },
  {
    title: '주문·배송',
    items: [
      { to: '/admin/orders', label: '주문관리', icon: 'order', show: (m) => !!m.주문, badge: 'orders' },
      { to: '/admin/orders?view=반품교환', label: '반품·교환', icon: 'return', show: (m) => !!m.주문, view: '반품교환', badge: 'claims' },
      { to: '/admin/delivery-problems', label: '배송 문제', icon: 'alert', show: (m) => !!m.배송, badge: 'deliveryProblems' },
      { to: '/admin/carriers', label: '택배계약', icon: 'truck', show: (m) => !!m.배송 },
      { to: '/admin/shipping', label: '배송비 정책', icon: 'box', show: (m) => !!m.배송 },
    ],
  },
  {
    title: '상품',
    items: [
      { to: '/admin/products', label: '상품', icon: 'tag', show: (m) => !!m.상품 },
      { to: '/admin/stock', label: '재고', icon: 'stack', show: (m) => !!m.상품 },
    ],
  },
  {
    title: '마케팅',
    items: [
      { to: '/admin/promotions', label: '프로모션', icon: 'spark', show: (m) => !!m.상품 },
      { to: '/admin/coupons', label: '쿠폰', icon: 'ticket', show: (m) => !!m.회원 },
    ],
  },
  {
    title: '고객',
    items: [
      { to: '/admin/members', label: '회원', icon: 'user', show: (m) => !!m.회원 },
      { to: '/admin/grades', label: '회원 등급', icon: 'medal', show: (m) => !!m.회원 },
      { to: '/admin/reviews', label: '후기', icon: 'star', show: (m) => !!m.상품 },
      { to: '/admin/inquiries', label: '문의', icon: 'chat', show: (m) => !!(m.주문 || m.상품), badge: 'inquiries' },
      { to: '/admin/notifications', label: '알림', icon: 'bell', show: (m) => !!m.알림 },
    ],
  },
  {
    title: '정산',
    items: [
      { to: '/admin/payments', label: '결제', icon: 'card', show: (m) => !!m.결제, badge: 'payments' },
      { to: '/admin/costs', label: '비용', icon: 'coin', show: (m) => !!m.비용관리 },
    ],
  },
  {
    title: '설정',
    items: [
      { to: '/admin/terms', label: '약관', icon: 'doc', show: (m) => !!m.회원 },
      { to: '/admin/admins', label: '관리자 계정', icon: 'shield', show: (m) => !!m.관리자 },
      { to: '/admin/logs', label: '작업 기록', icon: 'clock', show: (m) => !!m.관리자 },
    ],
  },
]

/** 선 아이콘 (24 칸 기준, 굵기 1.7) */
const ICONS = {
  home: 'M3 10.5 12 3l9 7.5V20a1 1 0 0 1-1 1h-5v-6H9v6H4a1 1 0 0 1-1-1z',
  order: 'M6 3h12l1 4H5zM5 7h14v13a1 1 0 0 1-1 1H6a1 1 0 0 1-1-1zM9 11h6M9 15h4',
  return: 'M9 14 4 9l5-5M4 9h10a6 6 0 0 1 0 12h-3',
  alert: 'M12 3 2 20h20zM12 10v4M12 17.5v.5',
  truck: 'M2 6h11v10H2zM13 10h4l4 4v2h-8zM6 19a2 2 0 1 0 0-.01M17 19a2 2 0 1 0 0-.01',
  box: 'M3 7.5 12 3l9 4.5v9L12 21l-9-4.5zM3 7.5l9 4.5 9-4.5M12 12v9',
  tag: 'M3 12V4a1 1 0 0 1 1-1h8l9 9-9 9zM8 8h.01',
  stack: 'M12 3 2 8l10 5 10-5zM2 13l10 5 10-5M2 17.5l10 5 10-5',
  spark: 'M12 2v6M12 16v6M2 12h6M16 12h6M5 5l3.5 3.5M15.5 15.5 19 19M19 5l-3.5 3.5M8.5 15.5 5 19',
  ticket: 'M3 7a2 2 0 0 0 0 4v6h18v-6a2 2 0 0 1 0-4V5H3zM14 5v14',
  user: 'M12 12a4 4 0 1 0 0-8 4 4 0 0 0 0 8M4 21a8 8 0 0 1 16 0',
  medal: 'M8 3h8l-2 6h-4zM12 21a6 6 0 1 0 0-12 6 6 0 0 0 0 12M12 13v4',
  star: 'm12 3 2.8 5.7 6.2.9-4.5 4.4 1 6.2L12 17.3 6.5 20.2l1-6.2L3 9.6l6.2-.9z',
  chat: 'M4 4h16v12H9l-5 4z',
  bell: 'M6 16V11a6 6 0 1 1 12 0v5l2 2H4zM10 21h4',
  card: 'M2 6h20v12H2zM2 10h20M6 15h4',
  coin: 'M12 21a9 9 0 1 0 0-18 9 9 0 0 0 0 18M7.5 8.5 9.8 15.5 12 9l2.2 6.5 2.3-7M6.8 12h10.4',
  doc: 'M6 2h9l5 5v15H6zM14 2v6h6M9 13h8M9 17h6',
  shield: 'M12 3 4 6v6c0 5 3.5 8 8 9 4.5-1 8-4 8-9V6zM9 12l2 2 4-4',
  clock: 'M12 21a9 9 0 1 0 0-18 9 9 0 0 0 0 18M12 7v5l3 2',
  ext: 'M14 4h6v6M20 4l-9 9M18 14v6H4V6h6',
  chevron: 'm6 9 6 6 6-6',
} as const

export function Icon({ name, size = 18 }: { name: keyof typeof ICONS; size?: number }) {
  return (
    <svg className="ico" width={size} height={size} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.7" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true">
      <path d={ICONS[name]} />
    </svg>
  )
}

/** 관리자 화면 틀: 왼쪽 묶음 메뉴(권한 있는 메뉴만) + 위 막대(지금 위치 · 쇼핑몰 보기 · 내 계정). 로그인 전이면 로그인 화면으로 */
export default function AdminLayout({ children }: { children: ReactNode }) {
  const navRow = useNavigate()
  /** 목록 표: 줄 아무 데나 눌러도 그 줄의 첫 링크(주문번호·상품·회원)로 이동. 단추·입력·링크·글자 고르기는 그대로 */
  const openRow = (e: React.MouseEvent) => {
    const t = e.target as HTMLElement
    if (e.defaultPrevented || e.button !== 0 || t.closest('a, button, input, select, textarea, label, summary, details[open] table')) return
    if (window.getSelection()?.toString()) return
    const row = t.closest('.admin-table tbody tr')
    if (row?.querySelector('input, select, textarea')) return   // 고치는 줄은 이동 안 함
    const a = row?.querySelector<HTMLAnchorElement>('a[href^="/admin/"]')
    if (!a) return
    const href = a.getAttribute('href')!
    if (e.ctrlKey || e.metaKey) window.open(href, '_blank')
    else navRow(href)
  }
  const { admin, ready, logout } = useAdmin()
  const loc = useLocation()
  const [me, setMe] = useState(false)
  const meRef = useRef<HTMLDivElement>(null)
  const badges = useBadges(loc.pathname + loc.search, !!admin)
  useEffect(() => {
    if (!me) return
    const close = (e: MouseEvent) => { if (!meRef.current?.contains(e.target as Node)) setMe(false) }
    document.addEventListener('mousedown', close)
    return () => document.removeEventListener('mousedown', close)
  }, [me])
  // 고른 메뉴 표시가 앞 메뉴에서 미끄러져 옴 + 화면이 바뀌면 내용이 살짝 떠오름 (다시 만들지 않아 저장 안내 같은 상태는 그대로)
  const navRef = useRef<HTMLElement>(null)
  const bodyRef = useRef<HTMLElement>(null)
  const spot = loc.pathname + (loc.pathname === '/admin/orders' ? new URLSearchParams(loc.search).get('view') === '반품교환' : '')
  useLayoutEffect(() => {
    const nav = navRef.current
    const on = nav?.querySelector<HTMLElement>('a.active')
    if (!nav) return
    const place = () => {
      nav.style.setProperty('--on-y', `${on?.offsetTop ?? 0}px`)
      nav.style.setProperty('--on-x', `${on?.offsetLeft ?? 0}px`)
      nav.style.setProperty('--on-w', `${on?.offsetWidth ?? 0}px`)
      nav.style.setProperty('--on-h', `${on?.offsetHeight ?? 0}px`)
    }
    place()
    // 휴대폰은 메뉴가 옆으로 긴 한 줄: 고른 메뉴가 보이는 곳까지 밀어 둠
    if (on && nav.scrollWidth > nav.clientWidth) nav.scrollLeft = on.offsetLeft - (nav.clientWidth - on.offsetWidth) / 2
    const ro = new ResizeObserver(place)
    ro.observe(nav)
    return () => ro.disconnect()
  }, [spot, ready, admin])
  useEffect(() => {
    if (window.matchMedia('(prefers-reduced-motion: reduce)').matches) return
    bodyRef.current?.animate([{ opacity: 0, transform: 'translateY(10px)' }, { opacity: 1, transform: 'none' }], { duration: 320, easing: 'cubic-bezier(0.2, 0.7, 0.2, 1)' })
  }, [spot])
  if (!ready) return <p className="center muted">불러오는 중…</p>
  if (!admin) return <Navigate to={`/admin/login?next=${encodeURIComponent(loc.pathname + loc.search)}`} replace />
  const menus = admin.menus
  const view = new URLSearchParams(loc.search).get('view')
  const isOn = (it: Item) => {
    const path = it.to.split('?')[0]
    if (!(loc.pathname === path || loc.pathname.startsWith(path + '/'))) return false
    return path === '/admin/orders' ? (view === '반품교환') === (it.view === '반품교환') : true
  }
  const groups = GROUPS.map((g) => ({ ...g, items: g.items.filter((it) => it.show(menus)) })).filter((g) => g.items.length > 0)
  const here = groups.flatMap((g) => g.items.map((it) => ({ g: g.title, it }))).find((x) => isOn(x.it))

  return (
    <div className="admin">
      <aside className="admin-nav">
        <Link to="/admin" className="admin-brand">
          <span className="admin-brand-mark">P</span>
          <span>
            PORTFOLIO <em>관리자</em>
          </span>
        </Link>
        <nav ref={navRef}>
          <span className="admin-nav-on" aria-hidden="true" />
          {groups.map((g) => (
            <div key={g.title || 'home'} className="admin-nav-group">
              {g.title && <p className="admin-nav-title">{g.title}</p>}
              {g.items.map((it) => (
                <NavLink key={it.to} to={it.to} className={() => (isOn(it) ? 'active' : '')}>
                  <Icon name={it.icon} />
                  {it.label}
                  {it.badge && (badges[it.badge] ?? 0) > 0 && (
                    <span className="admin-nav-badge" aria-label={`처리 대기 ${badges[it.badge]}건`}>{badges[it.badge]! > 999 ? '999+' : badges[it.badge]}</span>
                  )}
                </NavLink>
              ))}
            </div>
          ))}
        </nav>
      </aside>
      <div className="admin-main">
        <header className="admin-top">
          <p className="admin-crumb">
            {here?.g && <span>{here.g}</span>}
            <b>{here?.it.label ?? '관리자'}</b>
          </p>
          <QuickFind items={groups.flatMap((g) => g.items.map((it) => ({ to: it.to, label: it.label, group: g.title || '첫 화면', count: it.badge ? badges[it.badge] : undefined })))} />
          <Link to="/" className="admin-top-link" target="_blank">
            쇼핑몰 보기 <Icon name="ext" size={14} />
          </Link>
          <div className="admin-me" ref={meRef}>
            <button type="button" className="admin-me-btn" aria-expanded={me} onClick={() => setMe(!me)}>
              <span className="admin-avatar">{admin.adminName.slice(0, 1)}</span>
              <span className="admin-me-name">
                {admin.adminName} <small>{admin.adminId}</small>
              </span>
              <Icon name="chevron" size={14} />
            </button>
            {me && (
              <div className="admin-me-pop">
                <p className="admin-me-head">내 권한</p>
                <dl className="admin-perm">
                  {Object.entries(menus).map(([m, lv]) => (
                    <div key={m}>
                      <dt>{m}</dt>
                      <dd className={lv === '처리' ? 'do' : 'view'}>{lv}</dd>
                    </div>
                  ))}
                </dl>
                <Link to="/admin/my-password" className="admin-me-item" onClick={() => setMe(false)}>
                  내 비밀번호 바꾸기
                </Link>
              </div>
            )}
          </div>
          <button type="button" className="line-btn admin-logout" onClick={() => logout()}>
            로그아웃
          </button>
        </header>
        <main className="admin-body" ref={bodyRef} onClick={openRow}>
          <NewPlaceNotice adminId={admin.adminId} />
          <ErrorGuard home="/admin">{children}</ErrorGuard>
        </main>
        <StepUpDialog />
      </div>
    </div>
  )
}
