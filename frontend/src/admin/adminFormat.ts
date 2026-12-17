import { ApiFailure } from '../api/client'

/** 관리자 화면 공통: 오류 문장 · 수 표시 */
export const msg = (e: unknown) => (e instanceof ApiFailure ? e.message : '서버에 연결하지 못했습니다.')
export const n = (v: number | null | undefined) => (v == null ? '-' : v.toLocaleString('ko-KR'))

/** 통계 금액: 축 글자 줄여 쓰기 (만·억) · 원 · 큰 금액 줄여 쓰기 */
export const fmtAxis = (v: number) => {
  const a = Math.abs(v)
  if (a >= 100_000_000) return `${+(v / 100_000_000).toFixed(1)}억`
  if (a >= 10_000) return `${+(v / 10_000).toFixed(a >= 1_000_000 ? 0 : 1)}만`
  return v.toLocaleString('ko-KR')
}
export const won = (v: number) => `${Math.round(v).toLocaleString('ko-KR')}원`
/** 큰 금액 줄여 쓰기: 1,234,000 → 123.4만원 */
export const wonShort = (v: number) => (Math.abs(v) >= 10_000 ? `${fmtAxis(v)}원` : won(v))
