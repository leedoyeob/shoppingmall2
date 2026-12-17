import { useEffect, useState, type FormEvent } from 'react'
import { Link, Navigate } from 'react-router-dom'
import * as accountApi from '../api/account'
import type { Profile } from '../api/account'
import { ApiFailure } from '../api/client'
import { when } from '../api/orders'
import { useAuth } from '../auth/useAuth'
import MypageTabs from '../components/MypageTabs'
import PhoneCodeField from '../components/PhoneCodeField'

const msg = (e: unknown) => (e instanceof ApiFailure ? e.message : '서버에 연결하지 못했습니다.')
const num = (s: string) => (s.trim() === '' ? null : Number(s))
const str = (n: number | null) => (n == null ? '' : String(n))

/** 마이페이지 내 정보: 기본 정보 · 휴대폰 바꾸기 · 비밀번호 바꾸기 · 탈퇴로 가기 */
export default function ProfilePage() {
  const { member, ready } = useAuth()
  const [profile, setProfile] = useState<Profile | null>(null)
  const [error, setError] = useState<string | null>(null)

  useEffect(() => {
    if (!member) return
    accountApi.fetchProfile().then(setProfile).catch((e) => setError(msg(e)))
  }, [member])

  if (ready && !member) return <Navigate to="/login" replace state={{ from: '/mypage/profile' }} />

  return (
    <section className="mypage">
      <div className="list-head">
        <h1>PROFILE</h1>
        <p>내 정보</p>
      </div>
      <MypageTabs />
      {!profile ? (
        <p className="center muted">{error ?? '불러오는 중…'}</p>
      ) : (
        <div className="profile">
          <InfoForm profile={profile} onSaved={setProfile} />
          <PhoneForm profile={profile} onSaved={setProfile} />
          <PasswordForm changedAt={profile.passwordChangedAt} />
          <MarketingForm hasEmail={!!profile.memberEmail} />
          <p className="withdraw-link">
            <Link to="/mypage/withdraw">회원 탈퇴</Link>
          </p>
        </div>
      )}
    </section>
  )
}

function InfoForm({ profile, onSaved }: { profile: Profile; onSaved: (p: Profile) => void }) {
  const { reload } = useAuth()
  const [name, setName] = useState(profile.memberName)
  const [email, setEmail] = useState(profile.memberEmail ?? '')
  const [birth, setBirth] = useState(profile.birthDate ?? '')
  const [gender, setGender] = useState<'' | '남' | '여'>(profile.gender ?? '')
  const [nickname, setNickname] = useState(profile.nickname ?? '')
  const [height, setHeight] = useState(str(profile.height))
  const [weight, setWeight] = useState(str(profile.weight))
  const [shoe, setShoe] = useState(str(profile.shoeSize))
  const [result, setResult] = useState<{ ok: boolean; text: string } | null>(null)
  const [busy, setBusy] = useState(false)

  async function onSubmit(e: FormEvent) {
    e.preventDefault()
    setBusy(true)
    setResult(null)
    try {
      const p = await accountApi.updateProfile({
        memberName: name.trim(),
        memberEmail: email.trim() || null,
        birthDate: birth || null,
        gender: gender || null,
        nickname: nickname.trim() || null,
        height: num(height),
        weight: num(weight),
        shoeSize: num(shoe),
      })
      onSaved(p)
      setResult({ ok: true, text: '저장했습니다.' })
      if (p.memberName !== profile.memberName) await reload() // 위쪽 이름
    } catch (err) {
      setResult({ ok: false, text: msg(err) })
    } finally {
      setBusy(false)
    }
  }

  return (
    <form className="form profile-block" onSubmit={onSubmit}>
      <h2>기본 정보</h2>
      <label>
        아이디
        <input value={profile.loginId ?? '(소셜 로그인 회원)'} disabled />
        <small className="muted">{when(profile.joinedAt, false)} 가입</small>
      </label>
      <label>
        이름
        <input value={name} onChange={(e) => setName(e.target.value)} maxLength={50} required />
      </label>
      <label>
        <span>이메일 <small className="muted">(선택)</small></span>
        <input type="email" value={email} onChange={(e) => setEmail(e.target.value)} maxLength={100} />
      </label>
      <div className="row">
        <label>
          <span>생년월일 <small className="muted">(선택)</small></span>
          <input type="date" value={birth} onChange={(e) => setBirth(e.target.value)} />
        </label>
        <label>
          <span>성별 <small className="muted">(선택)</small></span>
          <select value={gender} onChange={(e) => setGender(e.target.value as '' | '남' | '여')}>
            <option value="">선택 안 함</option>
            <option value="남">남</option>
            <option value="여">여</option>
          </select>
        </label>
      </div>
      <label>
        <span>닉네임 <small className="muted">(후기에 보이는 이름, 없으면 아이디 앞 두 글자)</small></span>
        <input value={nickname} onChange={(e) => setNickname(e.target.value)} maxLength={20} placeholder="한글·영문·숫자·_ 2~20자" />
      </label>
      <div className="row">
        <label>
          키(cm)
          <input value={height} onChange={(e) => setHeight(e.target.value.replace(/\D/g, ''))} inputMode="numeric" maxLength={3} />
        </label>
        <label>
          몸무게(kg)
          <input value={weight} onChange={(e) => setWeight(e.target.value.replace(/\D/g, ''))} inputMode="numeric" maxLength={3} />
        </label>
        <label>
          신발(mm)
          <input value={shoe} onChange={(e) => setShoe(e.target.value.replace(/\D/g, ''))} inputMode="numeric" maxLength={3} />
        </label>
      </div>
      <small className="muted">키·몸무게는 후기를 쓸 때 미리 채워 드립니다. 후기에 보일지는 후기마다 정합니다.</small>
      {result && <p className={result.ok ? 'ok' : 'error'}>{result.text}</p>}
      <button type="submit" disabled={busy || !name.trim()}>
        {busy ? '저장 중…' : '저장'}
      </button>
    </form>
  )
}

function PhoneForm({ profile, onSaved }: { profile: Profile; onSaved: (p: Profile) => void }) {
  const [open, setOpen] = useState(false)
  const [phone, setPhone] = useState('')
  const [code, setCode] = useState('')
  const [result, setResult] = useState<{ ok: boolean; text: string } | null>(null)
  const [busy, setBusy] = useState(false)

  async function onSubmit(e: FormEvent) {
    e.preventDefault()
    setBusy(true)
    setResult(null)
    try {
      onSaved(await accountApi.changePhone(phone, code.trim()))
      setOpen(false)
      setPhone('')
      setCode('')
      setResult({ ok: true, text: '휴대폰 번호를 바꿨습니다.' })
    } catch (err) {
      setResult({ ok: false, text: msg(err) })
    } finally {
      setBusy(false)
    }
  }

  return (
    <form className="form profile-block" onSubmit={onSubmit}>
      <h2>휴대폰</h2>
      <div className="row">
        <input value={profile.memberPhone} disabled />
        {!open && (
          <button type="button" onClick={() => setOpen(true)}>
            바꾸기
          </button>
        )}
      </div>
      {open && (
        <>
          <PhoneCodeField label="새 휴대폰 번호" phone={phone} onPhone={setPhone} code={code} onCode={setCode} send={() => accountApi.sendPhoneChangeCode(phone)} />
          <div className="row">
            <button type="button" className="line" onClick={() => setOpen(false)}>
              그만두기
            </button>
            <button type="submit" disabled={busy || code.trim().length !== 6}>
              {busy ? '바꾸는 중…' : '이 번호로 바꾸기'}
            </button>
          </div>
        </>
      )}
      {result && <p className={result.ok ? 'ok' : 'error'}>{result.text}</p>}
    </form>
  )
}

function PasswordForm({ changedAt }: { changedAt: string | null }) {
  const [current, setCurrent] = useState('')
  const [next, setNext] = useState('')
  const [next2, setNext2] = useState('')
  const [result, setResult] = useState<{ ok: boolean; text: string } | null>(null)
  const [busy, setBusy] = useState(false)
  const ok = accountApi.passwordOk(next)

  async function onSubmit(e: FormEvent) {
    e.preventDefault()
    setBusy(true)
    setResult(null)
    try {
      await accountApi.changePassword(current, next)
      setCurrent('')
      setNext('')
      setNext2('')
      setResult({ ok: true, text: '비밀번호를 바꿨습니다.' })
    } catch (err) {
      setResult({ ok: false, text: msg(err) })
    } finally {
      setBusy(false)
    }
  }

  return (
    <form className="form profile-block" onSubmit={onSubmit}>
      <h2>비밀번호</h2>
      {changedAt && <small className="muted">마지막으로 바꾼 때: {when(changedAt, false)}</small>}
      <label>
        지금 비밀번호
        <input type="password" value={current} onChange={(e) => setCurrent(e.target.value)} autoComplete="current-password" />
      </label>
      <label>
        새 비밀번호
        <input type="password" value={next} onChange={(e) => setNext(e.target.value)} autoComplete="new-password" />
        {next && !ok && <small className="error">8자 이상, 영문과 숫자를 모두 넣어 주세요.</small>}
      </label>
      <label>
        새 비밀번호 확인
        <input type="password" value={next2} onChange={(e) => setNext2(e.target.value)} autoComplete="new-password" />
        {next2 && next !== next2 && <small className="error">비밀번호가 서로 다릅니다.</small>}
      </label>
      {result && <p className={result.ok ? 'ok' : 'error'}>{result.text}</p>}
      <button type="submit" disabled={busy || !current || !ok || next !== next2}>
        {busy ? '바꾸는 중…' : '비밀번호 바꾸기'}
      </button>
    </form>
  )
}

/** 쇼핑정보 수신: 문자·이메일마다 켜고 끔 (바꾼 채널만 동의·철회 기록). 밤 9시 ~ 아침 8시에는 광고를 보내지 않음 */
function MarketingForm({ hasEmail }: { hasEmail: boolean }) {
  const [state, setState] = useState<accountApi.MarketingState | null>(null)
  const [sms, setSms] = useState(false)
  const [email, setEmail] = useState(false)
  const [result, setResult] = useState<{ ok: boolean; text: string } | null>(null)
  const [busy, setBusy] = useState(false)

  useEffect(() => {
    accountApi
      .fetchMarketing()
      .then((s) => {
        setState(s)
        setSms(s.channels.find((c) => c.channel === 'SMS')?.agreed ?? false)
        setEmail(s.channels.find((c) => c.channel === '이메일')?.agreed ?? false)
      })
      .catch(() => setResult({ ok: false, text: '수신 동의를 불러오지 못했습니다.' }))
  }, [])

  async function onSubmit(e: FormEvent) {
    e.preventDefault()
    setBusy(true)
    setResult(null)
    try {
      setState(await accountApi.saveMarketing(sms, email))
      setResult({ ok: true, text: '저장했습니다.' })
    } catch (err) {
      setResult({ ok: false, text: err instanceof ApiFailure ? err.message : '서버에 연결하지 못했습니다.' })
    } finally {
      setBusy(false)
    }
  }

  if (!state) return result ? <p className="error">{result.text}</p> : null
  const at = (ch: string) => state.channels.find((c) => c.channel === ch)?.at
  return (
    <form className="form" onSubmit={onSubmit}>
      <h2>쇼핑정보 수신</h2>
      {!state.available && <p className="notice small">지금은 쇼핑정보 수신 약관을 준비 중이라 바꿀 수 없습니다.</p>}
      <label className="check">
        <input type="checkbox" checked={sms} onChange={(e) => setSms(e.target.checked)} disabled={!state.available} />
        문자(SMS)로 할인·쿠폰 소식 받기 {at('SMS') && <small className="muted">({when(at('SMS')!)})</small>}
      </label>
      <label className="check">
        <input type="checkbox" checked={email} onChange={(e) => setEmail(e.target.checked)} disabled={!state.available} />
        이메일로 할인·쿠폰 소식 받기 {at('이메일') && <small className="muted">({when(at('이메일')!)})</small>}
      </label>
      {email && !hasEmail && <small className="muted">이메일 주소를 위 기본 정보에 넣어야 메일을 받을 수 있습니다.</small>}
      <small className="muted">주문·배송 안내 같은 정보성 알림은 동의와 관계없이 보냅니다. 광고는 밤 9시 ~ 아침 8시에 보내지 않습니다.</small>
      {result && <p className={result.ok ? 'ok' : 'error'}>{result.text}</p>}
      <button type="submit" disabled={busy || !state.available}>
        {busy ? '저장 중…' : '수신 동의 저장'}
      </button>
    </form>
  )
}
