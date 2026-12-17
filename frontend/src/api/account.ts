import { api } from './client'

// 백엔드 com.shop.account.AccountController 와 같은 모양

const send = (method: string, body: unknown) => ({ method, body: JSON.stringify(body) })
type Sent = { sent: boolean; devCode?: string }

export type FoundAccount = { loginId: string; joinedAt: string; memberStatus: string }

export type Profile = {
  loginId: string
  memberName: string
  memberPhone: string
  memberEmail: string | null
  birthDate: string | null
  gender: '남' | '여' | null
  nickname: string | null
  height: number | null
  weight: number | null
  shoeSize: number | null
  joinPath: string
  joinedAt: string
  passwordChangedAt: string | null
}

export type ProfileInput = {
  memberName: string
  memberEmail: string | null
  birthDate: string | null
  gender: '남' | '여' | null
  nickname: string | null
  height: number | null
  weight: number | null
  shoeSize: number | null
}

/** 탈퇴 전에 보여 줄 것: 사라지는 적립금·쿠폰, 막는 주문·신청 */
export type WithdrawInfo = { totalPoint: number; coupons: number; openOrders: string[]; openClaims: string[] }

// 로그인 전: 아이디·비밀번호 찾기
export const sendFindIdCode = (memberName: string, phone: string) => api<Sent>('/account/find-id/send', send('POST', { memberName, phone }))
export const findId = (memberName: string, phone: string, code: string) =>
  api<{ accounts: FoundAccount[] }>('/account/find-id', send('POST', { memberName, phone, code }))
export const sendResetCode = (loginId: string, phone: string) => api<Sent>('/account/password/send', send('POST', { loginId, phone }))
export const verifyReset = (loginId: string, phone: string, code: string) =>
  api<{ resetToken: string; minutes: number }>('/account/password/verify', send('POST', { loginId, phone, code }))
export const resetPassword = (resetToken: string, password: string) =>
  api<void>('/account/password/reset', send('POST', { resetToken, password }))

// 마이페이지: 내 정보
export const fetchProfile = () => api<Profile>('/mypage/profile')
export const updateProfile = (p: ProfileInput) => api<Profile>('/mypage/profile', send('PUT', p))
export const sendPhoneChangeCode = (phone: string) => api<Sent>('/mypage/phone/send', send('POST', { phone }))
export const changePhone = (phone: string, code: string) => api<Profile>('/mypage/phone', send('POST', { phone, code }))
export const changePassword = (currentPassword: string, newPassword: string) =>
  api<void>('/mypage/password', send('PUT', { currentPassword, newPassword }))

// 마이페이지: 탈퇴
export const fetchWithdrawInfo = () => api<WithdrawInfo>('/mypage/withdraw')
export const withdraw = (password: string, reason: string) => api<void>('/mypage/withdraw', send('POST', { password, reason }))

/** 비밀번호 규칙 (가입과 같음): 8~64자, 영문과 숫자 */
export const passwordOk = (p: string) => p.length >= 8 && p.length <= 64 && /[A-Za-z]/.test(p) && /\d/.test(p)

// 쇼핑정보(광고) 수신 동의: 채널마다 (쿠폰 발급 알림 같은 광고성 알림은 동의한 채널로만)
export type MarketingChannel = { channel: 'SMS' | '이메일'; agreed: boolean; at: string | null }
export type MarketingState = { available: boolean; channels: MarketingChannel[] }
export const fetchMarketing = () => api<MarketingState>('/mypage/marketing')
export const saveMarketing = (sms: boolean, email: boolean) => api<MarketingState>('/mypage/marketing', send('PUT', { sms, email }))
