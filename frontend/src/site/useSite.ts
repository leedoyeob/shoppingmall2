import { createContext, useContext } from 'react'
import type { Category, Shipping } from '../api/products'

/** 화면 전체가 같이 쓰는 값 (한 번만 불러옴): 카테고리·배송 정책 */
export type SiteState = {
  categories: Category[]
  topCategories: Category[]
  shipping: Shipping | null
}

export const SiteContext = createContext<SiteState>({ categories: [], topCategories: [], shipping: null })

export const useSite = () => useContext(SiteContext)
