import { useCallback, useEffect, useState, type ReactNode } from 'react'
import * as adminApi from '../api/admin'
import { prepareCsrf } from '../api/auth'
import { AdminContext } from './useAdmin'

/** 관리자 로그인 상태 (회원 로그인과 같은 세션 쿠키, 역할만 다름) */
export function AdminProvider({ children }: { children: ReactNode }) {
  const [admin, setAdmin] = useState<adminApi.LoginAdmin | null>(null)
  const [ready, setReady] = useState(false)

  useEffect(() => {
    prepareCsrf()
      .then(() => adminApi.fetchAdminSession())
      .then(setAdmin)
      .catch(() => setAdmin(null))
      .finally(() => setReady(true))
  }, [])

  /** 로그인 한 단계 (비밀번호·인증번호·새 비밀번호). 끝나면(DONE) 로그인 상태로, 아니면 다음 단계를 돌려줌 */
  const step = useCallback(async (call: Promise<adminApi.LoginStep>) => {
    const r = await call
    if (r.step === 'DONE') {
      setAdmin(r.admin)
      await prepareCsrf() // 로그인하면 세션 번호가 바뀌어 새 CSRF 토큰
    }
    return r
  }, [])

  const logout = useCallback(async () => {
    await adminApi.adminLogout()
    setAdmin(null)
    await prepareCsrf()
  }, [])

  return <AdminContext.Provider value={{ admin, ready, step, logout }}>{children}</AdminContext.Provider>
}
