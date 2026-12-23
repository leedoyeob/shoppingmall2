// 알림: 고객 알림함·재입고 알림 신청 + 관리자 알림 (/api/mypage/notifications·restock, /api/restock, /api/admin/notifications)
import { api } from './client'

const post = (body?: unknown) => ({ method: 'POST', body: body === undefined ? undefined : JSON.stringify(body) })
const qs = (o: Record<string, string | number | null | undefined>) =>
  new URLSearchParams(Object.entries(o).filter(([, v]) => v !== '' && v != null).map(([k, v]) => [k, String(v)])).toString()

export type MyNotification = {
  notificationId: number
  eventType: string
  channel: string
  sendStatus: '요청' | '확인필요' | '접수' | '성공' | '실패'
  sentBody: string
  requestedAt: string
  completedAt: string | null
  orderNo: string | null
}
/** 고객에게 보이는 상태: 업체가 받았으면 보냄 */
export const sentLabel = (s: MyNotification['sendStatus']) => (s === '성공' || s === '접수' ? '보냄' : s === '실패' ? '못 보냄' : '보내는 중')

export type Restock = { interestId: number; productId: number; optionSeq: number }
export type MyRestock = Restock & {
  productName: string
  colorName: string
  sizeName: string
  imageUrl: string | null
  alertStatus: '대기' | '발송완료'
  buyable: boolean
  createdAt: string
  sentAt: string | null
}

export const fetchMyNotifications = () => api<MyNotification[]>('/mypage/notifications')
export const fetchMyRestocks = () => api<MyRestock[]>('/mypage/restock')
export const fetchWaitingOptions = (productId: number) => api<Restock[]>(`/restock/options?productId=${productId}`)
export const askRestock = (productId: number, optionSeq: number) => api<Restock>('/restock', post({ productId, optionSeq }))
export const cancelRestock = (interestId: number) => api<void>(`/restock/${interestId}`, { method: 'DELETE' })

// ── 관리자 ──

export const SEND_STATUSES = ['요청', '확인필요', '접수', '성공', '실패'] as const
export const EVENTS = ['결제완료', '발송', '배송완료', '주문취소', '환불완료', '교환반품접수', '재입고', '쿠폰발급', '입금안내', '배송지연', '배송문제', '새기기로그인', '관리자낯선곳로그인'] as const

export type AdminNotification = {
  receiverAdminId: string | null
  notificationId: number
  templateCode: string
  eventType: string
  channel: string
  sendStatus: MyNotification['sendStatus']
  retryNo: number
  retryOfId: number | null
  memberId: number | null
  loginId: string | null
  guestId: number | null
  phoneMasked: string | null
  orderNo: string | null
  sentBody: string
  requestedAt: string
  acceptedAt: string | null
  completedAt: string | null
  failKind: '일시' | '영구' | null
  failReason: string | null
  adminId: string | null
  retried: boolean
}
export type NotifySummary = {
  counts: { sendStatus: string; today: number; all: number }[]
  restock: { productId: number; optionSeq: number; productName: string; colorName: string; sizeName: string; optionStatus: string; stockQty: number; waiting: number; oldest: string }[]
}
export type Template = {
  templateCode: string
  eventType: string
  channel: string
  messageKind: string
  title: string | null
  body: string
  kakaoTemplateCode: string | null
  useYn: 'Y' | 'N'
  sent30d: number
  failed30d: number
}

export const fetchNotifications = (o: { status: string; event: string; q: string; page: number }) =>
  api<{ rows: AdminNotification[]; total: number; page: number; size: number }>('/admin/notifications?' + qs({ ...o, page: o.page > 1 ? o.page : null }))
export const fetchNotifySummary = () => api<NotifySummary>('/admin/notifications/summary')
export const fetchTemplates = () => api<Template[]>('/admin/notifications/templates')
export const resendNotification = (id: number) => api<{ requestKey: string }>(`/admin/notifications/${id}/resend`, post())
