// 공개 포트폴리오 데모 안내 (백엔드 demo 프로필에서만 enabled). 맨 위 안내 띠·로그인 화면의 데모 계정 버튼에 씀
import { useEffect, useState } from 'react'
import { api } from './client'

export type Demo =
  | { enabled: false }
  | {
      enabled: true
      resetNote: string
      member: { loginId: string; password: string }
      admins: { adminId: string; role: string }[]
      adminPassword: string
    }

let cached: Promise<Demo> | null = null
/** 한 번만 물어봄 (실패하면 데모가 아닌 것으로) */
export function fetchDemo(): Promise<Demo> {
  cached ??= api<Demo>('/demo').catch(() => ({ enabled: false }) as Demo)
  return cached
}

export function useDemo(): Demo | null {
  const [demo, setDemo] = useState<Demo | null>(null)
  useEffect(() => {
    let live = true
    fetchDemo().then((d) => live && setDemo(d))
    return () => {
      live = false
    }
  }, [])
  return demo
}
