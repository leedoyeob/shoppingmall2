// 관리자 '상품' → 프로모션 (특가 · 1+1 · 사은품) (/api/admin/promotions)
import { api } from './client'

const post = (body: unknown) => ({ method: 'POST', body: JSON.stringify(body) })
const put = (body: unknown) => ({ method: 'PUT', body: JSON.stringify(body) })

export type PromoType = '특가' | '1+1' | '사은품'
export type PromoState = '예정' | '진행중' | '멈춤' | '끝남'
export type PromoRow = {
  promotionId: number
  name: string
  type: PromoType
  use: boolean
  targetProductId: number | null
  targetName: string | null
  targetSalePrice: number | null
  specialPrice: number | null
  giftProductId: number | null
  giftOptionSeq: number | null
  giftName: string | null
  giftStock: number | null
  minOrderAmount: number | null
  startAt: string
  endAt: string
  state: PromoState
  usedLines: number
}
export type GiftOption = { productId: number; optionSeq: number; productName: string; optionName: string; stockQty: number; optionStatus: string }
export type PromoInput = {
  type?: PromoType
  name?: string
  targetProductId?: number | null
  specialPrice?: number | null
  giftProductId?: number | null
  giftOptionSeq?: number | null
  minOrderAmount?: number | null
  startAt?: string | null
  endAt?: string | null
  use?: boolean
}

export const fetchPromos = (state: string) =>
  api<{ rows: PromoRow[]; giftOptions: GiftOption[] }>(`/admin/promotions${state ? `?state=${encodeURIComponent(state)}` : ''}`)
export const createPromo = (b: PromoInput) => api<{ promotionId: number }>('/admin/promotions', post(b))
export const updatePromo = (id: number, b: PromoInput) => api<void>(`/admin/promotions/${id}`, put(b))
