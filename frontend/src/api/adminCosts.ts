// 관리자 '비용관리': 기타비용 (/api/admin/costs)
import { api } from './client'

const post = (body?: unknown) => ({ method: 'POST', body: body === undefined ? undefined : JSON.stringify(body) })
const put = (body: unknown) => ({ method: 'PUT', body: JSON.stringify(body) })

export type Cost = {
  costId: number
  costDate: string
  costType: string
  amount: number
  memo: string | null
  adminId: string
  adminName: string | null
  status: '정상' | '취소'
  canceledAt: string | null
  cancelAdminId: string | null
  cancelReason: string | null
  createdAt: string
  updatedAt: string
}
export type CostList = {
  types: string[]
  from: string
  to: string
  total: number
  byType: { costType: string; amount: number; count: number }[]
  rows: Cost[]
}
export type CostHistory = {
  changeType: '등록' | '수정' | '취소'
  beforeCostDate: string | null
  beforeCostType: string | null
  beforeAmount: number | null
  beforeMemo: string | null
  afterCostDate: string | null
  afterCostType: string | null
  afterAmount: number | null
  afterMemo: string | null
  changeAdminId: string
  changeReason: string | null
  changedAt: string
}
export type CostInput = { costDate: string; costType: string; amount: number; memo: string; reason?: string }

export const fetchCosts = (o: { from: string; to: string; type: string; status: string }) =>
  api<CostList>(`/admin/costs?${new URLSearchParams(Object.entries(o).filter(([, v]) => v !== ''))}`)
export const fetchCost = (id: number) => api<{ cost: Cost; history: CostHistory[] }>(`/admin/costs/${id}`)
export const addCost = (b: CostInput) => api<{ costId: number }>('/admin/costs', post(b))
export const updateCost = (id: number, b: CostInput) => api<void>(`/admin/costs/${id}`, put(b))
export const cancelCost = (id: number, reason: string) => api<void>(`/admin/costs/${id}/cancel`, post({ reason }))
