// 관리자 회원·쿠폰 API (/api/admin/members·grades·coupons, 메뉴 '회원')
import { api } from './client'

const post = (body?: unknown) => ({ method: 'POST', body: body === undefined ? undefined : JSON.stringify(body) })
const qs = (o: Record<string, string | number | null | undefined>) =>
  new URLSearchParams(Object.entries(o).filter(([, v]) => v !== '' && v != null).map(([k, v]) => [k, String(v)])).toString()

export type Page<T> = { rows: T[]; total: number; page: number; size: number }

export const MEMBER_STATUSES = ['정상', '정지', '휴면', '탈퇴', '잠김'] as const
export type MemberRow = {
  memberId: number
  loginId: string | null
  memberName: string
  phoneMasked: string | null
  emailMasked: string | null
  gradeName: string
  memberStatus: string
  joinedAt: string | null
  lastLoginAt: string | null
  totalPoint: number
  locked: boolean
  orderCount: number
  paidAmount: number
}
export type Grade = {
  gradeId: number
  gradeName: string
  gradeLevel: number
  pointRate: number
  discountRate: number
  freeShippingYn: 'Y' | 'N'
  upgradeAmount: number
  evalMonths: number
  memberCount: number
}
export type MemberDetail = {
  member: {
    memberId: number
    loginId: string | null
    memberName: string
    nickname: string | null
    memberPhone: string | null
    memberEmail: string | null
    birthDate: string | null
    gender: string | null
    gradeName: string
    memberStatus: string
    joinPath: string
    joinedAt: string | null
    lastLoginAt: string | null
    totalPoint: number
    loginFailCount: number
    lockedAt: string | null
    suspendStartAt: string | null
    suspendEndAt: string | null
    suspendReason: string | null
    withdrawnAt: string | null
    orderCount: number
    paidAmount: number
    confirmedAmount: number
  }
  orders: { orderNo: string; orderedAt: string; orderStatus: string; finalAmount: number; firstProductName: string; lineCount: number }[]
  coupons: { memberCouponId: number; couponName: string; holdStatus: string; issuePath: string; issuedAt: string; expiresAt: string; usedAt: string | null }[]
  points: { pointHistoryId: number; pointType: string; pointAmount: number; balanceAfter: number; reason: string | null; orderNo: string | null; occurredAt: string; expireDate: string | null }[]
  history: { historyType: string; targetItem: string | null; beforeValue: string | null; afterValue: string | null; actor: string; adminId: string | null; reason: string | null; occurredAt: string }[]
  logins: { loginAt: string; loginSuccessYn: 'Y' | 'N'; failReason: string | null; accessIp: string | null }[]
}

export const fetchMembers = (o: { q: string; status: string; gradeId: string; page: number }) =>
  api<Page<MemberRow>>('/admin/members?' + qs({ ...o, page: o.page > 1 ? o.page : null }))
export const fetchGrades = () => api<Grade[]>('/admin/grades')
export const fetchMember = (id: number) => api<MemberDetail>(`/admin/members/${id}`)
export const unlockMember = (id: number) => api<void>(`/admin/members/${id}/unlock`, post())
export const suspendMember = (id: number, reason: string, until: string | null) => api<void>(`/admin/members/${id}/suspend`, post({ reason, until }))
export const resumeMember = (id: number, reason: string) => api<void>(`/admin/members/${id}/resume`, post({ reason }))
export const grantPoint = (id: number, amount: number, reason: string) => api<{ balance: number }>(`/admin/members/${id}/points`, post({ amount, reason }))

// ── 쿠폰 ──

export const COUPON_STATUSES = ['발급중', '발급중지', '준비중', '종료'] as const
export type Coupon = {
  couponId: number
  couponName: string
  couponStatus: string
  autoIssueYn: 'Y' | 'N'
  manualIssueYn: 'Y' | 'N'
  autoIssueCondition: string | null
  targetType: '전체' | '카테고리' | '상품'
  targetName: string | null
  discountType: '정액' | '정률'
  discountValue: number
  minOrderAmount: number
  maxDiscountAmount: number | null
  stackableYn: 'Y' | 'N'
  validityType: '발급후일수' | '고정기간'
  validFrom: string | null
  validTo: string | null
  validDaysAfterIssue: number | null
  issueStartAt: string
  issueEndAt: string
  perMemberLimit: number
  totalIssueLimit: number | null
  issuedCount: number
  usableCount: number
  usedCount: number
  createdAt: string
}
export type CouponForm = {
  couponName: string
  discountType: '정액' | '정률'
  discountValue: number | null
  minOrderAmount: number | null
  maxDiscountAmount: number | null
  targetType: '전체' | '카테고리' | '상품'
  targetCategoryId: number | null
  targetProductId: number | null
  stackable: boolean
  validityType: '발급후일수' | '고정기간'
  validDays: number | null
  validFrom: string | null
  validTo: string | null
  issueEnd: string | null
  perMemberLimit: number | null
  totalIssueLimit: number | null
}
export type IssueResult = { issued: number; skipped: string[]; notFound: string[]; coupon: Coupon }

export const fetchCoupons = (status: string, page: number, hideOff = false) =>
  api<Page<Coupon>>('/admin/coupons?' + qs({ status, hideOff: hideOff ? 'true' : null, page: page > 1 ? page : null }))
export const createCoupon = (f: CouponForm) => api<Coupon>('/admin/coupons', post(f))
export const setCouponStatus = (id: number, status: string) => api<Coupon>(`/admin/coupons/${id}/status`, post({ status }))
export const issueCoupon = (id: number, body: { loginIds?: string; gradeId?: number; requestKey: string }) =>
  api<IssueResult>(`/admin/coupons/${id}/issue`, post(body))

/** 쿠폰 혜택 한 줄: 3,000원 할인 (20,000원 이상) · 10% 할인 (최대 5,000원) */
export const benefit = (c: Pick<Coupon, 'discountType' | 'discountValue' | 'minOrderAmount' | 'maxDiscountAmount'>) =>
  (c.discountType === '정률' ? `${c.discountValue}% 할인` : `${c.discountValue.toLocaleString('ko-KR')}원 할인`) +
  [c.minOrderAmount > 0 && `${c.minOrderAmount.toLocaleString('ko-KR')}원 이상`, c.maxDiscountAmount && `최대 ${c.maxDiscountAmount.toLocaleString('ko-KR')}원`]
    .filter(Boolean)
    .map((s) => ` · ${s}`)
    .join('')
