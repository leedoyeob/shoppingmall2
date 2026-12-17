import { useEffect, useState } from 'react'
import { Link } from 'react-router-dom'
import { ApiFailure } from '../api/client'
import { askRestock, cancelRestock, fetchWaitingOptions, type Restock } from '../api/notify'
import type { ProductOption } from '../api/products'
import { useAuth } from '../auth/useAuth'

/** 상품 상세: 고른 색의 품절 사이즈마다 재입고 알림 신청·취소 (회원만, 다시 들어오면 알림톡 한 번) */
export default function RestockAsk({ productId, soldOut, path }: { productId: number; soldOut: ProductOption[]; path: string }) {
  const { member } = useAuth()
  const [waiting, setWaiting] = useState<Restock[]>([])
  const [busy, setBusy] = useState<number | null>(null)
  const [msg, setMsg] = useState<string | null>(null)

  useEffect(() => {
    if (!member) return
    fetchWaitingOptions(productId).then(setWaiting).catch(() => setWaiting([]))
  }, [member, productId])

  if (soldOut.length === 0) return null
  if (!member) {
    return (
      <p className="restock small">
        품절된 사이즈는 <Link to="/login" state={{ from: path }} className="underline">로그인</Link> 뒤 재입고 알림을 신청할 수 있어요.
      </p>
    )
  }
  const toggle = async (o: ProductOption) => {
    const w = waiting.find((x) => x.optionSeq === o.optionSeq)
    setBusy(o.optionSeq)
    setMsg(null)
    try {
      if (w) {
        await cancelRestock(w.interestId)
        setWaiting((l) => l.filter((x) => x.interestId !== w.interestId))
        setMsg(`${o.sizeName} 재입고 알림을 취소했어요.`)
      } else {
        const r = await askRestock(productId, o.optionSeq)
        setWaiting((l) => [...l, r])
        setMsg(`${o.colorName} ${o.sizeName}이 다시 들어오면 알림톡으로 알려 드릴게요.`)
      }
    } catch (e) {
      setMsg(e instanceof ApiFailure ? e.message : '서버에 연결하지 못했습니다.')
    } finally {
      setBusy(null)
    }
  }
  return (
    <div className="restock">
      <span className="small">품절 · 재입고 알림</span>
      <div className="restock-btns">
        {soldOut.map((o) => {
          const on = waiting.some((x) => x.optionSeq === o.optionSeq)
          return (
            <button key={o.optionSeq} type="button" className={on ? 'on' : ''} disabled={busy === o.optionSeq} aria-pressed={on} onClick={() => toggle(o)}>
              {o.sizeName} {on ? '신청함 ✓' : '알림 신청'}
            </button>
          )
        })}
      </div>
      {msg && <p className="muted small" role="status">{msg}</p>}
    </div>
  )
}
