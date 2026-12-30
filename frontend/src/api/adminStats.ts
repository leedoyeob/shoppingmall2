// 관리자 대시보드·통계 API (/api/admin/stats, 메뉴 '통계' · 이익은 '손익통계')
import { api } from './client'

export type Today = {
  baseDate: string
  payAmount: number
  payCount: number
  refundAmount: number
  netSales: number
  cancelRequests: number
  exchangeRequests: number
  returnRequests: number
  shippedCount: number
  deliveredCount: number
  newProblems: number
  openProblems: number
  overdueProblems: number
}
export type RefreshStatus = {
  baseAt: string
  lastSuccessAt: string | null
  dataAsOf: string | null
  lastRunStatus: string | null
  lastFailedAt: string | null
  lastErrorCode: string | null
  showingOldYn: 'Y' | 'N'
  delayedYn: 'Y' | 'N'
}
export type Alert = { alertType: string; sortNo: number; alertCount: number; oldestAt: string | null }
export type Hourly = { hourOfDay: number; todayCount: number; avg7days: number }
export type Overview = { today: Today; refresh: RefreshStatus; alerts: Alert[]; hourly: Hourly[] }

export type Period = { from: string; to: string; days: number }
export type DailySales = {
  salesDate: string
  payAmount: number
  refundAmount: number
  netSales: number
  payCount: number
  orderCount: number
  refundCount: number
  usedPoint: number
  productAmount: number
  discountAmount: number
  shippingFee: number
}
export type Share = { name: string; amount: number; refund: number; net: number }
export type CategoryShare = { topCategory: string; netQty: number; netAmount: number }
export type ProductRank = {
  productId: number
  productCode: string
  productName: string
  topCategory: string
  paidQty: number
  netQty: number
  netAmount: number
  profit: number
  refundQty: number
  mainImage: string | null
}
export type DailyMembers = { actDate: string; joinCount: number; loginMembers: number }
export type Sales = {
  period: Period
  daily: DailySales[]
  byMethod: Share[]
  byChannel: Share[]
  byCategory: CategoryShare[]
  products: ProductRank[]
  members: DailyMembers[]
}
export type CartTop = { productId: number; productName: string; addCount: number; addQty: number; addPeople: number }
export type Conversion = { productId: number; productName: string; addMembers: number; orderMembers: number; conversionRate: number | null }
export type Cart = { period: Period; top: CartTop[]; conversion: Conversion[] }
export type Profit = { salesDate: string; netSales: number; salesCost: number; otherCost: number; profit: number }
export type ProfitPage = { period: Period; daily: Profit[]; costs: { costType: string; amount: number }[] }
export type StatusCount = { status: string; count: number }
export type DeliveryDaily = { statDate: string; shipCount: number; onTimeCount: number; shipHours: number; deliveredCount: number; deliveryHours: number }
export type CarrierStat = { carrierName: string; shipCount: number; onTimeCount: number; shipHours: number; deliveredCount: number; deliveryHours: number; problems: number }
export type Monthly = { month: string; buyers: number; newBuyers: number; returningBuyers: number; repeatBuyers: number; repeatRate: number; memberAmount: number; guestAmount: number }
export type Insights = {
  period: Period; prevPeriod: Period; prevDaily: DailySales[]; prevMembers: DailyMembers[]
  orderStatus: StatusCount[]; delivery: DeliveryDaily[]; carriers: CarrierStat[]; monthly: Monthly[]
  grades: { gradeName: string; members: number }[]
}

export type BoardSum = { payAmount: number; payCount: number; refundAmount: number }
export type BoardHour = { hour: number; amount: number; count: number; logins: number }
export type Board = {
  date: string; lastPaidDate: string | null; asOf: string; now: BoardSum; prev: BoardSum; hours: BoardHour[]; prevHours: BoardHour[]
  statuses: StatusCount[]; categories: { name: string; amount: number }[]
  products: { productId: number; productName: string; mainImage: string | null; qty: number; amount: number }[]
  activity: { id: number; at: string; kind: string; claimType: string | null; actor: string; status: string; orderNo: string; amount: number }[]
}

const range = (from: string, to: string, extra = '') => `?from=${from}&to=${to}${extra}`

export const fetchOverview = () => api<Overview>('/admin/stats/overview')
export const fetchBoard = (date: string) => api<Board>(`/admin/stats/board?date=${date}`)
export const fetchSales = (from: string, to: string, sort: 'amount' | 'qty') => api<Sales>('/admin/stats/sales' + range(from, to, `&sort=${sort}`))
export const fetchCart = (from: string, to: string) => api<Cart>('/admin/stats/cart' + range(from, to))
export const fetchProfit = (from: string, to: string) => api<ProfitPage>('/admin/stats/profit' + range(from, to))
export const fetchInsights = (from: string, to: string) => api<Insights>('/admin/stats/insights' + range(from, to))
export const refreshStats = () => api<RefreshStatus>('/admin/stats/refresh', { method: 'POST' })

/** 브라우저 기준 날짜 (YYYY-MM-DD, 로컬 시각) */
export const ymd = (d: Date) => `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`
export const addDays = (s: string, n: number) => {
  const d = new Date(s + 'T00:00:00')
  d.setDate(d.getDate() + n)
  return ymd(d)
}
/** from~to 모든 날짜 (판매 없는 날도 0으로 채우려고) */
export const daysBetween = (from: string, to: string) => {
  const out: string[] = []
  for (let d = from; d <= to; d = addDays(d, 1)) out.push(d)
  return out
}
