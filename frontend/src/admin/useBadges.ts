import { useEffect, useState } from 'react'
import { fetchBadges, type AdminBadges } from '../api/adminPayments'

/**
 * 처리 대기 숫자: 처음 · key가 바뀔 때(화면 이동, 처리 끝) · 1분마다 다시 부름.
 * 실패하면 숫자를 그냥 안 보여 줌 (메뉴는 그대로 쓸 수 있게).
 */
export function useBadges(key: unknown, enabled = true): AdminBadges {
  const [b, setB] = useState<AdminBadges>({})
  useEffect(() => {
    if (!enabled) return
    let alive = true
    const load = () => fetchBadges().then((x) => alive && setB(x)).catch(() => {})
    load()
    const t = setInterval(load, 60_000)
    return () => { alive = false; clearInterval(t) }
  }, [key, enabled])
  return b
}
