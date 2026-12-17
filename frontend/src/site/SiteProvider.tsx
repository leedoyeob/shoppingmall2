import { useEffect, useState, type ReactNode } from 'react'
import { fetchCategories, fetchShipping, type Category, type Shipping } from '../api/products'
import { SiteContext } from './useSite'

export function SiteProvider({ children }: { children: ReactNode }) {
  const [categories, setCategories] = useState<Category[]>([])
  const [shipping, setShipping] = useState<Shipping | null>(null)

  useEffect(() => {
    fetchCategories().then(setCategories).catch(() => setCategories([]))
    fetchShipping().then(setShipping).catch(() => setShipping(null))
  }, [])

  const topCategories = categories.filter((c) => c.parentCategoryId === null)
  return <SiteContext.Provider value={{ categories, topCategories, shipping }}>{children}</SiteContext.Provider>
}
