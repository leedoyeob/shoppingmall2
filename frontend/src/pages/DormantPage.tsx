import { useEffect, useState, type FormEvent } from 'react'
import { Link, useNavigate } from 'react-router-dom'
import { fetchDormant, releaseDormant, sendDormantCode } from '../api/auth'
import { ApiFailure } from '../api/client'
import { useAuth } from '../auth/useAuth'
import PhoneCodeField from '../components/PhoneCodeField'

/** 휴면 계정 다시 쓰기: 로그인에서 휴면이라고 나온 뒤에만 (아이디·비밀번호가 맞은 세션) */
export default function DormantPage() {
  const { reload } = useAuth()
  const navigate = useNavigate()
  const [loginId, setLoginId] = useState<string | null | undefined>(undefined)
  const [phone, setPhone] = useState('')
  const [code, setCode] = useState('')
  const [error, setError] = useState<string | null>(null)
  const [busy, setBusy] = useState(false)

  useEffect(() => {
    fetchDormant()
      .then((r) => setLoginId(r.pending ? (r.loginId ?? '') : null))
      .catch(() => setLoginId(null))
  }, [])

  async function onSubmit(e: FormEvent) {
    e.preventDefault()
    setBusy(true)
    setError(null)
    try {
      await releaseDormant(phone, code.trim())
      await reload()
      navigate('/', { replace: true, state: { dormantReleased: true } })
    } catch (err) {
      setError(err instanceof ApiFailure ? err.message : '서버에 연결하지 못했습니다.')
      if (err instanceof ApiFailure && err.error.code === 'DORMANT_EXPIRED') setLoginId(null)
    } finally {
      setBusy(false)
    }
  }

  if (loginId === undefined) return <p className="center muted">불러오는 중…</p>
  if (loginId === null) {
    return (
      <section className="form narrow">
        <h1>휴면 계정 해제</h1>
        <p className="notice">아이디·비밀번호로 먼저 로그인해 주세요. 휴면 계정이면 이 화면으로 다시 안내합니다.</p>
        <Link className="btn" to="/login">
          로그인
        </Link>
      </section>
    )
  }

  return (
    <form className="form narrow" onSubmit={onSubmit}>
      <h1>휴면 계정 해제</h1>
      <p className="notice">
        <b>{loginId}</b> 계정은 6개월 넘게 로그인하지 않아 휴면 상태입니다. 가입할 때 인증한 휴대폰으로 본인 확인을 하면 바로 다시 쓸 수 있습니다.
      </p>
      <PhoneCodeField label="휴대폰" phone={phone} onPhone={setPhone} code={code} onCode={setCode} send={() => sendDormantCode(phone)} disabled={busy} />
      {error && <p className="error">{error}</p>}
      <button type="submit" disabled={busy || code.trim().length !== 6}>
        {busy ? '확인 중…' : '본인 확인하고 로그인'}
      </button>
      <p className="sub small">휴대폰 번호가 바뀌었다면 고객센터로 문의해 주세요.</p>
    </form>
  )
}
