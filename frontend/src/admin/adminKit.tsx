import { useEffect, useState } from 'react'
import { fetchStock, type StockRow } from '../api/adminProducts'
import { msg, n, tone } from './adminFormat'

/** 관리자 화면 공통: 쪽 넘김 · 옵션 고르기 */
export function Pager({ page, pages, go }: { page: number; pages: number; go: (p: number) => void }) {
  if (pages <= 1) return null
  return (
    <div className="admin-pages">
      <button type="button" className="line-btn" disabled={page <= 1} onClick={() => go(page - 1)}>
        이전
      </button>
      <span className="small">
        {page} / {pages}
      </span>
      <button type="button" className="line-btn" disabled={page >= pages} onClick={() => go(page + 1)}>
        다음
      </button>
    </div>
  )
}

/** 상품코드·옵션코드·이름으로 찾아 옵션 하나 고르기 (입고·실사·격리에 씀) */
export function OptionPicker({ onPick, label = '옵션 찾기' }: { onPick: (o: StockRow) => void; label?: string }) {
  const [q, setQ] = useState('')
  const [rows, setRows] = useState<StockRow[] | null>(null)
  const [error, setError] = useState<string | null>(null)
  const [query, setQuery] = useState('')

  useEffect(() => {
    if (!query) return
    let stop = false
    fetchStock(query, false, 1)
      .then((p) => !stop && (setRows(p.rows), setError(null)))
      .catch((e) => !stop && setError(msg(e)))
    return () => {
      stop = true
    }
  }, [query])

  const search = () => setQuery(q.trim())
  return (
    <div className="option-picker">
      {/* 입고 등록처럼 다른 form 안에서도 쓰므로 form이 아님 (form 안의 form은 바깥 입력까지 날림) */}
      <div className="admin-search" role="search">
        <input
          value={q}
          onChange={(e) => setQ(e.target.value)}
          onKeyDown={(e) => {
            if (e.key !== 'Enter' || e.nativeEvent.isComposing) return
            e.preventDefault()
            search()
          }}
          placeholder="상품코드 · 옵션코드 · 상품 이름"
          aria-label={label}
        />
        <button type="button" className="line-btn" onClick={search}>
          찾기
        </button>
      </div>
      {error && <p className="error small">{error}</p>}
      {rows && query && (
        <ul className="option-picker-list">
          {rows.length === 0 && <li className="muted small">찾는 옵션이 없습니다.</li>}
          {rows.map((o) => (
            <li key={`${o.productId}-${o.optionSeq}`}>
              <button
                type="button"
                className="link-btn"
                onClick={() => {
                  onPick(o)
                  setRows(null)
                  setQ('')
                  setQuery('')
                }}
              >
                {o.optionCode}
              </button>
              <span className="small">
                {o.productName} · {o.colorName}/{o.sizeName}
              </span>
              <span className="muted small">재고 {n(o.stockQty)}</span>
            </li>
          ))}
        </ul>
      )}
    </div>
  )
}

/** 상태 표시 (색은 글자로 정함: 완료 초록 · 진행 파랑 · 대기 노랑 · 취소·실패·지연 빨강 · 끝남 회색) */
export function Chip({ s, sub }: { s: string | null | undefined; sub?: boolean }) {
  if (!s) return null
  return <span className={`chip chip-${tone(s)}${sub ? ' chip-sub' : ''}`}>{s}</span>
}
