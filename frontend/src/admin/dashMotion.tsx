import { useEffect, useRef, useState } from 'react'
import { useCount } from './useCount'

const NUM = /(\d[\d,]*(?:\.\d+)?)/
/** 글 속 숫자만 0에서 올라감 ("0 · 21건", "4,158만원"). 화면에 보일 때 한 번, 그 뒤 값이 바뀌면 바로 새 값 */
export function CountText({ text }: { text: string }) {
  const ref = useRef<HTMLSpanElement>(null)
  const [seen, setSeen] = useState(false)
  useEffect(() => {
    const io = new IntersectionObserver((es) => {
      if (!es.some((e) => e.isIntersecting)) return
      setSeen(true)
      io.disconnect()
    })
    io.observe(ref.current!)
    return () => io.disconnect()
  }, [])
  const p = useCount(seen ? 1000 : 0, 900) / 1000
  const show = (s: string) => {
    const digits = s.split('.')[1]?.length ?? 0
    return (Number(s.replace(/,/g, '')) * p).toLocaleString('ko-KR', { minimumFractionDigits: digits, maximumFractionDigits: digits })
  }
  return <span ref={ref}>{p === 1 ? text : text.split(NUM).map((s, i) => (i % 2 ? show(s) : s)).join('')}</span>
}

/** 구역 바로 가기: 위에 붙어 다니고, 지금 보는 구역이 진하게 */
export function DashNav({ items }: { items: { id: string; name: string; count?: number }[] }) {
  const [on, setOn] = useState(items[0]?.id)
  const ids = items.map((i) => i.id).join(',')
  useEffect(() => {
    const list = ids.split(',')
    const look = () => {
      // 위에서 200px 안까지 올라온 마지막 구역. 맨 끝까지 내리면 마지막 구역 (짧아서 위까지 못 올라오는 구역)
      const end = window.innerHeight + window.scrollY >= document.documentElement.scrollHeight - 4
      const up = list.filter((id) => (document.getElementById(id)?.getBoundingClientRect().top ?? Infinity) <= 200)
      setOn(end && window.scrollY > 0 ? list[list.length - 1] : up[up.length - 1] ?? list[0])
    }
    window.addEventListener('scroll', look, { passive: true })
    return () => window.removeEventListener('scroll', look)
  }, [ids])
  // 휴대폰: 고른 구역 단추가 옆으로 밀려 안 보이면 보이는 곳까지
  const bar = useRef<HTMLElement>(null)
  useEffect(() => {
    const el = bar.current, b = el?.querySelector<HTMLElement>('.on')
    if (el && b) el.scrollTo({ left: b.offsetLeft - (el.clientWidth - b.offsetWidth) / 2 })
  }, [on])
  const go = (id: string) =>
    document.getElementById(id)?.scrollIntoView({ behavior: window.matchMedia('(prefers-reduced-motion: reduce)').matches ? 'auto' : 'smooth' })
  return (
    <nav ref={bar} className="dash-nav" aria-label="대시보드 구역">
      {items.map((i) => (
        <button key={i.id} type="button" className={i.id === on ? 'on' : ''} aria-current={i.id === on || undefined} onClick={() => go(i.id)}>
          {i.name}
          {!!i.count && <em>{i.count}</em>}
        </button>
      ))}
    </nav>
  )
}
