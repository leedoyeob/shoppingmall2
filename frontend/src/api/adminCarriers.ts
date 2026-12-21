// 택배사 · 택배계약 관리 (메뉴 '배송')
import { api } from './client'

export type Carrier = {
  carrierCode: string
  carrierName: string
  carrierType: '택배' | '퀵'
  csPhone: string | null
  trackingUrlTemplate: string | null
  useYn: 'Y' | 'N'
  dispatchCount: number
  activeDispatchCount: number
  updatedAt: string
  updatedBy: string | null
}

export type Contract = {
  contractId: number
  carrierCode: string
  startDate: string
  endDate: string | null
  boxFare: number
  pickupFare: number
  jejuExtraFare: number
  islandExtraFare: number
  pickupCutoff: string
  pickupVisitDays: number
  lossLimit: number
  settleCycle: '월말' | '보름'
  managerName: string
  managerPhone: string
  memo: string | null
  updatedAt: string
  updatedBy: string | null
}

export type CarrierRow = { carrier: Carrier; currentContractId: number | null; contracts: Contract[] }
export type CarrierView = { carriers: CarrierRow[]; today: string; canDo: boolean }

export type CarrierForm = Pick<Carrier, 'carrierCode' | 'carrierName' | 'carrierType' | 'csPhone' | 'trackingUrlTemplate' | 'useYn'>
export type ContractForm = Omit<Contract, 'contractId' | 'carrierCode' | 'updatedAt' | 'updatedBy'>

const send = (method: string, body?: unknown) => ({ method, body: body === undefined ? undefined : JSON.stringify(body) })

export const fetchCarriers = () => api<CarrierView>('/admin/carriers')
export const addCarrier = (f: CarrierForm) => api<{ carrierCode: string }>('/admin/carriers', send('POST', f))
export const saveCarrier = (code: string, f: CarrierForm) => api<void>(`/admin/carriers/${encodeURIComponent(code)}`, send('PUT', f))
export const addContract = (code: string, f: ContractForm) => api<{ contractId: number }>(`/admin/carriers/${encodeURIComponent(code)}/contracts`, send('POST', f))
export const saveContract = (id: number, f: ContractForm) => api<void>(`/admin/carriers/contracts/${id}`, send('PUT', f))
export const deleteContract = (id: number) => api<void>(`/admin/carriers/contracts/${id}`, send('DELETE'))
