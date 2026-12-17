// 문의 API: 고객 1:1 문의(/api/inquiries, /api/mypage/inquiries) · 상품 Q&A(/api/products/{id}/qna) · 관리자(/api/admin/inquiries)
import { api } from './client'

export const INQUIRY_TYPES = ['주문', '배송', '취소교환반품', '상품문의'] as const
export type InquiryType = (typeof INQUIRY_TYPES)[number]
export const TYPE_LABEL: Record<string, string> = { 주문: '주문', 배송: '배송', 취소교환반품: '취소·교환·반품', 상품문의: '상품' }
/** 고객에게 보이는 상태 이름 */
export const STATUS_LABEL: Record<string, string> = { 대기: '답변 대기', 진행중: '확인 중', 완료: '답변 완료' }

export type MyInquiry = {
  consultId: number
  consultType: InquiryType
  consultStatus: '대기' | '진행중' | '완료'
  orderNo: string | null
  productId: number | null
  productName: string | null
  secretYn: 'Y' | 'N'
  inquiryContent: string
  answerContent: string | null
  startedAt: string
  endedAt: string | null
  updatedAt: string
}
export type InquiryInput = { consultType?: InquiryType; orderNo?: string | null; productId?: number | null; secret: boolean; content: string }

export type Qna = {
  consultId: number
  writer: string
  consultStatus: '대기' | '진행중' | '완료'
  secretYn: 'Y' | 'N'
  mine: boolean
  /** 비밀글이고 내 글이 아니면 null */
  inquiryContent: string | null
  answerContent: string | null
  startedAt: string
  endedAt: string | null
}
export type QnaPage = { rows: Qna[]; total: number; page: number; size: number }

const json = (method: string, body: unknown) => ({ method, body: JSON.stringify(body) })

export const fetchMyInquiries = () => api<MyInquiry[]>('/mypage/inquiries')
export const writeInquiry = (i: InquiryInput) => api<MyInquiry>('/inquiries', json('POST', i))
export const updateInquiry = (id: number, i: InquiryInput) => api<MyInquiry>(`/inquiries/${id}`, json('PUT', i))
export const deleteInquiry = (id: number) => api<void>(`/inquiries/${id}`, { method: 'DELETE' })
export const fetchQna = (productId: number, page: number) => api<QnaPage>(`/products/${productId}/qna?page=${page}`)

// ── 관리자 ──

export type AdminInquiry = {
  consultId: number
  consultType: InquiryType
  consultStatus: '대기' | '진행중' | '완료'
  consultChannel: string
  writer: string | null
  loginId: string | null
  orderNo: string | null
  productId: number | null
  productName: string | null
  secretYn: 'Y' | 'N'
  inquiryContent: string
  answerContent: string | null
  adminId: string | null
  adminName: string | null
  startedAt: string
  endedAt: string | null
  waitHours: number
}
export type AdminInquiryPage = {
  rows: AdminInquiry[]
  total: number
  page: number
  size: number
  counts: { waiting: number; inProgress: number; overdue: number }
  types: InquiryType[]
}

export const fetchAdminInquiries = (o: { status: string; type: string; q: string; page: number }) =>
  api<AdminInquiryPage>(
    '/admin/inquiries?' +
      new URLSearchParams(Object.entries(o).filter(([, v]) => v !== '' && v !== 1).map(([k, v]) => [k, String(v)])).toString(),
  )
export const takeInquiry = (id: number) => api<AdminInquiry>(`/admin/inquiries/${id}/take`, { method: 'POST' })
export const answerInquiry = (id: number, answer: string) => api<AdminInquiry>(`/admin/inquiries/${id}/answer`, json('PUT', { answer }))

// ── 비회원: 주문 조회 인증한 그 주문의 문의 (2026-12-12)
const guestBase = (orderNo: string) => `/guest/orders/${encodeURIComponent(orderNo)}/inquiries`
export const fetchGuestInquiries = (orderNo: string) => api<MyInquiry[]>(guestBase(orderNo))
export const writeGuestInquiry = (orderNo: string, i: { consultType: InquiryType; productId: number | null; content: string }) =>
  api<MyInquiry>(guestBase(orderNo), json('POST', i))
export const deleteGuestInquiry = (orderNo: string, id: number) => api<void>(`${guestBase(orderNo)}/${id}`, { method: 'DELETE' })
