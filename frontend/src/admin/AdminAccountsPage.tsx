import { Fragment, useEffect, useState, type FormEvent } from 'react'
import { Link, useSearchParams } from 'react-router-dom'
import type { Menu } from '../api/admin'
import { changeMyPassword, fetchRecoveryCodeAt, newRecoveryCode } from '../api/admin'
import { deletePasskey, fetchPasskeys, PasskeyCancelled, registerPasskey, type Passkey } from '../api/passkey'
import {
  checkLogIntegrity,
  createAccount,
  fetchAccounts,
  fetchLogIntegrity,
  fetchLogs,
  resetOtp,
  resetPassword,
  setMenus,
  setStatus,
  updateProfile,
  type Account,
  type AccountList,
  type Level,
  type LogFilter,
  type LogIntegrity,
  type LogPage,
} from '../api/adminSettings'
import { when } from '../api/orders'
import { Pager } from './adminKit'
import { msg, n } from './adminFormat'

type Menus = Partial<Record<Menu, Level>>
const RULE = '10~64자, 영문·숫자·특수문자를 모두 넣어 주세요.'

/** 권한 고르기: 메뉴마다 없음·조회·처리 */
function MenuPicker({ all, value, onChange, disabled }: { all: Menu[]; value: Menus; onChange: (m: Menus) => void; disabled?: boolean }) {
  return (
    <div className="menu-picker">
      {all.map((m) => (
        <label key={m} className="small">
          {m}
          <select
            value={value[m] ?? ''}
            disabled={disabled}
            onChange={(e) => {
              const next = { ...value }
              if (e.target.value) next[m] = e.target.value as Level
              else delete next[m]
              onChange(next)
            }}
          >
            <option value="">없음</option>
            <option value="조회">조회</option>
            <option value="처리">처리</option>
          </select>
        </label>
      ))}
    </div>
  )
}

const menuText = (m: Menus) =>
  Object.entries(m)
    .map(([k, v]) => `${k}${v === '처리' ? '' : '(조회)'}`)
    .join(' · ') || '권한 없음'

/**
 * 관리자 계정 (메뉴 '관리자'): 사람 계정 목록·만들기, 권한(메뉴별 조회·처리), 상태(재직·휴직·잠금·퇴사), 비밀번호·인증 앱 초기화.
 * 새 계정·비밀번호 초기화는 임시 비밀번호 → 다음 로그인 때 본인이 바꿈. 바꾼 것은 모두 작업 기록에 남음 (이유와 함께).
 */
export default function AdminAccountsPage() {
  const [data, setData] = useState<AccountList | null>(null)
  const [error, setError] = useState<string | null>(null)
  const [done, setDone] = useState<string | null>(null)
  const [busy, setBusy] = useState(false)
  const [version, setVersion] = useState(0)
  const [openId, setOpenId] = useState<string | null>(null)
  const [adding, setAdding] = useState(false)

  useEffect(() => {
    fetchAccounts()
      .then((d) => (setData(d), setError(null)))
      .catch((e) => setError(msg(e)))
  }, [version])

  async function run(work: () => Promise<unknown>, message: string) {
    setBusy(true)
    setError(null)
    setDone(null)
    try {
      await work()
      setDone(message)
      setVersion((v) => v + 1)
      return true
    } catch (e) {
      setError(msg(e))
      return false
    } finally {
      setBusy(false)
    }
  }

  const canDo = data?.canDo ?? false
  return (
    <>
      <h1 className="admin-title">관리자 계정</h1>
      <p className="muted small">
        모든 관리자는 로그인할 때 비밀번호 + 인증 앱 6자리(2차 인증)를 넣습니다. 권한은 메뉴마다 '조회'(보기만)·'처리'(바꾸기까지). 자기 권한·상태는 바꿀 수 없고, '관리자 처리' 권한이 있는 재직자가 한 명은 남아야 합니다.{' '}
        <Link to="/admin/logs">작업 기록 보기 →</Link>
      </p>
      {done && <p className="notice small">{done}</p>}
      {error && <p className="error">{error}</p>}
      {canDo && !adding && (
        <button type="button" className="line-btn" onClick={() => setAdding(true)}>
          + 계정 만들기
        </button>
      )}
      {canDo && adding && data && (
        <NewAccountForm
          all={data.menus}
          busy={busy}
          onCancel={() => setAdding(false)}
          onSubmit={async (b) => {
            if (await run(() => createAccount(b), `${b.adminId} 계정을 만들었습니다. 임시 비밀번호를 본인에게 따로 알려 주세요 (첫 로그인 때 인증 앱 등록·비밀번호 변경).`)) setAdding(false)
          }}
        />
      )}
      {!data && !error && <p className="muted">불러오는 중…</p>}
      {data && (
        <table className="admin-table">
          <thead>
            <tr>
              <th>아이디</th>
              <th>이름</th>
              <th>상태</th>
              <th>2차 인증</th>
              <th>권한</th>
              <th>마지막 로그인</th>
              <th />
            </tr>
          </thead>
          <tbody>
            {data.rows.map((a) => (
              <Fragment key={a.adminId}>
                <tr className={a.adminStatus === '퇴사' ? 'is-off' : ''}>
                  <td>{a.adminId}</td>
                  <td>
                    {a.adminName}
                    {a.adminPhone && <div className="muted small">{a.adminPhone}</div>}
                  </td>
                  <td>
                    {a.adminStatus}
                    {a.loginFailCount > 0 && a.adminStatus !== '퇴사' && <div className="small error">틀림 {a.loginFailCount}번</div>}
                    {a.tempPassword && <div className="small muted">임시 비밀번호</div>}
                  </td>
                  <td>{a.otpEnabled ? <span className="ok">등록됨</span> : <span className="muted">첫 로그인 때 등록</span>}</td>
                  <td className="small">{menuText(a.menus)}</td>
                  <td className="small">
                    {a.lastLoginAt ? when(a.lastLoginAt) : <span className="muted">없음</span>}
                    {a.stale && a.adminStatus === '재직' && <div className="error">90일 넘게 안 씀</div>}
                  </td>
                  <td>
                    {a.adminStatus !== '퇴사' && (
                      <button type="button" className="link" onClick={() => setOpenId(openId === a.adminId ? null : a.adminId)}>
                        {openId === a.adminId ? '닫기' : canDo ? '관리' : '보기'}
                      </button>
                    )}
                  </td>
                </tr>
                {openId === a.adminId && (
                  <tr>
                    <td colSpan={7}>
                      <AccountPanel a={a} all={data.menus} canDo={canDo} busy={busy} run={run} />
                    </td>
                  </tr>
                )}
              </Fragment>
            ))}
          </tbody>
        </table>
      )}
    </>
  )
}

function NewAccountForm({
  all,
  busy,
  onSubmit,
  onCancel,
}: {
  all: Menu[]
  busy: boolean
  onSubmit: (b: { adminId: string; name: string; phone: string; password: string; menus: Menus }) => void
  onCancel: () => void
}) {
  const [f, setF] = useState({ adminId: '', name: '', phone: '', password: '' })
  const [menus, setM] = useState<Menus>({})
  const set = (k: keyof typeof f) => (e: { target: { value: string } }) => setF({ ...f, [k]: e.target.value })
  return (
    <form
      className="problem-form"
      onSubmit={(e: FormEvent) => {
        e.preventDefault()
        onSubmit({ ...f, menus })
      }}
    >
      <b className="wide">새 관리자 계정</b>
      <label>
        아이디
        <input value={f.adminId} onChange={set('adminId')} maxLength={20} placeholder="영문 소문자로 시작 4~20자" />
      </label>
      <label>
        이름
        <input value={f.name} onChange={set('name')} maxLength={50} />
      </label>
      <label>
        휴대폰 (선택)
        <input value={f.phone} onChange={set('phone')} maxLength={20} placeholder="010-0000-0000" />
      </label>
      <label>
        임시 비밀번호
        <input type="text" value={f.password} onChange={set('password')} maxLength={64} autoComplete="off" placeholder={RULE} />
      </label>
      <div className="wide">
        <span className="small muted">권한</span>
        <MenuPicker all={all} value={menus} onChange={setM} disabled={busy} />
      </div>
      <button type="submit" disabled={busy || !f.adminId || !f.name || !f.password}>
        {busy ? '만드는 중…' : '만들기'}
      </button>
      <button type="button" className="link" onClick={onCancel} disabled={busy}>
        그만두기
      </button>
    </form>
  )
}

function AccountPanel({
  a,
  all,
  canDo,
  busy,
  run,
}: {
  a: Account
  all: Menu[]
  canDo: boolean
  busy: boolean
  run: (work: () => Promise<unknown>, message: string) => Promise<boolean>
}) {
  const [menus, setM] = useState<Menus>(a.menus)
  const [reason, setReason] = useState('')
  const [name, setName] = useState(a.adminName)
  const [phone, setPhone] = useState(a.adminPhone ?? '')
  const [status, setS] = useState<string>(a.adminStatus)
  const [pw, setPw] = useState('')
  const changed = JSON.stringify(Object.entries(menus).sort()) !== JSON.stringify(Object.entries(a.menus).sort())
  const off = !canDo || busy
  return (
    <div className="account-panel">
      <p className="small muted">
        만든 때 {when(a.createdAt)}
        {a.createdBy && ` (${a.createdBy})`}
        {a.otpEnabledAt && ` · 인증 앱 등록 ${when(a.otpEnabledAt)}`} ·{' '}
        <Link to={`/admin/logs?adminId=${a.adminId}`}>이 사람이 한 일</Link> · <Link to={`/admin/logs?targetAdminId=${a.adminId}`}>이 계정에 한 일</Link>
      </p>
      <div className="panel-grid">
        <section>
          <b>이름·연락처</b>
          <input value={name} onChange={(e) => setName(e.target.value)} disabled={off} maxLength={50} />
          <input value={phone} onChange={(e) => setPhone(e.target.value)} disabled={off} maxLength={20} placeholder="휴대폰" />
          {canDo && (
            <button type="button" className="line-btn" disabled={off || !name.trim()} onClick={() => run(() => updateProfile(a.adminId, name, phone), `${a.adminId}의 이름·연락처를 고쳤습니다.`)}>
              저장
            </button>
          )}
        </section>
        <section>
          <b>권한</b>
          <MenuPicker all={all} value={menus} onChange={setM} disabled={off} />
        </section>
        <section>
          <b>상태</b>
          <select value={status} onChange={(e) => setS(e.target.value)} disabled={off}>
            {['재직', '휴직', '잠금', '퇴사'].map((s) => (
              <option key={s}>{s}</option>
            ))}
          </select>
          {status === '퇴사' && <p className="small error">퇴사는 되돌릴 수 없고 권한이 모두 지워집니다 (기록은 남음).</p>}
          {a.adminStatus === '잠금' && status === '재직' && <p className="small muted">재직으로 바꾸면 틀린 횟수도 0이 됩니다.</p>}
        </section>
        <section>
          <b>비밀번호·인증 앱 초기화</b>
          <input value={pw} onChange={(e) => setPw(e.target.value)} disabled={off} placeholder={`새 임시 비밀번호 (${RULE})`} autoComplete="off" />
          {canDo && (
            <>
              <button type="button" className="line-btn" disabled={off || !pw || !reason.trim()} onClick={() => run(() => resetPassword(a.adminId, pw, reason), `${a.adminId}의 비밀번호를 임시 비밀번호로 바꿨습니다. 로그인돼 있던 곳은 풀립니다.`)}>
                비밀번호 초기화
              </button>
              <button
                type="button"
                className="line-btn"
                disabled={off || !a.otpEnabled || !reason.trim()}
                onClick={() => run(() => resetOtp(a.adminId, reason), `${a.adminId}의 인증 앱 등록을 지웠습니다. 다음 로그인 때 다시 등록합니다.`)}
              >
                인증 앱 초기화
              </button>
            </>
          )}
        </section>
      </div>
      {canDo && (
        <div className="panel-actions">
          <input value={reason} onChange={(e) => setReason(e.target.value)} disabled={busy} maxLength={500} placeholder="이유 (권한·상태·초기화는 꼭) 예: 12월 CS 담당 추가" />
          <button type="button" disabled={off || !changed || !reason.trim()} onClick={() => run(() => setMenus(a.adminId, menus, reason), `${a.adminId}의 권한을 바꿨습니다.`)}>
            권한 저장
          </button>
          <button
            type="button"
            disabled={off || status === a.adminStatus || (status !== '재직' && !reason.trim())}
            onClick={() => {
              if (status === '퇴사' && !confirm(`${a.adminName}(${a.adminId})을 퇴사 처리합니다. 되돌릴 수 없습니다.`)) return
              run(() => setStatus(a.adminId, status, reason), `${a.adminId}을 ${status}(으)로 바꿨습니다.`)
            }}
          >
            상태 저장
          </button>
        </div>
      )}
    </div>
  )
}

/** 관리자 작업 기록: 누가·언제·어느 메뉴에서·무엇을 (로그인·조회·처리·권한 변경). 고치거나 지울 수 없는 기록 */
export function AdminLogsPage() {
  const [params, setParams] = useSearchParams()
  const filter: LogFilter = Object.fromEntries(['adminId', 'targetAdminId', 'type', 'menu', 'from', 'to', 'q'].map((k) => [k, params.get(k) ?? '']))
  const [data, setData] = useState<LogPage | null>(null)
  const [error, setError] = useState<string | null>(null)
  const [draft, setDraft] = useState(filter)
  const key = params.toString()

  useEffect(() => {
    const f: LogFilter = Object.fromEntries(['adminId', 'targetAdminId', 'type', 'menu', 'from', 'to', 'q'].map((k) => [k, params.get(k) ?? '']))
    fetchLogs(f, Number(params.get('page') ?? 1))
      .then((d) => (setData(d), setError(null)))
      .catch((e) => setError(msg(e)))
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [key])

  const apply = (f: LogFilter, p = 1) => {
    const next: Record<string, string> = {}
    Object.entries(f).forEach(([k, v]) => v && (next[k] = v))
    if (p > 1) next.page = String(p)
    setParams(next)
  }
  const set = (k: keyof LogFilter) => (e: { target: { value: string } }) => setDraft({ ...draft, [k]: e.target.value })

  return (
    <>
      <h1 className="admin-title">작업 기록</h1>
      <p className="muted small">관리자가 로그인하고 보고 바꾼 것이 모두 남습니다 (이 화면을 본 것도). 기록은 고치거나 지울 수 없습니다.</p>
      <LogIntegrityBar />
      <form
        className="admin-search wrap"
        onSubmit={(e) => {
          e.preventDefault()
          apply(draft)
        }}
      >
        <input value={draft.adminId} onChange={set('adminId')} placeholder="한 사람 (아이디)" />
        <input value={draft.targetAdminId} onChange={set('targetAdminId')} placeholder="대상 관리자" />
        <select value={draft.type} onChange={set('type')}>
          <option value="">모든 종류</option>
          {data?.types.map((t) => <option key={t}>{t}</option>)}
        </select>
        <select value={draft.menu} onChange={set('menu')}>
          <option value="">모든 메뉴</option>
          {data?.menus.map((t) => <option key={t}>{t}</option>)}
        </select>
        <input type="date" value={draft.from} onChange={set('from')} />
        <input type="date" value={draft.to} onChange={set('to')} />
        <input value={draft.q} onChange={set('q')} placeholder="대상 (주문번호 등) · IP" />
        <button type="submit">찾기</button>
        <button
          type="button"
          className="link"
          onClick={() => {
            const empty = { adminId: '', targetAdminId: '', type: '', menu: '', from: '', to: '', q: '' }
            setDraft(empty)
            apply(empty)
          }}
        >
          모두 지우기
        </button>
      </form>
      {error && <p className="error">{error}</p>}
      {data && (
        <>
          <p className="small muted">{n(data.total)}건</p>
          <table className="admin-table">
            <thead>
              <tr>
                <th>때</th>
                <th>누가</th>
                <th>종류</th>
                <th>메뉴</th>
                <th>대상</th>
                <th>바뀐 것</th>
                <th>이유</th>
                <th>IP</th>
              </tr>
            </thead>
            <tbody>
              {data.rows.map((r) => (
                <tr key={r.adminLogId}>
                  <td className="small">{when(r.occurredAt)}</td>
                  <td>
                    {r.adminName ?? r.adminId}
                    <div className="muted small">{r.adminId}</div>
                  </td>
                  <td>{r.logType}</td>
                  <td>{r.menu ?? '-'}</td>
                  <td className="small">
                    {r.targetAdminId && <div>관리자 {r.targetAdminId}</div>}
                    {r.targetType && (
                      <div>
                        {r.targetType} {r.targetKey}
                      </div>
                    )}
                    {r.rowCount != null && <div className="muted">{n(r.rowCount)}건</div>}
                  </td>
                  <td className="small">
                    {r.oldValue || r.newValue ? (
                      <>
                        {r.oldValue && <span className="muted">{r.oldValue} → </span>}
                        {r.newValue}
                      </>
                    ) : (
                      '-'
                    )}
                  </td>
                  <td className="small">{r.reason ?? ''}</td>
                  <td className="small muted">{r.accessIp}</td>
                </tr>
              ))}
            </tbody>
          </table>
          {data.rows.length === 0 && <p className="muted center">기록이 없습니다.</p>}
          <Pager page={data.page} pages={Math.ceil(data.total / data.size)} go={(p) => apply(filter, p)} />
        </>
      )}
    </>
  )
}

/** 내 비밀번호 바꾸기 (권한 없이 누구나). 바꾸면 다른 곳의 로그인은 풀림 */
export function AdminMyPasswordPage() {
  const [cur, setCur] = useState('')
  const [pw, setPw] = useState('')
  const [pw2, setPw2] = useState('')
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const [done, setDone] = useState(false)
  async function submit(e: FormEvent) {
    e.preventDefault()
    setBusy(true)
    setError(null)
    try {
      await changeMyPassword(cur, pw)
      setDone(true)
      setCur('')
      setPw('')
      setPw2('')
    } catch (err) {
      setError(msg(err))
    } finally {
      setBusy(false)
    }
  }
  return (
    <>
      <h1 className="admin-title">내 비밀번호</h1>
      <form className="form narrow" onSubmit={submit}>
        <label>
          지금 비밀번호
          <input type="password" value={cur} onChange={(e) => setCur(e.target.value)} autoComplete="current-password" />
        </label>
        <label>
          새 비밀번호
          <input type="password" value={pw} onChange={(e) => setPw(e.target.value)} autoComplete="new-password" />
        </label>
        <label>
          한 번 더
          <input type="password" value={pw2} onChange={(e) => setPw2(e.target.value)} autoComplete="new-password" />
        </label>
        <p className="muted small">{RULE} 바꾸면 다른 브라우저의 로그인은 풀립니다.</p>
        {pw2 && pw !== pw2 && <p className="error">두 비밀번호가 다릅니다.</p>}
        {error && <p className="error">{error}</p>}
        {done && <p className="notice small">비밀번호를 바꿨습니다.</p>}
        <button type="submit" disabled={busy || !cur || !pw || pw !== pw2}>
          {busy ? '바꾸는 중…' : '바꾸기'}
        </button>
      </form>
      <RecoveryCodeBox />
      <PasskeyBox />
    </>
  )
}

/** 내 패스키: 하나라도 등록하면 로그인·다시 인증이 6자리 대신 패스키로만 됨 */
function PasskeyBox() {
  const [list, setList] = useState<Passkey[] | null>(null)
  const [name, setName] = useState('')
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<string | null>(null)
  useEffect(() => {
    fetchPasskeys().then(setList, (e) => setError(msg(e)))
  }, [])
  async function run(work: () => Promise<void>) {
    setBusy(true)
    setError(null)
    try {
      await work()
      setName('')
      setList(await fetchPasskeys())
    } catch (e) {
      setError(e instanceof PasskeyCancelled ? e.message : msg(e))
    } finally {
      setBusy(false)
    }
  }
  return (
    <section className="form narrow">
      <h2>패스키</h2>
      <p className="small">
        지문·얼굴·PIN으로 로그인합니다. 가짜 로그인 사이트에서는 동작하지 않아 속아도 안전합니다. 등록하면 그때부터 인증 앱 6자리로는 로그인할 수 없으니,
        복구 코드를 먼저 만들어 두세요.
      </p>
      {list?.length === 0 && <p className="muted small">아직 등록하지 않았습니다.</p>}
      {list && list.length > 0 && (
        <ul className="passkey-list">
          {list.map((p) => (
            <li key={p.passkeyId}>
              <span>
                <b>{p.name}</b>
                <span className="muted small"> · {when(p.createdAt, false)} 등록 · {p.lastUsedAt ? `${when(p.lastUsedAt, false)} 사용` : '아직 안 씀'}</span>
              </span>
              <button
                type="button"
                className="line-btn"
                disabled={busy}
                onClick={() =>
                  confirm(list.length === 1 ? '마지막 패스키입니다. 지우면 다시 인증 앱 6자리로 로그인합니다. 지울까요?' : `'${p.name}'을(를) 지울까요?`) &&
                  run(() => deletePasskey(p.passkeyId))
                }
              >
                지우기
              </button>
            </li>
          ))}
        </ul>
      )}
      <form
        className="passkey-add"
        onSubmit={(e) => {
          e.preventDefault()
          run(() => registerPasskey(name.trim()))
        }}
      >
        <label>
          기기 이름
          <input value={name} onChange={(e) => setName(e.target.value)} maxLength={50} placeholder="예: 사무실 노트북" />
        </label>
        {error && <p className="error">{error}</p>}
        <button type="submit" disabled={busy || !name.trim()}>
          {busy ? '기다리는 중…' : '이 기기를 패스키로 등록'}
        </button>
      </form>
    </section>
  )
}

/** 작업 기록 봉인 확인: DB에서 직접 고치거나 지운 것까지 드러남 */
function LogIntegrityBar() {
  const [r, setR] = useState<LogIntegrity | null>(null)
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<string | null>(null)
  useEffect(() => {
    fetchLogIntegrity().then(setR, (e) => setError(msg(e)))
  }, [])
  async function check() {
    setBusy(true)
    setError(null)
    try {
      setR(await checkLogIntegrity())
    } catch (e) {
      setError(msg(e))
    } finally {
      setBusy(false)
    }
  }
  return (
    <div className={r && !r.ok ? 'log-integrity bad' : 'log-integrity'} role="status">
      <div>
        {!r && !error && <span className="muted">아직 확인 전입니다.</span>}
        {r?.ok && <span className="ok">✓ 기록 {n(r.sealed)}건이 처음 그대로입니다.</span>}
        {r && r.problemCount > 0 && <b>기록이 {n(r.problemCount)}곳에서 어긋납니다. 누군가 DB에서 직접 고치거나 지웠을 수 있습니다.</b>}
        {r && r.late > 0 && <b> 봉인되지 않은 기록 {n(r.late)}건이 밀려 있습니다.</b>}
        {r && <span className="muted small"> · {when(r.checkedAt)} 확인</span>}
        {r && r.problems.length > 0 && (
          <ul className="small">
            {r.problems.map((p, i) => (
              <li key={i}>
                봉인 {p.sealNo}번{p.adminLogId ? ` · 기록 ${p.adminLogId}번` : ''}: {PROBLEM[p.kind]}
              </li>
            ))}
          </ul>
        )}
        {error && <span className="error">{error}</span>}
      </div>
      <button type="button" className="line-btn" onClick={check} disabled={busy}>
        {busy ? '확인하는 중…' : '지금 확인'}
      </button>
    </div>
  )
}
const PROBLEM = {
  기록바뀜: '봉인한 뒤 내용이 바뀜',
  기록지워짐: '봉인은 있는데 기록이 없음',
  봉인지워짐: '이 번호의 봉인이 없음',
  이어짐끊김: '앞 기록과 이어지지 않음',
  끝잘림: '여기까지 있던 마지막 기록이 없어짐 (또는 옛 백업으로 되돌아감)',
} as const

/** 내 복구 코드: 인증 앱을 못 쓸 때 한 번. 만들 때만 보이고 서버에는 해시만 */
function RecoveryCodeBox() {
  const [at, setAt] = useState<string | null | undefined>(undefined)
  const [code, setCode] = useState<string | null>(null)
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<string | null>(null)
  useEffect(() => {
    fetchRecoveryCodeAt().then(setAt, (e) => setError(msg(e)))
  }, [])
  async function make() {
    if (at && !confirm('새로 만들면 예전 복구 코드는 못 씁니다. 만들까요?')) return
    setBusy(true)
    setError(null)
    try {
      setCode(await newRecoveryCode())
      setAt(await fetchRecoveryCodeAt())
    } catch (e) {
      setError(msg(e))
    } finally {
      setBusy(false)
    }
  }
  return (
    <section className="form narrow">
      <h2>복구 코드</h2>
      <p className="small">휴대폰을 잃어버려 인증 앱을 못 쓸 때, 6자리 대신 한 번 쓰는 코드입니다. 종이나 비밀번호 관리자에 적어 두세요.</p>
      {code ? (
        <div className="notice">
          <code className="otp-key">{code}</code>
          <p className="small">지금만 보입니다. 적어 두었는지 확인해 주세요.</p>
        </div>
      ) : (
        at !== undefined && <p className="muted small">{at ? `${at.slice(0, 10)}에 만든 코드가 있습니다.` : '아직 만들지 않았습니다.'}</p>
      )}
      {error && <p className="error">{error}</p>}
      <button type="button" onClick={make} disabled={busy}>
        {busy ? '만드는 중…' : at ? '새로 만들기' : '복구 코드 만들기'}
      </button>
    </section>
  )
}
