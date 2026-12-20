import { useCallback, useEffect, useState, type ReactNode } from 'react'
import * as authApi from '../api/auth'
import type { MemberProfile } from '../api/auth'
import { AuthContext } from './useAuth'

/** 로그인 상태를 앱 전체에 (세션 쿠키 방식이라 화면은 /auth/session으로 상태만 확인, 손님이면 null) */
export function AuthProvider({ children }: { children: ReactNode }) {
  const [member, setMember] = useState<MemberProfile | null>(null)
  const [ready, setReady] = useState(false)

  useEffect(() => {
    authApi
      .prepareCsrf()
      .then(() => authApi.fetchSession())
      .then(setMember)
      .catch(() => setMember(null))
      .finally(() => setReady(true))
  }, [])

  const login = useCallback(async (loginId: string, password: string) => {
    setMember(await authApi.login(loginId, password))
  }, [])

  const logout = useCallback(async () => {
    await authApi.logout()
    setMember(null)
    await authApi.prepareCsrf() // 세션이 바뀌어 새 CSRF 토큰
  }, [])

  /** 내 정보를 바꿨거나 탈퇴해 세션이 끝났을 때 다시 읽음 */
  const reload = useCallback(async () => {
    try {
      const m = await authApi.fetchSession()
      setMember(m)
      if (!m) await authApi.prepareCsrf() // 세션이 끝났으면 새 CSRF 토큰
    } catch {
      setMember(null)
      await authApi.prepareCsrf()
    }
  }, [])

  return <AuthContext.Provider value={{ member, ready, login, logout, reload }}>{children}</AuthContext.Provider>
}
