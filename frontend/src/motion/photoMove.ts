import type { MouseEvent } from 'react'
import type { NavigateFunction } from 'react-router-dom'

const NAME = 'product-photo'
const MAX_WAIT = 900

/** 상품 화면의 사진이 다 그려질 때까지 기다림 (늦으면 그냥 넘어감). 전환 중에는 rAF가 멈추므로 setTimeout으로 봄 */
async function photoReady(productId: number) {
  const until = performance.now() + MAX_WAIT
  while (performance.now() < until) {
    const img = document.querySelector<HTMLImageElement>(`.detail[data-id="${productId}"] .gallery-main img`)
    if (img?.complete) return
    await new Promise((r) => setTimeout(r, 16))
  }
}

/**
 * 상품 링크를 누르면 누른 사진이 커지면서 상품 화면의 사진으로 이어짐 (View Transition).
 * BrowserRouter에서는 라우터의 viewTransition 옵션이 듣지 않아 브라우저 기능을 직접 씀.
 * 새 탭으로 열기 · 지원하지 않는 브라우저 · 움직임 줄이기일 때는 보통 링크 그대로.
 */
export function openWithPhoto(e: MouseEvent<HTMLElement>, photo: HTMLElement | null, productId: number, navigate: NavigateFunction) {
  if (e.defaultPrevented || e.button !== 0 || e.metaKey || e.ctrlKey || e.shiftKey || e.altKey) return
  if (!photo || !document.startViewTransition || window.matchMedia('(prefers-reduced-motion: reduce)').matches) return
  e.preventDefault()
  const root = document.documentElement
  photo.style.viewTransitionName = NAME
  root.classList.add('page-move') // 머리(메뉴)는 따로 움직여 두 겹으로 비치지 않게
  const t = document.startViewTransition(async () => {
    photo.style.viewTransitionName = ''
    root.classList.add('photo-move')
    navigate(`/product/${productId}`)
    await photoReady(productId)
  })
  t.ready.catch(() => {}) // 다른 전환이 끼어들면 움직임만 건너뜀 (화면 이동은 됨)
  t.finished.catch(() => {}).finally(() => root.classList.remove('photo-move', 'page-move'))
}
