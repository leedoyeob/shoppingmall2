// 관리자 상품·재고 API (/api/admin/products·stock·receipts·nonsale·stocktakes, 메뉴 '상품')
import { api, ApiFailure, type ApiError } from './client'

const post = (body?: unknown) => ({ method: 'POST', body: body === undefined ? undefined : JSON.stringify(body) })
const put = (body: unknown) => ({ method: 'PUT', body: JSON.stringify(body) })
const qs = (o: Record<string, string | number | boolean | null | undefined>) =>
  new URLSearchParams(Object.entries(o).filter(([, v]) => v !== '' && v != null && v !== false).map(([k, v]) => [k, String(v)])).toString()

export type Page<T> = { rows: T[]; total: number; page: number; size: number }
export const pagesOf = (p: Page<unknown>) => Math.max(1, Math.ceil(p.total / p.size))

// ── 상품 ──

export const PRODUCT_STATUS = ['판매중', '품절', '판매중지'] as const
export const OPTION_STATUS = ['판매중', '품절', '숨김'] as const
export const IMAGE_TYPES = ['대표', '추가', '컬러', '상세'] as const

export type ProductRow = {
  productId: number
  productCode: string
  productName: string
  categoryName: string
  productStatus: string
  saleType: string
  originalPrice: number
  salePrice: number
  optionCount: number
  totalStock: number
  lowStock: number
  mainImage: string | null
  updatedAt: string
}
export type Category = { categoryId: number; categoryName: string; parentName: string }

export type OptionForm = { optionCode: string; colorName: string; sizeName: string; addPrice: number; purchaseCost: number; safetyStock: number }
export type ProductForm = {
  productCode: string
  categoryId: number | null
  saleType: string
  productName: string
  summary: string
  gender: string
  seasonCode: string
  productDesc: string
  originalPrice: number | null
  salePrice: number | null
  priceReason?: string
  freeShipping: boolean
  material: string
  madeIn: string
  manufacturer: string
  madeYm: string
  careInstruction: string
  qualityGuarantee: string
  asPhone: string
  modelHeight: number | null
  modelWeight: number | null
  modelTopSize: string
  modelBottomSize: string
  modelShoeSize: number | null
  modelWearSize: string
  options?: OptionForm[]
}
export type Product = Omit<ProductForm, 'options' | 'priceReason' | 'categoryId' | 'originalPrice' | 'salePrice'> & {
  productId: number
  categoryId: number
  productStatus: string
  originalPrice: number
  salePrice: number
  createdAt: string
  updatedAt: string
}
export type Option = {
  optionSeq: number
  optionCode: string
  colorName: string
  sizeName: string
  optionStatus: string
  sortOrder: number
  addPrice: number
  purchaseCost: number
  stockQty: number
  safetyStock: number
  expectedShipDate: string | null
  delayNotice: string | null
  nonsaleQty: number
  unshippedQty: number
  incomingQty: number
}
export type Image = { imageSeq: number; imageType: string; colorName: string | null; imageUrl: string; altText: string | null; sortOrder: number; displayYn: string }
export type History = {
  productHistoryId: number
  occurredAt: string
  historyType: string
  optionSeq: number | null
  optionName: string | null
  originalPrice: number | null
  salePrice: number | null
  beforeStatus: string | null
  afterStatus: string | null
  reason: string | null
  adminId: string | null
}
export type ProductDetail = { product: Product; options: Option[]; images: Image[]; history: History[] }

export const fetchAdminProducts = (f: { q?: string; categoryId?: string; status?: string; saleType?: string; low?: boolean; hideOff?: boolean; page?: number }) =>
  api<Page<ProductRow>>(`/admin/products?${qs(f)}`)
export const fetchCategories = () => api<Category[]>('/admin/categories')
export const fetchAdminProduct = (id: number) => api<ProductDetail>(`/admin/products/${id}`)
export const createProduct = (f: ProductForm) => api<{ productId: number }>('/admin/products', post(f))
export const updateProduct = (id: number, f: ProductForm) => api<void>(`/admin/products/${id}`, put(f))
export const setProductStatus = (id: number, status: string, reason: string) => api<void>(`/admin/products/${id}/status`, post({ status, reason }))
export const addOption = (id: number, o: OptionForm) => api<void>(`/admin/products/${id}/options`, post(o))
export type OptionUpdate = {
  optionStatus: string
  sortOrder: number
  addPrice: number
  purchaseCost: number
  safetyStock: number
  expectedShipDate: string | null
  delayNotice: string | null
  reason: string | null
}
export const updateOption = (id: number, seq: number, u: OptionUpdate) => api<void>(`/admin/products/${id}/options/${seq}`, put(u))
export const updateImage = (id: number, seq: number, u: { colorName: string | null; altText: string | null; sortOrder: number; display: boolean }) =>
  api<void>(`/admin/products/${id}/images/${seq}`, put(u))
export const deleteImage = (id: number, seq: number) => api<void>(`/admin/products/${id}/images/${seq}`, { method: 'DELETE' })

/** 사진 올리기 (multipart: api()는 JSON 머리를 붙이므로 따로) */
export async function uploadImage(id: number, file: File, type: string, color: string, alt: string) {
  const form = new FormData()
  form.append('file', file)
  form.append('type', type)
  if (color) form.append('color', color)
  if (alt) form.append('alt', alt)
  const token = document.cookie.split('; ').find((c) => c.startsWith('XSRF-TOKEN='))?.split('=')[1]
  const res = await fetch(`/api/admin/products/${id}/images`, {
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
}

// ── 재고 ──

export type StockRow = {
  productId: number
  optionSeq: number
  productCode: string
  productName: string
  optionCode: string
  colorName: string
  sizeName: string
  productStatus: string
  optionStatus: string
  stockQty: number
  safetyStock: number
  nonsaleQty: number
  unshippedQty: number
  incomingQty: number
}
export type Move = {
  productHistoryId: number
  occurredAt: string
  changeType: string
  changeQty: number
  stockAfter: number
  orderNo: string | null
  orderCode: number | null
  claimId: number | null
  receiptNo: string | null
  stocktakeNo: string | null
  actor: string
  adminId: string | null
  reason: string | null
}
export const fetchStock = (q: string, low: boolean, page: number) => api<Page<StockRow>>(`/admin/stock?${qs({ q, low, page })}`)
export const fetchMoves = (id: number, seq: number, page: number) => api<{ option: StockRow; moves: Page<Move> }>(`/admin/stock/${id}/${seq}?page=${page}`)

// ── 입고 ──

export type ReceiptRow = {
  receiptId: number
  receiptNo: string
  supplierName: string
  expectedAt: string | null
  receiptStatus: string
  completedAt: string | null
  adminId: string
  memo: string | null
  lineCount: number
  doneCount: number
  expectedQty: number
  arrivedQty: number
  defectiveQty: number
  createdAt: string
}
export type ReceiptLine = {
  receiptLineNo: number
  productId: number
  optionSeq: number
  productName: string
  optionCode: string
  colorName: string
  sizeName: string
  expectedQty: number
  arrivedQty: number | null
  defectiveQty: number
  lineStatus: string
  inspectionMemo: string | null
}
export type LineReq = { productId: number; optionSeq: number; expectedQty: number }
export const fetchReceipts = (status: string, page: number) => api<Page<ReceiptRow>>(`/admin/receipts?${qs({ status, page })}`)
export const fetchReceipt = (id: number) => api<{ receipt: ReceiptRow; lines: ReceiptLine[] }>(`/admin/receipts/${id}`)
export const createReceipt = (b: { supplierName: string; expectedAt: string | null; memo: string; lines: LineReq[] }) =>
  api<{ receiptId: number }>('/admin/receipts', post(b))
export const addReceiptLine = (id: number, l: LineReq) => api<void>(`/admin/receipts/${id}/lines`, post(l))
export const arriveLine = (id: number, no: number, b: { arrivedQty: number; defectiveQty: number; memo: string; defectReason: string }) =>
  api<void>(`/admin/receipts/${id}/lines/${no}/arrive`, post(b))
export const cancelReceiptLine = (id: number, no: number) => api<void>(`/admin/receipts/${id}/lines/${no}/cancel`, post())
export const cancelReceipt = (id: number) => api<void>(`/admin/receipts/${id}/cancel`, post())

// ── 비판매재고 ──

export type NonsaleRow = {
  nonsaleStockId: number
  productId: number
  optionSeq: number
  productName: string
  optionCode: string
  colorName: string
  sizeName: string
  sourceType: string
  sourceRef: string | null
  remainQty: number
  reason: string | null
  quarantinedAt: string
  adminId: string | null
}
export type NonsaleHistory = { occurredAt: string; changeType: string; changeQty: number; remainAfter: number; reason: string | null; adminId: string | null }
export const fetchNonsale = (open: boolean, q: string, page: number) => api<Page<NonsaleRow>>(`/admin/nonsale?${qs({ open: String(open), q, page })}`)
export const fetchNonsaleHistory = (id: number) => api<NonsaleHistory[]>(`/admin/nonsale/${id}/history`)
export const quarantine = (b: { productId: number; optionSeq: number; qty: number; reason: string }) => api<void>('/admin/nonsale', post(b))
export const resolveNonsale = (id: number, b: { type: string; qty: number; reason: string }) => api<void>(`/admin/nonsale/${id}/resolve`, post(b))

// ── 실사 ──

export type StocktakeRow = {
  stocktakeId: number
  stocktakeNo: string
  startedAt: string
  completedAt: string | null
  stocktakeStatus: string
  adminId: string
  memo: string | null
  lineCount: number
  diffCount: number
  openCount: number
}
export type StocktakeLine = {
  stocktakeLineNo: number
  productId: number
  optionSeq: number
  productName: string
  optionCode: string
  colorName: string
  sizeName: string
  countedAt: string
  bookQty: number
  unshippedQty: number
  countedQty: number
  diff: number
  lineStatus: string
  adjustReason: string | null
  adminId: string | null
  adjustedAt: string | null
}
export const fetchStocktakes = (page: number) => api<Page<StocktakeRow>>(`/admin/stocktakes?page=${page}`)
export const fetchStocktake = (id: number) => api<{ stocktake: StocktakeRow; lines: StocktakeLine[] }>(`/admin/stocktakes/${id}`)
export const createStocktake = (memo: string) => api<{ stocktakeId: number }>('/admin/stocktakes', post({ memo }))
export const countLine = (id: number, b: { productId: number; optionSeq: number; countedQty: number }) => api<void>(`/admin/stocktakes/${id}/lines`, post(b))
export const adjustLine = (id: number, no: number, reason: string) => api<void>(`/admin/stocktakes/${id}/lines/${no}/adjust`, post({ reason }))
export const cancelCountLine = (id: number, no: number) => api<void>(`/admin/stocktakes/${id}/lines/${no}/cancel`, post())
export const completeStocktake = (id: number) => api<void>(`/admin/stocktakes/${id}/complete`, post())
export const cancelStocktake = (id: number) => api<void>(`/admin/stocktakes/${id}/cancel`, post())

// ── 카테고리 관리 · 일괄 등록 (2026-12-12)

export type CategoryRow = {
  categoryId: number
  parentCategoryId: number | null
  depth: number
  categoryCode: string
  categoryName: string
  sortOrder: number
  useYn: 'Y' | 'N'
  /** 상품 수 (대분류면 아래 소분류 포함) */
  products: number
  selling: number
}
export const fetchCategoryTree = () => api<CategoryRow[]>('/admin/categories/tree')
export const createCategory = (parentId: number | null, code: string, name: string) => api<void>('/admin/categories', post({ parentId, code, name }))
export const updateCategory = (id: number, u: { name?: string; sortOrder?: number; use?: boolean }) => api<void>(`/admin/categories/${id}`, put(u))

export type ImportResult = { dryRun: boolean; products: number; options: number; problems: { line: number; message: string }[]; productIds: number[] }

/** CSV 올리기. dryRun이면 확인만 */
export async function importProducts(file: File, dryRun: boolean): Promise<ImportResult> {
  const form = new FormData()
  form.append('file', file)
  const token = document.cookie.split('; ').find((c) => c.startsWith('XSRF-TOKEN='))?.split('=')[1]
  const res = await fetch(`/api/admin/products/import?dryRun=${dryRun}`, {
    method: 'POST',
    body: form,
    credentials: 'same-origin',
    headers: token ? { 'X-XSRF-TOKEN': decodeURIComponent(token) } : {},
  })
  if (!res.ok) {
    let error: ApiError = { code: 'HTTP_' + res.status, rule: null, message: '파일을 올리지 못했습니다.' }
    try {
      error = await res.json()
    } catch {
      /* 본문이 JSON이 아니면 기본 문장 */
    }
    throw new ApiFailure(res.status, error)
  }
  return res.json()
}
