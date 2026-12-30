import { api, ApiFailure, type ApiError } from './client'

// 백엔드 com.shop.order.OrderController 와 같은 모양

/** 장바구니에서 고른 줄 또는 바로구매 */
export type Pick = { cartIds?: number[]; items?: { productId: number; optionSeq: number; quantity: number }[] }

export type SheetLine = {
  productId: number
  optionSeq: number
  productName: string
  optionName: string
  imageUrl: string | null
  unitPrice: number
  originalUnitPrice: number
  quantity: number
  itemAmount: number
  /** 남은 수량 (10개 이하일 때만) */
  stockLeft: number | null
  problem: string | null
  /** 진행 중 행사: 1+1 · 특가 (unitPrice가 이미 특가) */
  promoLabel: '1+1' | '특가' | null
}

/** 0원으로 같이 받는 상품: 1+1 증정 · 사은품 */
export type BonusLine = {
  kind: '1+1' | '사은품'
  promotionName: string
  productId: number
  optionSeq: number
  productName: string
  optionName: string
  imageUrl: string | null
  quantity: number
}

export type Address = {
  addressId: number
  defaultYn: 'Y' | 'N'
  addressAlias: string | null
  receiverName: string
  zipcode: string
  baseAddress: string
  detailAddress: string | null
  receiverPhone: string
}

export type Pricing = {
  productAmount: number
  couponDiscount: number
  gradeDiscount: number
  usedPoint: number
  deliveryFee: number
  freeShippingReason: string | null
  remoteAreaFee: number
  finalAmount: number
  expectedPoint: number
  maxUsablePoint: number
}

/** 주문서의 내 쿠폰. forOrder = 주문 전체에 쓰는 쿠폰, 아니면 lineKeys(상품ID-옵션번호) 줄에만 */
export type Coupon = {
  memberCouponId: number
  couponName: string
  forOrder: boolean
  stackable: boolean
  expiresAt: string
  discountType: '정액' | '정률'
  discountValue: number
  maxDiscountAmount: number | null
  minOrderAmount: number
  minOk: boolean
  lineKeys: string[]
  estimate: number
}

export type LineCoupon = { productId: number; optionSeq: number; memberCouponId: number }
export type CouponChoice = { orderCouponId: number | null; lineCoupons: LineCoupon[] }

export type Sheet = {
  entryPath: '장바구니' | '바로구매'
  lines: SheetLine[]
  orderable: boolean
  buyer: {
    name: string
    phone: string
    email: string | null
    gradeName: string
    gradeDiscountRate: number
    pointRate: number
    pointBalance: number
    minor: boolean
  }
  addresses: Address[]
  notice: { termsId: number; termsContent: string } | null
  pricing: Pricing
  policy: { baseFee: number; freeThreshold: number; shipWithinDays: number; paymentDueHours: number; shippingGuide: string | null; pickupPlace: string | null; pickupPhone: string | null }
  coupons: Coupon[]
  appliedCoupons: CouponChoice
  /** 고른 쿠폰을 쓸 수 없는 이유 (있으면 쿠폰 없이 계산한 금액) */
  couponError: string | null
  /** 1+1 증정·사은품 (0원) */
  bonuses: BonusLine[]
}

export type Receiver = { name: string; phone: string; zipcode: string; roadAddress: string; addressDetail: string; message: string; receiptMethod?: ReceiptMethod }
export type ReceiptMethod = '택배' | '방문수령'

export type Created = { orderNo: string; finalAmount: number; paid: boolean }

/** 주문 하나를 다루는 주소: 회원 '/orders', 비회원(조회 인증한 주문) '/guest/orders' */
export type OrderBase = '/orders' | '/guest/orders'
export const MEMBER: OrderBase = '/orders'
export const GUEST: OrderBase = '/guest/orders'
/** 화면 주소: 회원 주문 상세 /mypage/orders/번호, 비회원 /guest/orders/번호 */
export const detailPath = (base: OrderBase, orderNo: string) => (base === GUEST ? `/guest/orders/${orderNo}` : `/mypage/orders/${orderNo}`)

export type OrderSummary = {
  orderNo: string
  orderedAt: string
  orderStatus: string
  payStatus: string | null
  finalAmount: number
  firstProductName: string
  firstImageUrl: string | null
  lineCount: number
  totalQuantity: number
}

export type OrderHead = Omit<Pricing, 'maxUsablePoint'> & {
  /** 적립 예정 중 취소·반품하지 않은 수량 몫 */
  remainingPoint: number
  ordererName: string | null
  orderNo: string
  orderedAt: string
  orderStatus: string
  payStatus: string | null
  paidAt: string | null
  paymentDueAt: string
  cancelType: string | null
  canceledAt: string | null
  gradeName: string | null
  receiverName: string | null
  receiverPhone: string | null
  zipcode: string | null
  roadAddress: string | null
  addressDetail: string | null
  deliveryMessage: string | null
  promisedShipDate: string | null
  payMethod: string | null
  cardName: string | null
  maskedCardNo: string | null
  installmentMonths: number | null
  approvalNo: string | null
  failReason: string | null
}

export type OrderLine = {
  orderCode: number
  productId: number
  productName: string
  optionName: string
  imageUrl: string | null
  salePrice: number
  quantity: number
  itemAmount: number
  itemPayAmount: number
  itemStatus: string
  /** 구매확정한 줄 (후기를 쓸 수 있음) · 쓴 후기 번호 */
  confirmed: boolean
  reviewId: number | null
  /** 0원 증정 줄 (1+1·사은품): 따로 취소·반품하지 않고 원래 상품을 따라감 */
  bonus: boolean
  parentOrderCode: number | null
  promoType: '1+1' | '사은품' | '특가' | null
  promoName: string | null
}

/** 취소·반품 기록 한 건. refundStatus = 카드 승인취소 상태 (요청·처리중·완료·실패, 돌려줄 돈이 없으면 null) */
export type Claim = {
  claimId: number
  orderCode: number
  productName: string
  optionName: string
  claimType: string
  claimStatus: string
  claimQty: number
  refundAmount: number
  restoredPoint: number
  requestedAt: string
  completedAt: string | null
  refundStatus: string | null
  refundedAt: string | null
  reasonType: string | null
  reasonDetail: string | null
  faultParty: string | null
  returnFee: number
  remoteReturnFee: number
  feeMethod: string | null
  shippingRefund: number
  shippingDeduction: number
  /** 교환으로 받을 옵션 */
  exchangeOptionName: string | null
  rejectReason: string | null
  returnDueDate: string | null
  /** 회수품이 창고에 도착한 때 */
  receivedAt: string | null
  /** 따로 낸 배송비 중 안 돌려준 금액 */
  feePaid: number
  photo1: string | null
  photo2: string | null
  photo3: string | null
  /** 마지막 회수 상자 상태 (없으면 null) */
  pickupStatus: string | null
  /** 바꾼 회수지 (받는 곳에서 가져가면 null) */
  pickupAddress: string | null
}

/** cancelable: 줄번호 → 지금 바로 취소할 수 있는 수량 (결제 뒤 발송 전만) */
/** 발송 상자(운송장) 하나 — 고객에게 오는 것. 담당 관리자·보류 이유는 관리자용 AdminBox(api/admin.ts)에만 */
export type Box = {
  dispatchId: number
  shipmentType: '출고' | '재발송' | '회수'
  deliveryMethod: string
  carrierCode: string | null
  carrierName: string | null
  carrierPhone: string | null
  trackingNo: string | null
  trackingUrl: string | null
  shipmentStatus: string
  shippedAt: string | null
  deliveredAt: string | null
  items: { dispatchItemId: number; orderCode: number; productName: string; optionName: string; quantity: number; claimId: number | null }[]
}

/** 반품·교환 안내: returnable = 줄번호 → 지금 신청할 수 있는 수량 (받은 날부터 days일 안, 구매확정 전) */
export type ReturnInfo = {
  returnable: Record<string, number>
  days: number
  returnFee: number
  exchangeFee: number
  extraReturnFee: number
  returnAddress: string | null
  returnPhone: string | null
}

/** 구매확정: confirmable = 지금 누를 수 있는지, why = 못 누르는 이유, earnPoint = 확정하면 받을 적립금, autoAt = 자동 구매확정 예정, earnedPoint = 받은 적립금 */
export type ConfirmInfo = {
  confirmable: boolean
  why: string | null
  earnPoint: number
  autoAt: string | null
  confirmedAt: string | null
  earnedPoint: number
}

export type OrderView = {
  head: OrderHead
  lines: OrderLine[]
  cancelable: Record<string, number>
  claims: Claim[]
  boxes: Box[]
  returns: ReturnInfo
  confirm: ConfirmInfo
  /** 입금 대기(가상계좌·무통장입금)면 입금할 곳 */
  deposit: DepositInfo | null
  /** 계좌로 돌려줄 환불이 있으면 (환불 계좌 1원 인증) */
  refund: RefundInfo | null
  /** 결제사 결과를 확인하는 중: 결제·취소 버튼을 잠시 감춤 */
  payChecking: boolean
}

export type DepositMethod = '가상계좌' | '무통장입금'
export type DepositInfo = { payMethod: DepositMethod; bankName: string; accountNo: string; holder: string; depositorName: string; amount: number; dueAt: string; overpaid: boolean }
export type PendingRefund = { paymentCancelId: number; payMethod: DepositMethod; cancelMethod: string; amount: number; accountReady: boolean; requestedAt: string }
export type RefundVerifying = { bankName: string; maskedAccountNo: string; holderName: string; expiresAt: string }
export type RefundInfo = { pending: PendingRefund[]; needAccount: boolean; waitingAmount: number; verifying: RefundVerifying | null }
export type Bank = { code: string; name: string }
export type ShopAccount = { bankAccountId: number; bankCode: string; bankName: string; accountNo: string; holder: string }

export type ReturnType = '반품' | '교환'
export type ReturnReason = '단순변심' | '상품불량' | '오배송'
export type ReturnPick = { orderCode: number; qty: number; exchangeOptionSeq?: number | null }
export type FeeMethod = '환불금차감' | '동봉' | '별도결제'
export type ReturnRequest = { type: ReturnType; reasonType: ReturnReason; reasonDetail: string; feeMethod: FeeMethod; lines: ReturnPick[]; photos?: string[] }
export type ReturnQuote = {
  type: ReturnType
  faultParty: string
  lines: {
    orderCode: number; productName: string; optionName: string; qty: number; exchangeOptionName: string | null
    refund: number; point: number; returnFee: number; remoteReturnFee: number; shippingRefund: number; shippingDeduction: number; refundAmount: number
  }[]
  returnFee: number
  shippingRefund: number
  shippingDeduction: number
  refundAmount: number
  restoredPoint: number
  feeMethod: string | null
  pickup: { name: string; phone: string; zipcode: string; address: string }
}
export type ExchangeOption = { productId: number; optionSeq: number; optionName: string; stockLeft: number | null }

/** 고객에게 보여 줄 반품·교환 진행 상태 */
export function claimLabel(c: Claim) {
  if (c.claimType === '취소') return c.claimStatus === '완료' ? '취소 완료' : c.claimStatus
  const t = c.claimType
  switch (c.claimStatus) {
    case '접수': return `${t} 신청됨 (판매자 확인 중)`
    case '승인': return `${t} 승인 · 회수 기사 방문 예정`
    case '회수중': return c.receivedAt ? `회수 상품 도착 · 검수 중` : '회수 중'
    case '완료': return `${t} 완료`
    case '거절': return `${t} 거절`
    case '철회': return '신청 철회'
    default: return c.claimStatus
  }
}

/** 고객에게 보여 줄 상자 상태 (배송대기 = 운송장은 나왔고 택배사가 아직 안 가져감) */
export const boxLabel = (s: string) =>
  ({ 배송준비중: '상품 준비 중', 배송보류: '발송 보류', 배송대기: '택배사 인계 대기', 배송중: '배송 중', 배송완료: '배송 완료', 배송실패: '배송 실패', 배송취소: '발송 취소' })[s] ?? s

export type CancelPick = { orderCode: number; qty: number }
export type CancelQuote = {
  lines: { orderCode: number; productName: string; optionName: string; qty: number; refund: number; point: number; lineDone: boolean }[]
  fullCancel: boolean
  shippingRefund: number
  shippingDeduction: number
  refundAmount: number
  restoredPoint: number
  couponBack: number
  couponExpired: number
  refundToCard: boolean
}

export type CardCompany = { code: string; name: string }

const post = (body: unknown) => ({ method: 'POST', body: JSON.stringify(body) })

export const fetchSheet = (pick: Pick, zipcode: string, usePoint: number, coupons: CouponChoice, receiptMethod: ReceiptMethod = '택배') =>
  api<Sheet>('/orders/sheet', post({ ...pick, zipcode: zipcode || null, usePoint, ...coupons, receiptMethod }))

export const createOrder = (body: Pick & CouponChoice & {
  receiver: Receiver
  usePoint: number
  agreed: boolean
  termsId: number
  requestKey: string
  expectedFinalAmount: number
  orderMemo?: string
}) => api<Created>('/orders', post(body))

// 주문 하나를 다루는 호출: base = MEMBER('/orders') 또는 GUEST('/guest/orders', 이 브라우저가 조회 인증한 주문)
/** 카드면 cardCompanyCode, 간편결제면 easyPayProvider */
export const payOrder = (base: OrderBase, orderNo: string, body: { cardCompanyCode: string | null; installmentMonths: number; idempotencyKey: string; simulateDecline: boolean; easyPayProvider?: EasyPay | null; windowToken?: string }) =>
  api<{ orderNo: string; paid: boolean; checking: boolean; message: string }>(`${base}/${orderNo}/pay`, post(body))

export const cancelOrder = (base: OrderBase, orderNo: string) => api<void>(`${base}/${orderNo}/cancel`, { method: 'POST' })
export const fetchOrders = () => api<OrderSummary[]>('/orders')
export const fetchOrder = (base: OrderBase, orderNo: string) => api<OrderView>(`${base}/${orderNo}`)
export const previewCancel = (base: OrderBase, orderNo: string, lines: CancelPick[]) =>
  api<CancelQuote>(`${base}/${orderNo}/cancel-request/preview`, post({ lines }))
export const requestCancel = (base: OrderBase, orderNo: string, lines: CancelPick[], reasonDetail: string) =>
  api<{ quote: CancelQuote; refunded: boolean; message: string }>(`${base}/${orderNo}/cancel-request`, post({ lines, reasonDetail }))
export const previewReturn = (base: OrderBase, orderNo: string, body: ReturnRequest) =>
  api<ReturnQuote>(`${base}/${orderNo}/return-request/preview`, post(body))
export const requestReturn = (base: OrderBase, orderNo: string, body: ReturnRequest) =>
  api<{ quote: ReturnQuote; claimIds: number[]; message: string }>(`${base}/${orderNo}/return-request`, post(body))
export const confirmOrder = (base: OrderBase, orderNo: string) =>
  api<{ orderNo: string; earnedPoint: number; expireDate: string | null; message: string }>(`${base}/${orderNo}/confirm`, { method: 'POST' })
export const withdrawClaim = (base: OrderBase, orderNo: string, claimId: number) =>
  api<void>(`${base}/${orderNo}/claims/${claimId}/withdraw`, { method: 'POST' })
export const fetchExchangeOptions = (base: OrderBase, orderNo: string, orderCode: number, qty: number) =>
  api<ExchangeOption[]>(`${base}/${orderNo}/lines/${orderCode}/exchange-options?qty=${qty}`)
export const fetchCardCompanies = () => api<CardCompany[]>('/orders/card-companies')

// 가상계좌·무통장입금 (입금 대기 → 입금 확인 때 결제완료) · 환불 계좌 1원 인증
export const fetchBanks = () => api<{ banks: Bank[]; shopAccount: ShopAccount | null; virtualAccount: boolean; tossClientKey: string | null }>('/orders/banks')
export const payDeposit = (base: OrderBase, orderNo: string, body: {
  method: DepositMethod; bankCode: string | null; depositorName: string; receiptType: string | null; receiptNo: string | null; idempotencyKey: string
}) => api<{ orderNo: string; deposit: DepositInfo | null; message: string }>(`${base}/${orderNo}/pay/deposit`, post(body))
export const changePayMethod = (base: OrderBase, orderNo: string) => api<void>(`${base}/${orderNo}/pay/change-method`, { method: 'POST' })
export const fakeDeposit = (base: OrderBase, orderNo: string) => api<{ result: string; message: string }>(`${base}/${orderNo}/pay/fake-deposit`, { method: 'POST' })
export const requestRefundAccount = (base: OrderBase, orderNo: string, body: { bankCode: string; accountNo: string; holderName: string }) =>
  api<{ verifying: RefundVerifying | null; devCode?: string | null }>(`${base}/${orderNo}/refund-account`, post(body))
export const verifyRefundAccount = (base: OrderBase, orderNo: string, code: string) =>
  api<{ refunded: boolean; message: string }>(`${base}/${orderNo}/refund-account/verify`, post({ code }))

// ── 비회원 주문 (로그인 없이)

export type GuestOrderer = { name: string; phone: string; email: string }
export const fetchGuestSheet = (pick: Pick, zipcode: string, receiptMethod: ReceiptMethod = '택배') =>
  api<Sheet>('/guest/orders/sheet', post({ ...pick, zipcode: zipcode || null, receiptMethod }))
export const createGuestOrder = (body: Pick & {
  orderer: GuestOrderer
  receiver: Receiver
  agreed: boolean
  termsId: number
  requestKey: string
  expectedFinalAmount: number
  orderMemo?: string
}) => api<Created>('/guest/orders', post(body))
/** 개발 서버에서만 devCode(인증번호)가 옴 */
export const sendGuestPhoneCode = (phone: string) => api<{ sent: boolean; devCode?: string }>('/guest/phone/send', post({ phone }))
export const verifyGuestPhone = (phone: string, code: string) => api<{ verified: boolean }>('/guest/phone/verify', post({ phone, code }))
export const sendLookupCode = (orderNo: string, phone: string) => api<{ sent: boolean; devCode?: string }>('/guest/lookup/send', post({ orderNo, phone }))
export const verifyLookup = (orderNo: string, phone: string, code: string) => api<{ orderNo: string }>('/guest/lookup/verify', post({ orderNo, phone, code }))
export const endLookup = () => api<void>('/guest/lookup/end', { method: 'POST' })


/** 주문서로 넘길 값: 새로고침해도 남게 sessionStorage에도 둠 */
const PICK_KEY = 'orderPick'
/** 새 주문을 고르면 상품 화면에서 골랐던 결제수단·선물하기는 지움 (필요하면 saveCheckout을 뒤에 부름) */
export const savePick = (p: Pick) => {
  sessionStorage.setItem(PICK_KEY, JSON.stringify(p))
  sessionStorage.removeItem(CHECKOUT_KEY)
  sessionStorage.removeItem(PLACED_KEY)
}
export const loadPick = (): Pick | null => {
  try {
    return JSON.parse(sessionStorage.getItem(PICK_KEY) ?? 'null')
  } catch {
    return null
  }
}

/** 결제하기 직전에 만든 주문: 새로고침해도 새 주문을 또 만들지 않고 그 주문으로 돌아감 */
const PLACED_KEY = 'orderPlaced'
/** 주문 상세 주소. null이면 끝난 것으로 지움 */
export const savePlaced = (path: string | null) => {
  if (path) sessionStorage.setItem(PLACED_KEY, path)
  else sessionStorage.removeItem(PLACED_KEY)
  sessionStorage.removeItem(PICK_KEY)
}
export const loadPlaced = () => sessionStorage.getItem(PLACED_KEY)

/** 간편결제 (시험 결제: 가짜 PG가 승인) */
export const EASY_PAYS = ['네이버페이', '카카오페이', '토스페이'] as const
export type EasyPay = (typeof EASY_PAYS)[number]

/** 상품 화면에서 고른 결제 방법·선물하기 (주문서·결제창이 미리 골라 둠). 주문 상품(Pick)과 따로 둠: Pick은 서버로 그대로 감 */
export type Checkout = { payWith?: EasyPay | null; gift?: boolean }
const CHECKOUT_KEY = 'orderCheckout'
export const saveCheckout = (c: Checkout) => sessionStorage.setItem(CHECKOUT_KEY, JSON.stringify(c))
export const loadCheckout = (): Checkout => {
  try {
    return JSON.parse(sessionStorage.getItem(CHECKOUT_KEY) ?? '{}') ?? {}
  } catch {
    return {}
  }
}

/** 쿠폰 한 줄 설명: 10% (최대 5,000원) · 20,000원 이상 · 12.31까지 */
export function couponLabel(c: Coupon) {
  const off = c.discountType === '정률' ? `${c.discountValue}%` : `${c.discountValue.toLocaleString('ko-KR')}원`
  const parts = [c.maxDiscountAmount ? `${off} (최대 ${c.maxDiscountAmount.toLocaleString('ko-KR')}원)` : off]
  if (c.minOrderAmount > 0) parts.push(`${c.minOrderAmount.toLocaleString('ko-KR')}원 이상`)
  parts.push([`${when(c.expiresAt, false)}까지`, leftText(c.expiresAt)].filter(Boolean).join(', '))
  if (!c.stackable) parts.push('다른 쿠폰과 같이 못 씀')
  return `${c.couponName} — ${parts.join(' · ')}`
}

/** 고객에게 보여 줄 상태 이름 (주문상태 + 결제상태) */
export function statusLabel(orderStatus: string, payStatus: string | null) {
  if (orderStatus === '주문접수') return payStatus === '미결제' ? '결제 대기' : '주문 접수'
  if (orderStatus === '주문취소') return '주문 취소'
  if (payStatus === '부분취소') return `${orderStatus} · 일부 취소`
  return orderStatus
}

/** 화면에 보여 줄 날짜 (2026-12-03T14:30:00 → 2026.12.03 14:30) */
export const when = (s: string | null, withTime = true) =>
  s ? s.replace('T', ' ').slice(0, withTime ? 16 : 10).replaceAll('-', '.') : ''

/**
 * 오늘부터 얼마나 남았는지: '7일 남음' · '내일까지' · '오늘까지' · (시각이 있고 하루 안) '3시간 남음'
 * 이미 지났거나 두 달 넘게 남았으면 빈 글자 (날짜만으로 충분)
 */
export function leftText(s: string | null, now = new Date()) {
  if (!s) return ''
  const hasTime = s.length > 10
  const end = new Date(hasTime ? s : `${s}T23:59:59`)
  const ms = end.getTime() - now.getTime()
  if (!(ms > 0)) return ''
  if (hasTime && ms < 3_600_000) return `${Math.max(1, Math.floor(ms / 60_000))}분 남음`
  if (hasTime && ms < 86_400_000) return `${Math.floor(ms / 3_600_000)}시간 남음`
  const midnight = (d: Date) => new Date(d.getFullYear(), d.getMonth(), d.getDate()).getTime()
  const days = Math.round((midnight(end) - midnight(now)) / 86_400_000)
  if (days > 60) return ''
  return days === 0 ? '오늘까지' : days === 1 ? '내일까지' : `${days}일 남음`
}

/** 기한: '2027.01.06까지 (7일 남음)' */
export function until(s: string | null, withTime = true) {
  if (!s) return ''
  const left = leftText(s)
  return `${when(s, withTime)}까지${left && ` (${left})`}`
}

// ── 반품·교환 더하기 (사진·회수지·배송비 따로 결제)

/** 반품·교환 사진 올리기 → 주소 (신청할 때 photos로 보냄) */
export async function uploadClaimPhoto(base: OrderBase, orderNo: string, file: File): Promise<string> {
  const token = document.cookie.split('; ').find((c) => c.startsWith('XSRF-TOKEN='))?.split('=')[1]
  const form = new FormData()
  form.append('file', file)
  const res = await fetch(`/api${base}/${orderNo}/claim-photos`, {
    method: 'POST',
    body: form,
    credentials: 'same-origin',
    headers: token ? { 'X-XSRF-TOKEN': decodeURIComponent(token) } : {},
  })
  if (!res.ok) {
    let error: ApiError = { code: 'HTTP_' + res.status, rule: null, message: '사진을 올리지 못했습니다.' }
    try {
      error = await res.json()
    } catch {
      /* 본문이 JSON이 아니면 기본 문장 */
    }
    throw new ApiFailure(res.status, error)
  }
  return (await res.json()).url
}

export type PickupInput = { name: string; phone: string; zipcode: string; roadAddress: string; addressDetail: string; memo: string }
export const changePickup = (base: OrderBase, orderNo: string, claimId: number, body: PickupInput) =>
  api<void>(`${base}/${orderNo}/claims/${claimId}/pickup`, { method: 'PUT', body: JSON.stringify(body) })

export const payClaimFee = (base: OrderBase, orderNo: string, claimId: number,
  body: { cardCompanyCode: string | null; installmentMonths: number; idempotencyKey: string; simulateDecline: boolean; easyPayProvider?: EasyPay | null; windowToken?: string }) =>
  api<{ claimId: number; fee: number; paid: number; checking: boolean; message: string }>(`${base}/${orderNo}/claims/${claimId}/fee-pay`, post(body))
