import { useEffect, useState, type FormEvent } from 'react'
import { Link, useLocation, useNavigate } from 'react-router-dom'
import AuthFrame from '../components/AuthFrame'
import PasswordField from '../components/PasswordField'
import { useAuth } from '../auth/useAuth'
import { ApiFailure } from '../api/client'
import { useDemo } from '../api/demo'
import { fetchSocialProviders, socialErrorText, socialStartUrl, type SocialProviders } from '../api/social'

export default function LoginPage() {
  const { login } = useAuth()
  const navigate = useNavigate()
  const location = useLocation()
  const [loginId, setLoginId] = useState((location.state as { loginId?: string } | null)?.loginId ?? '')
  const [password, setPassword] = useState('')
  const [error, setError] = useState<string | null>(null)
  const [locked, setLocked] = useState(false)
  const [busy, setBusy] = useState(false)

  // 로그인이 필요해서 온 경우 원래 가려던 곳으로 돌아감
  const from = (location.state as { from?: string } | null)?.from ?? '/'
  const joined = new URLSearchParams(location.search).get('joined') === '1'
  const socialError = new URLSearchParams(location.search).get('socialError')
  const [social, setSocial] = useState<SocialProviders | null>(null)
  const [fakeId, setFakeId] = useState('')
  const demo = useDemo()
  useEffect(() => {
    fetchSocialProviders().then(setSocial).catch(() => setSocial(null))
  }, [])

  async function onSubmit(e: FormEvent) {
    e.preventDefault()
    await signIn(loginId.trim(), password)
  }

  async function signIn(id: string, pw: string) {
    setBusy(true)
    setError(null)
    setLocked(false)
    try {
      await login(id, pw)
      navigate(from, { replace: true })
    } catch (err) {
      setError(err instanceof ApiFailure ? err.message : '서버에 연결하지 못했습니다.')
      setLocked(err instanceof ApiFailure && err.error.code === 'LOGIN_LOCKED')
      if (err instanceof ApiFailure && err.error.code === 'MEMBER_DORMANT') navigate('/dormant')
    } finally {
      setBusy(false)
    }
  }

  return (
    <AuthFrame photo="shirt" eyebrow="WELCOME BACK" title={'다시 만나서\n반가워요'} text="주문 내역, 쿠폰, 찜한 옷이 그대로 기다리고 있어요.">
    <form className="form" onSubmit={onSubmit}>
      <h1>로그인</h1>
      {joined && <p className="notice">가입이 끝났습니다. 로그인해 주세요.</p>}
      {socialError && <p className="error">{socialErrorText(socialError, '소셜 로그인에 실패했습니다.')}</p>}
      {demo?.enabled && (
        <div className="demo-box">
          <span>데모 고객 계정: <b>{demo.member.loginId}</b> / <b>{demo.member.password}</b> (주문·리뷰·쿠폰이 들어 있음)</span>
          <button type="button" disabled={busy} onClick={() => signIn(demo.member.loginId, demo.member.password)}>
            데모 고객으로 로그인
          </button>
        </div>
      )}
      <label>
        아이디
        <input value={loginId} onChange={(e) => setLoginId(e.target.value)} autoComplete="username" required />
      </label>
      <PasswordField label="비밀번호" value={password} onChange={setPassword} autoComplete="current-password" required />
      {error && <p className="error">{error}</p>}
      {locked && (
        <p className="notice small">
          기다리지 않으려면 <Link to={`/find-account?tab=pw&id=${encodeURIComponent(loginId.trim())}`}>비밀번호 찾기</Link>에서 비밀번호를 바꾸면 바로 풀립니다.
        </p>
      )}
      <button type="submit" disabled={busy}>
        {busy ? '확인 중…' : '로그인'}
      </button>
      <p className="sub find-links">
        <Link to="/find-account">아이디 찾기</Link>
        <Link to="/find-account?tab=pw">비밀번호 찾기</Link>
      </p>
      {social && social.providers.length > 0 && (
        <div className="social-login">
          <p className="auth-or">간편 로그인</p>
          {social.fake && (
            <input value={fakeId} onChange={(e) => setFakeId(e.target.value.replace(/[^A-Za-z0-9_-]/g, ''))} placeholder="개발용: 가짜 소셜 사용자 번호 (예 kim1)" aria-label="개발용 소셜 사용자 번호" />
          )}
          <div className="social-buttons">
            {social.providers.map((p) => (
              <a key={p.code} className={`social-btn ${p.code.toLowerCase()}`} href={socialStartUrl(p.code, { from, fakeId: fakeId || undefined })}>
                {p.name}로 로그인
              </a>
            ))}
          </div>
        </div>
      )}
      <p className="auth-swap">
        처음이신가요? <Link to="/signup">회원가입</Link>
      </p>
    </form>
    </AuthFrame>
  )
}
