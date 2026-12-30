import { useEffect, useState, type FormEvent } from 'react'
import { Link, useSearchParams } from 'react-router-dom'
import { fetchAdminProducts, type ProductRow } from '../api/adminProducts'
import { createPromo, fetchPromos, updatePromo, type GiftOption, type PromoRow, type PromoType } from '../api/adminPromos'
import { leftText, when } from '../api/orders'
import { msg, n, won } from './adminFormat'
import { useAdmin } from './useAdmin'

const STATES = ['', '진행중', '예정', '멈춤', '끝남'] as const
const pad = (v: number) => String(v).padStart(2, '0')
const local = (d: Date) => `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}T${pad(d.getHours())}:${pad(d.getMinutes())}`
const toServer = (v: string) => (v.length === 16 ? `${v}:00` : v)

type Form = {
  type: PromoType | ''
  name: string
  targetProductId: number | null
  targetLabel: string
  specialPrice: string
  gift: string
  minOrderAmount: string
  startAt: string
  endAt: string
}
const blank = (): Form => {
  const now = new Date()
  const end = new Date(now.getTime() + 7 * 86400000)
  return { type: '', name: '', targetProductId: null, targetLabel: '', specialPrice: '', gift: '', minOrderAmount: '', startAt: local(now), endAt: local(end) }
}

/**
 * 프로모션 (메뉴 '상품'): 특가 · 1+1 · 사은품.
 * 한 상품에 기간이 겹치는 특가·1+1은 하나만. 종류·대상·사은품은 만든 뒤 못 바꿈. 지우지 않고 멈춤.
 */
export default function AdminPromosPage() {
  const { admin } = useAdmin()
  const canDo = admin?.menus.상품 === '처리'
  const [params, setParams] = useSearchParams()
  const state = params.get('state') ?? ''
  const [rows, setRows] = useState<PromoRow[] | null>(null)
  const [loadedAt, setLoadedAt] = useState(0)
  const [gifts, setGifts] = useState<GiftOption[]>([])
  const [error, setError] = useState<string | null>(null)
  const [done, setDone] = useState<string | null>(null)
  const [version, setVersion] = useState(0)
  const [form, setForm] = useState<Form>(blank)
  const [open, setOpen] = useState(false)
  const [busy, setBusy] = useState(false)
  const [editing, setEditing] = useState<PromoRow | null>(null)

  useEffect(() => {
    fetchPromos(state)
      .then((r) => {
        setRows(r.rows)
        setLoadedAt(Date.now())
        setGifts(r.giftOptions)
      })
      .catch((e) => setError(msg(e)))
  }, [state, version])

  // 전체 탭에서는 끝난 행사를 접어 둠. 주문에 쓰인 행사라 지우지 않고, 누르면 다시 보임
  const showEnded = state !== '' || params.get('ended') === '1'
  const live = (rows ?? []).filter((r) => new Date(r.endAt).getTime() > loadedAt)
  const shown = showEnded ? (rows ?? []) : live
  const endedCount = (rows ?? []).length - live.length

  async function run(work: () => Promise<unknown>, message: string) {
    setBusy(true)
    setError(null)
    setDone(null)
    try {
      await work()
      setDone(message)
      setOpen(false)
      setEditing(null)
      setForm(blank())
      setVersion((v) => v + 1)
    } catch (e) {
      setError(msg(e))
    } finally {
      setBusy(false)
    }
  }

  function submit(e: FormEvent) {
    e.preventDefault()
    const [gp, go] = form.gift ? form.gift.split('-').map(Number) : [null, null]
    run(
      () =>
        createPromo({
          type: form.type as PromoType,
          name: form.name.trim(),
          targetProductId: form.type === '사은품' ? null : form.targetProductId,
          specialPrice: form.type === '특가' ? Number(form.specialPrice) : null,
          giftProductId: form.type === '사은품' ? gp : null,
          giftOptionSeq: form.type === '사은품' ? go : null,
          minOrderAmount: form.type === '사은품' ? Number(form.minOrderAmount || 0) : null,
          startAt: toServer(form.startAt),
          endAt: toServer(form.endAt),
        }),
      `${form.type} 행사 "${form.name.trim()}"를 만들었습니다.`,
    )
  }

  function toggle(r: PromoRow) {
    const stop = r.use
    if (stop && !confirm(`"${r.name}"을 멈출까요? 멈추면 바로 고객 화면·주문에서 빠집니다.`)) return
    run(() => updatePromo(r.promotionId, { use: !stop }), stop ? `"${r.name}"을 멈췄습니다.` : `"${r.name}"을 다시 시작했습니다.`)
  }

  return (
    <>
      <h1 className="admin-title">
        프로모션
        {canDo && !open && (
          <button type="button" className="small-btn" onClick={() => { setOpen(true); setEditing(null); setForm(blank()); setError(null); setDone(null) }}>
            행사 만들기
          </button>
        )}
      </h1>
      <p className="muted small">
        특가: 기간 동안 판매가를 낮춤 (목록·상세·장바구니·주문 모두). 1+1: 사면 같은 옵션을 같은 수량만큼 0원으로 더 줌 (재고는 두 배 필요). 사은품: 상품금액(특가 반영, 쿠폰 전)이 기준 이상이면 비매품 1개.
        증정품은 원래 상품을 따라 취소·반품되고, 사은품은 주문 전체가 취소·반품될 때만 같이 돌아옵니다. 이미 받은 주문은 행사를 고쳐도 바뀌지 않아요.
      </p>
      {done && <p className="notice small">{done}</p>}
      {error && <p className="error">{error}</p>}

      {open && canDo && (
        <form className="problem-form" onSubmit={submit}>
          <label>
            종류
            <select value={form.type} onChange={(e) => setForm({ ...form, type: e.target.value as PromoType })} disabled={busy}>
              <option value="">고르기</option>
              <option value="특가">특가</option>
              <option value="1+1">1+1</option>
              <option value="사은품">사은품</option>
            </select>
          </label>
          <label className="wide">
            이름 (고객 화면에 보임)
            <input value={form.name} maxLength={100} onChange={(e) => setForm({ ...form, name: e.target.value })} disabled={busy} placeholder="예: 겨울 아우터 특가" />
          </label>
          {(form.type === '특가' || form.type === '1+1') && (
            <ProductPicker
              value={form.targetLabel}
              onPick={(p) => setForm({ ...form, targetProductId: p.productId, targetLabel: `${p.productName} (#${p.productId}, ${won(p.salePrice)})` })}
              disabled={busy}
            />
          )}
          {form.type === '특가' && (
            <label>
              특가 (원)
              <input type="number" min={0} value={form.specialPrice} onChange={(e) => setForm({ ...form, specialPrice: e.target.value })} disabled={busy} />
            </label>
          )}
          {form.type === '사은품' && (
            <>
              <label>
                사은품 (비매품 상품)
                <select value={form.gift} onChange={(e) => setForm({ ...form, gift: e.target.value })} disabled={busy}>
                  <option value="">고르기</option>
                  {gifts.map((g) => (
                    <option key={`${g.productId}-${g.optionSeq}`} value={`${g.productId}-${g.optionSeq}`}>
                      {g.productName} ({g.optionName}) · 재고 {g.stockQty}
                    </option>
                  ))}
                </select>
              </label>
              <label>
                상품금액 기준 (원 이상)
                <input type="number" min={0} value={form.minOrderAmount} onChange={(e) => setForm({ ...form, minOrderAmount: e.target.value })} disabled={busy} />
              </label>
              {gifts.length === 0 && <p className="warn wide">비매품 상품이 없습니다. 상품 등록에서 판매구분을 &lsquo;비매품&rsquo;으로 만들어 주세요.</p>}
            </>
          )}
          <label>
            시작
            <input type="datetime-local" value={form.startAt} onChange={(e) => setForm({ ...form, startAt: e.target.value })} disabled={busy} />
          </label>
          <label>
            끝
            <input type="datetime-local" value={form.endAt} onChange={(e) => setForm({ ...form, endAt: e.target.value })} disabled={busy} />
          </label>
          <button
            type="submit"
            disabled={
              busy || !form.type || !form.name.trim() || !form.startAt || !form.endAt ||
              (form.type !== '사은품' && !form.targetProductId) || (form.type === '특가' && form.specialPrice === '') || (form.type === '사은품' && !form.gift)
            }
          >
            {busy ? '만드는 중…' : '만들기'}
          </button>
          <button type="button" className="link" onClick={() => { setOpen(false); setError(null) }} disabled={busy}>
            닫기
          </button>
        </form>
      )}

      {editing && canDo && <EditForm row={editing} busy={busy} onCancel={() => { setEditing(null); setError(null) }} onSave={(b, m) => run(() => updatePromo(editing.promotionId, b), m)} />}

      <nav className="admin-tabs">
        {STATES.map((s) => (
          <button key={s || 'all'} type="button" className={state === s ? 'on' : ''} onClick={() => setParams(s ? { state: s } : {})}>
            {s || '전체'}
          </button>
        ))}
      </nav>
      {state === '' && endedCount > 0 && (
        <p className="muted small">
          {showEnded ? `끝난 행사 ${n(endedCount)}개까지 보는 중` : `끝난 행사 ${n(endedCount)}개는 숨겼습니다`}{' '}
          <button type="button" className="text-btn" onClick={() => setParams(showEnded ? {} : { ended: '1' })}>
            {showEnded ? '숨기기' : '모두 보기'}
          </button>
        </p>
      )}
      {!rows ? (
        !error && <p className="muted">불러오는 중…</p>
      ) : shown.length === 0 ? (
        <p className="muted">행사가 없습니다.</p>
      ) : (
        <table className="admin-table">
          <thead>
            <tr>
              <th>행사</th>
              <th>내용</th>
              <th>기간</th>
              <th>상태</th>
              <th className="num">쓴 주문 줄</th>
              <th />
            </tr>
          </thead>
          <tbody>
            {shown.map((r) => (
              <tr key={r.promotionId} className={r.state === '끝남' || r.state === '멈춤' ? 'is-off' : ''}>
                <td>
                  <span className="tag promo-tag">{r.type}</span> <b>{r.name}</b>
                  <br />
                  <span className="muted small">#{r.promotionId}</span>
                </td>
                <td className="small">
                  {r.type === '사은품' ? (
                    <>
                      상품 {won(r.minOrderAmount ?? 0)} 이상 → {r.giftName}
                      <br />
                      <span className={(r.giftStock ?? 0) === 0 ? 'error' : 'muted'}>사은품 재고 {n(r.giftStock)}</span>
                    </>
                  ) : (
                    <>
                      <Link to={`/admin/products/${r.targetProductId}`}>{r.targetName}</Link>
                      <br />
                      <span className="muted">
                        {r.type === '특가' ? `${won(r.targetSalePrice ?? 0)} → ${won(r.specialPrice ?? 0)}` : `판매가 ${won(r.targetSalePrice ?? 0)} · 같은 옵션 1개 더`}
                      </span>
                    </>
                  )}
                </td>
                <td className="small">
                  {when(r.startAt)}
                  <br />~ {when(r.endAt)}
                  {r.state === '진행중' && leftText(r.endAt) && <div className="muted">{leftText(r.endAt)}</div>}
                </td>
                <td>
                  <span className={`admin-status${r.state === '진행중' ? '' : ' line'}`}>{r.state}</span>
                </td>
                <td className="num">{n(r.usedLines)}</td>
                <td className="small">
                  {canDo && r.state !== '끝남' && (
                    <>
                      <button type="button" className="link" onClick={() => { setEditing(r); setOpen(false) }} disabled={busy}>
                        고치기
                      </button>
                      {' · '}
                      <button type="button" className="link" onClick={() => toggle(r)} disabled={busy}>
                        {r.use ? '멈춤' : '다시 시작'}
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

/** 대상 상품 찾기 (판매 상품만) */
function ProductPicker({ value, onPick, disabled }: { value: string; onPick: (p: ProductRow) => void; disabled: boolean }) {
  const [q, setQ] = useState('')
  const [found, setFound] = useState<ProductRow[] | null>(null)
  const [err, setErr] = useState<string | null>(null)
  async function search() {
    setErr(null)
    try {
      const r = await fetchAdminProducts({ q: q.trim(), saleType: '판매' })
      setFound(r.rows)
    } catch (e) {
      setErr(msg(e))
    }
  }
  return (
    <div className="wide">
      <label>
        대상 상품 {value && <b className="small">· {value}</b>}
        <span style={{ display: 'flex', gap: 6 }}>
          <input
            value={q}
            onChange={(e) => setQ(e.target.value)}
            onKeyDown={(e) => {
              if (e.key === 'Enter') {
                e.preventDefault()
                search()
              }
            }}
            placeholder="상품명·코드로 찾기"
            disabled={disabled}
          />
          <button type="button" onClick={search} disabled={disabled || !q.trim()}>
            찾기
          </button>
        </span>
      </label>
      {err && <p className="error small">{err}</p>}
      {found && (
        <ul className="cost-log">
          {found.length === 0 && <li className="muted">찾는 상품이 없습니다.</li>}
          {found.slice(0, 10).map((p) => (
            <li key={p.productId}>
              <button
                type="button"
                className="link"
                onClick={() => {
                  onPick(p)
                  setFound(null)
                }}
              >
                #{p.productId} {p.productName} · {won(p.salePrice)} · {p.productStatus}
              </button>
            </li>
          ))}
        </ul>
      )}
    </div>
  )
}

/** 고치기: 이름 · 기간 · 특가 · 사은품 기준 (종류·대상·사은품은 못 바꿈) */
function EditForm({ row, busy, onCancel, onSave }: { row: PromoRow; busy: boolean; onCancel: () => void; onSave: (b: object, m: string) => void }) {
  const [name, setName] = useState(row.name)
  const [special, setSpecial] = useState(row.specialPrice == null ? '' : String(row.specialPrice))
  const [min, setMin] = useState(row.minOrderAmount == null ? '' : String(row.minOrderAmount))
  const [start, setStart] = useState(row.startAt.slice(0, 16))
  const [end, setEnd] = useState(row.endAt.slice(0, 16))
  const [started] = useState(() => new Date(row.startAt) <= new Date())   // 창을 연 때 기준
  return (
    <form
      className="problem-form"
      onSubmit={(e) => {
        e.preventDefault()
        onSave(
          {
            name: name.trim(),
            specialPrice: row.type === '특가' ? Number(special) : null,
            minOrderAmount: row.type === '사은품' ? Number(min || 0) : null,
            startAt: toServer(start),
            endAt: toServer(end),
          },
          `"${name.trim()}"을 고쳤습니다.`,
        )
      }}
    >
      <b className="wide">
        #{row.promotionId} {row.type} 고치기 <span className="muted small">(종류·대상·사은품은 바꿀 수 없어요. 바꾸려면 멈추고 새로 만드세요)</span>
      </b>
      <label className="wide">
        이름
        <input value={name} maxLength={100} onChange={(e) => setName(e.target.value)} disabled={busy} />
      </label>
      {row.type === '특가' && (
        <label>
          특가 (원, 지금 판매가 {won(row.targetSalePrice ?? 0)})
          <input type="number" min={0} value={special} onChange={(e) => setSpecial(e.target.value)} disabled={busy} />
        </label>
      )}
      {row.type === '사은품' && (
        <label>
          상품금액 기준
          <input type="number" min={0} value={min} onChange={(e) => setMin(e.target.value)} disabled={busy} />
        </label>
      )}
      <label>
        시작 {started && '(이미 시작함)'}
        <input type="datetime-local" value={start} onChange={(e) => setStart(e.target.value)} disabled={busy || started} />
      </label>
      <label>
        끝
        <input type="datetime-local" value={end} onChange={(e) => setEnd(e.target.value)} disabled={busy} />
      </label>
      <button type="submit" disabled={busy || !name.trim()}>
        {busy ? '저장 중…' : '저장'}
      </button>
      <button type="button" className="link" onClick={onCancel} disabled={busy}>
        닫기
      </button>
    </form>
  )
}
