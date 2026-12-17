import { createContext, useContext } from 'react'
import type { MemberProfile } from '../api/auth'

export type AuthState = {
  member: MemberProfile | null
  ready: boolean // 처음 로그인 상태를 확인했는지
  login: (loginId: string, password: string) => Promise<void>
  logout: () => Promise<void>
  reload: () => Promise<void>
}

export const AuthContext = createContext<AuthState | null>(null)

export function useAuth() {
  const ctx = useContext(AuthContext)
  if (!ctx) throw new Error('AuthProvider 밖에서 useAuth를 씀')
  return ctx
}
