import { api } from './client'

// 백엔드 com.shop.member.MemberProfile
export type MemberProfile = {
  memberId: number
  /** 소셜 가입 회원은 아이디가 없음 */
  loginId: string | null
  memberName: string
  memberPhone: string
  memberEmail: string | null
  phoneVerifiedYn: 'Y' | 'N'
  gradeName: string
  totalPoint: number
}

// 백엔드 com.shop.member.SignupTerms
export type SignupTerms = {
  termsId: number
  termsType: string
  termsVersion: number
  requiredYn: 'Y' | 'N'
  termsContent: string
}

export type SignupForm = {
  loginId: string
  password: string
  memberName: string
  memberPhone: string
  memberEmail?: string
  birthDate?: string
  gender?: '남' | '여'
  agreedTermsIds: number[]
}

const post = (body: unknown) => ({ method: 'POST', body: JSON.stringify(body) })

/** CSRF 쿠키를 먼저 받아 둠 (앱 시작 때 한 번, 로그아웃 뒤 한 번) */
export const prepareCsrf = () => api<unknown>('/auth/csrf')

export const fetchMe = () => api<MemberProfile>('/auth/me')
/** 로그인 상태 확인 (손님이면 member: null, 401이 아님) */
export const fetchSession = () => api<{ member: MemberProfile | null }>('/auth/session').then((s) => s.member)
export const login = (loginId: string, password: string) => api<MemberProfile>('/auth/login', post({ loginId, password }))
export const logout = () => api<void>('/auth/logout', { method: 'POST' })

export const fetchSignupTerms = () => api<SignupTerms[]>('/terms/signup')
export const checkLoginId = (loginId: string) =>
  api<{ available: boolean }>(`/members/login-id-available?loginId=${encodeURIComponent(loginId)}`)
export const sendPhoneCode = (phone: string) => api<{ sent: boolean; devCode?: string }>('/auth/phone/send', post({ phone }))
export const verifyPhoneCode = (phone: string, code: string) => api<{ verified: boolean }>('/auth/phone/verify', post({ phone, code }))
export const signup = (form: SignupForm) => api<{ memberId: number }>('/members', post(form))

// 휴면 해제: 로그인에서 MEMBER_DORMANT를 받은 세션만 (10분), 가입한 휴대폰으로 본인 확인 → 풀리면 바로 로그인
export const fetchDormant = () => api<{ pending: boolean; loginId?: string }>('/auth/dormant')
export const sendDormantCode = (phone: string) => api<{ sent: boolean; devCode?: string }>('/auth/dormant/send', post({ phone }))
export const releaseDormant = (phone: string, code: string) => api<MemberProfile>('/auth/dormant/release', post({ phone, code }))
