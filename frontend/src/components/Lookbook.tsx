import { useCallback, useRef, useState } from 'react'
import { Link, useNavigate } from 'react-router-dom'
import { krw, type ProductSummary } from '../api/products'
import { openWithPhoto } from '../motion/photoMove'
import { bigPhoto } from '../motion/bigPhoto'
import { useScrollFrame } from '../motion/useScrollFrame'
import ProductImage from './ProductImage'

export type LookScene = { key: string; kicker: string; title: string; sub: string; product: ProductSummary }

/**
 * 스크롤 룩북: 화면이 멈춘 채 스크롤하면 다음 장면이 아래에서 덮으며 올라옴.
 * 장면마다 한 화면 높이만큼 스크롤함. 움직임 줄이기를 켜면 장면이 아래로 나란히 놓임 (index.css)
 */
export default function Lookbook({ scenes }: { scenes: LookScene[] }) {
  const ref = useRef<HTMLElement>(null)
  const [now, setNow] = useState(0)
  const navigate = useNavigate()
  const n = scenes.length

  const draw = useCallback(
    (el: HTMLElement) => {
      const stage = el.firstElementChild as HTMLElement
      const top = parseFloat(getComputedStyle(stage).top) || 0
      const room = el.offsetHeight - stage.offsetHeight
      const t = Math.min(1, Math.max(0, (top - el.getBoundingClientRect().top) / room)) * n
      el.querySelectorAll<HTMLElement>('.look-scene').forEach((s, k) => {
        // k번째 장면은 앞 장면의 끝 무렵(k-0.45)에 올라오기 시작해 k+0.15에 다 덮음
        const shown = k === 0 ? 1 : Math.min(1, Math.max(0, (t - (k - 0.45)) / 0.6))
        s.style.setProperty('--shown', shown.toFixed(4))
        s.style.setProperty('--drift', Math.min(1, Math.max(0, (t - k + 0.45) / 1.45)).toFixed(4))
      })
      setNow(Math.min(n - 1, Math.max(0, Math.floor(t + 0.15))))
    },
    [n],
  )
  useScrollFrame(ref, draw)

  const goTo = (k: number) => {
    const el = ref.current
    if (!el) return
    const stage = el.firstElementChild as HTMLElement
    const top = parseFloat(getComputedStyle(stage).top) || 0
    const room = el.offsetHeight - stage.offsetHeight
    window.scrollTo({ top: window.scrollY + el.getBoundingClientRect().top - top + (room * (k + 0.35)) / n, behavior: 'smooth' })
  }

  return (
    <section className="look" ref={ref} style={{ ['--n' as string]: n }} aria-label="룩북">
      <div className="look-stage">
        {scenes.map((s, k) => {
          const p = s.product
          return (
            <article key={s.key} className={`look-scene${k === now ? ' on' : ''}`} style={{ ['--shown' as string]: k === 0 ? 1 : 0 }}>
              <div className="look-photo">
                <ProductImage src={bigPhoto(p.mainImageUrl, 1200, 1500)} alt={p.productName} />
              </div>
              <div className="look-copy">
                <p className="look-kicker">{s.kicker}</p>
                <h2>{s.title}</h2>
                <p className="look-sub">{s.sub}</p>
                <Link to={`/product/${p.productId}`} className="look-product" onFocus={() => k !== now && goTo(k)}
                  onClick={(e) => openWithPhoto(e, e.currentTarget.closest('.look-scene')!.querySelector<HTMLElement>('.look-photo'), p.productId, navigate)}>
                  <span>
                    <b>{p.productName}</b>
                    <span>
                      {p.discountRate > 0 && <em>{p.discountRate}%</em>} {krw(p.salePrice)}
                    </span>
                  </span>
                  <i aria-hidden="true">→</i>
                </Link>
              </div>
            </article>
          )
        })}
        <div className="look-nav">
          {scenes.map((s, k) => (
            <button key={s.key} type="button" className={k === now ? 'on' : ''} aria-label={`룩북 ${k + 1}번째 장면`} aria-current={k === now} onClick={() => goTo(k)}>
              {String(k + 1).padStart(2, '0')}
            </button>
          ))}
        </div>
      </div>
    </section>
  )
}
