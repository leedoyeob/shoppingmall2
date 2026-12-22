import { useEffect, useState, type FormEvent } from 'react'
import { Link, NavLink, useNavigate, useParams, useSearchParams } from 'react-router-dom'
import { when } from '../api/orders'
import {
  addReceiptLine,
  adjustLine,
  arriveLine,
  cancelCountLine,
  cancelReceipt,
  cancelReceiptLine,
  cancelStocktake,
  completeStocktake,
  countLine,
  createReceipt,
  createStocktake,
  fetchMoves,
  fetchNonsale,
  fetchNonsaleHistory,
  fetchReceipt,
  fetchReceipts,
  fetchStock,
  fetchStocktake,
  fetchStocktakes,
  pagesOf,
  quarantine,
  resolveNonsale,
  type LineReq,
  type NonsaleHistory,
  type NonsaleRow,
  type ReceiptLine,
  type StockRow,
} from '../api/adminProducts'
import { msg, n } from './adminFormat'
import { OptionPicker, Pager } from './adminKit'
import { useAdmin } from './useAdmin'

/** 재고 화면 공통 탭 */
function StockTabs() {
  return (
    <>
      <h1 className="admin-title">재고</h1>
      <nav className="admin-tabs">
        <NavLink to="/admin/stock" end>
          재고 현황
        </NavLink>
        <NavLink to="/admin/receipts">입고</NavLink>
        <NavLink to="/admin/nonsale">비판매재고</NavLink>
        <NavLink to="/admin/stocktakes">실사</NavLink>
      </nav>
    </>
  )
}

const useCanDo = () => useAdmin().admin?.menus.상품 === '처리'
const optName = (o: { colorName: string; sizeName: string }) => `${o.colorName}/${o.sizeName}`

/** 불러오기 공통: key가 바뀌거나 reload하면 다시 */
function useLoad<T>(key: string, load: () => Promise<T>) {
  const [data, setData] = useState<{ key: string; v: T } | null>(null)
  const [error, setError] = useState<string | null>(null)
  const [version, setVersion] = useState(0)
  useEffect(() => {
    let stop = false
    load()
      .then((v) => !stop && (setData({ key, v }), setError(null)))
      .catch((e) => !stop && setError(msg(e)))
    return () => {
      stop = true
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [key, version])
  return { data: data?.key === key ? data.v : null, error, reload: () => setVersion((x) => x + 1) }
}

/** 버튼 하나 처리 공통: 바쁨·오류 */
function useRun(onDone: () => void) {
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<string | null>(null)
  async function run(job: () => Promise<unknown>) {
    setBusy(true)
    setError(null)
    try {
      await job()
      onDone()
      return true
    } catch (e) {
      setError(msg(e))
      return false
    } finally {
      setBusy(false)
    }
  }
  return { busy, error, run }
}

// ── 재고 현황 ──

export function AdminStockPage() {
  const [params, setParams] = useSearchParams()
  const q = params.get('q') ?? ''
  const low = params.get('low') === 'true'
  const page = Number(params.get('page') ?? '1') || 1
  const { data, error } = useLoad(`${q}|${low}|${page}`, () => fetchStock(q, low, page))
  const [input, setInput] = useState(q)
  const go = (nq: string, nl: boolean, p = 1) => setParams({ ...(nq ? { q: nq } : {}), ...(nl ? { low: 'true' } : {}), ...(p > 1 ? { page: String(p) } : {}) })
  const search = (e: FormEvent) => {
    e.preventDefault()
    go(input.trim(), low)
  }
  return (
    <>
      <StockTabs />
      <form className="admin-search" onSubmit={search}>
        <input value={input} onChange={(e) => setInput(e.target.value)} placeholder="상품코드 · 옵션코드 · 상품 이름" aria-label="옵션 찾기" />
        <button type="submit">찾기</button>
        <label className="check small">
          <input type="checkbox" checked={low} onChange={(e) => go(q, e.target.checked)} /> 안전재고 이하만
        </label>
      </form>
      <p className="muted small">
        재고 = 지금 팔 수 있는 수. 선반 위 수 = 재고 + 안 나간 수(결제됐지만 아직 출고 안 됨). 안전재고 이하가 위로 옵니다.
      </p>
      {error && <p className="error">{error}</p>}
      {!data ? (
        !error && <p className="muted">불러오는 중…</p>
      ) : data.rows.length === 0 ? (
        <p className="empty">옵션이 없습니다.</p>
      ) : (
        <>
          <StockTable rows={data.rows} />
          <Pager page={page} pages={pagesOf(data)} go={(p) => go(q, low, p)} />
        </>
      )}
    </>
  )
}

function StockTable({ rows }: { rows: StockRow[] }) {
  return (
    <table className="admin-table">
      <thead>
        <tr>
          <th>옵션</th>
          <th>상품</th>
          <th>상태</th>
          <th className="num">재고</th>
          <th className="num">안전재고</th>
          <th className="num">안 나간 수</th>
          <th className="num">비판매</th>
          <th className="num">입고 예정</th>
        </tr>
      </thead>
      <tbody>
        {rows.map((o) => {
          const low = o.optionStatus !== '숨김' && o.stockQty <= o.safetyStock
          return (
            <tr key={`${o.productId}-${o.optionSeq}`} className={o.optionStatus === '숨김' || o.productStatus === '판매중지' ? 'is-off' : ''}>
              <td>
                <Link to={`/admin/stock/${o.productId}/${o.optionSeq}`} className="underline">
                  {o.optionCode}
                </Link>
                <div className="muted small">{optName(o)}</div>
              </td>
              <td>
                <Link to={`/admin/products/${o.productId}`}>{o.productName}</Link>
              </td>
              <td className="small">
                {/* 상품을 직접 '품절'로 둔 것(재고가 있어도 못 삼)과 옵션 재고가 0이라 품절인 것을 나눠 보여 줌 */}
                {o.productStatus === '품절' && o.stockQty > 0 ? (
                  <span className="warn-chip" title="상품 상태를 직접 '품절'로 바꿔 둬서 재고가 있어도 고객이 살 수 없습니다. 상품 화면에서 '판매중'으로 바꾸세요.">
                    품절(직접 설정) · 재고 있음
                  </span>
                ) : (
                  o.productStatus
                )}
                {o.optionStatus !== '판매중' && ` · 옵션 ${o.optionStatus}${o.optionStatus === '품절' && o.stockQty === 0 ? '(재고 0)' : ''}`}
              </td>
              <td className={`num ${low ? 'error' : ''}`}>
                <b>{n(o.stockQty)}</b>
              </td>
              <td className="num">{n(o.safetyStock)}</td>
              <td className="num">{n(o.unshippedQty)}</td>
              <td className="num">{n(o.nonsaleQty)}</td>
              <td className="num">{n(o.incomingQty)}</td>
            </tr>
          )
        })}
      </tbody>
    </table>
  )
}

export function AdminMovesPage() {
  const { pid, seq } = useParams()
  const [params, setParams] = useSearchParams()
  const page = Number(params.get('page') ?? '1') || 1
  const { data, error } = useLoad(`${pid}|${seq}|${page}`, () => fetchMoves(Number(pid), Number(seq), page))
  return (
    <>
      <StockTabs />
      {error && <p className="error">{error}</p>}
      {!data ? (
        !error && <p className="muted">불러오는 중…</p>
      ) : (
        <>
          <h2 className="admin-sub">
            {data.option.productName} · {optName(data.option)} <span className="muted small">{data.option.optionCode}</span>
          </h2>
          <StockTable rows={[data.option]} />
          <h2 className="admin-sub">재고 이력</h2>
          {data.moves.rows.length === 0 ? (
            <p className="muted small">이력이 없습니다.</p>
          ) : (
            <table className="admin-table">
              <thead>
                <tr>
                  <th>때</th>
                  <th>종류</th>
                  <th className="num">바뀐 수</th>
                  <th className="num">바뀐 뒤</th>
                  <th>근거</th>
                  <th>이유</th>
                  <th>누가</th>
                </tr>
              </thead>
              <tbody>
                {data.moves.rows.map((m) => (
                  <tr key={m.productHistoryId}>
                    <td className="small">{when(m.occurredAt)}</td>
                    <td>{m.changeType}</td>
                    <td className={`num ${m.changeQty < 0 ? 'error' : ''}`}>{m.changeQty > 0 ? `+${m.changeQty}` : m.changeQty}</td>
                    <td className="num">{n(m.stockAfter)}</td>
                    <td className="small">
                      {m.orderNo && (
                        <Link to={`/admin/orders/${m.orderNo}`} className="underline">
                          {m.orderNo}
                        </Link>
                      )}
                      {m.receiptNo}
                      {m.stocktakeNo}
                    </td>
                    <td className="small">{m.reason}</td>
                    <td className="small">{m.adminId ?? m.actor}</td>
                  </tr>
                ))}
              </tbody>
            </table>
          )}
          <Pager page={page} pages={pagesOf(data.moves)} go={(p) => setParams({ page: String(p) })} />
        </>
      )}
    </>
  )
}

// ── 입고 ──

const RECEIPT_STATUS = ['', '입고예정', '부분입고', '입고완료', '취소']

export function AdminReceiptsPage() {
  const canDo = useCanDo()
  const [params, setParams] = useSearchParams()
  const status = params.get('status') ?? ''
  const page = Number(params.get('page') ?? '1') || 1
  const { data, error } = useLoad(`${status}|${page}`, () => fetchReceipts(status, page))
  const [creating, setCreating] = useState(false)
  return (
    <>
      <StockTabs />
      <div className="admin-search">
        <select value={status} onChange={(e) => setParams(e.target.value ? { status: e.target.value } : {})} aria-label="입고 상태">
          {RECEIPT_STATUS.map((s) => (
            <option key={s} value={s}>
              {s || '상태 전체'}
            </option>
          ))}
        </select>
        {canDo && !creating && (
          <button type="button" onClick={() => setCreating(true)}>
            입고 예정 등록
          </button>
        )}
      </div>
      {creating && <NewReceipt onClose={() => setCreating(false)} />}
      {error && <p className="error">{error}</p>}
      {!data ? (
        !error && <p className="muted">불러오는 중…</p>
      ) : data.rows.length === 0 ? (
        <p className="empty">입고가 없습니다.</p>
      ) : (
        <>
          <table className="admin-table">
            <thead>
              <tr>
                <th>입고번호</th>
                <th>공급처</th>
                <th>상태</th>
                <th>예정일</th>
                <th className="num">줄</th>
                <th className="num">예정</th>
                <th className="num">도착</th>
                <th className="num">불량</th>
                <th>등록</th>
              </tr>
            </thead>
            <tbody>
              {data.rows.map((r) => (
                <tr key={r.receiptId} className={r.receiptStatus === '취소' ? 'is-off' : ''}>
                  <td>
                    <Link to={`/admin/receipts/${r.receiptId}`} className="underline">
                      {r.receiptNo}
                    </Link>
                  </td>
                  <td>{r.supplierName}</td>
                  <td>
                    <span className={`admin-status ${r.receiptStatus === '입고완료' ? 'line' : ''}`}>{r.receiptStatus}</span>
                  </td>
                  <td className="small">{r.expectedAt ? when(r.expectedAt, false) : '-'}</td>
                  <td className="num">
                    {r.doneCount}/{r.lineCount}
                  </td>
                  <td className="num">{n(r.expectedQty)}</td>
                  <td className="num">{n(r.arrivedQty)}</td>
                  <td className="num">{r.defectiveQty > 0 ? <span className="error">{r.defectiveQty}</span> : 0}</td>
                  <td className="small">
                    {when(r.createdAt)} · {r.adminId}
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
          <Pager page={page} pages={pagesOf(data)} go={(p) => setParams({ ...(status ? { status } : {}), page: String(p) })} />
        </>
      )}
    </>
  )
}

function NewReceipt({ onClose }: { onClose: () => void }) {
  const nav = useNavigate()
  const [supplier, setSupplier] = useState('')
  const [expectedAt, setExpectedAt] = useState('')
  const [memo, setMemo] = useState('')
  const [lines, setLines] = useState<(LineReq & { label: string })[]>([])
  const { busy, error, run } = useRun(() => {})
  async function submit(e: FormEvent) {
    e.preventDefault()
    let id = 0
    const ok = await run(async () => {
      id = (await createReceipt({ supplierName: supplier, expectedAt: expectedAt ? `${expectedAt}T00:00:00` : null, memo, lines })).receiptId
    })
    if (ok) nav(`/admin/receipts/${id}`)
  }
  return (
    <form className="form admin-box" onSubmit={submit}>
      <div className="grid3">
        <label>
          공급처
          <input value={supplier} onChange={(e) => setSupplier(e.target.value)} required maxLength={100} />
        </label>
        <label>
          들어올 날 (선택)
          <input type="date" value={expectedAt} onChange={(e) => setExpectedAt(e.target.value)} />
        </label>
        <label>
          메모 (선택)
          <input value={memo} onChange={(e) => setMemo(e.target.value)} maxLength={500} />
        </label>
      </div>
      <OptionPicker
        label="들어올 옵션 찾기"
        onPick={(o) =>
          setLines((x) =>
            x.some((l) => l.productId === o.productId && l.optionSeq === o.optionSeq)
              ? x
              : [...x, { productId: o.productId, optionSeq: o.optionSeq, expectedQty: 10, label: `${o.optionCode} · ${o.productName} ${optName(o)}` }],
          )
        }
      />
      {lines.length > 0 && (
        <ul className="admin-lines">
          {lines.map((l, i) => (
            <li key={`${l.productId}-${l.optionSeq}`}>
              <span>{l.label}</span>
              <input
                type="number"
                min={1}
                value={l.expectedQty}
                onChange={(e) => setLines((x) => x.map((y, j) => (j === i ? { ...y, expectedQty: Number(e.target.value) } : y)))}
                aria-label="예정 수량"
              />
              <button type="button" className="line-btn" onClick={() => setLines((x) => x.filter((_, j) => j !== i))}>
                빼기
              </button>
            </li>
          ))}
        </ul>
      )}
      {error && <p className="error small">{error}</p>}
      <div className="addr-actions left">
        <button type="submit" disabled={busy || lines.length === 0}>
          등록
        </button>
        <button type="button" className="line-btn" onClick={onClose}>
          그만두기
        </button>
      </div>
    </form>
  )
}

export function AdminReceiptPage() {
  const id = Number(useParams().id)
  const canDo = useCanDo()
  const { data, error, reload } = useLoad(String(id), () => fetchReceipt(id))
  const act = useRun(reload)
  if (!data) return error ? <p className="error">{error}</p> : <p className="muted">불러오는 중…</p>
  const r = data.receipt
  const open = r.receiptStatus === '입고예정' || r.receiptStatus === '부분입고'
  return (
    <>
      <StockTabs />
      <h2 className="admin-sub">
        {r.receiptNo} <span className="admin-status">{r.receiptStatus}</span>
      </h2>
      <p className="small">
        공급처 {r.supplierName} · 들어올 날 {r.expectedAt ? when(r.expectedAt, false) : '-'} · 등록 {r.adminId}
        {r.completedAt && ` · 끝난 때 ${when(r.completedAt)}`}
        {r.memo && <span className="muted"> · {r.memo}</span>}
      </p>
      <p className="muted small">도착 처리하면 (도착 − 불량)만큼 판매 재고가 늘고, 불량은 비판매재고(입고불량)로 따로 둡니다. 처리한 줄은 고칠 수 없습니다.</p>
      <table className="admin-table">
        <thead>
          <tr>
            <th>#</th>
            <th>옵션</th>
            <th className="num">예정</th>
            <th className="num">도착</th>
            <th className="num">불량</th>
            <th>상태</th>
            <th>{canDo && open ? '도착 처리' : '검수 메모'}</th>
          </tr>
        </thead>
        <tbody>
          {data.lines.map((l) => (
            <ReceiptLineRow key={`${l.receiptLineNo}-${l.lineStatus}`} id={id} l={l} canDo={canDo && open} onDone={reload} />
          ))}
        </tbody>
      </table>
      {canDo && open && (
        <div className="admin-box">
          <OptionPicker label="줄 더하기" onPick={(o) => act.run(() => addReceiptLine(id, { productId: o.productId, optionSeq: o.optionSeq, expectedQty: 1 }))} />
          <p className="muted small">더한 줄은 예정 1개로 들어갑니다 (도착 처리 때 실제 수를 적음).</p>
          <button
            type="button"
            className="line-btn"
            disabled={act.busy}
            onClick={() => confirm('이 입고를 통째로 취소할까요? (들어온 줄이 있으면 못 함)') && act.run(() => cancelReceipt(id))}
          >
            입고 전체 취소
          </button>
        </div>
      )}
      {act.error && <p className="error small">{act.error}</p>}
    </>
  )
}

function ReceiptLineRow({ id, l, canDo, onDone }: { id: number; l: ReceiptLine; canDo: boolean; onDone: () => void }) {
  const [arrived, setArrived] = useState(String(l.expectedQty))
  const [defective, setDefective] = useState('0')
  const [memo, setMemo] = useState('')
  const [reason, setReason] = useState('')
  const { busy, error, run } = useRun(onDone)
  const waiting = l.lineStatus === '입고대기' || l.lineStatus === '검수중'
  return (
    <tr className={l.lineStatus === '취소' ? 'is-off' : ''}>
      <td>{l.receiptLineNo}</td>
      <td>
        {l.optionCode}
        <div className="muted small">
          {l.productName} {optName(l)}
        </div>
      </td>
      <td className="num">{n(l.expectedQty)}</td>
      <td className="num">{n(l.arrivedQty)}</td>
      <td className="num">{l.defectiveQty > 0 ? <span className="error">{l.defectiveQty}</span> : l.arrivedQty == null ? '-' : 0}</td>
      <td className="small">{l.lineStatus}</td>
      <td>
        {canDo && waiting ? (
          <div className="admin-inline">
            <input type="number" min={0} value={arrived} onChange={(e) => setArrived(e.target.value)} aria-label="도착 수량" title="도착" />
            <input type="number" min={0} value={defective} onChange={(e) => setDefective(e.target.value)} aria-label="불량 수량" title="불량" />
            {Number(defective) > 0 && <input value={reason} onChange={(e) => setReason(e.target.value)} placeholder="불량 내용 (필수)" maxLength={500} />}
            <input value={memo} onChange={(e) => setMemo(e.target.value)} placeholder="검수 메모" maxLength={500} />
            <button
              type="button"
              disabled={busy}
              onClick={() => run(() => arriveLine(id, l.receiptLineNo, { arrivedQty: Number(arrived), defectiveQty: Number(defective), memo, defectReason: reason }))}
            >
              도착
            </button>
            <button type="button" className="line-btn" disabled={busy} onClick={() => confirm('이 줄을 취소할까요?') && run(() => cancelReceiptLine(id, l.receiptLineNo))}>
              줄 취소
            </button>
          </div>
        ) : (
          <span className="small">{l.inspectionMemo}</span>
        )}
        {error && <div className="error small">{error}</div>}
      </td>
    </tr>
  )
}

// ── 비판매재고 ──

export function AdminNonsalePage() {
  const canDo = useCanDo()
  const [params, setParams] = useSearchParams()
  const all = params.get('all') === 'true'
  const q = params.get('q') ?? ''
  const page = Number(params.get('page') ?? '1') || 1
  const { data, error, reload } = useLoad(`${all}|${q}|${page}`, () => fetchNonsale(!all, q, page))
  const [input, setInput] = useState(q)
  const [adding, setAdding] = useState(false)
  const go = (na: boolean, nq: string, p = 1) => setParams({ ...(na ? { all: 'true' } : {}), ...(nq ? { q: nq } : {}), ...(p > 1 ? { page: String(p) } : {}) })
  return (
    <>
      <StockTabs />
      <form
        className="admin-search"
        onSubmit={(e) => {
          e.preventDefault()
          go(all, input.trim())
        }}
      >
        <input value={input} onChange={(e) => setInput(e.target.value)} placeholder="상품코드 · 옵션코드 · 상품 이름" aria-label="비판매재고 찾기" />
        <button type="submit">찾기</button>
        <label className="check small">
          <input type="checkbox" checked={all} onChange={(e) => go(e.target.checked, q)} /> 처리 끝난 것도
        </label>
        {canDo && !adding && (
          <button type="button" className="line-btn" onClick={() => setAdding(true)}>
            보관 중 파손 격리
          </button>
        )}
      </form>
      <p className="muted small">팔 수 없는 물건을 판매 재고와 따로 둡니다. 정상전환하면 판매 재고로 돌아가고, 폐기하면 없어집니다.</p>
      {adding && (
        <Quarantine
          onClose={() => setAdding(false)}
          onDone={() => {
            setAdding(false)
            reload()
          }}
        />
      )}
      {error && <p className="error">{error}</p>}
      {!data ? (
        !error && <p className="muted">불러오는 중…</p>
      ) : data.rows.length === 0 ? (
        <p className="empty">비판매재고가 없습니다.</p>
      ) : (
        <>
          <table className="admin-table">
            <thead>
              <tr>
                <th>옵션</th>
                <th>출처</th>
                <th>이유</th>
                <th className="num">남은 수</th>
                <th>격리한 때</th>
                <th>{canDo ? '처리' : ''}</th>
              </tr>
            </thead>
            <tbody>
              {data.rows.map((r) => (
                <NonsaleRowView key={`${r.nonsaleStockId}-${r.remainQty}`} r={r} canDo={canDo} onDone={reload} />
              ))}
            </tbody>
          </table>
          <Pager page={page} pages={pagesOf(data)} go={(p) => go(all, q, p)} />
        </>
      )}
    </>
  )
}

function Quarantine({ onClose, onDone }: { onClose: () => void; onDone: () => void }) {
  const [opt, setOpt] = useState<StockRow | null>(null)
  const [qty, setQty] = useState('1')
  const [reason, setReason] = useState('')
  const { busy, error, run } = useRun(onDone)
  return (
    <div className="form admin-box">
      {opt ? (
        <p className="small">
          <b>{opt.optionCode}</b> {opt.productName} {optName(opt)} · 지금 재고 {n(opt.stockQty)}{' '}
          <button type="button" className="line-btn" onClick={() => setOpt(null)}>
            다시 고르기
          </button>
        </p>
      ) : (
        <OptionPicker label="파손된 옵션 찾기" onPick={setOpt} />
      )}
      <div className="admin-inline">
        <input type="number" min={1} value={qty} onChange={(e) => setQty(e.target.value)} aria-label="수량" />
        <input value={reason} onChange={(e) => setReason(e.target.value)} placeholder="무슨 일인지 (필수)" maxLength={500} />
        <button
          type="button"
          disabled={busy || !opt}
          onClick={() => opt && run(() => quarantine({ productId: opt.productId, optionSeq: opt.optionSeq, qty: Number(qty), reason }))}
        >
          판매 재고에서 빼기
        </button>
        <button type="button" className="line-btn" onClick={onClose}>
          그만두기
        </button>
      </div>
      {error && <p className="error small">{error}</p>}
    </div>
  )
}

function NonsaleRowView({ r, canDo, onDone }: { r: NonsaleRow; canDo: boolean; onDone: () => void }) {
  const [qty, setQty] = useState(String(r.remainQty))
  const [reason, setReason] = useState('')
  const [hist, setHist] = useState<NonsaleHistory[] | null>(null)
  const { busy, error, run } = useRun(onDone)
  return (
    <tr className={r.remainQty === 0 ? 'is-off' : ''}>
      <td>
        {r.optionCode}
        <div className="muted small">
          {r.productName} {optName(r)}
        </div>
      </td>
      <td className="small">
        {r.sourceType}
        {r.sourceRef && <div className="muted">{r.sourceRef}</div>}
      </td>
      <td className="small">{r.reason}</td>
      <td className="num">
        <b>{n(r.remainQty)}</b>
      </td>
      <td className="small">
        {when(r.quarantinedAt)}
        <div>
          <button type="button" className="link-btn small" onClick={() => (hist ? setHist(null) : fetchNonsaleHistory(r.nonsaleStockId).then(setHist))}>
            {hist ? '이력 닫기' : '이력'}
          </button>
        </div>
        {hist && (
          <ul className="admin-mini">
            {hist.map((h, i) => (
              <li key={i}>
                {when(h.occurredAt)} {h.changeType} {h.changeQty > 0 ? `+${h.changeQty}` : h.changeQty} → {h.remainAfter}
                {h.reason && ` (${h.reason})`}
              </li>
            ))}
          </ul>
        )}
      </td>
      <td>
        {canDo && r.remainQty > 0 && (
          <div className="admin-inline">
            <input type="number" min={1} max={r.remainQty} value={qty} onChange={(e) => setQty(e.target.value)} aria-label="처리 수량" />
            <input value={reason} onChange={(e) => setReason(e.target.value)} placeholder="이유 (필수)" maxLength={500} />
            <button type="button" disabled={busy} onClick={() => run(() => resolveNonsale(r.nonsaleStockId, { type: '정상전환', qty: Number(qty), reason }))}>
              정상전환
            </button>
            <button
              type="button"
              className="line-btn"
              disabled={busy}
              onClick={() => confirm(`${qty}개를 폐기할까요?`) && run(() => resolveNonsale(r.nonsaleStockId, { type: '폐기', qty: Number(qty), reason }))}
            >
              폐기
            </button>
          </div>
        )}
        {error && <div className="error small">{error}</div>}
      </td>
    </tr>
  )
}

// ── 실사 ──

export function AdminStocktakesPage() {
  const canDo = useCanDo()
  const nav = useNavigate()
  const [params, setParams] = useSearchParams()
  const page = Number(params.get('page') ?? '1') || 1
  const { data, error } = useLoad(String(page), () => fetchStocktakes(page))
  const [memo, setMemo] = useState('')
  const act = useRun(() => {})
  return (
    <>
      <StockTabs />
      <p className="muted small">
        옵션마다 센 수를 적으면 그때 재고 + 안 나간 수와 비교합니다. 차이가 있으면 이유를 적고 반영 (재고를 손으로 고치는 길은 실사뿐).
      </p>
      {canDo && (
        <form
          className="admin-search"
          onSubmit={async (e) => {
            e.preventDefault()
            let id = 0
            if (await act.run(async () => (id = (await createStocktake(memo)).stocktakeId))) nav(`/admin/stocktakes/${id}`)
          }}
        >
          <input value={memo} onChange={(e) => setMemo(e.target.value)} placeholder="메모 (선택: 12월 정기 실사)" maxLength={500} />
          <button type="submit" disabled={act.busy}>
            실사 시작
          </button>
        </form>
      )}
      {act.error && <p className="error small">{act.error}</p>}
      {error && <p className="error">{error}</p>}
      {!data ? (
        !error && <p className="muted">불러오는 중…</p>
      ) : data.rows.length === 0 ? (
        <p className="empty">실사가 없습니다.</p>
      ) : (
        <>
          <table className="admin-table">
            <thead>
              <tr>
                <th>실사번호</th>
                <th>상태</th>
                <th className="num">센 옵션</th>
                <th className="num">차이</th>
                <th className="num">처리 안 함</th>
                <th>시작</th>
                <th>메모</th>
              </tr>
            </thead>
            <tbody>
              {data.rows.map((s) => (
                <tr key={s.stocktakeId} className={s.stocktakeStatus === '취소' ? 'is-off' : ''}>
                  <td>
                    <Link to={`/admin/stocktakes/${s.stocktakeId}`} className="underline">
                      {s.stocktakeNo}
                    </Link>
                  </td>
                  <td>
                    <span className={`admin-status ${s.stocktakeStatus === '진행중' ? '' : 'line'}`}>{s.stocktakeStatus}</span>
                  </td>
                  <td className="num">{s.lineCount}</td>
                  <td className="num">{s.diffCount}</td>
                  <td className={`num ${s.openCount > 0 ? 'error' : ''}`}>{s.openCount}</td>
                  <td className="small">
                    {when(s.startedAt)} · {s.adminId}
                  </td>
                  <td className="small">{s.memo}</td>
                </tr>
              ))}
            </tbody>
          </table>
          <Pager page={page} pages={pagesOf(data)} go={(p) => setParams({ page: String(p) })} />
        </>
      )}
    </>
  )
}

export function AdminStocktakePage() {
  const id = Number(useParams().id)
  const canDo = useCanDo()
  const { data, error, reload } = useLoad(String(id), () => fetchStocktake(id))
  const [opt, setOpt] = useState<StockRow | null>(null)
  const [counted, setCounted] = useState('')
  const act = useRun(reload)
  if (!data) return error ? <p className="error">{error}</p> : <p className="muted">불러오는 중…</p>
  const s = data.stocktake
  const open = s.stocktakeStatus === '진행중'
  return (
    <>
      <StockTabs />
      <h2 className="admin-sub">
        {s.stocktakeNo} <span className="admin-status">{s.stocktakeStatus}</span>
      </h2>
      <p className="small">
        시작 {when(s.startedAt)} · {s.adminId}
        {s.completedAt && ` · 끝난 때 ${when(s.completedAt)}`}
        {s.memo && <span className="muted"> · {s.memo}</span>}
      </p>
      {canDo && open && (
        <div className="form admin-box">
          {opt ? (
            <div className="admin-inline">
              <span className="small">
                <b>{opt.optionCode}</b> {opt.productName} {optName(opt)}
              </span>
              <input type="number" min={0} value={counted} onChange={(e) => setCounted(e.target.value)} placeholder="센 수" aria-label="센 수" autoFocus />
              <button
                type="button"
                disabled={act.busy || counted === ''}
                onClick={async () => {
                  if (await act.run(() => countLine(id, { productId: opt.productId, optionSeq: opt.optionSeq, countedQty: Number(counted) }))) {
                    setOpt(null)
                    setCounted('')
                  }
                }}
              >
                적기
              </button>
              <button type="button" className="line-btn" onClick={() => setOpt(null)}>
                다시 고르기
              </button>
            </div>
          ) : (
            <OptionPicker label="센 옵션 찾기" onPick={setOpt} />
          )}
          <p className="muted small">선반에 있는 수를 그대로 세 주세요 (포장했지만 아직 안 나간 상자 포함). 비판매재고는 빼고 셉니다.</p>
        </div>
      )}
      {act.error && <p className="error small">{act.error}</p>}
      {data.lines.length === 0 ? (
        <p className="muted small">아직 센 옵션이 없습니다.</p>
      ) : (
        <table className="admin-table">
          <thead>
            <tr>
              <th>옵션</th>
              <th className="num">그때 재고</th>
              <th className="num">안 나간 수</th>
              <th className="num">센 수</th>
              <th className="num">차이</th>
              <th>상태</th>
              <th>처리</th>
            </tr>
          </thead>
          <tbody>
            {data.lines.map((l) => (
              <tr key={`${l.stocktakeLineNo}-${l.lineStatus}`} className={l.lineStatus === '취소' ? 'is-off' : ''}>
                <td>
                  {l.optionCode}
                  <div className="muted small">
                    {l.productName} {optName(l)} · {when(l.countedAt)}
                  </div>
                </td>
                <td className="num">{n(l.bookQty)}</td>
                <td className="num">{n(l.unshippedQty)}</td>
                <td className="num">{n(l.countedQty)}</td>
                <td className={`num ${l.diff !== 0 ? 'error' : ''}`}>{l.diff > 0 ? `+${l.diff}` : l.diff}</td>
                <td className="small">{l.lineStatus}</td>
                <td>
                  {canDo && open && l.lineStatus === '센완료' ? (
                    <AdjustCell id={id} no={l.stocktakeLineNo} diff={l.diff} onDone={reload} />
                  ) : (
                    <span className="small">
                      {l.adjustReason}
                      {l.adjustedAt && <span className="muted"> · {l.adminId}</span>}
                    </span>
                  )}
                </td>
              </tr>
            ))}
          </tbody>
        </table>
      )}
      {canDo && open && (
        <div className="addr-actions left">
          <button type="button" disabled={act.busy || s.openCount > 0} onClick={() => act.run(() => completeStocktake(id))}>
            실사 끝내기
          </button>
          <button type="button" className="line-btn" disabled={act.busy} onClick={() => confirm('실사를 취소할까요? (반영한 줄이 있으면 못 함)') && act.run(() => cancelStocktake(id))}>
            실사 취소
          </button>
          {s.openCount > 0 && <span className="muted small">차이를 반영하거나 취소하지 않은 줄이 {s.openCount}개 있습니다.</span>}
        </div>
      )}
    </>
  )
}

function AdjustCell({ id, no, diff, onDone }: { id: number; no: number; diff: number; onDone: () => void }) {
  const [reason, setReason] = useState('')
  const { busy, error, run } = useRun(onDone)
  return (
    <div className="admin-inline">
      <input value={reason} onChange={(e) => setReason(e.target.value)} placeholder="차이 이유 (필수: 분실·오출고…)" maxLength={500} />
      <button type="button" disabled={busy} onClick={() => run(() => adjustLine(id, no, reason))}>
        재고 {diff > 0 ? `+${diff}` : diff} 반영
      </button>
      <button type="button" className="line-btn" disabled={busy} onClick={() => run(() => cancelCountLine(id, no))}>
        줄 취소
      </button>
      {error && <div className="error small">{error}</div>}
    </div>
  )
}
