// 관리자 '결제' 메뉴: 무통장 입금 확인 · 계좌 환불 송금 · PG 알림(웹훅) (/api/admin/payments)
import { api } from './client'

const post = (body?: unknown) => ({ method: 'POST', body: body === undefined ? undefined : JSON.stringify(body) })

export type DepositWaiting = {
  orderNo: string
  orderedAt: string
  ordererName: string | null
  amount: number
  depositorName: string
  bankName: string
  accountNo: string
  dueAt: string
  expired: boolean
}

export type RefundTransfer = {
  paymentCancelId: number
  orderNo: string
  ordererName: string | null
  amount: number
  requestedAt: string
  refundDueDate: string
  accountReady: boolean
  bankName: string | null
  accountNo: string | null
  holderName: string | null
  /** 누가 만든 환불인지: 고객 신청 · 시스템 · 관리자 아이디 */
  madeBy: string
  /** 내가 만든 환불: 송금 승인은 다른 관리자만 (요청·승인 분리) */
  madeByMe: boolean
}

export type PgWebhook = {
  webhookEventId: number
  provider: string
  eventId: string
  eventType: string
  processStatus: '수신' | '처리완료' | '무시' | '실패'
  retryCount: number
  lastError: string | null
  orderNo: string | null
  createdAt: string
  processedAt: string | null
}

export const fetchDepositWaiting = () => api<DepositWaiting[]>('/admin/payments/deposits')
export const confirmDeposit = (orderNo: string, body: { amount: number; depositorName: string; depositedAt: string | null }) =>
  api<void>(`/admin/payments/deposits/${orderNo}/confirm`, post(body))
export const fetchRefundTransfers = () => api<RefundTransfer[]>('/admin/payments/refund-transfers')
export const finishRefundTransfer = (paymentCancelId: number, transferNo: string) =>
  api<void>(`/admin/payments/refund-transfers/${paymentCancelId}/done`, post({ transferNo }))
export const fetchWebhooks = (status: string) =>
  api<PgWebhook[]>(`/admin/payments/webhooks${status ? `?status=${encodeURIComponent(status)}` : ''}`)
export const retryWebhook = (id: number) => api<{ result: string; message: string }>(`/admin/payments/webhooks/${id}/retry`, post())

/** PG 대사: 결제 회사 거래 목록 ↔ 우리 결제·취소 기록 (30분마다 자동, 바로 돌릴 수도 있음) */
export type ReconSummary = {
  ranAt: string
  by: string
  from: string
  pgTx: number
  matched: number
  mismatched: number
  autoCanceled: number
  needCheck: number
  normal: number
  waiting: number
}
export type ReconRow = {
  id: number
  settlementDate: string
  txType: string
  pgTid: string
  orderNo: string | null
  pgAmount: number | null
  ourAmount: number | null
  result: string
  status: string
  memo: string | null
  processedAt: string | null
  updatedBy: string
  createdAt: string
}
export type ReconView = { last: ReconSummary | null; counts: { unresolved: number; matchedToday: number }; rows: ReconRow[] }
export const fetchRecon = (status: string) => api<ReconView>(`/admin/payments/recon?status=${encodeURIComponent(status)}`)
export const runRecon = () => api<ReconSummary>('/admin/payments/recon/run', post())
export const resolveRecon = (id: number, memo: string) => api<void>(`/admin/payments/recon/${id}/resolve`, post({ memo }))

/** 왼쪽 메뉴·탭의 처리 대기 숫자 (볼 수 있는 메뉴만 들어 있음) */
export type AdminBadges = Partial<Record<'orders' | 'claims' | 'deliveryProblems' | 'inquiries' | 'payments' | 'deposits' | 'transfers' | 'webhooks' | 'recon', number>>
export const fetchBadges = () => api<AdminBadges>('/admin/badges')
