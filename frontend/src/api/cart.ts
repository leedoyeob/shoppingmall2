import { api } from './client'

// 백엔드 com.shop.cart.CartItem / CartService.View
export type CartItem = {
  cartId: number
  productId: number
  optionSeq: number
  productName: string
  colorName: string
  sizeName: string
  imageUrl: string | null
  quantity: number
  unitPrice: number
  originalUnitPrice: number
  priceWhenAdded: number | null
  selectedYn: 'Y' | 'N'
  freeShippingYn: 'Y' | 'N'
  buyable: boolean
  /** 남은 수량 (10개 이하일 때만) */
  stockLeft: number | null
  /** 진행 중 행사: 1+1 (같은 옵션 같은 수량 더) · 특가 */
  promoLabel: '1+1' | '특가' | null
  priceChanged: boolean
  stockShort: boolean
  orderable: boolean
  selected: boolean
}

export type CartSummary = {
  itemCount: number
  selectedCount: number
  productAmount: number
  originalAmount: number
  deliveryFee: number
  freeShippingReason: string | null
  freeThreshold: number
  remainForFree: number
  hasProblem: boolean
}

export type CartView = { items: CartItem[]; summary: CartSummary }

const json = (method: string, body: unknown) => ({ method, body: JSON.stringify(body) })

export const fetchCart = () => api<CartView>('/cart')
export const fetchCartCount = () => api<{ count: number }>('/cart/count')
export const addToCart = (items: { productId: number; optionSeq: number; quantity: number }[]) =>
  api<CartView>('/cart/items', json('POST', { items }))
export const changeCartItem = (cartId: number, change: { quantity?: number; selected?: boolean }) =>
  api<CartView>(`/cart/items/${cartId}`, json('PATCH', change))
export const selectAllCart = (selected: boolean) => api<CartView>('/cart/selection', json('PUT', { selected }))
export const removeCartItems = (ids: number[]) => api<CartView>(`/cart/items?ids=${ids.join(',')}`, { method: 'DELETE' })
