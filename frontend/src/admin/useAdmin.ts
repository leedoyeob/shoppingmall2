import { createContext, useContext } from 'react'
import type { LoginAdmin, LoginStep } from '../api/admin'

export type AdminState = {
  admin: LoginAdmin | null
  ready: boolean
  step: (call: Promise<LoginStep>) => Promise<LoginStep>
  logout: () => Promise<void>
}

export const AdminContext = createContext<AdminState | null>(null)

export function useAdmin() {
  const ctx = useContext(AdminContext)
  if (!ctx) throw new Error('AdminProvider 밖에서 useAdmin을 씀')
  return ctx
}
