import type { EasyPay } from '../api/orders'

/** 토스페이먼츠 결제창 (시험 키만). 인증이 끝나면 /pay/return으로 돌아오고, 승인은 그 화면이 우리 서버에 시킴 */
type TossRequest = {
  method: 'CARD'
  amount: { currency: 'KRW'; value: number }
  orderId: string
  orderName: string
  successUrl: string
  failUrl: string
  card: { flowMode: 'DIRECT'; cardCompany?: string; easyPay?: string; cardInstallmentPlan?: number }
}
type Toss = ((clientKey: string) => { payment: (o: { customerKey: string }) => { requestPayment: (r: TossRequest) => Promise<void> } }) & { ANONYMOUS: string }
declare global {
  interface Window {
    TossPayments?: Toss
  }
}

const SDK = 'https://js.tosspayments.com/v2/standard'
/** 서버 TossPgClient.ORDER_PREFIX와 같은 글자 */
export const TOSS_ORDER_PREFIX = 'shop-'

// 우리 카드사 코드 → 토스 코드 (docs.tosspayments.com/codes/org-codes)
const CARDS: Record<string, string> = { C01: 'SHINHAN', C02: 'KOOKMIN', C03: 'HYUNDAI', C04: 'SAMSUNG', C05: 'LOTTE', C06: 'HANA', C07: 'WOORI', C08: 'BC' }
const EASY: Partial<Record<EasyPay, string>> = { 네이버페이: 'NAVERPAY', 토스페이: 'TOSSPAY' }
/** 카카오페이는 계약한 뒤의 시험 키로만 됨 */
export const tossEasy = (m: EasyPay) => EASY[m] !== undefined

function loadSdk(): Promise<Toss> {
  if (window.TossPayments) return Promise.resolve(window.TossPayments)
  return new Promise((resolve, reject) => {
    const s = document.createElement('script')
    s.src = SDK
    s.onload = () => (window.TossPayments ? resolve(window.TossPayments) : reject(new Error('sdk')))
    s.onerror = () => {
      s.remove()
      reject(new Error('sdk'))
    }
    document.head.append(s)
  })
}

export async function openTossWindow(p: {
  clientKey: string; payKey: string; orderNo: string; amount: number; guest: boolean; claimId?: number; card: string; months: number; easy: EasyPay | null
}) {
  const toss = await loadSdk()
  const back = new URL('/pay/return', window.location.origin)
  back.searchParams.set('no', p.orderNo)
  if (p.guest) back.searchParams.set('guest', '1')
  if (p.claimId != null) back.searchParams.set('claim', String(p.claimId))
  if (p.easy) back.searchParams.set('easy', p.easy)
  else {
    back.searchParams.set('card', p.card)
    back.searchParams.set('months', String(p.months))
  }
  await toss(p.clientKey).payment({ customerKey: toss.ANONYMOUS }).requestPayment({
    method: 'CARD',
    amount: { currency: 'KRW', value: p.amount },
    orderId: TOSS_ORDER_PREFIX + p.payKey,
    orderName: p.claimId != null ? `배송비 ${p.orderNo}` : `주문 ${p.orderNo}`,
    successUrl: back.href,
    failUrl: back.href,
    card: p.easy ? { flowMode: 'DIRECT', easyPay: EASY[p.easy] } : { flowMode: 'DIRECT', cardCompany: CARDS[p.card], cardInstallmentPlan: p.months },
  })
}
