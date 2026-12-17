import { api, ApiFailure, type ApiError } from './client'

// 백엔드 com.shop.review.ReviewController · com.shop.admin.AdminReviewController 와 같은 모양

export type SizeFeedback = '작아요' | '정사이즈' | '커요'
export const SIZES: SizeFeedback[] = ['작아요', '정사이즈', '커요']
export const MIN_CONTENT = 10
export const MAX_CONTENT = 2000

/** 후기를 쓸 수 있는 줄 (구매확정, 아직 안 씀) */
export type WritableLine = {
  orderNo: string
  orderCode: number
  productId: number
  productName: string
  optionName: string
  imageUrl: string | null
  confirmedAt: string
}

export type MyReview = {
  reviewId: number
  orderNo: string
  orderCode: number
  productId: number
  productName: string
  optionName: string
  imageUrl: string | null
  rating: number
  content: string
  sizeFeedback: SizeFeedback | null
  height: number | null
  weight: number | null
  photo1: string | null
  photo2: string | null
  photo3: string | null
  displayStatus: '노출' | '숨김'
  adminReply: string | null
  createdAt: string
  updatedAt: string
}

export type ReviewInput = {
  orderNo: string
  orderCode: number
  rating: number
  content: string
  sizeFeedback: SizeFeedback | null
  height: number | null
  weight: number | null
  photos: string[]
}

export type ReviewSummary = {
  count: number
  average: number | null
  star1: number
  star2: number
  star3: number
  star4: number
  star5: number
  small: number
  fit: number
  large: number
  withPhoto: number
}

export type PublicReview = {
  reviewId: number
  rating: number
  content: string
  sizeFeedback: SizeFeedback | null
  height: number | null
  weight: number | null
  photo1: string | null
  photo2: string | null
  photo3: string | null
  optionName: string
  writer: string
  createdAt: string
  adminReply: string | null
}

export type ReviewSort = 'new' | 'high' | 'low'
export type ProductReviews = { summary: ReviewSummary; items: PublicReview[]; page: number; hasMore: boolean }

export const photosOf = (r: { photo1: string | null; photo2: string | null; photo3: string | null }) =>
  [r.photo1, r.photo2, r.photo3].filter((u): u is string => !!u)

const json = (method: string, body?: unknown) => ({ method, body: body === undefined ? undefined : JSON.stringify(body) })

export const fetchMyReviews = () => api<{ writable: WritableLine[]; written: MyReview[] }>('/mypage/reviews')
export const writeReview = (r: ReviewInput) => api<MyReview>('/reviews', json('POST', r))
export const updateReview = (id: number, r: ReviewInput) => api<MyReview>(`/reviews/${id}`, json('PUT', r))
export const deleteReview = (id: number) => api<void>(`/reviews/${id}`, json('DELETE'))
export const fetchProductReviews = (productId: number, sort: ReviewSort, photo: boolean, page: number) =>
  api<ProductReviews>(`/products/${productId}/reviews?sort=${sort}&photo=${photo}&page=${page}`)

/** 사진 올리기 (multipart라 api()를 쓰지 않음: Content-Type은 브라우저가 정함) */
export async function uploadReviewPhoto(file: File): Promise<string> {
  const token = document.cookie.split('; ').find((c) => c.startsWith('XSRF-TOKEN='))?.split('=')[1]
  const form = new FormData()
  form.append('file', file)
  const res = await fetch('/api/reviews/photos', {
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

// ── 관리자

export type AdminReview = MyReview & { loginId: string; replyAdminId: string | null }
export type AdminReviewPage = { rows: AdminReview[]; total: number; page: number; size: number }
export const fetchAdminReviews = (p: { status: string; reply: string; rating: string; q: string; page: number }) =>
  api<AdminReviewPage>(
    `/admin/reviews?status=${encodeURIComponent(p.status)}&reply=${p.reply}&q=${encodeURIComponent(p.q)}&page=${p.page}` +
      (p.rating ? `&rating=${p.rating}` : ''),
  )
export const setReviewStatus = (id: number, status: '노출' | '숨김') => api<void>(`/admin/reviews/${id}/status`, json('POST', { status }))
export const setReviewReply = (id: number, reply: string) => api<void>(`/admin/reviews/${id}/reply`, json('PUT', { reply }))
