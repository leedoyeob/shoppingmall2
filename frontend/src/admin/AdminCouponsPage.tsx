import { useEffect, useState, type FormEvent } from 'react'
import { useSearchParams } from 'react-router-dom'
import {
  benefit, COUPON_STATUSES, createCoupon, fetchCoupons, fetchGrades, issueCoupon, setCouponStatus,
  type Coupon, type CouponForm, type Grade, type Page,
} from '../api/adminMembers'
import { fetchCategories, type Category } from '../api/products'
import { when } from '../api/orders'
import { msg, n } from './adminFormat'
import { Pager } from './adminKit'
import { useAdmin } from './useAdmin'
import HiddenNote from './HiddenNote'

const today = () => new Date().toLocaleDateString('sv-SE')
const plus = (days: number) => new Date(Date.now() + days * 86400000).toLocaleDateString('sv-SE')

/** 쿠폰 (메뉴 '회원'): 목록 · 만들기(수동발급) · 아이디/등급으로 발급 · 발급중지/다시/종료 */
export function AdminCouponsPage() {
  const { admin } = useAdmin()
  const canDo = admin?.menus.회원 === '처리'
  const [params, setParams] = useSearchParams()
  const status = params.get('status') ?? ''
  const page = Number(params.get('page') ?? '1') || 1
  const all = params.get('all') === 'true'
  const [off, setOff] = useState(0)
  const [d, setD] = useState<Page<Coupon> | null>(null)
  const [version, setVersion] = useState(0)
  const [error, setError] = useState<string | null>(null)
  const [creating, setCreating] = useState(false)
  const [open, setOpen] = useState<number | null>(null)
  const [grades, setGrades] = useState<Grade[]>([])

  useEffect(() => {
    fetchGrades().then(setGrades).catch(() => setGrades([]))
  }, [])
  useEffect(() => {
    let stop = false
    // 전체 탭에서는 종료된 쿠폰을 접어 둠
    Promise.all([fetchCoupons(status, page, !status && !all), status ? 0 : fetchCoupons('종료', 1).then((p) => p.total)])
      .then(([p, ended]) => !stop && (setD(p), setOff(ended), setError(null)))
      .catch((e) => !stop && setError(msg(e)))
    return () => {
      stop = true
    }
  }, [status, page, all, version])

  const go = (o: { status?: string; page?: number; all?: boolean }) => {
    const next = { status, page: 1, all: o.status === undefined && all, ...o }
    setParams(Object.fromEntries(Object.entries(next).filter(([k, v]) => v !== '' && v !== false && !(k === 'page' && v === 1)).map(([k, v]) => [k, String(v)])))
  }
  const replace = (c: Coupon) => setD((p) => p && { ...p, rows: p.rows.map((r) => (r.couponId === c.couponId ? c : r)) })

  return (
    <>
      <h1 className="admin-title">
        쿠폰 <span className="muted small">{d && `${n(d.total)}종`}</span>
        {canDo && !creating && <button type="button" className="small-btn" onClick={() => setCreating(true)}>+ 쿠폰 만들기</button>}
      </h1>
      {creating && (
        <NewCoupon
          onCancel={() => setCreating(false)}
          onDone={(c) => { setCreating(false); setOpen(c.couponId); go({ status: '' }); setVersion((v) => v + 1) }}
        />
      )}
      <nav className="admin-tabs">
        {['', ...COUPON_STATUSES].map((s) => (
          <a key={s} href="#" className={s === status ? 'active' : ''} onClick={(e) => { e.preventDefault(); go({ status: s }) }}>{s || '전체'}</a>
        ))}
      </nav>
      {error && <p className="error">{error}</p>}
      {d && <HiddenNote what="종료된 쿠폰" count={off} all={all} onToggle={() => go({ all: !all })} />}
      {!d ? (
        !error && <p className="muted">불러오는 중…</p>
      ) : d.rows.length === 0 ? (
        <p className="empty">쿠폰이 없습니다.</p>
      ) : (
        <table className="admin-table">
          <thead>
            <tr>
              <th>쿠폰</th><th>혜택 · 대상</th><th>사용 기간</th><th>발급 기간</th><th className="num">발급</th><th className="num">사용</th><th>상태</th>
            </tr>
          </thead>
          <tbody>
            {d.rows.map((c) => (
              <CouponRows key={c.couponId} c={c} canDo={canDo} open={open === c.couponId} grades={grades}
                toggle={() => setOpen(open === c.couponId ? null : c.couponId)} onChange={replace} />
            ))}
          </tbody>
        </table>
      )}
      {d && <Pager page={d.page} pages={Math.max(1, Math.ceil(d.total / d.size))} go={(p) => go({ page: p })} />}
    </>
  )
}

function CouponRows({ c, canDo, open, toggle, onChange, grades }: {
  c: Coupon; canDo: boolean; open: boolean; toggle: () => void; onChange: (c: Coupon) => void; grades: Grade[]
}) {
  const [error, setError] = useState<string | null>(null)
  const [busy, setBusy] = useState(false)
  const status = async (to: string) => {
    if (to === '종료' && !confirm(`'${c.couponName}' 쿠폰을 끝낼까요? 다시 발급할 수 없습니다 (이미 받은 쿠폰은 만료일까지 쓸 수 있음).`)) return
    setBusy(true)
    setError(null)
    try {
      onChange(await setCouponStatus(c.couponId, to))
    } catch (e) {
      setError(msg(e))
    } finally {
      setBusy(false)
    }
  }
  const manual = c.manualIssueYn === 'Y'
  return (
    <>
      <tr className={c.couponStatus === '종료' ? 'is-off' : ''}>
        <td>
          {manual && canDo ? <button type="button" className="link" onClick={toggle}>{c.couponName}</button> : c.couponName}
          <div className="muted small">#{c.couponId} · {manual ? '관리자 발급' : `자동 (${c.autoIssueCondition ?? '-'})`}{c.stackableYn === 'N' && ' · 중복 불가'}</div>
        </td>
        <td className="small">{benefit(c)}<div className="muted">{c.targetType === '전체' ? '전체 상품' : `${c.targetType}: ${c.targetName ?? '-'}`}</div></td>
        <td className="small">{c.validityType === '발급후일수' ? `받고 ${c.validDaysAfterIssue}일` : `${when(c.validFrom, false)} ~ ${when(c.validTo, false)}`}</td>
        <td className="small">~ {when(c.issueEndAt, false)}<div className="muted">1인 {c.perMemberLimit}장{c.totalIssueLimit != null && ` · 총 ${n(c.totalIssueLimit)}장`}</div></td>
        <td className="num">{n(c.issuedCount)}</td>
        <td className="num">{n(c.usedCount)}<div className="muted small">{c.issuedCount > 0 ? `${Math.round((c.usedCount / c.issuedCount) * 100)}%` : ''}</div></td>
        <td>
          <span className={`admin-status${c.couponStatus === '발급중' ? '' : ' line'}`}>{c.couponStatus}</span>
          {canDo && c.couponStatus !== '종료' && (
            <div className="admin-inline">
              {c.couponStatus === '발급중' && <button type="button" className="line-btn" disabled={busy} onClick={() => status('발급중지')}>중지</button>}
              {c.couponStatus === '발급중지' && <button type="button" className="line-btn" disabled={busy} onClick={() => status('발급중')}>다시 발급</button>}
              <button type="button" className="line-btn" disabled={busy} onClick={() => status('종료')}>끝내기</button>
            </div>
          )}
          {error && <p className="error small">{error}</p>}
        </td>
      </tr>
      {open && (
        <tr>
          <td colSpan={7}>
            <IssueForm c={c} grades={grades} onIssued={onChange} />
          </td>
        </tr>
      )}
    </>
  )
}

function IssueForm({ c, grades, onIssued }: { c: Coupon; grades: Grade[]; onIssued: (c: Coupon) => void }) {
  const [mode, setMode] = useState<'ids' | 'grade'>('ids')
  const [ids, setIds] = useState('')
  const [gradeId, setGradeId] = useState('')
  const [key, setKey] = useState(() => crypto.randomUUID())
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const [result, setResult] = useState<string | null>(null)
  if (c.couponStatus !== '발급중') return <p className="muted small">발급중인 쿠폰만 줄 수 있습니다.</p>

  const submit = async (e: FormEvent) => {
    e.preventDefault()
    const g = grades.find((x) => String(x.gradeId) === gradeId)
    if (mode === 'grade' && !confirm(`${g?.gradeName} 등급 정상 회원 모두(최대 1,000명)에게 '${c.couponName}'을 줄까요?`)) return
    setBusy(true)
    setError(null)
    setResult(null)
    try {
      const r = await issueCoupon(c.couponId, mode === 'ids' ? { loginIds: ids, requestKey: key } : { gradeId: Number(gradeId), requestKey: key })
      setResult(
        `${n(r.issued)}명에게 줬습니다.` +
          (r.skipped.length ? ` 이미 받은 회원 ${r.skipped.length}명은 건너뜀 (${r.skipped.slice(0, 5).join(', ')}${r.skipped.length > 5 ? ' …' : ''}).` : '') +
          (r.notFound.length ? ` 없거나 정상이 아닌 아이디: ${r.notFound.join(', ')}.` : ''),
      )
      onIssued(r.coupon)
      setIds('')
      setKey(crypto.randomUUID())
    } catch (e) {
      setError(msg(e))
    } finally {
      setBusy(false)
    }
  }
  return (
    <form className="coupon-issue" onSubmit={submit}>
      <div className="admin-inline">
        <b className="small">쿠폰 주기</b>
        <label className="small"><input type="radio" checked={mode === 'ids'} onChange={() => setMode('ids')} /> 아이디로</label>
        <label className="small"><input type="radio" checked={mode === 'grade'} onChange={() => setMode('grade')} /> 등급 전체</label>
      </div>
      {mode === 'ids' ? (
        <textarea rows={3} value={ids} onChange={(e) => setIds(e.target.value)} placeholder="회원 아이디 (쉼표·띄어쓰기·줄바꿈으로 여러 명, 최대 1,000명)" aria-label="회원 아이디" />
      ) : (
        <select value={gradeId} onChange={(e) => setGradeId(e.target.value)} aria-label="등급">
          <option value="">등급 고르기</option>
          {grades.map((g) => <option key={g.gradeId} value={g.gradeId}>{g.gradeName} ({n(g.memberCount)}명)</option>)}
        </select>
      )}
      <div className="admin-inline">
        <button type="submit" disabled={busy || (mode === 'ids' ? !ids.trim() : !gradeId)}>{busy ? '주는 중…' : '주기'}</button>
        <span className="muted small">회원당 {c.perMemberLimit}장까지 · 이미 받은 회원은 건너뜀{c.totalIssueLimit != null && ` · 남은 ${n(c.totalIssueLimit - c.issuedCount)}장`}</span>
      </div>
      {result && <p className="notice small">{result}</p>}
      {error && <p className="error small">{error}</p>}
    </form>
  )
}

const EMPTY: CouponForm = {
  couponName: '', discountType: '정액', discountValue: null, minOrderAmount: null, maxDiscountAmount: null, targetType: '전체',
  targetCategoryId: null, targetProductId: null, stackable: true, validityType: '발급후일수', validDays: 30, validFrom: null, validTo: null,
  issueEnd: null, perMemberLimit: 1, totalIssueLimit: null,
}

function NewCoupon({ onCancel, onDone }: { onCancel: () => void; onDone: (c: Coupon) => void }) {
  const [f, setF] = useState<CouponForm>({ ...EMPTY, issueEnd: plus(30), validFrom: today(), validTo: plus(60) })
  const [cats, setCats] = useState<Category[]>([])
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<string | null>(null)
  useEffect(() => {
    fetchCategories().then(setCats).catch(() => setCats([]))
  }, [])
  const set = <K extends keyof CouponForm>(k: K, v: CouponForm[K]) => setF((p) => ({ ...p, [k]: v }))
  const num = (s: string) => (s === '' ? null : Number(s))
  const rate = f.discountType === '정률'

  const submit = async (e: FormEvent) => {
    e.preventDefault()
    setBusy(true)
    setError(null)
    try {
      onDone(await createCoupon({
        ...f,
        maxDiscountAmount: rate ? f.maxDiscountAmount : null,
        targetCategoryId: f.targetType === '카테고리' ? f.targetCategoryId : null,
        targetProductId: f.targetType === '상품' ? f.targetProductId : null,
        validDays: f.validityType === '발급후일수' ? f.validDays : null,
        validFrom: f.validityType === '고정기간' ? f.validFrom : null,
        validTo: f.validityType === '고정기간' ? f.validTo : null,
      }))
    } catch (e) {
      setError(msg(e))
    } finally {
      setBusy(false)
    }
  }
  return (
    <form className="form admin-form admin-section" onSubmit={submit}>
      <h2>새 쿠폰 — 만들면 바로 '발급중', 아래 목록에서 회원에게 줍니다</h2>
      <div className="grid3">
        <label>쿠폰 이름<input value={f.couponName} onChange={(e) => set('couponName', e.target.value)} maxLength={100} required placeholder="예) 겨울 감사 3,000원" /></label>
        <label>할인 방식
          <select value={f.discountType} onChange={(e) => set('discountType', e.target.value as CouponForm['discountType'])}>
            <option value="정액">정액 (원)</option><option value="정률">정률 (%)</option>
          </select>
        </label>
        <label>{rate ? '할인율 (1~90%)' : '할인 금액 (원)'}<input type="number" min={1} value={f.discountValue ?? ''} onChange={(e) => set('discountValue', num(e.target.value))} required /></label>
      </div>
      <div className="grid3">
        <label>최소 주문 금액 (원)<input type="number" min={0} value={f.minOrderAmount ?? ''} onChange={(e) => set('minOrderAmount', num(e.target.value))} placeholder="없으면 비움" /></label>
        {rate ? (
          <label>최대 할인 금액 (원)<input type="number" min={100} value={f.maxDiscountAmount ?? ''} onChange={(e) => set('maxDiscountAmount', num(e.target.value))} placeholder="없으면 비움" /></label>
        ) : <span />}
        <label className="check"><input type="checkbox" checked={f.stackable} onChange={(e) => set('stackable', e.target.checked)} /> 다른 쿠폰과 함께 쓸 수 있음</label>
      </div>
      <div className="grid3">
        <label>적용 대상
          <select value={f.targetType} onChange={(e) => set('targetType', e.target.value as CouponForm['targetType'])}>
            <option value="전체">전체 상품</option><option value="카테고리">카테고리</option><option value="상품">상품 하나</option>
          </select>
        </label>
        {f.targetType === '카테고리' && (
          <label>카테고리
            <select value={f.targetCategoryId ?? ''} onChange={(e) => set('targetCategoryId', num(e.target.value))} required>
              <option value="">고르기</option>
              {cats.map((c) => <option key={c.categoryId} value={c.categoryId}>{c.depth > 1 ? '　└ ' : ''}{c.categoryName}</option>)}
            </select>
          </label>
        )}
        {f.targetType === '상품' && (
          <label>상품번호<input type="number" min={1} value={f.targetProductId ?? ''} onChange={(e) => set('targetProductId', num(e.target.value))} required placeholder="상품 관리의 번호" /></label>
        )}
      </div>
      <div className="grid3">
        <label>사용 기간
          <select value={f.validityType} onChange={(e) => set('validityType', e.target.value as CouponForm['validityType'])}>
            <option value="발급후일수">받은 날부터 며칠</option><option value="고정기간">정한 기간</option>
          </select>
        </label>
        {f.validityType === '발급후일수' ? (
          <label>받고 며칠 (1~365)<input type="number" min={1} max={365} value={f.validDays ?? ''} onChange={(e) => set('validDays', num(e.target.value))} required /></label>
        ) : (
          <>
            <label>사용 시작<input type="date" value={f.validFrom ?? ''} onChange={(e) => set('validFrom', e.target.value)} required /></label>
            <label>사용 끝<input type="date" value={f.validTo ?? ''} onChange={(e) => set('validTo', e.target.value)} required /></label>
          </>
        )}
      </div>
      <div className="grid3">
        <label>발급 끝나는 날<input type="date" value={f.issueEnd ?? ''} min={plus(1)} onChange={(e) => set('issueEnd', e.target.value)} required /></label>
        <label>회원당 장수 (1~10)<input type="number" min={1} max={10} value={f.perMemberLimit ?? ''} onChange={(e) => set('perMemberLimit', num(e.target.value))} required /></label>
        <label>전체 발급 한도 (장)<input type="number" min={1} value={f.totalIssueLimit ?? ''} onChange={(e) => set('totalIssueLimit', num(e.target.value))} placeholder="없으면 비움" /></label>
      </div>
      {f.discountValue != null && f.discountValue > 0 && (
        <p className="muted small">미리보기: <b>{f.couponName || '(이름)'}</b> — {benefit({ discountType: f.discountType, discountValue: f.discountValue, minOrderAmount: f.minOrderAmount ?? 0, maxDiscountAmount: rate ? f.maxDiscountAmount : null })}</p>
      )}
      {error && <p className="error">{error}</p>}
      <div className="admin-inline">
        <button type="submit" disabled={busy}>{busy ? '만드는 중…' : '만들기'}</button>
        <button type="button" className="line-btn" onClick={onCancel}>닫기</button>
      </div>
    </form>
  )
}
