import { useEffect, useState, type FormEvent } from 'react'
import { Navigate, useSearchParams } from 'react-router-dom'
import QRCode from 'qrcode'
import { adminLogin, adminOtp, adminRecovery, adminTempPassword, type LoginStep } from '../api/admin'
import { ApiFailure } from '../api/client'
import { passkeyLogin, PasskeyCancelled } from '../api/passkey'
import { useAdmin } from './useAdmin'
import { useDemo } from '../api/demo'

type Pending = Exclude<LoginStep, { step: 'DONE' }>

/**
 * 관리자 로그인: 비밀번호 → 2차 인증(인증 앱 6자리) → (임시 비밀번호면) 새 비밀번호.
 * 처음 로그인하면 인증 앱(Google Authenticator·Microsoft Authenticator 등)에 QR을 등록하고 나온 번호로 확인.
 */
export default function AdminLoginPage() {
  const { admin, ready, step } = useAdmin()
  const [params] = useSearchParams()
  const [pending, setPending] = useState<Pending | null>(null)
  const [error, setError] = useState<string | null>(null)
  const [busy, setBusy] = useState(false)
  const next = params.get('next') ?? '/admin'
  if (ready && admin) return <Navigate to={next.startsWith('/admin') ? next : '/admin'} replace />

  async function run(call: () => Promise<LoginStep>) {
    setBusy(true)
    setError(null)
    try {
      const r = await step(call())
      setPending(r.step === 'DONE' ? null : r)
    } catch (err) {
      setError(err instanceof ApiFailure || err instanceof PasskeyCancelled ? err.message : '서버에 연결하지 못했습니다.')
      // 단계 시간이 지났거나 잠기면 처음부터
      if (err instanceof ApiFailure && ['ADMIN_LOGIN_EXPIRED', 'ADMIN_LOCKED', 'ADMIN_INACTIVE'].includes(err.error.code)) setPending(null)
    } finally {
      setBusy(false)
    }
  }

  return (
    <div className="admin-login">
      <div className="al-card">
      <div className="al-side" aria-hidden="true">
        <span className="al-mark">P</span>
        <svg viewBox="0 0 400 150" preserveAspectRatio="none">
          <defs>
            <linearGradient id="alFade" x1="0" y1="0" x2="0" y2="1">
              <stop offset="0" stopColor="#e0a48f" stopOpacity="0.28" />
              <stop offset="1" stopColor="#e0a48f" stopOpacity="0" />
            </linearGradient>
          </defs>
          <path className="al-area" fill="url(#alFade)" d="M0 120C40 116 60 84 100 88S170 128 210 96s60-62 100-52 60 6 90-24V150H0Z" />
          <path className="al-line" pathLength="1" d="M0 120C40 116 60 84 100 88S170 128 210 96s60-62 100-52 60 6 90-24" />
        </svg>
        <p>
          주문부터 정산까지
          <br />
          한곳에서
        </p>
      </div>
      <div className="form">
        <h1>관리자 로그인</h1>
        <ol className="al-steps">
          {['비밀번호', pending?.step === 'PASSWORD' ? '새 비밀번호' : '2차 인증'].map((name, i) => (
            <li key={i} className={i === (pending ? 1 : 0) ? 'on' : i === 0 && pending ? 'ok' : ''}>
              <i aria-hidden="true">{i === 0 && pending ? '✓' : i + 1}</i>
              {name}
            </li>
          ))}
        </ol>
        {!pending && <PasswordStep busy={busy} onSubmit={(id, pw) => run(() => adminLogin(id, pw))} />}
        {pending && (pending.step === 'OTP' || pending.step === 'OTP_SETUP') && (
          <OtpStep key={pending.step} p={pending} busy={busy} onSubmit={(code) => run(() => adminOtp(code))} onRecovery={(code) => run(() => adminRecovery(code))} />
        )}
        {pending?.step === 'PASSKEY' && <PasskeyStep p={pending} busy={busy} onSubmit={() => run(passkeyLogin)} onRecovery={(code) => run(() => adminRecovery(code))} />}
        {pending?.step === 'PASSWORD' && <NewPasswordStep p={pending} busy={busy} onSubmit={(pw) => run(() => adminTempPassword(pw))} />}
        {error && <p className="error">{error}</p>}
        {pending && (
          <button type="button" className="line-btn" onClick={() => (setPending(null), setError(null))}>
            처음으로
          </button>
        )}
        <p className="muted small">
          비밀번호나 2차 인증을 5번 틀리면 계정이 잠기고, 다른 관리자가 풀어 줘야 합니다. 로그인·조회·처리는 모두 관리자기록에 남습니다.
        </p>
      </div>
      </div>
    </div>
  )
}

function PasswordStep({ busy, onSubmit }: { busy: boolean; onSubmit: (id: string, pw: string) => void }) {
  const [id, setId] = useState('')
  const [pw, setPw] = useState('')
  const demo = useDemo()
  return (
    <form
      onSubmit={(e: FormEvent) => {
        e.preventDefault()
        onSubmit(id, pw)
      }}
    >
      <label>
        관리자 아이디
        <input value={id} onChange={(e) => setId(e.target.value)} autoComplete="username" autoFocus />
      </label>
      <label>
        비밀번호
        <input type="password" value={pw} onChange={(e) => setPw(e.target.value)} autoComplete="current-password" />
      </label>
      <button type="submit" className="btn-block" disabled={busy || !id || !pw}>
        {busy ? '확인하는 중…' : '다음'}
      </button>
      {demo?.enabled && (
        <div className="demo-box">
          <span>데모 관리자 계정 (비밀번호 <b>{demo.adminPassword}</b>). 다음 단계의 인증 앱 번호는 화면에 보여 드립니다.</span>
          <div className="demo-buttons">
            {demo.admins.map((a) => (
              <button key={a.adminId} type="button" disabled={busy} onClick={() => onSubmit(a.adminId, demo.adminPassword)}>
                {a.adminId} ({a.role})
              </button>
            ))}
          </div>
        </div>
      )}
      {import.meta.env.DEV && !demo?.enabled && (
        <p className="dev small">개발용: admin01 (주문 조회·배송 처리·통계 조회) / admin02 (전부) / admin03 (주문 조회만), 비밀번호 admin1234!</p>
      )}
    </form>
  )
}

function OtpStep({ p, busy, onSubmit, onRecovery }: { p: Pending; busy: boolean; onSubmit: (code: string) => void; onRecovery: (code: string) => void }) {
  const [recovering, setRecovering] = useState(false)
  const [code, setCode] = useState('')
  const [qr, setQr] = useState<string | null>(null)
  const setup = p.step === 'OTP_SETUP'
  useEffect(() => {
    if (!setup || !p.otpauthUri) return
    QRCode.toDataURL(p.otpauthUri, { margin: 1, width: 200 }).then(setQr, () => setQr(null))
  }, [setup, p.otpauthUri])
  if (recovering) return <RecoveryStep p={p} busy={busy} onSubmit={onRecovery} onBack={() => setRecovering(false)} />
  return (
    <form
      onSubmit={(e: FormEvent) => {
        e.preventDefault()
        onSubmit(code)
      }}
    >
      <p>
        <b>{p.adminName}</b>님, {setup ? '2차 인증을 등록해 주세요.' : '인증 앱의 6자리 번호를 넣어 주세요.'}
      </p>
      {setup && (
        <div className="otp-setup">
          <ol className="small">
            <li>휴대폰에 인증 앱(Google Authenticator, Microsoft Authenticator 등)을 설치합니다.</li>
            <li>앱에서 아래 QR을 찍거나, 키를 직접 넣습니다.</li>
            <li>앱에 나온 6자리 번호를 넣으면 등록이 끝납니다. 다음부터는 로그인할 때마다 이 번호를 넣습니다.</li>
          </ol>
          {qr && <img src={qr} alt="인증 앱 등록 QR" width={200} height={200} />}
          <p className="small">
            직접 넣을 키: <code className="otp-key">{p.secret?.replace(/(.{4})/g, '$1 ').trim()}</code>
          </p>
        </div>
      )}
      <label>
        인증번호 6자리
        <input
          value={code}
          onChange={(e) => setCode(e.target.value.replace(/\D/g, '').slice(0, 6))}
          inputMode="numeric"
          autoComplete="one-time-code"
          autoFocus
          placeholder="000000"
        />
      </label>
      <button type="submit" className="btn-block" disabled={busy || code.length !== 6}>
        {busy ? '확인하는 중…' : setup ? '등록하고 로그인' : '로그인'}
      </button>
      {!setup && (
        <p className="muted small">
          인증 앱을 쓸 수 없나요?{' '}
          <button type="button" className="link-btn" onClick={() => setRecovering(true)}>
            복구 코드로 들어가기
          </button>
          . 복구 코드도 없으면 '관리자' 권한이 있는 다른 관리자에게 인증 앱 초기화를 부탁하세요.
        </p>
      )}
      {p.devCode && <p className="dev small">개발용: 지금 번호 {p.devCode}</p>}
    </form>
  )
}

/** 패스키를 등록한 관리자: 6자리 대신 기기의 지문·얼굴·PIN. 가짜 사이트에서는 기기가 서명해 주지 않음 */
function PasskeyStep({ p, busy, onSubmit, onRecovery }: { p: Pending; busy: boolean; onSubmit: () => void; onRecovery: (code: string) => void }) {
  const [recovering, setRecovering] = useState(false)
  if (recovering) return <RecoveryStep p={p} busy={busy} onSubmit={onRecovery} onBack={() => setRecovering(false)} back="패스키로 하기" />
  return (
    <form
      onSubmit={(e: FormEvent) => {
        e.preventDefault()
        onSubmit()
      }}
    >
      <p>
        <b>{p.adminName}</b>님, 등록한 기기로 확인해 주세요.
      </p>
      <button type="submit" className="btn-block" disabled={busy} autoFocus>
        {busy ? '기기에서 확인하는 중…' : '패스키로 로그인'}
      </button>
      <p className="muted small">
        기기를 잃어버렸나요?{' '}
        <button type="button" className="link-btn" onClick={() => setRecovering(true)}>
          복구 코드로 들어가기
        </button>
        . 복구 코드도 없으면 '관리자' 권한이 있는 다른 관리자에게 인증 앱 초기화를 부탁하세요.
      </p>
    </form>
  )
}

/** 복구 코드 한 번 → 예전 인증 앱은 지워지고 새로 등록 */
function RecoveryStep({ p, busy, onSubmit, onBack, back = '인증 앱 번호로 하기' }: { p: Pending; busy: boolean; onSubmit: (code: string) => void; onBack: () => void; back?: string }) {
  const [code, setCode] = useState('')
  return (
    <form
      onSubmit={(e: FormEvent) => {
        e.preventDefault()
        onSubmit(code)
      }}
    >
      <p>
        <b>{p.adminName}</b>님, 적어 둔 복구 코드를 넣어 주세요.
      </p>
      <label>
        복구 코드
        <input value={code} onChange={(e) => setCode(e.target.value.toUpperCase())} maxLength={60} autoComplete="off" autoFocus placeholder="ABCDE-ABCDE-ABCDE-ABCDE" />
      </label>
      <button type="submit" className="btn-block" disabled={busy || code.replace(/[^A-Z2-7]/g, '').length !== 20}>
        {busy ? '확인하는 중…' : '확인하고 새 인증 앱 등록'}
      </button>
      <p className="muted small">한 번 쓴 복구 코드는 다시 쓸 수 없고, 예전 인증 앱과 등록한 패스키도 모두 지워집니다.</p>
      <button type="button" className="line-btn" onClick={onBack}>
        {back}
      </button>
    </form>
  )
}

function NewPasswordStep({ p, busy, onSubmit }: { p: Pending; busy: boolean; onSubmit: (pw: string) => void }) {
  const [pw, setPw] = useState('')
  const [pw2, setPw2] = useState('')
  const mismatch = pw2 !== '' && pw !== pw2
  return (
    <form
      onSubmit={(e: FormEvent) => {
        e.preventDefault()
        onSubmit(pw)
      }}
    >
      <p>
        <b>{p.adminName}</b>님, 임시 비밀번호로 로그인했습니다. 새 비밀번호를 정해 주세요.
      </p>
      <label>
        새 비밀번호
        <input type="password" value={pw} onChange={(e) => setPw(e.target.value)} autoComplete="new-password" autoFocus />
      </label>
      <label>
        한 번 더
        <input type="password" value={pw2} onChange={(e) => setPw2(e.target.value)} autoComplete="new-password" />
      </label>
      <p className="muted small">10~64자, 영문·숫자·특수문자를 모두 넣어 주세요. 임시 비밀번호와 달라야 합니다.</p>
      {mismatch && <p className="error">두 비밀번호가 다릅니다.</p>}
      <button type="submit" className="btn-block" disabled={busy || !pw || pw !== pw2}>
        {busy ? '바꾸는 중…' : '바꾸고 로그인'}
      </button>
    </form>
  )
}
