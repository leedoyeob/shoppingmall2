import { useState, type FormEvent } from 'react'
import { Link, useSearchParams } from 'react-router-dom'
import * as accountApi from '../api/account'
import type { FoundAccount } from '../api/account'
import { ApiFailure } from '../api/client'
import { when } from '../api/orders'
import AuthFrame from '../components/AuthFrame'
import PasswordField from '../components/PasswordField'
import PhoneCodeField from '../components/PhoneCodeField'

const msg = (e: unknown) => (e instanceof ApiFailure ? e.message : '서버에 연결하지 못했습니다.')

/** 아이디 찾기 · 비밀번호 찾기 (휴대폰 인증). ?tab=pw 이면 비밀번호 찾기 */
export default function FindAccountPage() {
  const [params, setParams] = useSearchParams()
  const tab = params.get('tab') === 'pw' ? 'pw' : 'id'
  return (
    <AuthFrame photo="shirt" eyebrow="ACCOUNT" title={'금방\n찾아 드릴게요'} text="가입할 때 인증한 휴대폰만 있으면 됩니다.">
    <section className="form find-account">
      <h1>{tab === 'id' ? '아이디 찾기' : '비밀번호 찾기'}</h1>
      <nav className="find-tabs">
        <button type="button" className={tab === 'id' ? 'on' : ''} onClick={() => setParams({})}>
          아이디 찾기
        </button>
        <button type="button" className={tab === 'pw' ? 'on' : ''} onClick={() => setParams({ tab: 'pw' })}>
          비밀번호 찾기
        </button>
      </nav>
      {tab === 'id' ? <FindId key="id" /> : <ResetPassword key="pw" initialId={params.get('id') ?? ''} />}
    </section>
    </AuthFrame>
  )
}

function FindId() {
  const [name, setName] = useState('')
  const [phone, setPhone] = useState('')
  const [code, setCode] = useState('')
  const [found, setFound] = useState<FoundAccount[] | null>(null)
  const [error, setError] = useState<string | null>(null)
  const [busy, setBusy] = useState(false)

  async function onSubmit(e: FormEvent) {
    e.preventDefault()
    setBusy(true)
    setError(null)
    try {
      setFound((await accountApi.findId(name.trim(), phone, code.trim())).accounts)
    } catch (err) {
      setError(msg(err))
    } finally {
      setBusy(false)
    }
  }

  if (found) {
    return (
      <div className="find-result">
        {found.length === 0 ? (
          <p className="notice">이 이름과 휴대폰 번호로 가입한 아이디가 없습니다.</p>
        ) : (
          <>
            <p className="notice">휴대폰 인증한 번호로 가입한 아이디입니다.</p>
            <ul>
              {found.map((a) => (
                <li key={a.loginId}>
                  <strong>{a.loginId}</strong>
                  <span className="muted">
                    {when(a.joinedAt, false)} 가입{a.memberStatus !== '정상' && ` · ${a.memberStatus}`}
                  </span>
                </li>
              ))}
            </ul>
          </>
        )}
        <div className="row">
          <Link className="btn-line" to="/find-account?tab=pw">
            비밀번호 찾기
          </Link>
          <Link className="btn" to="/login" state={found.length === 1 ? { loginId: found[0].loginId } : undefined}>
            로그인
          </Link>
        </div>
      </div>
    )
  }

  return (
    <form className="form" onSubmit={onSubmit}>
      <label>
        이름
        <input value={name} onChange={(e) => setName(e.target.value)} autoComplete="name" required />
      </label>
      <PhoneCodeField
        label="가입할 때 인증한 휴대폰"
        phone={phone}
        onPhone={setPhone}
        code={code}
        onCode={setCode}
        send={() => accountApi.sendFindIdCode(name.trim(), phone)}
        disabled={!name.trim()}
      />
      {error && <p className="error">{error}</p>}
      <button type="submit" disabled={busy || code.trim().length !== 6}>
        {busy ? '확인 중…' : '아이디 찾기'}
      </button>
    </form>
  )
}

function ResetPassword({ initialId }: { initialId: string }) {
  const [loginId, setLoginId] = useState(initialId)
  const [phone, setPhone] = useState('')
  const [code, setCode] = useState('')
  const [token, setToken] = useState<{ value: string; minutes: number } | null>(null)
  const [pw, setPw] = useState('')
  const [pw2, setPw2] = useState('')
  const [done, setDone] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const [busy, setBusy] = useState(false)

  async function onVerify(e: FormEvent) {
    e.preventDefault()
    setBusy(true)
    setError(null)
    try {
      const r = await accountApi.verifyReset(loginId.trim(), phone, code.trim())
      setToken({ value: r.resetToken, minutes: r.minutes })
    } catch (err) {
      setError(msg(err))
    } finally {
      setBusy(false)
    }
  }

  async function onReset(e: FormEvent) {
    e.preventDefault()
    if (!token) return
    setBusy(true)
    setError(null)
    try {
      await accountApi.resetPassword(token.value, pw)
      setDone(true)
    } catch (err) {
      if (err instanceof ApiFailure && err.error.code === 'RESET_TOKEN_INVALID') setToken(null)
      setError(msg(err))
    } finally {
      setBusy(false)
    }
  }

  if (done) {
    return (
      <div className="find-result">
        <p className="notice">비밀번호를 바꿨습니다. 잠겨 있던 로그인도 풀렸습니다.</p>
        <Link className="btn" to="/login" state={{ loginId: loginId.trim() }}>
          로그인
        </Link>
      </div>
    )
  }

  if (token) {
    const ok = accountApi.passwordOk(pw)
    return (
      <form className="form" onSubmit={onReset}>
        <p className="notice">
          <strong>{loginId}</strong> 의 새 비밀번호를 넣어 주세요. ({token.minutes}분 안에)
        </p>
        <PasswordField label="새 비밀번호" value={pw} onChange={setPw} autoComplete="new-password">
          {pw && !ok && <small className="error">8자 이상, 영문과 숫자를 모두 넣어 주세요.</small>}
        </PasswordField>
        <PasswordField label="새 비밀번호 확인" value={pw2} onChange={setPw2} autoComplete="new-password">
          {pw2 && pw !== pw2 && <small className="error">비밀번호가 서로 다릅니다.</small>}
        </PasswordField>
        {error && <p className="error">{error}</p>}
        <button type="submit" disabled={busy || !ok || pw !== pw2}>
          {busy ? '바꾸는 중…' : '비밀번호 바꾸기'}
        </button>
      </form>
    )
  }

  return (
    <form className="form" onSubmit={onVerify}>
      <label>
        아이디
        <input value={loginId} onChange={(e) => setLoginId(e.target.value)} autoComplete="username" required />
      </label>
      <PhoneCodeField
        label="가입할 때 인증한 휴대폰"
        phone={phone}
        onPhone={setPhone}
        code={code}
        onCode={setCode}
        send={() => accountApi.sendResetCode(loginId.trim(), phone)}
        disabled={!loginId.trim()}
      />
      {error && <p className="error">{error}</p>}
      <button type="submit" disabled={busy || code.trim().length !== 6}>
        {busy ? '확인 중…' : '다음'}
      </button>
      <p className="sub">비밀번호를 여러 번 틀려 로그인이 잠겼을 때도 여기서 바꾸면 바로 풀립니다.</p>
    </form>
  )
}
