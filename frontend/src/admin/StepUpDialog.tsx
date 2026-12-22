import { useEffect, useRef, useState, type FormEvent } from 'react'
import { api, ApiFailure, setStepUpHandler } from '../api/client'

/**
 * 위험 작업 전 6자리 다시 묻기 (2026-12-22, 서버 @StepUp).
 * 관리자 화면 틀에 하나 둠 → 어느 화면에서든 서버가 STEP_UP_REQUIRED를 주면 이 창이 뜨고, 맞히면 하던 요청을 다시 보냄.
 * 로컬 개발 서버는 지금 번호를 알려 줌 (로그인 화면과 같은 방식).
 */
export default function StepUpDialog() {
  const [open, setOpen] = useState(false)
  const [code, setCode] = useState('')
  const [devCode, setDevCode] = useState<string | null>(null)
  const [error, setError] = useState<string | null>(null)
  const [busy, setBusy] = useState(false)
  const resolver = useRef<((ok: boolean) => void) | null>(null)

  useEffect(() => {
    setStepUpHandler(
      () =>
        new Promise<boolean>((resolve) => {
          resolver.current?.(false)   // 앞에 열린 창이 있으면 그건 취소로
          resolver.current = resolve
          setCode('')
          setError(null)
          setDevCode(null)
          setOpen(true)
          api<{ devCode?: string }>('/admin/auth/step-up').then((r) => setDevCode(r.devCode ?? null)).catch(() => {})
        }),
    )
    return () => setStepUpHandler(null)
  }, [])

  const close = (ok: boolean) => {
    setOpen(false)
    resolver.current?.(ok)
    resolver.current = null
  }

  const submit = async (e: FormEvent) => {
    e.preventDefault()
    setBusy(true)
    setError(null)
    try {
      await api('/admin/auth/step-up', { method: 'POST', body: JSON.stringify({ code }) })
      close(true)
    } catch (err) {
      setCode('')
      setError(err instanceof ApiFailure ? err.message : '확인하지 못했습니다.')
      if (err instanceof ApiFailure && err.status === 401) close(false)   // 다 틀려 잠김 → 로그인 화면으로
    } finally {
      setBusy(false)
    }
  }

  if (!open) return null
  return (
    <div className="modal-back" role="dialog" aria-modal="true" aria-label="다시 인증">
      <form className="modal" onSubmit={submit}>
        <div className="modal-head">
          <b>다시 인증</b>
          <button type="button" className="text-btn" aria-label="닫기" onClick={() => close(false)} disabled={busy}>
            ✕
          </button>
        </div>
        <p className="small">
          돈이 나가거나 권한·계정을 바꾸는 작업입니다. 인증 앱의 6자리 번호를 한 번 더 넣어 주세요.
          <br />
          <span className="muted">맞히면 10분 동안은 다시 묻지 않습니다.</span>
        </p>
        <label className="stepup-code">
          인증 앱 6자리
          <input
            value={code}
            onChange={(e) => setCode(e.target.value.replace(/\D/g, '').slice(0, 6))}
            inputMode="numeric"
            autoComplete="one-time-code"
            autoFocus
            placeholder="000000"
          />
        </label>
        {devCode && <p className="muted small">개발 서버: 지금 번호 {devCode}</p>}
        {error && <p className="error small">{error}</p>}
        <button type="submit" className="btn-block" disabled={busy || code.length !== 6}>
          {busy ? '확인하는 중…' : '확인하고 계속'}
        </button>
      </form>
    </div>
  )
}
