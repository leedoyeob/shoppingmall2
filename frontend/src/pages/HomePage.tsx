import { useCallback, useEffect, useRef, useState } from 'react'
import { Link } from 'react-router-dom'
import { fetchHome, type Home, type HomeReview, type ProductSummary } from '../api/products'
import Lookbook, { type LookScene } from '../components/Lookbook'
import ProductCard from '../components/ProductCard'
import ProductImage from '../components/ProductImage'
import Rail from '../components/Rail'
import Reveal from '../components/Reveal'
import { Stars } from '../components/Stars'
import { bigPhoto } from '../motion/bigPhoto'
import { useScrollFrame } from '../motion/useScrollFrame'
import { useSite } from '../site/useSite'

type Slide = { kicker: string; title: string; sub: string; link: string; cta: string; product: ProductSummary }

/**
 * 첫 화면 (2026-12-21 미니멀 편집숍 디자인): 큰 사진 두 장 배너 · 카테고리 사진 타일 · 넉넉한 여백의 상품 줄.
 * 빨간 띠·동그란 아이콘·네모 표시 없이 사진과 글씨로만.
 * 2026-12-30 움직임: 사진 한 장 배너 · 스크롤 룩북 · 스크롤 등장 · 옆으로 넘기는 줄 · 흐르는 세일 띠 (움직임 줄이기를 켜면 모두 멈춤).
 */
export default function HomePage() {
  const [data, setData] = useState<Home | null>(null)
  const [error, setError] = useState(false)
  const { topCategories } = useSite()

  useEffect(() => {
    fetchHome().then(setData).catch(() => setError(true))
  }, [])

  const maxSale = data?.maxSale ?? 0
  const slides = data ? heroSlides(data, topCategories.find((c) => c.categoryCode === 'OUTER')?.categoryId, topCategories.find((c) => c.categoryCode === 'SHOES')?.categoryId) : []
  const scenes = data ? lookScenes(data) : []

  return (
    <div className="home">
      {slides.length > 0 && <Hero slides={slides} />}
      {!data && !error && <div className="hero-skeleton" />}

      {data && (
        <Reveal className="home-section">
          <SectionHead kicker="Category" title="카테고리" />
          <ul className="cat-tiles">
            {topCategories.map((c) => {
              const img = data.tiles[String(c.categoryId)] ?? null
              return (
                <li key={c.categoryId}>
                  <Link to={`/category/${c.categoryId}`}>
                    <span className="cat-tile-img">
                      <ProductImage src={img} alt={c.categoryName} />
                    </span>
                    <span className="cat-tile-name">
                      {c.categoryName}
                      <em>{c.categoryCode}</em>
                    </span>
                  </Link>
                </li>
              )
            })}
          </ul>
        </Reveal>
      )}

      {error && <p className="error center">상품을 불러오지 못했습니다.</p>}
      {data && (
        <>
          <BestRail items={data.best} />
          {scenes.length > 1 && <Lookbook scenes={scenes} />}
          <CategoryTabs data={data} />
          {maxSale > 0 && <SaleTicker maxSale={maxSale} />}
          <Magazine items={data.newArrivals} />
          <SaleRail items={data.sale} />
          <ReviewRail items={data.reviews} />
        </>
      )}
    </div>
  )
}

function heroSlides(d: Home, outerId?: number, shoesId?: number): Slide[] {
  const { outer, shoes, sale } = d.hero
  const out: Slide[] = []
  if (outer) out.push({ kicker: '26 F/W Outerwear', title: '겨울을\n가볍게', sub: '코트·패딩·점퍼, 이번 시즌 아우터', link: outerId ? `/category/${outerId}` : '/shop', cta: '아우터 보기', product: outer })
  if (shoes) out.push({ kicker: 'Shoes', title: '오래 신을\n한 켤레', sub: '더비·로퍼·몽크, 발끝을 정리하는 구두', link: shoesId ? `/category/${shoesId}` : '/shop', cta: '신발 보기', product: shoes })
  if (sale) out.push({ kicker: 'Season Off', title: `시즌오프\n최대 ${d.maxSale}%`, sub: '이번 시즌 인기 상품을 가장 좋은 가격에', link: '/shop?sort=sale', cta: '세일 상품 보기', product: sale })
  return out
}

function lookScenes(d: Home): LookScene[] {
  const { coat, knit, shoes } = d.look
  const out: LookScene[] = []
  if (coat) out.push({ key: 'coat', kicker: 'Look — Coat', title: '코트 하나로\n끝나는 날', sub: '안을 단순하게 입을수록 코트가 또렷해집니다.', product: coat })
  if (knit) out.push({ key: 'knit', kicker: 'Look — Knit', title: '결이 살아\n있는 니트', sub: '셔츠 위에 겹쳐 입기 좋은 한 겹.', product: knit })
  if (shoes) out.push({ key: 'shoes', kicker: 'Look — Shoes', title: '발끝까지\n단정하게', sub: '바지 끝이 살짝 닿는 길이와 잘 어울립니다.', product: shoes })
  return out
}

/**
 * 큰 배너: 사진 한 장이 화면을 채우고 큰 글씨가 올라감. 스크롤하면 사진이 안쪽으로 줄어들며 다음 구역으로 이어짐 (--p).
 * 막대가 다 차면 다음 장 (마우스를 올리거나 멈춤을 누르면 멈춤)
 */
function Hero({ slides }: { slides: Slide[] }) {
  const [i, setI] = useState(0)
  const [stopped, setStopped] = useState(false)
  const ref = useRef<HTMLElement>(null)
  const draw = useCallback((el: HTMLElement) => {
    el.style.setProperty('--p', Math.min(1, Math.max(0, window.scrollY / el.offsetHeight)).toFixed(4))
  }, [])
  useScrollFrame(ref, draw)
  return (
    <section ref={ref} className={`hero${stopped ? ' stopped' : ''}`} aria-roledescription="carousel" aria-label="추천 상품 배너">
      <div className="hero-frame">
        {slides.map((s, k) => (
          <div key={s.kicker} className={`hero-slide${k === i ? ' on' : ''}`} inert={k !== i}>
            <picture className="hero-photo">
              <source media="(max-width: 900px)" srcSet={bigPhoto(s.product.mainImageUrl, 900, 1300) ?? undefined} />
              <img src={bigPhoto(s.product.mainImageUrl, 2000, 1200) ?? undefined} alt="" fetchPriority={k === 0 ? 'high' : 'low'} />
            </picture>
            <div className="hero-copy">
              <p className="hero-kicker">{s.kicker}</p>
              <h1 className="hero-title">{s.title}</h1>
              <p className="hero-sub">{s.sub}</p>
              <Link to={s.link} className="hero-link">
                {s.cta}
              </Link>
            </div>
            <Link to={`/product/${s.product.productId}`} className="hero-product">
              {s.product.productName} →
            </Link>
          </div>
        ))}
        <div className="hero-dots">
          {slides.map((x, k) => (
            <button key={x.kicker} type="button" className={k === i ? 'on' : ''} aria-label={`${k + 1}번째 배너`} aria-current={k === i} onClick={() => setI(k)}>
              <i onAnimationEnd={() => setI((i + 1) % slides.length)} />
            </button>
          ))}
          <span className="hero-count">
            {String(i + 1).padStart(2, '0')} / {String(slides.length).padStart(2, '0')}
          </span>
          <button type="button" className="hero-stop" aria-label={stopped ? '배너 자동 넘김 켜기' : '배너 자동 넘김 멈추기'} onClick={() => setStopped(!stopped)}>
            {stopped ? '재생' : '멈춤'}
          </button>
        </div>
      </div>
    </section>
  )
}

/** 베스트: 큰 순위 숫자, 옆으로 넘겨 봄 */
function BestRail({ items }: { items: ProductSummary[] }) {
  if (items.length === 0) return null
  return (
    <Reveal className="home-section home-best">
      <Rail label="베스트" head={<SectionHead kicker="Best" title="지금 많이 찾는 옷" more="/shop?sort=best" />}>
        {items.map((p, i) => (
          <ProductCard key={p.productId} p={p} rank={i + 1} />
        ))}
      </Rail>
    </Reveal>
  )
}

/** 흐르는 세일 띠: 같은 글을 두 벌 이어 끊김 없이 흐름. 읽어 주는 글은 링크 이름 하나 */
function SaleTicker({ maxSale }: { maxSale: number }) {
  const words = ['Season Off', `이번 시즌 인기 상품 최대 ${maxSale}%`, 'Sale', '세일 상품 보기 →']
  return (
    <Link to="/shop?sort=sale" className="ticker" aria-label={`시즌오프, 이번 시즌 인기 상품 최대 ${maxSale}% 할인. 세일 상품 보기`}>
      <span className="ticker-track" aria-hidden="true">
        {Array.from({ length: 8 }, (_, k) => words.map((w) => <span key={k + w}>{w}</span>))}
      </span>
    </Link>
  )
}

/** 최근 구매 후기: 별점으로 거르지 않고 최근 순 */
function ReviewRail({ items }: { items: HomeReview[] }) {
  if (items.length === 0) return null
  return (
    <Reveal className="home-section home-reviews">
      <Rail label="후기" head={<SectionHead kicker="Review" title="최근 구매 후기" />}>
        {items.map((r) => (
          <li key={r.reviewId}>
            <Link to={`/product/${r.productId}`} className="review-card">
              <span className="review-card-img">
                <ProductImage src={r.imageUrl} alt={r.productName} />
              </span>
              <span className="review-card-body">
                <Stars rating={r.rating} />
                <span className="review-card-text">{r.content}</span>
                <b>{r.productName}</b>
                <span className="review-card-by">
                  {r.writer}
                  {r.optionName && ` · ${r.optionName}`}
                </span>
              </span>
            </Link>
          </li>
        ))}
      </Rail>
    </Reveal>
  )
}

function SectionHead({ kicker, title, more }: { kicker: string; title: string; more?: string }) {
  return (
    <div className="section-head">
      <div>
        <p className="section-kicker">{kicker}</p>
        <h2>{title}</h2>
      </div>
      {more && (
        <Link to={more} className="more">
          전체 보기
        </Link>
      )}
    </div>
  )
}

/** 카테고리별 인기 상품: 글자 탭으로 바꿔 봄 */
function CategoryTabs({ data }: { data: Home }) {
  const { topCategories } = useSite()
  const tabs = topCategories.filter((c) => (data.categoryBest[String(c.categoryId)] ?? []).length > 0)
  const [picked, setPicked] = useState<number | null>(null)
  const cur = tabs.find((c) => c.categoryId === picked) ?? tabs[0]
  if (!cur) return null
  return (
    <Reveal className="home-section">
      <SectionHead kicker="Category Best" title="카테고리별 인기" more={`/category/${cur.categoryId}`} />
      <div className="tabs" role="tablist">
        {tabs.map((c) => (
          <button key={c.categoryId} type="button" role="tab" aria-selected={c.categoryId === cur.categoryId} className={c.categoryId === cur.categoryId ? 'on' : ''} onClick={() => setPicked(c.categoryId)}>
            {c.categoryName}
          </button>
        ))}
      </div>
      <ul className="grid tab-in" key={cur.categoryId}>
        {data.categoryBest[String(cur.categoryId)].slice(0, 8).map((p) => (
          <ProductCard key={p.productId} p={p} />
        ))}
      </ul>
    </Reveal>
  )
}

/** 새로 들어온 옷: 잡지처럼 큰 사진 하나와 작은 사진 넷을 엇갈려 놓음 */
function Magazine({ items }: { items: ProductSummary[] }) {
  if (items.length === 0) return null
  return (
    <Reveal className="home-section">
      <SectionHead kicker="New" title="새로 들어온 옷" more="/shop?sort=new" />
      <ul className="mag">
        {items.slice(0, 5).map((p) => (
          <ProductCard key={p.productId} p={p} />
        ))}
      </ul>
    </Reveal>
  )
}

function SaleRail({ items }: { items: ProductSummary[] }) {
  if (items.length === 0) return null
  return (
    <Reveal className="home-section home-sale">
      <Rail label="할인" head={<SectionHead kicker="Sale" title="할인 중인 옷" more="/shop?sort=sale" />}>
        {items.map((p) => (
          <ProductCard key={p.productId} p={p} />
        ))}
      </Rail>
    </Reveal>
  )
}
