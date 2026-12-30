import { api } from './client'

// 백엔드 com.shop.product.* 와 같은 모양
export type ProductSummary = {
  productId: number
  productName: string
  summary: string | null
  originalPrice: number
  salePrice: number
  discountRate: number
  productStatus: '판매중' | '품절'
  soldOut: boolean
  colorCount: number
  freeShippingYn: 'Y' | 'N'
  reviewCount: number
  rating: number | null
  mainImageUrl: string | null
  hoverImageUrl: string | null
  colors: string | null
  isNew: boolean
  /** 진행 중 행사: 1+1 · 특가 (salePrice가 이미 특가) */
  promoLabel: '1+1' | '특가' | null
}

/** 진행 중 행사. 사은품은 상품금액 minOrderAmount 이상이면 giftName 1개 */
export type Promo = {
  promotionId: number
  name: string
  type: '1+1' | '특가' | '사은품'
  specialPrice: number | null
  minOrderAmount: number | null
  giftName: string | null
  endAt: string
}

export type Category = {
  categoryId: number
  parentCategoryId: number | null
  depth: number
  categoryCode: string
  categoryName: string
}

export type Shipping = {
  baseFee: number
  freeThreshold: number
  returnFee: number
  exchangeFee: number
  returnAddress: string | null
  returnPhone: string | null
  shippingGuide: string | null
  returnGuide: string | null
}

export type ProductOption = {
  optionSeq: number
  colorName: string
  sizeName: string
  addPrice: number
  optionStatus: '판매중' | '품절'
  buyable: boolean
  stockLeft: number | null
  expectedShipDate: string | null
  delayNotice: string | null
}

export type SizeSpec = {
  sizeName: string
  totalLength: number | null
  chest: number | null
  shoulder: number | null
  sleeve: number | null
  waist: number | null
  thigh: number | null
  rise: number | null
  hem: number | null
}

export type ProductDetail = {
  product: {
    productId: number
    categoryId: number
    categoryName: string
    productName: string
    summary: string | null
    productDesc: string | null
    originalPrice: number
    salePrice: number
    discountRate: number
    productStatus: '판매중' | '품절'
    freeShippingYn: 'Y' | 'N'
    material: string | null
    madeIn: string | null
    manufacturer: string | null
    madeYm: string | null
    careInstruction: string | null
    qualityGuarantee: string | null
    asPhone: string | null
    modelHeight: number | null
    modelWeight: number | null
    modelTopSize: string | null
    modelBottomSize: string | null
    modelWearSize: string | null
    reviewCount: number
    rating: number | null
    productCode: string
    modelShoeSize: number | null
    parentCategoryId: number | null
    parentCategoryName: string | null
    seasonCode: string | null
    /** 특가가 아닐 때 판매가 */
    normalPrice: number
  }
  images: { imageSeq: number; imageType: '대표' | '추가' | '컬러' | '상세'; colorName: string | null; imageUrl: string; altText: string | null }[]
  options: ProductOption[]
  sizeSpecs: SizeSpec[]
  coordinates: ProductSummary[]
  similar: ProductSummary[]
  shipping: Shipping
  promotions: Promo[]
}

export type Home = {
  best: ProductSummary[]
  newArrivals: ProductSummary[]
  sale: ProductSummary[]
  categoryBest: Record<string, ProductSummary[]>
  /** 배너 사진 (아래 구역과 겹치지 않게 서버가 고름) */
  hero: { outer?: ProductSummary; shoes?: ProductSummary; sale?: ProductSummary }
  /** 스크롤 룩북 장면 (상품이 없으면 빠짐) */
  look: { coat?: ProductSummary; knit?: ProductSummary; shoes?: ProductSummary }
  /** 대분류ID → 카테고리 사진 */
  tiles: Record<string, string>
  maxSale: number
  reviews: HomeReview[]
}

export type HomeReview = {
  reviewId: number
  productId: number
  productName: string
  imageUrl: string | null
  rating: number
  content: string
  optionName: string | null
  writer: string
  createdAt: string
}

export type Sort = 'new' | 'best' | 'price_asc' | 'price_desc' | 'review' | 'sale'

export const fetchHome = () => api<Home>('/home')
export const fetchCategories = () => api<Category[]>('/categories')
export const fetchShipping = () => api<Shipping>('/shipping-policy')
export const fetchProducts = (categoryId: number | null, sort: Sort, q?: string) =>
  api<ProductSummary[]>(`/products?sort=${sort}${categoryId ? `&categoryId=${categoryId}` : ''}${q ? `&q=${encodeURIComponent(q)}` : ''}`)
export const fetchProduct = (productId: number) => api<ProductDetail>(`/products/${productId}`)

/** 39,000원 */
export const krw = (n: number) => n.toLocaleString('ko-KR') + '원'

// ── 찜 (회원만)
export const fetchWishes = () => api<ProductSummary[]>('/wishes')
export const fetchWishIds = () => api<number[]>('/wishes/ids')
export const setWish = (productId: number, on: boolean) =>
  api<{ productId: number; wished: boolean }>(`/wishes/${productId}`, { method: on ? 'PUT' : 'DELETE' })
