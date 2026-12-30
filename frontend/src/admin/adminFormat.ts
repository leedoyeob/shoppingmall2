import { ApiFailure } from '../api/client'

/** 관리자 화면 공통: 오류 문장 · 수 표시 */
export const msg = (e: unknown) => (e instanceof ApiFailure ? e.message : '서버에 연결하지 못했습니다.')
export const n = (v: number | null | undefined) => (v == null ? '-' : v.toLocaleString('ko-KR'))

/** 소수 d자리까지 + 천 단위 쉼표 (4158.3 → 4,158) */
const dec = (v: number, d: number) => v.toLocaleString('ko-KR', { maximumFractionDigits: d })
/** 비율: 늘 소수 한 자리 (화면마다 자릿수가 다르지 않게) */
export const rate = (v: number | null | undefined) => (v == null ? '-' : `${Number(v).toFixed(1)}%`)

/** 통계 금액: 축 글자 줄여 쓰기 (만·억) · 원 · 큰 금액 줄여 쓰기 */
export const fmtAxis = (v: number) => {
  const a = Math.abs(v)
  if (a >= 100_000_000) return `${dec(v / 100_000_000, 1)}억`
  if (a >= 10_000) return `${dec(v / 10_000, a >= 1_000_000 ? 0 : 1)}만`
  return v.toLocaleString('ko-KR')
}
export const won = (v: number) => `${Math.round(v).toLocaleString('ko-KR')}원`
/** 큰 금액 줄여 쓰기: 1,234,000 → 123.4만원 */
export const wonShort = (v: number) =>
  Math.abs(v) >= 100_000_000 ? `${dec(v / 100_000_000, 2)}억원` : Math.abs(v) >= 10_000 ? `${fmtAxis(v)}원` : won(v)

/** 상태 글자 → 색 (관리자 상태 표시). 앞에서부터 먼저 맞는 것 */
const TONES: [RegExp, 'red' | 'amber' | 'blue' | 'green' | 'grey'][] = [
  [/판매중지|종료|만료|퇴사|탈퇴|철회|파기|숨김|사용안함|미사용/, 'grey'],
  [/취소|실패|거절|정지|잠금|지연|품절|반려|문제|오류|분실|파손/, 'red'],
  [/대기|신청|보류|요청|미답변|휴면|예정|접수/, 'amber'],
  [/준비|배송중|처리중|진행|검수|회수|발송|이동|입고/, 'blue'],
  [/완료|확정|해결|승인|정상|재직|판매중|사용가능|답변|게시|시행|발급/, 'green'],
]
export const tone = (s: string | null | undefined) => (s ? (TONES.find(([re]) => re.test(s))?.[1] ?? 'grey') : 'grey')

/** 기록 문장 끝의 DB 규칙 이름 "(TRG_…)" 은 화면에서 뺌 (개발용 표시) */
export const cleanNote = (s: string | null | undefined) => (s ? s.replace(/\s*\((?:TRG|PR|FN|EV|CK|UQ|FK)_[A-Z0-9_]+\)/g, '').trim() : s)
