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
