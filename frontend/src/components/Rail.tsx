import { useCallback, useEffect, useRef, useState, type ReactNode } from 'react'

/** 옆으로 넘기는 줄: 손가락·휠로 밀거나 화살표로 넘김, 아래 막대가 지금 위치 */
export default function Rail({ label, head, children }: { label: string; head: ReactNode; children: ReactNode }) {
  const ref = useRef<HTMLUListElement>(null)
  const [pos, setPos] = useState({ start: true, end: false, left: 0, width: 1 })

  const measure = useCallback(() => {
    const el = ref.current
    if (!el || el.scrollWidth === 0) return
    setPos({
      start: el.scrollLeft < 8,
      end: el.scrollLeft + el.clientWidth > el.scrollWidth - 8,
      left: el.scrollLeft / el.scrollWidth,
      width: Math.min(1, el.clientWidth / el.scrollWidth),
    })
  }, [])

  useEffect(() => {
    const el = ref.current
    if (!el) return
    const ro = new ResizeObserver(measure)
    ro.observe(el)
    return () => ro.disconnect()
  }, [measure])

  const go = (dir: number) => {
    const el = ref.current
    if (!el) return
    const calm = window.matchMedia('(prefers-reduced-motion: reduce)').matches
    el.scrollBy({ left: dir * el.clientWidth * 0.8, behavior: calm ? 'auto' : 'smooth' })
  }

  return (
    <>
      <div className="rail-head">
        {head}
        <div className="rail-arrows">
          <button type="button" aria-label={`${label} 이전`} disabled={pos.start} onClick={() => go(-1)}>←</button>
          <button type="button" aria-label={`${label} 다음`} disabled={pos.end} onClick={() => go(1)}>→</button>
        </div>
      </div>
      <ul className="rail" ref={ref} onScroll={measure}>
        {children}
      </ul>
      {pos.width < 1 && (
        <div className="rail-bar" aria-hidden="true">
          <i style={{ left: `${pos.left * 100}%`, width: `${pos.width * 100}%` }} />
        </div>
      )}
    </>
  )
}
