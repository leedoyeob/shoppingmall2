import { useEffect, type RefObject } from 'react'

/**
 * 대시보드 카드가 화면에 들어올 때 한 번만 떠오르고 그래프가 자라게 함: 들어온 카드에 .in을 붙임 (모양은 index.css의 .fx).
 * 자료가 늦게 와서 나중에 생긴 카드도 지켜봄. 움직임 줄이기를 켜면 아무것도 안 해서 처음부터 다 보임
 */
export function useCardsIn(ref: RefObject<HTMLElement | null>) {
  useEffect(() => {
    const root = ref.current
    if (!root || window.matchMedia('(prefers-reduced-motion: reduce)').matches) return
    root.classList.add('fx')
    const known = new WeakSet<Element>()
    const io = new IntersectionObserver((es) => {
      for (const e of es) {
        if (!e.isIntersecting) continue
        e.target.classList.add('in')
        io.unobserve(e.target)
      }
    }, { rootMargin: '0px 0px -8% 0px' })
    const look = () => root.querySelectorAll('.dash-card, .stat-grid').forEach((el) => {
      if (known.has(el)) return
      known.add(el)
      io.observe(el)
    })
    look()
    const mo = new MutationObserver(look)
    mo.observe(root, { childList: true, subtree: true })
    return () => {
      io.disconnect()
      mo.disconnect()
      root.classList.remove('fx')
    }
  }, [ref])
}
