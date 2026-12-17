import { useCallback, useEffect, useState, type ReactNode } from 'react'
import { fetchCartCount } from '../api/cart'
import { useAuth } from '../auth/useAuth'
import { CartCountContext } from './useCartCount'

export function CartCountProvider({ children }: { children: ReactNode }) {
  const { member, ready } = useAuth()
  const [count, setCount] = useState(0)

  const refresh = useCallback(() => {
    fetchCartCount()
      .then((r) => setCount(r.count))
      .catch(() => setCount(0))
  }, [])

  // 로그인·로그아웃하면 주인이 바뀜 (로그인 때 비회원 장바구니가 합쳐짐)
  useEffect(() => {
    if (ready) refresh()
  }, [ready, member?.memberId, refresh])

  return <CartCountContext.Provider value={{ count, refresh }}>{children}</CartCountContext.Provider>
}
