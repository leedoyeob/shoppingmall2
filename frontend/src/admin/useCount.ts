import { useEffect, useRef, useState } from 'react'

/** 숫자가 앞 값에서 새 값으로 굴러감 (움직임 줄이기면 바로) */
export function useCount(value: number, ms = 700) {
  const [shown, setShown] = useState(0)
  const from = useRef(0)
  useEffect(() => {
    const start = from.current
    const time = window.matchMedia('(prefers-reduced-motion: reduce)').matches ? 1 : ms
    const t0 = performance.now()
    let raf = 0
    const tick = (t: number) => {
      const p = Math.min(1, Math.max(0, (t - t0) / time))
      from.current = start + (value - start) * (1 - (1 - p) ** 3)
      setShown(from.current)
      if (p < 1) raf = requestAnimationFrame(tick)
    }
    raf = requestAnimationFrame(tick)
    return () => cancelAnimationFrame(raf)
  }, [value, ms])
  return Math.round(shown)
}
