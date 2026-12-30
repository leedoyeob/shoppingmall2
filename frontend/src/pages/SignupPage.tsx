import { useEffect, useState, type FormEvent } from 'react'
import { Link, useNavigate } from 'react-router-dom'
import * as authApi from '../api/auth'
import type { SignupTerms } from '../api/auth'
import { ApiFailure } from '../api/client'
import { fetchSocialPending, socialSignup, type SocialPending } from '../api/social'
import AuthFrame from '../components/AuthFrame'
import PasswordField from '../components/PasswordField'
import { useAuth } from '../auth/useAuth'

const msg = (e: unknown) => (e instanceof ApiFailure ? e.message : '서버에 연결하지 못했습니다.')

/**
 * 회원가입: 아이디(중복 확인) → 비밀번호 → 이름 → 휴대폰 인증 → 선택 정보 → 약관.
 * 규칙의 최종 판단은 서버(입력 검사·DB 제약). 화면 검사는 빨리 알려 주려는 것.
 */
export default function SignupPage({ social = false }: { social?: boolean }) {
  const navigate = useNavigate()
  const { reload } = useAuth()
  const [pending, setPending] = useState<SocialPending | null>(null)
  const [terms, setTerms] = useState<SignupTerms[]>([])
  const [agreed, setAgreed] = useState<Set<number>>(new Set())
  const [openTerms, setOpenTerms] = useState<number | null>(null)

  const [loginId, setLoginId] = useState('')
  const [idState, setIdState] = useState<'unknown' | 'ok' | 'taken' | 'invalid'>('unknown')
  const [password, setPassword] = useState('')
  const [password2, setPassword2] = useState('')
  const [memberName, setMemberName] = useState('')
  const [memberEmail, setMemberEmail] = useState('')
  const [birthDate, setBirthDate] = useState('')
  const [gender, setGender] = useState<'' | '남' | '여'>('')

  const [phone, setPhone] = useState('')
  const [codeSent, setCodeSent] = useState(false)
  const [devCode, setDevCode] = useState<string | null>(null)
  const [code, setCode] = useState('')
  const [phoneVerified, setPhoneVerified] = useState(false)
  const [phoneMsg, setPhoneMsg] = useState<string | null>(null)
  const [phoneOk, setPhoneOk] = useState(false) // 휴대폰 안내가 좋은 소식인지 (보냈습니다도 빨갛게 나오지 않게)

  const [error, setError] = useState<string | null>(null)
  const [busy, setBusy] = useState(false)

  useEffect(() => {
    authApi.fetchSignupTerms().then(setTerms).catch((e) => setError(msg(e)))
  }, [])
  useEffect(() => {
    if (!social) return
    fetchSocialPending()
      .then((p) => {
        setPending(p)
        setMemberEmail(p.email ?? '')
      })
      .catch(() => navigate('/login?socialError=SOCIAL_STATE', { replace: true }))
  }, [social, navigate])

  const idPattern = /^[a-z][a-z0-9]{3,19}$/
  async function checkId() {
    if (!idPattern.test(loginId)) return setIdState('invalid')
    try {
      setIdState((await authApi.checkLoginId(loginId)).available ? 'ok' : 'taken')
    } catch {
      setIdState('unknown')
    }
  }

  async function sendCode() {
    setPhoneMsg(null)
    try {
      const r = await authApi.sendPhoneCode(phone)
      setCodeSent(true)
      setDevCode(r.devCode ?? null)
      setPhoneVerified(false)
      setPhoneOk(true)
      setPhoneMsg('인증번호를 보냈습니다.')
    } catch (e) {
      setPhoneOk(false)
      setPhoneMsg(msg(e))
    }
  }

  async function verifyCode() {
    setPhoneMsg(null)
    try {
      await authApi.verifyPhoneCode(phone, code.trim())
      setPhoneVerified(true)
      setPhoneOk(true)
      setPhoneMsg('인증되었습니다.')
    } catch (e) {
      setPhoneOk(false)
      setPhoneMsg(msg(e))
    }
  }

  const allAgreed = terms.length > 0 && terms.every((t) => agreed.has(t.termsId))
  const toggle = (id: number) =>
    setAgreed((s) => {
      const n = new Set(s)
      if (n.has(id)) n.delete(id)
      else n.add(id)
      return n
    })
  const toggleAll = () => setAgreed(allAgreed ? new Set() : new Set(terms.map((t) => t.termsId)))

  const pwOk = password.length >= 8 && /[A-Za-z]/.test(password) && /\d/.test(password)
  const requiredOk = terms.filter((t) => t.requiredYn === 'Y').every((t) => agreed.has(t.termsId))
  const accountOk = social ? pending !== null : idState === 'ok' && pwOk && password === password2
  const personOk = memberName.trim() !== '' && phoneVerified
  const termsOk = terms.length > 0 && requiredOk
  const canSubmit = accountOk && personOk && requiredOk
  const steps = [...(social ? [] : [{ name: '계정', ok: accountOk }]), { name: '본인 확인', ok: personOk }, { name: '약관', ok: termsOk }]
  const left = [
    !social && idState !== 'ok' && '아이디',
    !social && !(pwOk && password === password2) && '비밀번호',
    memberName.trim() === '' && '이름',
    !phoneVerified && '휴대폰 인증',
    !requiredOk && '필수 약관',
  ].filter(Boolean)
  const pwRules = [
    { name: '8자 이상', ok: password.length >= 8 },
    { name: '영문', ok: /[A-Za-z]/.test(password) },
    { name: '숫자', ok: /\d/.test(password) },
  ]

  async function onSubmit(e: FormEvent) {
    e.preventDefault()
    setBusy(true)
    setError(null)
    try {
      if (social) {
        const r = await socialSignup({
          memberName: memberName.trim(),
          memberPhone: phone,
          memberEmail: memberEmail.trim() || undefined,
          birthDate: birthDate || undefined,
          gender: gender || undefined,
          agreedTermsIds: [...agreed],
        })
        await reload()
        navigate(r.from || '/', { replace: true })
        return
      }
      await authApi.signup({
        loginId,
        password,
        memberName: memberName.trim(),
        memberPhone: phone,
        memberEmail: memberEmail.trim() || undefined,
        birthDate: birthDate || undefined,
        gender: gender || undefined,
        agreedTermsIds: [...agreed],
      })
      navigate('/login?joined=1', { replace: true })
    } catch (err) {
      setError(msg(err))
      if (err instanceof ApiFailure && err.error.code === 'LOGIN_ID_TAKEN') setIdState('taken')
      if (err instanceof ApiFailure && err.error.code === 'PHONE_NOT_VERIFIED') setPhoneVerified(false)
    } finally {
      setBusy(false)
    }
  }

  return (
    <AuthFrame photo="knit" eyebrow="JOIN US" title={'내 옷장의\n새로운 시작'} text="주문과 배송, 쿠폰과 적립금을 한곳에서 볼 수 있어요.">
    <form className="form" onSubmit={onSubmit}>
      <h1>{social ? `${pending?.providerName ?? '소셜'}로 가입` : '회원가입'}</h1>
      <ol className="join-steps">
        {steps.map((s, i) => (
          <li key={s.name} className={s.ok ? 'ok' : ''}>
            <i aria-hidden="true">{s.ok ? '✓' : i + 1}</i>
            {s.name}
            {s.ok && <span className="sr-only"> 완료</span>}
          </li>
        ))}
      </ol>
      {social && pending && (
        <p className="notice small">
          {pending.providerName} 계정{pending.nickname ? ` (${pending.nickname})` : ''}으로 처음 오셨습니다. 아래를 채우면 가입하고 바로 로그인합니다. 이미 아이디로 가입했다면 그 아이디로 로그인한 뒤 마이페이지 '소셜 로그인 연결'에서 연결해 주세요.
        </p>
      )}

      {!social && (<>
      <label>
        <span>아이디 <span className="req">*</span></span>
        <input
          value={loginId}
          onChange={(e) => {
            setLoginId(e.target.value.toLowerCase())
            setIdState('unknown')
          }}
          onBlur={checkId}
          autoComplete="username"
          placeholder="영문 소문자·숫자 4~20자"
        />
        {idState === 'invalid' && <small className="error">영문 소문자로 시작하는 4~20자 영문 소문자·숫자</small>}
        {idState === 'taken' && <small className="error">이미 사용 중인 아이디입니다.</small>}
        {idState === 'ok' && <small className="ok">사용할 수 있는 아이디입니다.</small>}
      </label>

      <PasswordField label={<>비밀번호 <span className="req">*</span></>} value={password} onChange={setPassword} autoComplete="new-password">
        <ul className="pw-rules">
          {pwRules.map((r) => (
            <li key={r.name} className={r.ok ? 'ok' : ''}>
              {r.ok ? '✓ ' : ''}
              {r.name}
            </li>
          ))}
        </ul>
      </PasswordField>
      <PasswordField label={<>비밀번호 확인 <span className="req">*</span></>} value={password2} onChange={setPassword2} autoComplete="new-password">
        {password2 && password !== password2 && <small className="error">비밀번호가 서로 다릅니다.</small>}
        {password2 && pwOk && password === password2 && <small className="ok">비밀번호가 같습니다.</small>}
      </PasswordField>
      </>)}

      <label>
        <span>이름 <span className="req">*</span></span>
        <input value={memberName} onChange={(e) => setMemberName(e.target.value)} autoComplete="name" />
      </label>

      <div className="field">
        <span>
          <span>휴대폰 <span className="req">*</span></span>
        </span>
        <div className="row">
          <input
            value={phone}
            onChange={(e) => {
              setPhone(e.target.value)
              setPhoneVerified(false)
              setCodeSent(false)
            }}
            placeholder="010-1234-5678"
            aria-label="휴대폰 번호"
            inputMode="tel"
            autoComplete="tel"
            disabled={phoneVerified}
          />
          <button type="button" onClick={sendCode} disabled={!phone || phoneVerified}>
            {codeSent ? '다시 받기' : '인증번호 받기'}
          </button>
        </div>
        {codeSent && !phoneVerified && (
          <div className="row">
            <input value={code} onChange={(e) => setCode(e.target.value)} placeholder="인증번호 6자리" aria-label="인증번호" inputMode="numeric" autoComplete="one-time-code" />
            <button type="button" onClick={verifyCode} disabled={code.trim().length !== 6}>
              확인
            </button>
          </div>
        )}
        {devCode && !phoneVerified && <small className="dev">개발용 인증번호: {devCode}</small>}
        {phoneMsg && <small className={phoneOk ? 'ok' : 'error'}>{phoneMsg}</small>}
      </div>

      <div className="join-more">
      <p>더 알려 주기 <span>선택</span></p>
      <label>
        이메일
        <input type="email" value={memberEmail} onChange={(e) => setMemberEmail(e.target.value)} autoComplete="email" />
      </label>
      <div className="row">
        <label>
          생년월일
          <input type="date" value={birthDate} onChange={(e) => setBirthDate(e.target.value)} />
        </label>
        <div className="field" role="radiogroup" aria-label="성별">
          <span>성별</span>
          <div className="pick">
            {([['', '안 함'], ['남', '남'], ['여', '여']] as const).map(([v, name]) => (
              <label key={v} className={gender === v ? 'on' : ''}>
                <input type="radio" name="gender" value={v} checked={gender === v} onChange={() => setGender(v)} />
                {name}
              </label>
            ))}
          </div>
        </div>
      </div>
      </div>

      <fieldset className="terms">
        <legend>약관 동의</legend>
        <label className="check all">
          <input type="checkbox" checked={allAgreed} onChange={toggleAll} /> 전체 동의
        </label>
        {terms.map((t) => (
          <div key={t.termsId}>
            <label className="check">
              <input type="checkbox" checked={agreed.has(t.termsId)} onChange={() => toggle(t.termsId)} />
              {t.termsType} ({t.requiredYn === 'Y' ? '필수' : '선택'})
              <button type="button" className="link" onClick={() => setOpenTerms(openTerms === t.termsId ? null : t.termsId)}>
                보기
              </button>
            </label>
            {openTerms === t.termsId && <pre className="terms-body">{t.termsContent}</pre>}
          </div>
        ))}
      </fieldset>

      {error && <p className="error">{error}</p>}
      <button type="submit" disabled={!canSubmit || busy}>
        {busy ? '가입 중…' : '가입하기'}
      </button>
      {left.length > 0 && <p className="join-left">남은 항목: {left.join(', ')}</p>}
      <p className="auth-swap">
        이미 회원이신가요? <Link to="/login">로그인</Link>
      </p>
    </form>
    </AuthFrame>
  )
}
