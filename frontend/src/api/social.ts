// 소셜 로그인 (2026-12-12): 시작은 페이지 이동(업체 화면을 거쳐 돌아옴), 나머지는 JSON
import { api } from './client'
import type { MemberProfile } from './auth'

export type SocialProviderCode = 'KAKAO' | 'NAVER' | 'GOOGLE'
export type SocialProviders = { fake: boolean; providers: { code: SocialProviderCode; name: string }[] }
export type SocialPending = { provider: SocialProviderCode; providerName: string; email: string | null; nickname: string | null }
export type SocialLink = { provider: SocialProviderCode; socialEmail: string | null; socialNickname: string | null; linkedAt: string; lastSocialLoginAt: string | null }
export type SocialLinks = { hasPassword: boolean; links: SocialLink[]; available: SocialProviderCode[] }

export const PROVIDER_NAME: Record<string, string> = { KAKAO: '카카오', NAVER: '네이버', GOOGLE: '구글' }

/** 업체 로그인으로 보낼 주소. 가짜 모드(개발)는 fakeId가 소셜 사용자 번호 */
export function socialStartUrl(provider: SocialProviderCode, o: { from?: string; mode?: 'login' | 'link'; fakeId?: string } = {}) {
  const q = new URLSearchParams()
  if (o.from) q.set('from', o.from)
  if (o.mode) q.set('mode', o.mode)
  if (o.fakeId) q.set('fakeId', o.fakeId)
  return `/api/auth/social/${provider.toLowerCase()}/start?${q}`
}

export const fetchSocialProviders = () => api<SocialProviders>('/auth/social/providers')
export const fetchSocialPending = () => api<SocialPending>('/auth/social/pending')
export type SocialSignupForm = { memberName: string; memberPhone: string; memberEmail?: string; birthDate?: string; gender?: string; agreedTermsIds: number[] }
export const socialSignup = (f: SocialSignupForm) =>
  api<{ profile: MemberProfile; from: string }>('/auth/social/signup', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(f) })
export const fetchSocialLinks = () => api<SocialLinks>('/mypage/social')
export const unlinkSocial = (p: SocialProviderCode) => api<void>(`/mypage/social/${p.toLowerCase()}`, { method: 'DELETE' })

/** 돌아온 주소의 오류 코드 → 문장 */
const SOCIAL_ERROR: Record<string, string> = {
  SOCIAL_STATE: '로그인 요청이 맞지 않거나 시간이 지났습니다. 다시 해 주세요.',
  SOCIAL_CANCELED: '소셜 로그인을 취소했습니다.',
  SOCIAL_FAILED: '소셜 로그인 확인에 실패했습니다. 잠시 뒤 다시 해 주세요.',
  SOCIAL_OFF: '쓰지 않는 소셜 로그인입니다.',
  MEMBER_SUSPENDED: '이용이 정지된 계정입니다. 고객센터로 문의해 주세요.',
  MEMBER_WITHDRAWN: '탈퇴한 계정입니다.',
  SOCIAL_TAKEN: '그 소셜 계정은 다른 회원에 연결되어 있습니다.',
  SOCIAL_ALREADY: '이미 그 업체 계정이 연결되어 있습니다. 바꾸려면 먼저 해제해 주세요.',
}

// 주소에서 온 값으로 찾을 때는 우리가 적어 둔 것만 (?socialError=__proto__ 같은 값이 객체를 돌려줘 화면이 깨지지 않게)
const own = (o: Record<string, string>, key: string) => (Object.hasOwn(o, key) ? o[key] : undefined)
export const socialErrorText = (code: string, fallback: string) => own(SOCIAL_ERROR, code) ?? fallback
export const providerName = (code: string) => own(PROVIDER_NAME, code)
