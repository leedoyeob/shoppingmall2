import { useEffect, type RefObject } from 'react'

/** 스크롤·창 크기가 바뀔 때 화면을 그리기 직전에 한 번만 부름 (el = 지켜볼 구역). 움직임 줄이기를 켜면 부르지 않음 */
export function useScrollFrame(ref: RefObject<HTMLElement | null>, draw: (el: HTMLElement) => void) {
  useEffect(() => {
    const el = ref.current
    if (!el || window.matchMedia('(prefers-reduced-motion: reduce)').matches) return
    let id = 0
    const ask = () => {
      cancelAnimationFrame(id)
      id = requestAnimationFrame(() => draw(el))
    }
    ask()
    window.addEventListener('scroll', ask, { passive: true })
    window.addEventListener('resize', ask)
    return () => {
      cancelAnimationFrame(id)
      window.removeEventListener('scroll', ask)
      window.removeEventListener('resize', ask)
    }
  }, [ref, draw])
}
