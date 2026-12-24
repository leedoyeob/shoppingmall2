// 관리자 계정·권한·작업 기록 (메뉴 '관리자') · 회원 등급·약관 (메뉴 '회원') · 배송비 정책 (메뉴 '배송')
import { api } from './client'
import type { Menu } from './admin'

const post = (body?: unknown) => ({ method: 'POST', body: body === undefined ? undefined : JSON.stringify(body) })
const put = (body: unknown) => ({ method: 'PUT', body: JSON.stringify(body) })
const del = { method: 'DELETE' }

// ── 관리자 계정

export type Level = '조회' | '처리'
export type Account = {
  adminId: string
  adminName: string
  adminPhone: string | null
  adminStatus: '재직' | '휴직' | '잠금' | '퇴사'
  loginFailCount: number
  lastLoginAt: string | null
  retiredAt: string | null
  otpEnabled: boolean
  otpEnabledAt: string | null
  tempPassword: boolean
  createdAt: string
  createdBy: string | null
  menus: Partial<Record<Menu, Level>>
  stale: boolean
}
export type AccountList = { rows: Account[]; menus: Menu[]; canDo: boolean }

export const fetchAccounts = () => api<AccountList>('/admin/admins')
export const createAccount = (b: { adminId: string; name: string; phone: string; password: string; menus: Partial<Record<Menu, Level>> }) =>
  api<{ adminId: string }>('/admin/admins', post(b))
export const updateProfile = (id: string, name: string, phone: string) => api<void>(`/admin/admins/${id}`, put({ name, phone }))
export const setMenus = (id: string, menus: Partial<Record<Menu, Level>>, reason: string) => api<void>(`/admin/admins/${id}/menus`, put({ menus, reason }))
export const setStatus = (id: string, status: string, reason: string) => api<void>(`/admin/admins/${id}/status`, post({ status, reason }))
export const resetPassword = (id: string, password: string, reason: string) => api<void>(`/admin/admins/${id}/reset-password`, post({ password, reason }))
export const resetOtp = (id: string, reason: string) => api<void>(`/admin/admins/${id}/reset-otp`, post({ reason }))

export type LogRow = {
  adminLogId: number
  occurredAt: string
  adminId: string
  adminName: string | null
  logType: string
  menu: string | null
  targetAdminId: string | null
  targetType: string | null
  targetKey: string | null
  rowCount: number | null
  oldValue: string | null
  newValue: string | null
  reason: string | null
  accessIp: string | null
}
export type LogPage = { rows: LogRow[]; total: number; page: number; size: number; types: string[]; menus: string[] }
export type LogFilter = { adminId?: string; targetAdminId?: string; type?: string; menu?: string; from?: string; to?: string; q?: string }
export const fetchLogs = (f: LogFilter, page: number) => {
  const p = new URLSearchParams({ page: String(page) })
  Object.entries(f).forEach(([k, v]) => v && p.set(k, v))
  return api<LogPage>(`/admin/logs?${p}`)
}

/** 작업 기록이 몰래 고쳐지거나 지워지지 않았는지 (봉인 확인). 서버를 막 켜서 아직 확인 전이면 null */
export type LogProblem = { kind: '기록바뀜' | '기록지워짐' | '봉인지워짐' | '이어짐끊김' | '끝잘림'; sealNo: number; adminLogId: number | null }
export type LogIntegrity = { checkedAt: string; ok: boolean; sealed: number; late: number; problemCount: number; problems: LogProblem[] }
export const fetchLogIntegrity = () => api<{ report: LogIntegrity | null }>('/admin/logs/integrity').then((r) => r.report)
export const checkLogIntegrity = () => api<{ report: LogIntegrity }>('/admin/logs/integrity', { method: 'POST' }).then((r) => r.report)

// ── 회원 등급

export type Grade = {
  gradeId: number
  gradeName: string
  gradeStatus: '사용' | '사용중지'
  gradeLevel: number
  evalMonths: number
  upgradeAmount: number
  pointRate: number
  discountRate: number
  freeShippingYn: 'Y' | 'N'
  updatedAt: string
  updatedBy: string | null
  memberCount: number
}
export type GradeForm = Omit<Grade, 'gradeId' | 'updatedAt' | 'updatedBy' | 'memberCount'>
export const fetchGrades = () => api<{ grades: Grade[]; changeCount: number; canDo: boolean }>('/admin/settings/grades')
export const addGrade = (g: GradeForm) => api<{ gradeId: number }>('/admin/settings/grades', post(g))
export const saveGrade = (id: number, g: GradeForm) => api<void>(`/admin/settings/grades/${id}`, put(g))
export const applyGrades = () => api<{ changed: number }>('/admin/settings/grades/apply', post())

// ── 약관

export type TermsStatus = '작성중' | '시행예정' | '시행중' | '종료'
export type TermsRow = {
  termsId: number
  termsType: string
  termsVersion: number
  requiredYn: 'Y' | 'N'
  termsStatus: TermsStatus
  effectiveDate: string
  contentLength: number
  updatedAt: string
  updatedBy: string | null
  agreementCount: number
}
export type TermsFull = Omit<TermsRow, 'contentLength' | 'updatedAt' | 'updatedBy'> & { termsContent: string | null }
export const fetchTermsList = () => api<{ rows: TermsRow[]; types: string[]; canDo: boolean }>('/admin/settings/terms')
export const fetchTerms = (id: number) => api<TermsFull>(`/admin/settings/terms/${id}`)
export const addTerms = (termsType: string, content: string, effectiveDate: string | null) =>
  api<{ termsId: number }>('/admin/settings/terms', post({ termsType, content, effectiveDate }))
export const saveTerms = (id: number, content: string, effectiveDate: string | null) => api<void>(`/admin/settings/terms/${id}`, put({ content, effectiveDate }))
export const publishTerms = (id: number, effectiveDate: string | null) => api<{ status: TermsStatus }>(`/admin/settings/terms/${id}/publish`, post({ effectiveDate }))
export const unpublishTerms = (id: number) => api<void>(`/admin/settings/terms/${id}/unpublish`, post())
export const deleteTerms = (id: number) => api<void>(`/admin/settings/terms/${id}`, del)

// ── 배송비 정책

export type Policy = {
  shippingPolicyId: number
  policyType: '기본' | '제주' | '도서산간'
  appliedAt: string
  baseFee: number | null
  freeThreshold: number | null
  returnFee: number | null
  exchangeFee: number | null
  returnZipcode: string | null
  returnAddress: string | null
  returnReceiver: string | null
  returnPhone: string | null
  shippingGuide: string | null
  returnGuide: string | null
  zipcodeFrom: string | null
  zipcodeTo: string | null
  areaName: string | null
  extraFee: number | null
  extraReturnFee: number | null
  createdAt: string
  createdBy: string | null
  scheduled: boolean
}
export type ShippingView = { base: Policy | null; areas: Policy[]; scheduled: Policy[]; history: Policy[]; canDo: boolean }
export const fetchShipping = () => api<ShippingView>('/admin/settings/shipping')
export const saveBase = (p: Partial<Policy>) => api<{ shippingPolicyId: number }>('/admin/settings/shipping/base', post(p))
export const saveArea = (p: Partial<Policy>) => api<{ shippingPolicyId: number }>('/admin/settings/shipping/areas', post(p))
export const deleteScheduled = (id: number) => api<void>(`/admin/settings/shipping/${id}`, del)
