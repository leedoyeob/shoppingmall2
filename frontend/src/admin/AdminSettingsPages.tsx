import { Fragment, useEffect, useState, type FormEvent } from 'react'
import {
  addGrade,
  addTerms,
  applyGrades,
  deleteScheduled,
  deleteTerms,
  fetchGrades,
  fetchShipping,
  fetchTerms,
  fetchTermsList,
  publishTerms,
  saveArea,
  saveBase,
  saveGrade,
  saveTerms,
  unpublishTerms,
  type Grade,
  type GradeForm,
  type Policy,
  type ShippingView,
  type TermsRow,
} from '../api/adminSettings'
import { when } from '../api/orders'
import { msg, n, won } from './adminFormat'

const today = () => new Date().toLocaleDateString('sv-SE')
const day = (s: string | null) => (s ? s.slice(0, 10).replaceAll('-', '.') : '')

/** 처리 중·결과 문장·오류를 다루는 공통 */
function useRunner(reload: () => void) {
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const [done, setDone] = useState<string | null>(null)
  async function run(work: () => Promise<unknown>, message: string | ((r: unknown) => string)) {
    setBusy(true)
    setError(null)
    setDone(null)
    try {
      const r = await work()
      setDone(typeof message === 'string' ? message : message(r))
      reload()
      return true
    } catch (e) {
      setError(msg(e))
      return false
    } finally {
      setBusy(false)
    }
  }
  return { busy, error, done, run, setError }
}

// ═════════ 회원 등급

const blankGrade = (level: number): GradeForm => ({
  gradeName: '',
  gradeStatus: '사용',
  gradeLevel: level,
  evalMonths: 12,
  upgradeAmount: 0,
  pointRate: 1,
  discountRate: 0,
  freeShippingYn: 'N',
})

/**
 * 회원 등급 기준 (메뉴 '회원'): 최근 N개월 구매확정 금액이 기준 이상인 가장 높은 등급.
 * 쓰는 등급 중 가장 낮은 것 = 0원 (가입하면 이 등급). 할인·적립·무료배송은 저장하면 다음 주문부터, 회원 등급은 매일 밤 다시 계산.
 */
export function AdminGradesPage() {
  const [data, setData] = useState<{ grades: Grade[]; changeCount: number; canDo: boolean } | null>(null)
  const [version, setVersion] = useState(0)
  const [form, setForm] = useState<GradeForm | null>(null)
  const [editId, setEditId] = useState<number | null>(null)
  const r = useRunner(() => setVersion((v) => v + 1))
  const { setError } = r

  useEffect(() => {
    fetchGrades()
      .then((d) => (setData(d), setError(null)))
      .catch((e) => setError(msg(e)))
  }, [version, setError])

  const num = (k: keyof GradeForm) => (e: { target: { value: string } }) => form && setForm({ ...form, [k]: e.target.value === '' ? 0 : Number(e.target.value) })

  async function submit(e: FormEvent) {
    e.preventDefault()
    if (!form) return
    const ok = await r.run(() => (editId == null ? addGrade(form) : saveGrade(editId, form)), `${form.gradeName} 등급을 저장했습니다. 할인·적립은 다음 주문부터, 회원 등급은 오늘 밤(또는 '지금 다시 계산') 반영됩니다.`)
    if (ok) {
      setForm(null)
      setEditId(null)
    }
  }

  const canDo = data?.canDo ?? false
  return (
    <>
      <h1 className="admin-title">회원 등급</h1>
      <p className="muted small">
        등급 = 최근 산정 기간 동안 <b>구매확정</b>한 금액(취소·반품 뺌)이 기준 이상인 가장 높은 등급. 매일 밤 다시 계산하고, 바뀐 회원은 회원 기록에 남습니다. 쓰는 등급 중 가장 낮은 등급은 기준 0원이어야 해요 (가입하면 이 등급).
      </p>
      {r.done && <p className="notice small">{r.done}</p>}
      {r.error && <p className="error">{r.error}</p>}
      {data && (
        <div className="stat-grid four">
          <div className="stat">
            <span className="muted small">등급을 바꿔야 할 회원</span>
            <b>{n(data.changeCount)}명</b>
            {canDo && data.changeCount > 0 && (
              <button type="button" className="line-btn" disabled={r.busy} onClick={() => r.run(() => applyGrades(), (x) => `${n((x as { changed: number }).changed)}명의 등급을 바꿨습니다.`)}>
                지금 다시 계산
              </button>
            )}
          </div>
        </div>
      )}
      {data && (
        <table className="admin-table">
          <thead>
            <tr>
              <th>순서</th>
              <th>등급</th>
              <th>상태</th>
              <th className="num">기준 (최근 구매확정)</th>
              <th className="num">적립</th>
              <th className="num">할인</th>
              <th>무료배송</th>
              <th className="num">회원</th>
              <th>고친 때</th>
              <th />
            </tr>
          </thead>
          <tbody>
            {data.grades.map((g) => (
              <tr key={g.gradeId} className={g.gradeStatus === '사용' ? '' : 'is-off'}>
                <td>{g.gradeLevel}</td>
                <td>
                  <b>{g.gradeName}</b>
                </td>
                <td>{g.gradeStatus}</td>
                <td className="num">
                  {g.evalMonths}개월 {won(g.upgradeAmount)} 이상
                </td>
                <td className="num">{g.pointRate}%</td>
                <td className="num">{g.discountRate}%</td>
                <td>{g.freeShippingYn === 'Y' ? '늘 무료' : '-'}</td>
                <td className="num">{n(g.memberCount)}명</td>
                <td className="small muted">
                  {when(g.updatedAt)} {g.updatedBy}
                </td>
                <td>
                  {canDo && (
                    <button
                      type="button"
                      className="link"
                      onClick={() => {
                        setEditId(g.gradeId)
                        setForm({ ...g })
                      }}
                    >
                      고치기
                    </button>
                  )}
                </td>
              </tr>
            ))}
          </tbody>
        </table>
      )}
      {canDo && !form && data && (
        <button type="button" className="line-btn" onClick={() => (setEditId(null), setForm(blankGrade(Math.max(0, ...data.grades.map((g) => g.gradeLevel)) + 1)))}>
          + 등급 추가
        </button>
      )}
      {form && (
        <form className="problem-form" onSubmit={submit}>
          <b className="wide">{editId == null ? '새 등급' : `${form.gradeName} 고치기`}</b>
          <label>
            이름
            <input value={form.gradeName} maxLength={30} onChange={(e) => setForm({ ...form, gradeName: e.target.value })} />
          </label>
          <label>
            상태
            <select value={form.gradeStatus} onChange={(e) => setForm({ ...form, gradeStatus: e.target.value as Grade['gradeStatus'] })}>
              <option>사용</option>
              <option>사용중지</option>
            </select>
          </label>
          <label>
            순서 (높을수록 좋은 등급)
            <input type="number" min={1} max={99} value={form.gradeLevel} onChange={num('gradeLevel')} />
          </label>
          <label>
            산정 기간 (개월)
            <input type="number" min={1} max={24} value={form.evalMonths} onChange={num('evalMonths')} />
          </label>
          <label>
            기준 금액 (원 이상)
            <input type="number" min={0} step={1000} value={form.upgradeAmount} onChange={num('upgradeAmount')} />
          </label>
          <label>
            적립률 (%)
            <input type="number" min={0} max={20} step={0.1} value={form.pointRate} onChange={num('pointRate')} />
          </label>
          <label>
            할인율 (%)
            <input type="number" min={0} max={50} step={0.1} value={form.discountRate} onChange={num('discountRate')} />
          </label>
          <label>
            무료배송
            <select value={form.freeShippingYn} onChange={(e) => setForm({ ...form, freeShippingYn: e.target.value as 'Y' | 'N' })}>
              <option value="N">아니오 (기준 금액 이상만)</option>
              <option value="Y">늘 무료</option>
            </select>
          </label>
          {editId != null && form.gradeStatus === '사용중지' && <p className="wide small muted">사용중지해도 지금 이 등급인 회원은 그대로이고, 오늘 밤 다시 계산할 때 맞는 등급으로 옮겨집니다.</p>}
          <button type="submit" disabled={r.busy || !form.gradeName.trim()}>
            {r.busy ? '저장 중…' : '저장'}
          </button>
          <button type="button" className="link" onClick={() => (setForm(null), setEditId(null))}>
            그만두기
          </button>
        </form>
      )}
    </>
  )
}

// ═════════ 약관

const STATUS_CLASS: Record<string, string> = { 시행중: 'ok', 시행예정: '', 작성중: 'muted', 종료: 'muted' }

/**
 * 약관 (메뉴 '회원'): 고칠 때마다 새 버전. 작성중 → 시행예정(시행일 전 고객에게 미리 알림) → 시행중 → 종료.
 * 시행된 버전은 고칠 수 없음 (누가 어느 버전에 동의했는지 남아야 해서).
 */
export function AdminTermsPage() {
  const [data, setData] = useState<{ rows: TermsRow[]; types: string[]; canDo: boolean } | null>(null)
  const [version, setVersion] = useState(0)
  const [open, setOpen] = useState<{ id: number | null; type: string; content: string; effective: string; status: string } | null>(null)
  const r = useRunner(() => setVersion((v) => v + 1))
  const { setError } = r

  useEffect(() => {
    fetchTermsList()
      .then((d) => (setData(d), setError(null)))
      .catch((e) => setError(msg(e)))
  }, [version, setError])

  async function openRow(t: TermsRow) {
    try {
      const f = await fetchTerms(t.termsId)
      setOpen({ id: t.termsId, type: t.termsType, content: f.termsContent ?? '', effective: f.effectiveDate.slice(0, 10), status: t.termsStatus })
    } catch (e) {
      setError(msg(e))
    }
  }

  async function submit(e: FormEvent) {
    e.preventDefault()
    if (!open) return
    const ok =
      open.id == null
        ? await r.run(() => addTerms(open.type, open.content, open.effective || null), `${open.type} 새 버전을 작성중으로 만들었습니다. '시행'을 누르기 전까지 고객에게 보이지 않습니다.`)
        : await r.run(() => saveTerms(open.id!, open.content, open.effective || null), '저장했습니다.')
    if (ok) setOpen(null)
  }

  const canDo = data?.canDo ?? false
  const editable = open && (open.id == null || open.status === '작성중') && canDo
  return (
    <>
      <h1 className="admin-title">약관</h1>
      <p className="muted small">
        고칠 때마다 새 버전으로 씁니다. 시행일을 미래로 하면 '시행예정'으로 고객 약관 화면에 미리 안내되고, 그날 0시에 자동으로 시행돼 앞 버전은 종료됩니다. 시행 전 알림(보통 7일 전, 불리한 변경은 30일 전)은 따로 보내 주세요.
      </p>
      {r.done && <p className="notice small">{r.done}</p>}
      {r.error && <p className="error">{r.error}</p>}
      {canDo && data && !open && (
        <div className="admin-search">
          {data.types.map((t) => (
            <button key={t} type="button" className="line-btn" onClick={() => setOpen({ id: null, type: t, content: '', effective: '', status: '작성중' })}>
              + {t} 새 버전
            </button>
          ))}
        </div>
      )}
      {open && (
        <form className="problem-form" onSubmit={submit}>
          <b className="wide">
            {open.type} {open.id == null ? '새 버전' : `#${open.id} (${open.status})`}
          </b>
          <label>
            시행일
            <input type="date" min={today()} value={open.effective} onChange={(e) => setOpen({ ...open, effective: e.target.value })} disabled={!editable} />
          </label>
          <label className="wide">
            내용
            <textarea rows={16} value={open.content} onChange={(e) => setOpen({ ...open, content: e.target.value })} disabled={!editable} />
          </label>
          {editable && (
            <button type="submit" disabled={r.busy || open.content.trim().length < 20}>
              {r.busy ? '저장 중…' : '저장 (작성중)'}
            </button>
          )}
          <button type="button" className="link" onClick={() => setOpen(null)}>
            닫기
          </button>
        </form>
      )}
      {data && (
        <table className="admin-table">
          <thead>
            <tr>
              <th>종류</th>
              <th>버전</th>
              <th>필수</th>
              <th>상태</th>
              <th>시행일</th>
              <th className="num">동의</th>
              <th className="num">글자</th>
              <th>고친 때</th>
              <th />
            </tr>
          </thead>
          <tbody>
            {data.rows.map((t) => (
              <tr key={t.termsId} className={t.termsStatus === '종료' ? 'is-off' : ''}>
                <td>{t.termsType}</td>
                <td>v{t.termsVersion}</td>
                <td>{t.requiredYn === 'Y' ? '필수' : '선택'}</td>
                <td className={STATUS_CLASS[t.termsStatus]}>{t.termsStatus}</td>
                <td>{day(t.effectiveDate)}</td>
                <td className="num">{n(t.agreementCount)}</td>
                <td className="num">{n(t.contentLength)}</td>
                <td className="small muted">
                  {when(t.updatedAt)} {t.updatedBy}
                </td>
                <td className="actions">
                  <button type="button" className="link" onClick={() => openRow(t)}>
                    {t.termsStatus === '작성중' && canDo ? '고치기' : '보기'}
                  </button>
                  {canDo && t.termsStatus === '작성중' && (
                    <>
                      {' · '}
                      <button
                        type="button"
                        className="link"
                        disabled={r.busy}
                        onClick={() => {
                          const d = prompt('시행일 (YYYY-MM-DD). 오늘이나 비우면 바로 시행합니다.', t.effectiveDate.slice(0, 10))
                          if (d == null) return
                          r.run(() => publishTerms(t.termsId, d.trim() || null), (x) => `${t.termsType} v${t.termsVersion}: ${(x as { status: string }).status}`)
                        }}
                      >
                        시행
                      </button>
                      {' · '}
                      <button type="button" className="link" disabled={r.busy} onClick={() => confirm(`${t.termsType} v${t.termsVersion}을 지웁니다.`) && r.run(() => deleteTerms(t.termsId), '지웠습니다.')}>
                        지우기
                      </button>
                    </>
                  )}
                  {canDo && t.termsStatus === '시행예정' && (
                    <>
                      {' · '}
                      <button type="button" className="link" disabled={r.busy} onClick={() => r.run(() => unpublishTerms(t.termsId), '작성중으로 되돌렸습니다.')}>
                        시행 거두기
                      </button>
                    </>
                  )}
                </td>
              </tr>
            ))}
          </tbody>
        </table>
      )}
    </>
  )
}

// ═════════ 배송비 정책

type BaseForm = {
  baseFee: string
  freeThreshold: string
  returnFee: string
  exchangeFee: string
  returnZipcode: string
  returnAddress: string
  returnReceiver: string
  returnPhone: string
  shippingGuide: string
  returnGuide: string
  appliedAt: string
}
type AreaForm = { policyType: '제주' | '도서산간'; zipcodeFrom: string; zipcodeTo: string; areaName: string; extraFee: string; extraReturnFee: string; appliedAt: string }
const s = (v: number | string | null | undefined) => (v == null ? '' : String(v))
const toBase = (p: Policy | null): BaseForm => ({
  baseFee: s(p?.baseFee),
  freeThreshold: s(p?.freeThreshold),
  returnFee: s(p?.returnFee),
  exchangeFee: s(p?.exchangeFee),
  returnZipcode: s(p?.returnZipcode),
  returnAddress: s(p?.returnAddress),
  returnReceiver: s(p?.returnReceiver),
  returnPhone: s(p?.returnPhone),
  shippingGuide: s(p?.shippingGuide),
  returnGuide: s(p?.returnGuide),
  appliedAt: '',
})
const policyText = (p: Policy) =>
  p.policyType === '기본'
    ? `배송비 ${won(p.baseFee ?? 0)} · ${won(p.freeThreshold ?? 0)} 이상 무료 · 반품 ${won(p.returnFee ?? 0)} · 교환 ${won(p.exchangeFee ?? 0)}`
    : `${p.areaName} ${p.zipcodeFrom}~${p.zipcodeTo} · +${won(p.extraFee ?? 0)} / 반품 +${won(p.extraReturnFee ?? 0)}${p.extraFee === 0 && p.extraReturnFee === 0 ? ' (멈춤)' : ''}`

/**
 * 배송비 정책 (메뉴 '배송'): 기본 배송비·무료배송 기준·반품/교환비·반품지 + 제주·도서산간 우편번호 구간별 추가 요금.
 * 고치면 새 행 (지난 주문이 그때 배송비로 계산된 기록이 남음). 적용 시작을 미래로 하면 예약.
 */
export function AdminShippingPage() {
  const [data, setData] = useState<ShippingView | null>(null)
  const [version, setVersion] = useState(0)
  const [base, setBase] = useState<BaseForm | null>(null)
  const [area, setArea] = useState<AreaForm | null>(null)
  const r = useRunner(() => setVersion((v) => v + 1))
  const { setError } = r

  useEffect(() => {
    fetchShipping()
      .then((d) => (setData(d), setError(null)))
      .catch((e) => setError(msg(e)))
  }, [version, setError])

  const nb = (v: string) => (v === '' ? null : Number(v))
  async function submitBase(e: FormEvent) {
    e.preventDefault()
    if (!base) return
    const body = {
      ...base,
      baseFee: nb(base.baseFee),
      freeThreshold: nb(base.freeThreshold),
      returnFee: nb(base.returnFee),
      exchangeFee: nb(base.exchangeFee),
      appliedAt: base.appliedAt ? `${base.appliedAt}:00` : null,
    } as unknown as Partial<Policy>
    if (await r.run(() => saveBase(body), base.appliedAt ? `${base.appliedAt.replace('T', ' ')}부터 적용하도록 예약했습니다.` : '새 배송비 정책을 바로 적용했습니다. 이미 받은 주문은 그때 배송비 그대로입니다.')) setBase(null)
  }
  async function submitArea(e: FormEvent) {
    e.preventDefault()
    if (!area) return
    const body = { ...area, extraFee: nb(area.extraFee), extraReturnFee: nb(area.extraReturnFee), appliedAt: area.appliedAt ? `${area.appliedAt}:00` : null } as unknown as Partial<Policy>
    if (await r.run(() => saveArea(body), `${area.areaName} 구간을 저장했습니다.`)) setArea(null)
  }

  const canDo = data?.canDo ?? false
  const b = data?.base
  const setB = (k: keyof BaseForm) => (e: { target: { value: string } }) => base && setBase({ ...base, [k]: e.target.value })
  const setA = (k: keyof AreaForm) => (e: { target: { value: string } }) => area && setArea({ ...area, [k]: e.target.value } as AreaForm)
  return (
    <>
      <h1 className="admin-title">배송비 정책</h1>
      <p className="muted small">
        바꾸면 지난 정책을 고치지 않고 새 정책을 넣습니다 (지난 주문이 그때 배송비로 계산된 것이 남아요). 적용 시작을 비우면 바로, 미래로 하면 예약. 고객 '배송 안내' 화면과 주문서에 바로 반영됩니다.
      </p>
      {r.done && <p className="notice small">{r.done}</p>}
      {r.error && <p className="error">{r.error}</p>}
      {data && (
        <>
          <h2 className="admin-sub">지금 기본 정책</h2>
          {b ? (
            <table className="notice-table">
              <tbody>
                <tr>
                  <th>배송비</th>
                  <td>
                    {won(b.baseFee ?? 0)} · {won(b.freeThreshold ?? 0)} 이상 무료 <span className="muted small">(제주·도서산간은 아래 추가 요금)</span>
                  </td>
                </tr>
                <tr>
                  <th>반품·교환비</th>
                  <td>
                    반품 {won(b.returnFee ?? 0)} (편도) · 교환 {won(b.exchangeFee ?? 0)} (왕복) <span className="muted small">고객 변심일 때만, 상품 문제면 무료</span>
                  </td>
                </tr>
                <tr>
                  <th>반품지</th>
                  <td>
                    ({b.returnZipcode}) {b.returnAddress} · {b.returnReceiver} · {b.returnPhone}
                  </td>
                </tr>
                <tr>
                  <th>배송 안내</th>
                  <td className="pre">{b.shippingGuide ?? <span className="muted">없음</span>}</td>
                </tr>
                <tr>
                  <th>반품 안내</th>
                  <td className="pre">{b.returnGuide ?? <span className="muted">없음</span>}</td>
                </tr>
                <tr>
                  <th>적용</th>
                  <td className="small muted">
                    {when(b.appliedAt)}부터 (#{b.shippingPolicyId}, {b.createdBy})
                  </td>
                </tr>
              </tbody>
            </table>
          ) : (
            <p className="error">적용 중인 기본 정책이 없습니다. 주문을 받을 수 없으니 넣어 주세요.</p>
          )}
          {canDo && !base && (
            <button type="button" className="line-btn" onClick={() => setBase(toBase(b ?? null))}>
              기본 정책 바꾸기
            </button>
          )}
          {base && (
            <form className="problem-form" onSubmit={submitBase}>
              <b className="wide">새 기본 정책</b>
              <label>
                기본 배송비 (원)
                <input type="number" min={0} value={base.baseFee} onChange={setB('baseFee')} />
              </label>
              <label>
                무료배송 기준 (원 이상)
                <input type="number" min={0} value={base.freeThreshold} onChange={setB('freeThreshold')} />
              </label>
              <label>
                반품비 (편도)
                <input type="number" min={0} value={base.returnFee} onChange={setB('returnFee')} />
              </label>
              <label>
                교환비 (왕복)
                <input type="number" min={0} value={base.exchangeFee} onChange={setB('exchangeFee')} />
              </label>
              <label>
                반품지 우편번호
                <input value={base.returnZipcode} maxLength={5} onChange={setB('returnZipcode')} />
              </label>
              <label className="wide">
                반품지 주소
                <input value={base.returnAddress} maxLength={200} onChange={setB('returnAddress')} />
              </label>
              <label>
                받는 곳
                <input value={base.returnReceiver} maxLength={50} onChange={setB('returnReceiver')} />
              </label>
              <label>
                연락처
                <input value={base.returnPhone} maxLength={20} onChange={setB('returnPhone')} />
              </label>
              <label className="wide">
                배송 안내 (고객에게 보임)
                <textarea rows={4} value={base.shippingGuide} maxLength={2000} onChange={setB('shippingGuide')} />
              </label>
              <label className="wide">
                반품 안내 (고객에게 보임)
                <textarea rows={4} value={base.returnGuide} maxLength={2000} onChange={setB('returnGuide')} />
              </label>
              <label>
                적용 시작 (비우면 바로)
                <input type="datetime-local" value={base.appliedAt} onChange={setB('appliedAt')} />
              </label>
              <button type="submit" disabled={r.busy}>
                {r.busy ? '저장 중…' : base.appliedAt ? '예약' : '바로 적용'}
              </button>
              <button type="button" className="link" onClick={() => setBase(null)}>
                그만두기
              </button>
            </form>
          )}

          <h2 className="admin-sub">제주·도서산간 추가 요금</h2>
          <p className="muted small">배송지 우편번호가 구간 안이면 배송비에 더합니다 (무료배송이어도 추가 요금은 받음). 반품·교환으로 회수할 때는 추가 반품비를 더합니다.</p>
          <table className="admin-table">
            <thead>
              <tr>
                <th>종류</th>
                <th>지역</th>
                <th>우편번호</th>
                <th className="num">추가 배송비</th>
                <th className="num">추가 반품비</th>
                <th>적용</th>
                <th />
              </tr>
            </thead>
            <tbody>
              {data.areas.map((p) => (
                <tr key={p.shippingPolicyId} className={p.extraFee === 0 && p.extraReturnFee === 0 ? 'is-off' : ''}>
                  <td>{p.policyType}</td>
                  <td>{p.areaName}</td>
                  <td>
                    {p.zipcodeFrom}~{p.zipcodeTo}
                  </td>
                  <td className="num">{won(p.extraFee ?? 0)}</td>
                  <td className="num">{won(p.extraReturnFee ?? 0)}</td>
                  <td className="small muted">{when(p.appliedAt)}부터</td>
                  <td className="actions">
                    {canDo && (
                      <>
                        <button
                          type="button"
                          className="link"
                          onClick={() =>
                            setArea({
                              policyType: p.policyType as AreaForm['policyType'],
                              zipcodeFrom: s(p.zipcodeFrom),
                              zipcodeTo: s(p.zipcodeTo),
                              areaName: s(p.areaName),
                              extraFee: s(p.extraFee),
                              extraReturnFee: s(p.extraReturnFee),
                              appliedAt: '',
                            })
                          }
                        >
                          고치기
                        </button>
                        {(p.extraFee ?? 0) + (p.extraReturnFee ?? 0) > 0 && (
                          <>
                            {' · '}
                            <button
                              type="button"
                              className="link"
                              disabled={r.busy}
                              onClick={() =>
                                confirm(`${p.areaName} ${p.zipcodeFrom}~${p.zipcodeTo}의 추가 요금을 멈춥니다 (0원).`) &&
                                r.run(
                                  () => saveArea({ policyType: p.policyType, zipcodeFrom: p.zipcodeFrom, zipcodeTo: p.zipcodeTo, areaName: p.areaName, extraFee: 0, extraReturnFee: 0 }),
                                  `${p.areaName} 추가 요금을 멈췄습니다.`,
                                )
                              }
                            >
                              멈추기
                            </button>
                          </>
                        )}
                      </>
                    )}
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
          {canDo && !area && (
            <button type="button" className="line-btn" onClick={() => setArea({ policyType: '도서산간', zipcodeFrom: '', zipcodeTo: '', areaName: '', extraFee: '', extraReturnFee: '', appliedAt: '' })}>
              + 구간 추가
            </button>
          )}
          {area && (
            <form className="problem-form" onSubmit={submitArea}>
              <b className="wide">제주·도서산간 구간 (같은 종류·시작 우편번호면 그 구간을 바꿈)</b>
              <label>
                종류
                <select value={area.policyType} onChange={setA('policyType')}>
                  <option>제주</option>
                  <option>도서산간</option>
                </select>
              </label>
              <label>
                지역 이름
                <input value={area.areaName} maxLength={100} onChange={setA('areaName')} placeholder="예: 울릉도" />
              </label>
              <label>
                우편번호 시작
                <input value={area.zipcodeFrom} maxLength={5} onChange={setA('zipcodeFrom')} />
              </label>
              <label>
                우편번호 끝
                <input value={area.zipcodeTo} maxLength={5} onChange={setA('zipcodeTo')} />
              </label>
              <label>
                추가 배송비 (원)
                <input type="number" min={0} value={area.extraFee} onChange={setA('extraFee')} />
              </label>
              <label>
                추가 반품비 (원)
                <input type="number" min={0} value={area.extraReturnFee} onChange={setA('extraReturnFee')} />
              </label>
              <label>
                적용 시작 (비우면 바로)
                <input type="datetime-local" value={area.appliedAt} onChange={setA('appliedAt')} />
              </label>
              <button type="submit" disabled={r.busy || !area.areaName || !area.zipcodeFrom || !area.zipcodeTo}>
                {r.busy ? '저장 중…' : '저장'}
              </button>
              <button type="button" className="link" onClick={() => setArea(null)}>
                그만두기
              </button>
            </form>
          )}

          {data.scheduled.length > 0 && (
            <>
              <h2 className="admin-sub">예약된 정책</h2>
              <table className="admin-table">
                <tbody>
                  {data.scheduled.map((p) => (
                    <tr key={p.shippingPolicyId}>
                      <td className="small">{when(p.appliedAt)}부터</td>
                      <td>{p.policyType}</td>
                      <td className="small">{policyText(p)}</td>
                      <td>
                        {canDo && (
                          <button type="button" className="link" disabled={r.busy} onClick={() => confirm('예약을 지웁니다.') && r.run(() => deleteScheduled(p.shippingPolicyId), '예약을 지웠습니다.')}>
                            예약 지우기
                          </button>
                        )}
                      </td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </>
          )}

          <details className="notice-box">
            <summary>지난 정책 {data.history.length}건</summary>
            <table className="admin-table">
              <tbody>
                {data.history.map((p) => (
                  <Fragment key={p.shippingPolicyId}>
                    <tr>
                      <td className="small">#{p.shippingPolicyId}</td>
                      <td className="small">{when(p.appliedAt)}부터</td>
                      <td>{p.policyType}</td>
                      <td className="small">{policyText(p)}</td>
                      <td className="small muted">{p.createdBy}</td>
                    </tr>
                  </Fragment>
                ))}
              </tbody>
            </table>
          </details>
        </>
      )}
    </>
  )
}
