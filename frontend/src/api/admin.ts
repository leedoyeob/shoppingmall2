// 관리자 화면 API (/api/admin/**). 같은 브라우저 세션 하나에 로그인 하나 → 관리자로 로그인하면 회원 로그인은 풀림
import { api } from './client'
import type { Box, Claim, OrderHead, OrderLine } from './orders'

/** 관리자에게만 오는 상자 정보: 담당 관리자·보류 이유 */
export type AdminBox = Box & { holdReason: string | null; createdAt: string; adminId: string | null }

export type Menu = '주문' | '결제' | '배송' | '상품' | '회원' | '알림' | '통계' | '손익통계' | '비용관리' | '관리자'
export type LoginAdmin = { adminId: string; adminName: string; menus: Partial<Record<Menu, '조회' | '처리'>> }

const post = (body?: unknown) => ({ method: 'POST', body: body === undefined ? undefined : JSON.stringify(body) })
const put = (body: unknown) => ({ method: 'PUT', body: JSON.stringify(body) })

/** 로그인 단계: 비밀번호 → (처음이면 인증 앱 등록 OTP_SETUP, 패스키를 등록했으면 PASSKEY, 아니면 OTP) → (임시 비밀번호면 PASSWORD) → DONE */
export type LoginStep =
  | { step: 'DONE'; admin: LoginAdmin }
  | { step: 'OTP' | 'OTP_SETUP' | 'PASSKEY' | 'PASSWORD'; adminId: string; adminName: string; secret: string | null; otpauthUri: string | null; devCode: string | null }
export const adminLogin = (adminId: string, password: string) => api<LoginStep>('/admin/auth/login', post({ adminId, password }))
export const adminOtp = (code: string) => api<LoginStep>('/admin/auth/otp', post({ code }))
/** 인증 앱을 못 쓸 때 복구 코드 → 새 인증 앱 등록 단계(OTP_SETUP) */
export const adminRecovery = (code: string) => api<LoginStep>('/admin/auth/recovery', post({ code }))
export const fetchRecoveryCodeAt = () => api<{ createdAt: string | null }>('/admin/auth/recovery-code').then((r) => r.createdAt)
export const newRecoveryCode = () => api<{ code: string }>('/admin/auth/recovery-code', post()).then((r) => r.code)
export const adminTempPassword = (password: string) => api<LoginStep>('/admin/auth/password', post({ password }))
export const changeMyPassword = (current: string, password: string) => api<void>('/admin/auth/my-password', post({ current, password }))
export const adminLogout = () => api<void>('/admin/auth/logout', post())
export const fetchAdminMe = () => api<LoginAdmin>('/admin/auth/me')
/** 로그인 전이면 null (401 없이) */
export const fetchAdminSession = () => api<{ admin: LoginAdmin | null }>('/admin/auth/session').then((s) => s.admin)

export const VIEWS = ['발송대기', '발송지연', '배송중', '반품교환', '환불지연', '주문접수', '상품준비중', '배송완료', '구매확정', '주문취소', '전체'] as const
export type View = (typeof VIEWS)[number]

export type OrderRow = {
  orderNo: string
  orderedAt: string
  ordererName: string
  loginId: string | null
  firstProductName: string
  lineCount: number
  finalAmount: number
  orderStatus: string
  payStatus: string | null
  promisedShipDate: string | null
  unsentQty: number
  refundFailCount: number
  /** 3일 넘게 안 끝난 환불 (요청·처리중) */
  refundStuckCount: number
  openClaimCount: number
}
export type Counts = { toShip: number; overdue: number; shipping: number; refundFailed: number; openClaims: number }
export type OrderPage = { rows: OrderRow[]; total: number; page: number; size: number; counts: Counts }

/** 날짜 조건 기준: 주문일 · 결제일 · 취소 신청일 · 반품·교환 신청일 · 발송일 · 배송완료일 */
export const DATE_BY = { ordered: '주문일', paid: '결제일', cancel: '취소 신청일', claim: '반품·교환 신청일', shipped: '발송일', delivered: '배송완료일' } as const
export type DateBy = keyof typeof DATE_BY
export const fetchAdminOrders = (view: View, q: string, page: number, from = '', to = '', by: DateBy = 'ordered') =>
  api<OrderPage>(`/admin/orders?${new URLSearchParams({ view, q, page: String(page), ...(from ? { from } : {}), ...(to ? { to } : {}), ...(by !== 'ordered' ? { by } : {}) })}`)

export type Refund = {
  paymentCancelId: number
  claimId: number | null
  cancelMethod: string
  requestedBy: string
  amount: number
  status: '요청' | '처리중' | '완료' | '실패'
  failReason: string | null
  pgCancelTid: string | null
  createdAt: string
  canceledAt: string | null
  retryable: boolean
}
export type HistoryRow = {
  occurredAt: string
  orderCode: number | null
  historyType: string
  beforeValue: string | null
  afterValue: string | null
  actor: string | null
  adminId: string | null
  reason: string | null
}
export type ShipLogRow = { occurredAt: string; dispatchId: number | null; source: string; oldStatus: string | null; newStatus: string | null; content: string | null; adminId: string | null }
export type Carrier = { carrierCode: string; carrierName: string; carrierType: string; contracted: boolean }
export type AdminOrder = {
  head: OrderHead
  orderer: {
    memberId: number | null
    loginId: string | null
    guestId: number | null
    name: string
    phone: string | null
    email: string | null
    orderMemo: string | null
    adminMemo: string | null
    receiptMethod: string
    promisedShipDate: string | null
  }
  lines: OrderLine[]
  unsent: Record<string, number>
  claims: Claim[]
  boxes: AdminBox[]
  refunds: Refund[]
  history: HistoryRow[]
  shipLog: ShipLogRow[]
  carriers: Carrier[]
  can: { ship: boolean; refund: boolean; memo: boolean }
  inspections: Inspection[]
  grades: { gradeCode: string; gradeName: string; restockYn: 'Y' | 'N' }[]
}

/** 반품·교환 회수품 검수 한 건 */
export type Inspection = {
  claimId: number
  inspectionNo: number
  dispatchItemId: number
  inspectedQty: number
  result: string
  grade: string
  restockQty: number
  quarantineQty: number
  memo: string | null
  adminId: string
  inspectedAt: string
}
export type InspectBody = { result: string; grade: string; restockQty: number; quarantineQty: number; memo: string; sellerFault: boolean | null }

export const approveClaim = (id: number) => api<void>(`/admin/claims/${id}/approve`, post())
export const rejectClaim = (id: number, reason: string) => api<void>(`/admin/claims/${id}/reject`, post({ reason }))
export const createPickup = (id: number) => api<{ dispatchId: number }>(`/admin/claims/${id}/pickup`, post())
export const inspectClaim = (id: number, body: InspectBody) => api<void>(`/admin/claims/${id}/inspect`, post(body))
export const createResend = (id: number) => api<{ dispatchId: number }>(`/admin/claims/${id}/resend`, post())
export const completeClaim = (id: number) => api<{ refundAmount: number; refunded: boolean; message: string }>(`/admin/claims/${id}/complete`, post())

export const fetchAdminOrder = (orderNo: string) => api<AdminOrder>(`/admin/orders/${orderNo}`)
export const createBox = (orderNo: string, lines: { orderCode: number; qty: number }[]) =>
  api<{ dispatchId: number }>(`/admin/orders/${orderNo}/boxes`, post({ lines }))
export const setTracking = (id: number, carrierCode: string, trackingNo: string) => api<void>(`/admin/boxes/${id}/tracking`, put({ carrierCode, trackingNo }))
export const shipBox = (id: number) => api<void>(`/admin/boxes/${id}/ship`, post())
export const deliverBox = (id: number) => api<void>(`/admin/boxes/${id}/deliver`, post())
export const cancelBox = (id: number) => api<void>(`/admin/boxes/${id}/cancel`, post())
export const retryRefund = (id: number) => api<{ ok: boolean; message: string }>(`/admin/refunds/${id}/retry`, post())
export const saveMemo = (orderNo: string, memo: string) => api<void>(`/admin/orders/${orderNo}/memo`, put({ memo }))
