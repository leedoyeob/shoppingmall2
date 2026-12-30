import { useEffect, useRef, useState, type ReactNode } from 'react'

/** 화면에 들어올 때 한 번 떠오르는 구역 (모양은 index.css의 .rv). 움직임 줄이기를 켜면 처음부터 보임 */
export default function Reveal({ className = '', children }: { className?: string; children: ReactNode }) {
  const ref = useRef<HTMLElement>(null)
  const [seen, setSeen] = useState(false)
  useEffect(() => {
    const el = ref.current
    if (!el) return
    const io = new IntersectionObserver(
      (es) => {
        if (es.some((e) => e.isIntersecting)) {
          setSeen(true)
          io.disconnect()
        }
      },
      { rootMargin: '0px 0px -12% 0px' },
    )
    io.observe(el)
    return () => io.disconnect()
  }, [])
  return (
    <section ref={ref} className={`${className} rv${seen ? ' in' : ''}`}>
      {children}
    </section>
  )
}
