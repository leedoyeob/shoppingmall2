import { useState } from 'react'
import { ApiFailure } from '../api/client'

type Props = {
  label: string
  phone: string
  onPhone: (v: string) => void
  code: string
  onCode: (v: string) => void
  /** 인증번호 보내기 (개발 프로필이면 devCode가 옴) */
  send: () => Promise<{ devCode?: string }>
  disabled?: boolean
}

/** 휴대폰 번호 + 인증번호 받기 + 인증번호 칸. 인증번호 확인은 부르는 쪽의 다음 단계에서 */
export default function PhoneCodeField({ label, phone, onPhone, code, onCode, send, disabled }: Props) {
  const [sent, setSent] = useState(false)
  const [devCode, setDevCode] = useState<string | null>(null)
  const [msg, setMsg] = useState<{ ok: boolean; text: string } | null>(null)
  const [busy, setBusy] = useState(false)

  async function onSend() {
    setBusy(true)
    setMsg(null)
    try {
      const r = await send()
      setSent(true)
      setDevCode(r.devCode ?? null)
      onCode('')
      setMsg({ ok: true, text: '인증번호를 보냈습니다.' })
    } catch (e) {
      setMsg({ ok: false, text: e instanceof ApiFailure ? e.message : '서버에 연결하지 못했습니다.' })
    } finally {
      setBusy(false)
    }
  }

  return (
    <div className="field">
      <span>{label}</span>
      <div className="row">
        <input
          value={phone}
          onChange={(e) => {
            onPhone(e.target.value)
            setSent(false)
            setDevCode(null)
          }}
          placeholder="010-1234-5678"
          autoComplete="tel"
          inputMode="tel"
          disabled={disabled}
        />
        <button type="button" onClick={onSend} disabled={!phone.trim() || busy || disabled}>
          {sent ? '다시 받기' : '인증번호 받기'}
        </button>
      </div>
      {sent && (
        <input value={code} onChange={(e) => onCode(e.target.value)} placeholder="인증번호 6자리" inputMode="numeric" maxLength={6} disabled={disabled} />
      )}
      {devCode && <small className="dev">개발용 인증번호: {devCode}</small>}
      {msg && <small className={msg.ok ? 'ok' : 'error'}>{msg.text}</small>}
    </div>
  )
}
