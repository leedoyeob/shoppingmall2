import { useLayoutEffect, useRef, useState } from 'react'

/** 칸 너비 (차트를 칸에 맞춤) */
export function useWidth<T extends HTMLElement>(min = 280) {
  const ref = useRef<T>(null)
  const [w, setW] = useState(min > 100 ? 600 : 120)
  useLayoutEffect(() => {
    const el = ref.current
    if (!el) return
    const ro = new ResizeObserver(([e]) => setW(Math.max(min, Math.floor(e.contentRect.width))))
    ro.observe(el)
    return () => ro.disconnect()
  }, [min])
  return [ref, w] as const
}
