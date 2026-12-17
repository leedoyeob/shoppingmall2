import { api } from './client'

// 백엔드 com.shop.mypage.MypageController 와 같은 모양

export type SavedAddress = {
  addressId: number
  isDefault: boolean
  alias: string | null
  receiverName: string
  receiverPhone: string
  receiverTel: string | null
  zipcode: string
  baseAddress: string
  detailAddress: string | null
  updatedAt: string
}

export type AddressInput = {
  alias: string
  receiverName: string
  receiverPhone: string
  receiverTel: string
  zipcode: string
  baseAddress: string
  detailAddress: string
  makeDefault: boolean
}

/** balance: 쓸 수 있는 적립금 · pending: 구매확정하면 받을 적립금 · expiringSoon: soonDays일 안에 사라질 적립금 */
export type Points = {
  summary: { balance: number; pending: number; expiringSoon: number; nextExpireDate: string | null }
  soonDays: number
  history: {
    pointHistoryId: number
    occurredAt: string
    pointType: '적립' | '사용' | '소멸' | '복원'
    pointAmount: number
    balanceAfter: number
    reason: string | null
    orderNo: string | null
    expireDate: string | null
    /** 적립·복원 건에서 아직 쓰지 않은 금액 */
    remain: number | null
  }[]
}

const json = (method: string, body?: unknown) => ({ method, body: body === undefined ? undefined : JSON.stringify(body) })

export const fetchAddresses = () => api<SavedAddress[]>('/mypage/addresses')
export const addAddress = (a: AddressInput) => api<SavedAddress[]>('/mypage/addresses', json('POST', a))
export const updateAddress = (id: number, a: AddressInput) => api<SavedAddress[]>(`/mypage/addresses/${id}`, json('PUT', a))
export const deleteAddress = (id: number) => api<SavedAddress[]>(`/mypage/addresses/${id}`, json('DELETE'))
export const setDefaultAddress = (id: number) => api<SavedAddress[]>(`/mypage/addresses/${id}/default`, json('POST'))
export const fetchPoints = () => api<Points>('/mypage/points')
