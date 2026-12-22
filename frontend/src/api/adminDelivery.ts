// 관리자 '배송' → 배송 문제 (/api/admin/delivery-problems)
import { api } from './client'

const post = (body?: unknown) => ({ method: 'POST', body: body === undefined ? undefined : JSON.stringify(body) })

export type ProblemType = {
  code: string
  name: string
  category: '수취인' | '주소' | '물류' | '상품' | '시스템'
  scope: '상자' | '상품'
  needsResend: boolean
  defaultResponsible: string | null
  beforeShip: boolean
}
export type ProblemStep = { typeCode: string; stepNo: number; actionType: string; dueHours: number | null; required: boolean; guide: string | null }
export type ProblemTypes = { types: ProblemType[]; steps: Record<string, ProblemStep[]>; actions: string[]; resolutions: string[] }

export type ProblemStatus = '접수' | '처리중' | '보류' | '해결' | '취소'
export type Problem = {
  problemId: number
  orderNo: string
  dispatchId: number
  shipmentType: string
  shipmentStatus: string
  carrierName: string | null
  trackingNo: string | null
  dispatchItemId: number | null
  productName: string | null
  optionName: string | null
  typeCode: string
  typeName: string
  category: string
  detail: string | null
  occurredAt: string
  status: ProblemStatus
  nextActionAt: string | null
  /** 아직 안 한 첫 필수 단계와 기한 (끝난 문제는 null) */
  nextStep: string | null
  nextStepDueAt: string | null
  resolutionType: string | null
  resolvedAt: string | null
  cancelReason: string | null
  responsible: string | null
  adminId: string | null
  adminName: string | null
}
export type ProblemSummary = { open: number; overdue: number; held: number }
export type ProblemList = { summary: ProblemSummary; rows: Problem[] }
export type StepView = { stepNo: number; actionType: string; required: boolean; guide: string | null; dueAt: string | null; done: boolean; late: boolean }
export type ProblemHistory = {
  occurredAt: string
  source: string
  actionType: string | null
  oldStatus: string | null
  newStatus: string | null
  content: string | null
  adminId: string | null
}
export type ProblemDetail = { problem: Problem; steps: StepView[]; history: ProblemHistory[] }

export const RESPONSIBLES = ['고객', '판매자', '택배사'] as const
export const isOpen = (s: ProblemStatus) => s === '접수' || s === '처리중' || s === '보류'

let typesCache: Promise<ProblemTypes> | null = null
export const fetchProblemTypes = () => {
  typesCache ??= api<ProblemTypes>('/admin/delivery-problems/types').catch((e) => {
    typesCache = null
    throw e
  })
  return typesCache
}
export const fetchProblems = (status: string, q: string) =>
  api<ProblemList>(`/admin/delivery-problems?${new URLSearchParams({ status, ...(q ? { q } : {}) })}`)
export const fetchProblem = (id: number) => api<ProblemDetail>(`/admin/delivery-problems/${id}`)
export const createProblem = (b: { dispatchId: number; dispatchItemId: number | null; typeCode: string; detail: string; occurredAt: string | null }) =>
  api<{ problemId: number }>('/admin/delivery-problems', post(b))
export const addProblemAction = (id: number, b: { actionType: string; content: string; nextActionAt: string | null }) =>
  api<void>(`/admin/delivery-problems/${id}/actions`, post(b))
export const resolveProblem = (id: number, b: { resolutionType: string; responsible: string | null; note: string }) =>
  api<void>(`/admin/delivery-problems/${id}/resolve`, post(b))
export const cancelProblem = (id: number, reason: string) => api<void>(`/admin/delivery-problems/${id}/cancel`, post({ reason }))

/** datetime-local 입력값 → 서버 (초 붙임), 빈 값은 null */
export const localToServer = (v: string) => (v ? (v.length === 16 ? `${v}:00` : v) : null)
/** 서버 시각 → datetime-local 입력값 */
export const serverToLocal = (v: string | null) => (v ? v.slice(0, 16) : '')
