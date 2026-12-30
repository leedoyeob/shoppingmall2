import { useEffect, useState, type FormEvent } from 'react'
import { Link, useParams, useSearchParams } from 'react-router-dom'
import {
  addProblemAction, cancelProblem, createProblem, fetchProblem, fetchProblems, fetchProblemTypes, isOpen, localToServer, resolveProblem,
  RESPONSIBLES, serverToLocal,
  type Problem, type ProblemDetail, type ProblemList, type ProblemTypes,
} from '../api/adminDelivery'
import type { Box } from '../api/orders'
import { until, when } from '../api/orders'
import { msg, n } from './adminFormat'
import { useAdmin } from './useAdmin'
import { Loading } from './adminKit'

const FILTERS = [
  ['open', '처리 안 끝남'],
  ['접수', '접수'],
  ['처리중', '처리중'],
  ['보류', '보류'],
  ['해결', '해결'],
  ['취소', '취소'],
  ['', '전체'],
] as const

const where = (p: Problem) => `상자 #${p.dispatchId}${p.productName ? ` · ${p.productName}${p.optionName ? ` (${p.optionName})` : ''}` : ''}`
/** 다음 기한: 관리자가 정한 시각, 없으면 아직 안 한 첫 필수 단계의 기한 */
const dueOf = (p: Problem) => p.nextActionAt ?? p.nextStepDueAt
const overdue = (p: Problem) => isOpen(p.status) && dueOf(p) != null && new Date(dueOf(p)!) < new Date()
/** 다음 할 일 칸: "SMS발송 · 12.22 15:45" (정한 시각이 있으면 시각만) */
function NextCell({ p }: { p: Problem }) {
  if (!isOpen(p.status)) return <>-</>
  if (p.nextActionAt) return <>{when(p.nextActionAt)}{overdue(p) && ' (지남)'}</>
  if (p.nextStep) return <><b>{p.nextStep}</b><br />{p.nextStepDueAt ? when(p.nextStepDueAt) : '기한 없음'}{overdue(p) && ' (지남)'}</>
  return <span className="muted">필수 단계 끝 · 해결 처리 대기</span>
}

/**
 * 배송 문제 목록 (메뉴 '배송'). 분실·파손·수취인 부재 같은 문제를 접수 → 처리 기록 → 해결/취소까지 따라감.
 * 접수는 주문 상세의 '배송 문제'에서 상자를 골라 함.
 */
export default function AdminDeliveryProblemsPage() {
  const [params, setParams] = useSearchParams()
  const status = params.get('status') ?? 'open'
  const q = params.get('q') ?? ''
  const [input, setInput] = useState(q)
  const [data, setData] = useState<ProblemList | null>(null)
  const [error, setError] = useState<string | null>(null)

  useEffect(() => {
    fetchProblems(status, q)
      .then((d) => {
        setData(d)
        setError(null)
      })
      .catch((e) => setError(msg(e)))
  }, [status, q])

  const go = (s: string, query: string) => {
    const next: Record<string, string> = {}
    if (s !== 'open') next.status = s
    if (query) next.q = query
    setParams(next)
  }
  const s = data?.summary

  return (
    <>
      <h1 className="admin-title">배송 문제</h1>
      <p className="muted small">
        분실·파손·수취인 부재 같은 문제를 끝까지 따라갑니다. 접수는 주문 상세의 &lsquo;배송 문제&rsquo;에서 상자를 골라서 합니다. 다시 보내기·환불은 주문 화면의 기존 기능으로 하고, 여기에는 한 일과 해결방법·책임을 남깁니다.
      </p>
      <div className="stat-grid">
        <button type="button" className={`stat noti-stat${status === 'open' ? ' on' : ''}`} onClick={() => go('open', q)}>
          <span className="stat-label">처리 안 끝남</span>
          <b className="stat-value">{n(s?.open)}</b>
          <span className="stat-sub">접수·처리중·보류</span>
        </button>
        <button type="button" className="stat noti-stat" onClick={() => go('open', q)}>
          <span className="stat-label">다음 할 일 기한 지남</span>
          <b className={`stat-value${(s?.overdue ?? 0) > 0 ? ' error' : ''}`}>{n(s?.overdue)}</b>
          <span className="stat-sub">목록 맨 위에</span>
        </button>
        <button type="button" className={`stat noti-stat${status === '보류' ? ' on' : ''}`} onClick={() => go('보류', q)}>
          <span className="stat-label">보류</span>
          <b className="stat-value">{n(s?.held)}</b>
          <span className="stat-sub">답 기다리는 중</span>
        </button>
      </div>
      <form
        className="admin-search"
        onSubmit={(e: FormEvent) => {
          e.preventDefault()
          go(status, input.trim())
        }}
      >
        <select value={status} onChange={(e) => go(e.target.value, q)} aria-label="상태">
          {FILTERS.map(([k, label]) => (
            <option key={k || 'all'} value={k}>
              {label}
            </option>
          ))}
        </select>
        <input value={input} onChange={(e) => setInput(e.target.value)} placeholder="주문번호 · 운송장번호" aria-label="배송 문제 찾기" />
        <button type="submit">찾기</button>
      </form>
      {error && <p className="error">{error}</p>}
      {!data ? (
        !error && <Loading />
      ) : data.rows.length === 0 ? (
        <p className="muted">배송 문제가 없습니다.</p>
      ) : (
        <ProblemTable rows={data.rows} />
      )}
    </>
  )
}

function ProblemTable({ rows, showOrder = true }: { rows: Problem[]; showOrder?: boolean }) {
  return (
    <table className="admin-table">
      <thead>
        <tr>
          <th>문제</th>
          {showOrder && <th>주문</th>}
          <th>어디</th>
          <th>생긴 때</th>
          <th>상태</th>
          <th>다음 할 일</th>
          <th>담당</th>
        </tr>
      </thead>
      <tbody>
        {rows.map((p) => (
          <tr key={p.problemId}>
            <td>
              <Link to={`/admin/delivery-problems/${p.problemId}`}>
                <b>{p.typeName}</b>
              </Link>
              <br />
              <span className="muted small">{p.category} · #{p.problemId}</span>
            </td>
            {showOrder && (
              <td>
                <Link to={`/admin/orders/${p.orderNo}`}>{p.orderNo}</Link>
              </td>
            )}
            <td className="small">
              {where(p)}
              <br />
              <span className="muted">
                {p.shipmentStatus}
                {p.trackingNo && ` · ${p.carrierName ?? ''} ${p.trackingNo}`}
              </span>
            </td>
            <td className="small">{when(p.occurredAt)}</td>
            <td>
              <span className={`admin-status${isOpen(p.status) ? '' : ' line'}`}>{p.status}</span>
              {p.resolutionType && <span className="muted small"> {p.resolutionType}</span>}
            </td>
            <td className={`small${overdue(p) ? ' error' : ''}`}><NextCell p={p} /></td>
            <td className="small">{p.adminName ?? p.adminId ?? '-'}</td>
          </tr>
        ))}
      </tbody>
    </table>
  )
}

/** 배송 문제 한 건: 처리단계(할 일·기한) · 기록 · 기록 더하기 · 해결 · 취소 */
export function AdminDeliveryProblemPage() {
  const id = Number(useParams().id)
  const { admin } = useAdmin()
  const canDo = admin?.menus.배송 === '처리'
  const [d, setD] = useState<ProblemDetail | null>(null)
  const [types, setTypes] = useState<ProblemTypes | null>(null)
  const [error, setError] = useState<string | null>(null)
  const [done, setDone] = useState<string | null>(null)
  const [version, setVersion] = useState(0)
  const [busy, setBusy] = useState(false)
  const [mode, setMode] = useState<'act' | 'resolve' | 'cancel'>('act')
  const [action, setAction] = useState('')
  const [content, setContent] = useState('')
  const [next, setNext] = useState('')
  const [resolution, setResolution] = useState('')
  const [responsible, setResponsible] = useState('')
  const [note, setNote] = useState('')
  const [reason, setReason] = useState('')

  useEffect(() => {
    fetchProblem(id)
      .then((r) => {
        setD(r)
        setNext(serverToLocal(r.problem.nextActionAt))
        setResponsible(r.problem.responsible ?? '')
        const todo = r.steps.find((s) => !s.done)
        setAction((a) => a || (todo?.actionType ?? '원인확인'))
      })
      .catch((e) => setError(msg(e)))
  }, [id, version])
  useEffect(() => {
    fetchProblemTypes().then(setTypes).catch(() => setTypes(null))
  }, [])

  async function run(work: () => Promise<unknown>, message: string) {
    setBusy(true)
    setError(null)
    setDone(null)
    try {
      await work()
      setDone(message)
      setContent('')
      setNote('')
      setReason('')
      setAction('')
      setVersion((v) => v + 1)
    } catch (e) {
      setError(msg(e))
    } finally {
      setBusy(false)
    }
  }

  if (!d) return error ? <p className="error">{error}</p> : <Loading />
  const p = d.problem
  const open = isOpen(p.status)
  const type = types?.types.find((t) => t.code === p.typeCode)

  return (
    <>
      <p className="small">
        <Link to="/admin/delivery-problems">← 배송 문제</Link>
      </p>
      <h1 className="admin-title">
        {p.typeName} <span className={`admin-status${open ? '' : ' line'}`}>{p.status}</span>
      </h1>
      {done && <p className="notice small">{done}</p>}
      {error && <p className="error">{error}</p>}
      <table className="notice-table">
        <tbody>
          <tr>
            <th>주문 · 상자</th>
            <td>
              <Link to={`/admin/orders/${p.orderNo}`}>{p.orderNo}</Link> · {where(p)} · {p.shipmentType} {p.shipmentStatus}
              {p.trackingNo && ` · ${p.carrierName ?? ''} ${p.trackingNo}`}
            </td>
          </tr>
          <tr>
            <th>종류</th>
            <td>
              {p.category} · {p.typeName}
              {type?.needsResend && <span className="muted small"> (보통 다시 보내야 하는 문제)</span>}
            </td>
          </tr>
          <tr>
            <th>내용</th>
            <td>{p.detail ?? <span className="muted">-</span>}</td>
          </tr>
          <tr>
            <th>생긴 때 · 담당</th>
            <td>
              {when(p.occurredAt)} · {p.adminName ?? p.adminId ?? '-'}
            </td>
          </tr>
          <tr>
            <th>책임</th>
            <td>{p.responsible ?? <span className="muted">정하지 않음</span>}</td>
          </tr>
          {open && (
            <tr>
              <th>다음 할 일 시각</th>
              <td className={overdue(p) ? 'error' : ''}><NextCell p={p} /></td>
            </tr>
          )}
          {p.status === '해결' && (
            <tr>
              <th>해결</th>
              <td>
                {p.resolutionType} · {when(p.resolvedAt)}
              </td>
            </tr>
          )}
          {p.status === '취소' && (
            <tr>
              <th>취소 이유</th>
              <td>{p.cancelReason}</td>
            </tr>
          )}
        </tbody>
      </table>

      <h2 className="sec-title">STEPS · 처리 단계</h2>
      {d.steps.length === 0 ? (
        <p className="muted small">이 종류는 정해 둔 처리 단계가 없습니다.</p>
      ) : (
        <ol className="problem-steps">
          {d.steps.map((s) => (
            <li key={s.stepNo} className={s.done ? 'is-done' : s.late ? 'is-late' : ''}>
              <b>{s.actionType}</b>
              {!s.required && <span className="muted small"> (필요하면)</span>}
              {s.guide && <span className="muted small"> · {s.guide}</span>}
              <span className="small">
                {' '}
                {s.done ? '✓ 함' : s.dueAt ? until(s.dueAt) : ''}
                {s.late && (s.done ? ' (늦게 함)' : ' (기한 지남)')}
              </span>
            </li>
          ))}
        </ol>
      )}

      {open && canDo && (
        <>
          <nav className="admin-tabs">
            {(
              [
                ['act', '한 일 기록'],
                ['resolve', '해결'],
                ['cancel', '잘못 접수 (취소)'],
              ] as const
            ).map(([k, label]) => (
              <button key={k} type="button" className={mode === k ? 'on' : ''} onClick={() => setMode(k)}>
                {label}
              </button>
            ))}
          </nav>
          {mode === 'act' && (
            <form
              className="problem-form"
              onSubmit={(e) => {
                e.preventDefault()
                run(() => addProblemAction(id, { actionType: action, content: content.trim(), nextActionAt: localToServer(next) }), `${action} 기록을 남겼습니다.`)
              }}
            >
              <label>
                한 일
                <select value={action} onChange={(e) => setAction(e.target.value)} disabled={busy}>
                  {(types?.actions ?? []).filter((a) => a !== '재개' || p.status === '보류').map((a) => (
                    <option key={a} value={a}>
                      {a}
                      {d.steps.some((s) => s.actionType === a && !s.done) ? ' ← 할 단계' : ''}
                    </option>
                  ))}
                </select>
              </label>
              <label className="wide">
                내용
                <textarea value={content} maxLength={500} rows={2} onChange={(e) => setContent(e.target.value)} disabled={busy} placeholder="예: 고객과 통화, 내일 오전 재배송 약속" />
              </label>
              <label>
                다음 할 일 시각 {action === '보류' ? '(꼭)' : '(비우면 없음)'}
                <input type="datetime-local" value={next} onChange={(e) => setNext(e.target.value)} disabled={busy} />
              </label>
              <button type="submit" disabled={busy || !action || !content.trim()}>
                {busy ? '저장 중…' : '기록'}
              </button>
              {action === '보류' && <p className="muted small wide">보류하면 상태가 &lsquo;보류&rsquo;가 되고, 다시 하려면 &lsquo;재개&rsquo;를 기록합니다.</p>}
            </form>
          )}
          {mode === 'resolve' && (
            <form
              className="problem-form"
              onSubmit={(e) => {
                e.preventDefault()
                run(() => resolveProblem(id, { resolutionType: resolution, responsible: responsible || null, note: note.trim() }), '해결로 닫았습니다.')
              }}
            >
              <label>
                해결방법
                <select value={resolution} onChange={(e) => setResolution(e.target.value)} disabled={busy}>
                  <option value="">고르기</option>
                  {(types?.resolutions ?? []).map((r) => (
                    <option key={r} value={r}>
                      {r}
                    </option>
                  ))}
                </select>
              </label>
              <label>
                책임 {resolution === '보상' ? '(꼭)' : ''}
                <select value={responsible} onChange={(e) => setResponsible(e.target.value)} disabled={busy}>
                  <option value="">정하지 않음</option>
                  {RESPONSIBLES.map((r) => (
                    <option key={r} value={r}>
                      {r}
                    </option>
                  ))}
                </select>
              </label>
              <label className="wide">
                남길 말 (선택)
                <textarea value={note} maxLength={500} rows={2} onChange={(e) => setNote(e.target.value)} disabled={busy} />
              </label>
              <button type="submit" disabled={busy || !resolution || (resolution === '보상' && !responsible)}>
                {busy ? '저장 중…' : '해결'}
              </button>
              <p className="muted small wide">해결하면 다시 열 수 없습니다. 같은 문제가 또 생기면 새로 접수하세요.</p>
            </form>
          )}
          {mode === 'cancel' && (
            <form
              className="problem-form"
              onSubmit={(e) => {
                e.preventDefault()
                run(() => cancelProblem(id, reason.trim()), '접수를 취소했습니다.')
              }}
            >
              <label className="wide">
                취소 이유
                <input value={reason} maxLength={500} onChange={(e) => setReason(e.target.value)} disabled={busy} placeholder="예: 같은 문제를 두 번 접수함" />
              </label>
              <button type="submit" disabled={busy || !reason.trim()}>
                {busy ? '저장 중…' : '취소'}
              </button>
            </form>
          )}
        </>
      )}

      <h2 className="sec-title">HISTORY · 기록</h2>
      <table className="admin-table">
        <thead>
          <tr>
            <th>때</th>
            <th>누가</th>
            <th>무엇</th>
            <th>내용</th>
          </tr>
        </thead>
        <tbody>
          {d.history.map((h, i) => (
            <tr key={i}>
              <td className="small">{when(h.occurredAt)}</td>
              <td className="small">{h.adminId ?? h.source}</td>
              <td className="small">
                {h.actionType === '상태변경' ? `${h.oldStatus ? `${h.oldStatus} → ` : ''}${h.newStatus}` : h.actionType}
              </td>
              <td className="small">{h.content ?? ''}</td>
            </tr>
          ))}
        </tbody>
      </table>
    </>
  )
}

/** 주문 상세 안: 이 주문의 배송 문제 + 접수 (상자 고르기 → 종류 → 상품 하나 문제면 상품) */
export function OrderProblems(props: { orderNo: string; boxes: Box[]; canDo: boolean }) {
  const { admin } = useAdmin()
  return admin?.menus.배송 ? <OrderProblemsInner {...props} /> : null
}

function OrderProblemsInner({ orderNo, boxes, canDo }: { orderNo: string; boxes: Box[]; canDo: boolean }) {
  const [rows, setRows] = useState<Problem[] | null>(null)
  const [types, setTypes] = useState<ProblemTypes | null>(null)
  const [version, setVersion] = useState(0)
  const [open, setOpen] = useState(false)
  const [boxId, setBoxId] = useState('')
  const [typeCode, setTypeCode] = useState('')
  const [itemId, setItemId] = useState('')
  const [detail, setDetail] = useState('')
  const [at, setAt] = useState('')
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const [done, setDone] = useState<string | null>(null)

  useEffect(() => {
    fetchProblems('', orderNo)
      .then((r) => setRows(r.rows))
      .catch((e) => setError(msg(e)))
  }, [orderNo, version])
  useEffect(() => {
    if (open && !types) fetchProblemTypes().then(setTypes).catch((e) => setError(msg(e)))
  }, [open, types])

  const usable = boxes.filter((b) => b.shipmentStatus !== '배송취소')
  if (rows === null && !error) return null
  if (usable.length === 0 && (rows?.length ?? 0) === 0) return null

  const box = usable.find((b) => String(b.dispatchId) === boxId)
  const sent = box != null && !['배송준비중', '배송보류', '배송대기'].includes(box.shipmentStatus)
  const choices = (types?.types ?? []).filter((t) => sent || t.beforeShip)
  const type = choices.find((t) => t.code === typeCode)

  async function submit(e: FormEvent) {
    e.preventDefault()
    if (!box || !type) return
    setBusy(true)
    setError(null)
    setDone(null)
    try {
      const r = await createProblem({
        dispatchId: box.dispatchId,
        dispatchItemId: type.scope === '상품' ? Number(itemId) : null,
        typeCode: type.code,
        detail: detail.trim(),
        occurredAt: localToServer(at),
      })
      setDone(`${type.name} 문제를 접수했습니다 (#${r.problemId}).`)
      setOpen(false)
      setTypeCode('')
      setItemId('')
      setDetail('')
      setAt('')
      setVersion((v) => v + 1)
    } catch (e2) {
      setError(msg(e2))
    } finally {
      setBusy(false)
    }
  }

  return (
    <>
      <h2 className="sec-title">
        PROBLEMS · 배송 문제
        {canDo && usable.length > 0 && !open && (
          <button
            type="button"
            className="small-btn line-btn"
            style={{ marginLeft: 12 }}
            onClick={() => {
              setOpen(true)
              setBoxId(usable.length === 1 ? String(usable[0].dispatchId) : '')
              setTypeCode('')
              setItemId('')
            }}
          >
            문제 접수
          </button>
        )}
      </h2>
      {done && <p className="notice small">{done}</p>}
      {error && <p className="error">{error}</p>}
      {open && (
        <form className="problem-form" onSubmit={submit}>
          <label>
            상자
            <select
              value={boxId}
              onChange={(e) => {
                setBoxId(e.target.value)
                setTypeCode('')
                setItemId('')
              }}
              disabled={busy}
            >
              <option value="">고르기</option>
              {usable.map((b) => (
                <option key={b.dispatchId} value={b.dispatchId}>
                  #{b.dispatchId} {b.shipmentType} · {b.shipmentStatus}
                  {b.trackingNo ? ` · ${b.trackingNo}` : ''}
                </option>
              ))}
            </select>
          </label>
          <label>
            종류
            <select value={typeCode} onChange={(e) => setTypeCode(e.target.value)} disabled={busy || !box}>
              <option value="">고르기</option>
              {choices.map((t) => (
                <option key={t.code} value={t.code}>
                  {t.category} · {t.name}
                  {t.scope === '상품' ? ' (상품 하나)' : ''}
                </option>
              ))}
            </select>
          </label>
          {type?.scope === '상품' && box && (
            <label>
              상품
              <select value={itemId} onChange={(e) => setItemId(e.target.value)} disabled={busy}>
                <option value="">고르기</option>
                {box.items.map((i) => (
                  <option key={i.dispatchItemId} value={i.dispatchItemId}>
                    {i.productName} {i.optionName} ×{i.quantity}
                  </option>
                ))}
              </select>
            </label>
          )}
          <label>
            생긴 때 (비우면 지금)
            <input type="datetime-local" value={at} onChange={(e) => setAt(e.target.value)} disabled={busy} />
          </label>
          <label className="wide">
            내용
            <textarea value={detail} maxLength={500} rows={2} onChange={(e) => setDetail(e.target.value)} disabled={busy} placeholder="자세한 상황 (고객 연락 내용, 택배사 답 등)" />
          </label>
          <button type="submit" disabled={busy || !box || !type || (type.scope === '상품' && !itemId)}>
            {busy ? '접수 중…' : '접수'}
          </button>
          <button type="button" className="link" onClick={() => setOpen(false)} disabled={busy}>
            닫기
          </button>
          {box && !sent && <p className="muted small wide">아직 보내기 전 상자라 보내기 전에도 생길 수 있는 문제(주소 오류 등)만 고를 수 있어요.</p>}
        </form>
      )}
      {rows && rows.length > 0 ? <ProblemTable rows={rows} showOrder={false} /> : !open && <p className="muted small">배송 문제가 없습니다.</p>}
    </>
  )
}
