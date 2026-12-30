import { Fragment, useEffect, useState, type FormEvent } from 'react'
import { Link, useSearchParams } from 'react-router-dom'
import { addCost, cancelCost, fetchCost, fetchCosts, updateCost, type Cost, type CostHistory, type CostList } from '../api/adminCosts'
import { when } from '../api/orders'
import { msg, n, won } from './adminFormat'
import { useAdmin } from './useAdmin'
import HiddenNote from './HiddenNote'
import { Loading } from './adminKit'

const ymd = (d: Date) => `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`
const today = () => ymd(new Date())
const monthStart = () => today().slice(0, 8) + '01'
const day = (s: string | null) => (s ? s.slice(0, 10).replaceAll('-', '.') : '')

type Form = { costDate: string; costType: string; amount: string; memo: string; reason: string }
const blank = (): Form => ({ costDate: today(), costType: '', amount: '', memo: '', reason: '' })

/**
 * 비용관리 (메뉴 '비용관리'): 택배운임·포장재·광고비·인건비·임대료·기타.
 * 대시보드 손익의 '기타비용'이 여기서 넣은 금액 (취소한 비용은 빠짐). 지우지 않고 고치기·취소는 이유와 함께 기록에 남음.
 */
export default function AdminCostsPage() {
  const { admin } = useAdmin()
  const canDo = admin?.menus.비용관리 === '처리'
  const [params, setParams] = useSearchParams()
  const from = params.get('from') ?? monthStart()
  const to = params.get('to') ?? today()
  const type = params.get('type') ?? ''
  const status = params.get('status') ?? ''
  const [data, setData] = useState<CostList | null>(null)
  const [error, setError] = useState<string | null>(null)
  const [done, setDone] = useState<string | null>(null)
  const [version, setVersion] = useState(0)
  const [form, setForm] = useState<Form>(blank)
  const [editing, setEditing] = useState<number | null>(null)
  const [busy, setBusy] = useState(false)
  const [all, setAll] = useState(false)
  const [openId, setOpenId] = useState<number | null>(null)

  useEffect(() => {
    fetchCosts({ from, to, type, status })
      .then((d) => {
        setData(d)
        setError(null)
      })
      .catch((e) => setError(msg(e)))
  }, [from, to, type, status, version])

  // 취소한 비용은 접어 둠 (합계에는 원래 안 들어감). 상태를 고르면 고른 대로 보임
  const live = (data?.rows ?? []).filter((c) => c.status !== '취소')
  const shown = status || all ? (data?.rows ?? []) : live
  const canceled = status ? 0 : (data?.rows.length ?? 0) - live.length

  const go = (o: Record<string, string>) => {
    const next = { from, to, type, status, ...o }
    setParams(Object.fromEntries(Object.entries(next).filter(([k, v]) => v !== '' && !(k === 'from' && v === monthStart()) && !(k === 'to' && v === today()))))
  }
  const set = (k: keyof Form) => (e: { target: { value: string } }) => setForm({ ...form, [k]: e.target.value })

  async function run(work: () => Promise<unknown>, message: string) {
    setBusy(true)
    setError(null)
    setDone(null)
    try {
      await work()
      setDone(`${message} 대시보드 손익에는 통계를 새로 고치면 반영됩니다.`)
      setForm(blank())
      setEditing(null)
      setOpenId(null)
      setVersion((v) => v + 1)
    } catch (e) {
      setError(msg(e))
    } finally {
      setBusy(false)
    }
  }

  function submit(e: FormEvent) {
    e.preventDefault()
    const body = { costDate: form.costDate, costType: form.costType, amount: Number(form.amount), memo: form.memo.trim(), reason: form.reason.trim() }
    if (editing == null) run(() => addCost(body), `${form.costType} ${won(body.amount)}을 넣었습니다.`)
    else run(() => updateCost(editing, body), `비용 #${editing}을 고쳤습니다.`)
  }

  function edit(c: Cost) {
    setEditing(c.costId)
    setForm({ costDate: c.costDate, costType: c.costType, amount: String(c.amount), memo: c.memo ?? '', reason: '' })
    setDone(null)
    window.scrollTo({ top: 0, behavior: 'smooth' })
  }

  function cancel(c: Cost) {
    const reason = prompt(`${day(c.costDate)} ${c.costType} ${won(c.amount)}을 취소합니다. 이유를 적어 주세요.`)
    if (reason == null) return
    run(() => cancelCost(c.costId, reason.trim()), `비용 #${c.costId}을 취소했습니다.`)
  }

  return (
    <>
      <h1 className="admin-title">비용</h1>
      <p className="muted small">
        상품 원가 말고 든 돈을 쓴 날짜로 넣습니다. 대시보드 손익의 이익 = 순매출 − 상품원가 − 여기 비용(취소한 것 빼고). 지우지 않고, 고치거나 취소하면 이유와 바뀌기 전 값이 기록에 남아요.
      </p>

      {canDo && (
        <form className="problem-form" onSubmit={submit}>
          <b className="wide">{editing == null ? '비용 넣기' : `비용 #${editing} 고치기`}</b>
          <label>
            쓴 날
            <input type="date" value={form.costDate} max={today()} onChange={set('costDate')} disabled={busy} />
          </label>
          <label>
            종류
            <select value={form.costType} onChange={set('costType')} disabled={busy}>
              <option value="">고르기</option>
              {(data?.types ?? []).map((t) => (
                <option key={t} value={t}>
                  {t}
                </option>
              ))}
            </select>
          </label>
          <label>
            금액 (원)
            <input type="number" min={1} step={1} value={form.amount} onChange={set('amount')} disabled={busy} />
          </label>
          <label className="wide">
            내용
            <input value={form.memo} maxLength={200} onChange={set('memo')} disabled={busy} placeholder="예: 12월 1주 네이버 검색광고" />
          </label>
          {editing != null && (
            <label className="wide">
              고치는 이유 (꼭)
              <input value={form.reason} maxLength={500} onChange={set('reason')} disabled={busy} placeholder="예: 영수증 금액 다시 확인" />
            </label>
          )}
          <button type="submit" disabled={busy || !form.costDate || !form.costType || !(Number(form.amount) >= 1) || (editing != null && !form.reason.trim())}>
            {busy ? '저장 중…' : editing == null ? '넣기' : '고치기'}
          </button>
          {editing != null && (
            <button
              type="button"
              className="link"
              onClick={() => {
                setEditing(null)
                setForm(blank())
              }}
              disabled={busy}
            >
              그만 고치기
            </button>
          )}
        </form>
      )}
      {done && <p className="notice small">{done}</p>}
      {error && <p className="error">{error}</p>}

      <form className="admin-search" onSubmit={(e) => e.preventDefault()}>
        <input type="date" value={from} max={to} onChange={(e) => e.target.value && go({ from: e.target.value })} aria-label="시작일" style={{ flex: 'none' }} />
        <span className="muted">~</span>
        <input type="date" value={to} min={from} onChange={(e) => e.target.value && go({ to: e.target.value })} aria-label="끝일" style={{ flex: 'none' }} />
        <select value={type} onChange={(e) => go({ type: e.target.value })} aria-label="종류">
          <option value="">종류 전체</option>
          {(data?.types ?? []).map((t) => (
            <option key={t} value={t}>
              {t}
            </option>
          ))}
        </select>
        <select value={status} onChange={(e) => go({ status: e.target.value })} aria-label="상태">
          <option value="">정상·취소</option>
          <option value="정상">정상</option>
          <option value="취소">취소</option>
        </select>
      </form>

      {data && (
        <div className="stat-grid">
          <div className="stat is-hero">
            <span className="stat-label">기간 비용 (취소 빼고)</span>
            <b className="stat-value">{won(data.total)}</b>
            <span className="stat-sub">
              {day(data.from)} ~ {day(data.to)}
            </span>
          </div>
          {data.byType.map((t) => (
            <button key={t.costType} type="button" className={`stat noti-stat${type === t.costType ? ' on' : ''}`} onClick={() => go({ type: type === t.costType ? '' : t.costType })}>
              <span className="stat-label">{t.costType}</span>
              <b className="stat-value">{won(t.amount)}</b>
              <span className="stat-sub">{n(t.count)}건</span>
            </button>
          ))}
        </div>
      )}

      <HiddenNote what="취소한 비용" count={canceled} all={all} onToggle={() => setAll(!all)} />
      {!data ? (
        !error && <Loading />
      ) : shown.length === 0 ? (
        <p className="muted">이 기간에 넣은 비용이 없습니다.</p>
      ) : (
        <table className="admin-table">
          <thead>
            <tr>
              <th>쓴 날</th>
              <th>종류</th>
              <th className="num">금액</th>
              <th>내용</th>
              <th>넣은 사람</th>
              <th>상태</th>
              <th />
            </tr>
          </thead>
          <tbody>
            {shown.map((c) => (
              <Fragment key={c.costId}>
                <tr className={c.status === '취소' ? 'is-off' : ''}>
                  <td>{day(c.costDate)}</td>
                  <td>{c.costType}</td>
                  <td className="num">{c.status === '취소' ? <s>{won(c.amount)}</s> : won(c.amount)}</td>
                  <td className="small">{c.memo ?? ''}</td>
                  <td className="small">{c.adminName ?? c.adminId}</td>
                  <td className="small">
                    {c.status}
                    {c.status === '취소' && <span className="muted"> · {c.cancelReason}</span>}
                  </td>
                  <td className="small">
                    <button type="button" className="link" onClick={() => setOpenId(openId === c.costId ? null : c.costId)}>
                      기록
                    </button>
                    {canDo && c.status === '정상' && (
                      <>
                        {' · '}
                        <button type="button" className="link" onClick={() => edit(c)} disabled={busy}>
                          고치기
                        </button>
                        {' · '}
                        <button type="button" className="link" onClick={() => cancel(c)} disabled={busy}>
                          취소
                        </button>
                      </>
                    )}
                  </td>
                </tr>
                {openId === c.costId && (
                  <tr>
                    <td colSpan={7}>
                      <CostLog id={c.costId} />
                    </td>
                  </tr>
                )}
              </Fragment>
            ))}
          </tbody>
        </table>
      )}
      <p className="muted small">
        손익은 <Link to="/admin/dashboard">대시보드</Link>에서 봅니다 (통계는 자동으로 새로 고치고, 바로 보려면 대시보드의 &lsquo;지금 새로 고침&rsquo;).
      </p>
    </>
  )
}

function CostLog({ id }: { id: number }) {
  const [rows, setRows] = useState<CostHistory[] | null>(null)
  const [error, setError] = useState<string | null>(null)
  useEffect(() => {
    fetchCost(id)
      .then((r) => setRows(r.history))
      .catch((e) => setError(msg(e)))
  }, [id])
  if (!rows) return <p className="muted small">{error ?? '불러오는 중…'}</p>
  const v = (d: string | null, t: string | null, a: number | null, m: string | null) =>
    d == null ? '' : `${day(d)} ${t} ${a == null ? '' : won(a)}${m ? ` · ${m}` : ''}`
  return (
    <ul className="cost-log">
      {rows.map((h, i) => (
        <li key={i}>
          <span className="muted">{when(h.changedAt)}</span> <b>{h.changeType}</b> {h.changeAdminId}
          {h.changeType === '등록' && ` · ${v(h.afterCostDate, h.afterCostType, h.afterAmount, h.afterMemo)}`}
          {h.changeType === '수정' && ` · ${v(h.beforeCostDate, h.beforeCostType, h.beforeAmount, h.beforeMemo)} → ${v(h.afterCostDate, h.afterCostType, h.afterAmount, h.afterMemo)}`}
          {h.changeReason && <span className="muted"> (이유: {h.changeReason})</span>}
        </li>
      ))}
    </ul>
  )
}
