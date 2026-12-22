// 백엔드 호출 공통: 오류는 서버의 ApiError 모양 { code, rule, message } 그대로 던짐
export type ApiError = { code: string; rule: string | null; message: string }

export class ApiFailure extends Error {
  readonly status: number
  readonly error: ApiError
  constructor(status: number, error: ApiError) {
    super(error.message)
    this.status = status
    this.error = error
  }
}

// Spring Security가 준 CSRF 토큰 (쿠키 XSRF-TOKEN) → POST·PUT·DELETE 헤더로 돌려줌
function csrfToken(): string | undefined {
  return document.cookie.split('; ').find((c) => c.startsWith('XSRF-TOKEN='))?.split('=')[1]
}

/**
 * 관리자 위험 작업(환불·적립금·권한·계정·정지)은 서버가 403 STEP_UP_REQUIRED로 6자리를 한 번 더 요구함.
 * 관리자 화면 틀(AdminLayout)이 묻는 창을 등록해 두면 → 창에서 다시 인증 → 같은 요청을 한 번 더 보냄. 취소하면 원래 오류 그대로.
 */
let stepUpHandler: (() => Promise<boolean>) | null = null
export function setStepUpHandler(fn: (() => Promise<boolean>) | null) {
  stepUpHandler = fn
}

export async function api<T>(path: string, init: RequestInit = {}, retried = false): Promise<T> {
  const headers = new Headers(init.headers)
  if (init.body && !headers.has('Content-Type')) headers.set('Content-Type', 'application/json')
  const token = csrfToken()
  if (token && init.method && init.method !== 'GET') headers.set('X-XSRF-TOKEN', decodeURIComponent(token))

  const res = await fetch(`/api${path}`, { ...init, headers, credentials: 'same-origin' })
  if (!res.ok) {
    let error: ApiError = { code: 'HTTP_' + res.status, rule: null, message: '요청을 처리하지 못했습니다.' }
    try {
      error = await res.json()
    } catch {
      /* 본문이 JSON이 아니면 기본 문장 */
    }
    if (res.status === 403 && error.code === 'STEP_UP_REQUIRED' && stepUpHandler && !retried && (await stepUpHandler())) {
      return api<T>(path, init, true)
    }
    throw new ApiFailure(res.status, error)
  }
  // 204·본문 없는 201 (만들기만 하고 돌려줄 값 없음)
  const body = await res.text()
  return (body ? JSON.parse(body) : undefined) as T
}
