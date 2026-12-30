import { useEffect, useRef, useState } from 'react'
import { useNavigate } from 'react-router-dom'

export type FindItem = { to: string; label: string; group: string; count?: number }

/** 빠른 찾기 (Ctrl+K): 메뉴로 바로 가기 + 넣은 글자로 주문·회원·상품 찾기. 권한 있는 메뉴만 받음 */
export default function QuickFind({ items }: { items: FindItem[] }) {
  const box = useRef<HTMLDialogElement>(null)
  const [open, setOpen] = useState(false)
  useEffect(() => {
    const onKey = (e: KeyboardEvent) => {
      if (!(e.ctrlKey || e.metaKey) || e.key.toLowerCase() !== 'k' || document.querySelector('dialog[open], [role=dialog]')) return
      e.preventDefault()
      setOpen(true)
    }
    window.addEventListener('keydown', onKey)
    return () => window.removeEventListener('keydown', onKey)
  }, [])
  useEffect(() => {
    if (open) box.current?.showModal()
  }, [open])
  return (
    <>
      <button type="button" className="quick-open" onClick={() => setOpen(true)}>
        빠른 찾기 <kbd>Ctrl K</kbd>
      </button>
      {open && (
        <dialog ref={box} className="quick" aria-label="빠른 찾기" onClose={() => setOpen(false)} onClick={(e) => e.target === box.current && box.current?.close()}>
          <FindBox items={items} close={() => box.current?.close()} />
        </dialog>
      )}
    </>
  )
}

const SEARCH: { path: string; to: string; name: string }[] = [
  { path: '/admin/orders', to: '/admin/orders?view=전체&q=', name: '주문' },
  { path: '/admin/members', to: '/admin/members?q=', name: '회원' },
  { path: '/admin/products', to: '/admin/products?q=', name: '상품' },
]

function FindBox({ items, close }: { items: FindItem[]; close: () => void }) {
  const nav = useNavigate()
  const [q, setQ] = useState('')
  const [at, setAt] = useState(0)
  const word = q.trim()
  // 메뉴 이름이 그 글자로 시작 → 이름에 들어 있음 → 묶음 이름에 들어 있음 순서
  const w = word.replace(/\s/g, '')
  const rank = (i: FindItem) => {
    const name = i.label.replace(/\s/g, '')
    return name.startsWith(w) ? 0 : name.includes(w) ? 1 : i.group.includes(w) ? 2 : 3
  }
  const menus = word ? items.filter((i) => rank(i) < 3).sort((a, b) => rank(a) - rank(b)) : items
  const finds = word ? SEARCH.filter((s) => items.some((i) => i.to === s.path)).map((s) => ({ to: s.to + encodeURIComponent(word), label: `${s.name}에서 “${word}” 찾기`, group: '찾기', count: undefined })) : []
  const rows = [...menus, ...finds]
  const cur = Math.min(at, Math.max(0, rows.length - 1))
  const go = (to: string) => {
    close()
    nav(to)
  }
  return (
    <div className="quick-in">
      <input
        value={q}
        onChange={(e) => (setQ(e.target.value), setAt(0))}
        onKeyDown={(e) => {
          if (e.nativeEvent.isComposing) return
          if (e.key === 'ArrowDown' || e.key === 'ArrowUp') {
            e.preventDefault()
            setAt((cur + (e.key === 'ArrowDown' ? 1 : -1) + rows.length) % Math.max(1, rows.length))
          } else if (e.key === 'Enter' && rows[cur]) {
            e.preventDefault()
            go(rows[cur].to)
          }
        }}
        placeholder="메뉴 이름, 주문번호, 회원, 상품"
        aria-label="찾을 말"
        autoFocus
      />
      <ul>
        {rows.length === 0 && <li className="quick-none">맞는 메뉴가 없습니다.</li>}
        {rows.map((r, i) => (
          <li key={r.to}>
            <button type="button" className={i === cur ? 'on' : ''} ref={i === cur ? (el) => el?.scrollIntoView({ block: 'nearest' }) : undefined} onMouseMove={() => i !== at && setAt(i)} onClick={() => go(r.to)}>
              <span>{r.label}</span>
              {!!r.count && <em>{r.count}건 대기</em>}
              <small>{r.group}</small>
            </button>
          </li>
        ))}
      </ul>
      <p>
        <kbd>↑</kbd> <kbd>↓</kbd> 고르기 · <kbd>Enter</kbd> 이동 · <kbd>Esc</kbd> 닫기
      </p>
    </div>
  )
}
