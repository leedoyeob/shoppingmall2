import { createContext, useContext } from 'react'

/** 머리의 장바구니 개수. 담거나 지운 뒤 refresh()로 다시 셈 */
export type CartCountState = { count: number; refresh: () => void }

export const CartCountContext = createContext<CartCountState>({ count: 0, refresh: () => {} })

export const useCartCount = () => useContext(CartCountContext)
