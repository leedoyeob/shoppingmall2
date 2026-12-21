import { useEffect, useState } from 'react'
import { Link } from 'react-router-dom'
import { fetchHome, type Home, type ProductSummary } from '../api/products'
import ProductCard from '../components/ProductCard'
import ProductImage from '../components/ProductImage'
import { useSite } from '../site/useSite'

type Slide = { kicker: string; title: string; sub: string; link: string; cta: string; items: ProductSummary[] }

/**
 * 첫 화면 (2026-12-21 미니멀 편집숍 디자인): 큰 사진 두 장 배너 · 카테고리 사진 타일 · 넉넉한 여백의 상품 줄.
 * 빨간 띠·동그란 아이콘·네모 표시 없이 사진과 글씨로만.
 */
export default function HomePage() {
  const [data, setData] = useState<Home | null>(null)
  const [error, setError] = useState(false)
  const { topCategories } = useSite()

  useEffect(() => {
    fetchHome().then(setData).catch(() => setError(true))
  }, [])

  const catBest = (code: string) => {
    const c = topCategories.find((x) => x.categoryCode === code)
    return c && data ? (data.categoryBest[String(c.categoryId)] ?? []) : []
  }
  const outer = topCategories.find((x) => x.categoryCode === 'OUTER')
  const maxSale = data?.sale[0]?.discountRate ?? 0
  const slides: Slide[] = data
    ? [
        { kicker: '26 F/W Outerwear', title: '겨울을 준비하는\n가장 쉬운 방법', sub: '코트·패딩·블루종, 이번 시즌 새로 나온 아우터', link: outer ? `/category/${outer.categoryId}` : '/shop', cta: '아우터 보기', items: catBest('OUTER').slice(0, 2) },
        { kicker: 'New Arrivals', title: '이번 주\n새로 들어온 옷', sub: '매주 업데이트되는 신상품을 먼저 만나 보세요', link: '/shop?sort=new', cta: '신상품 보기', items: data.newArrivals.slice(0, 2) },
        { kicker: 'Season Off', title: `시즌오프\n최대 ${maxSale}%`, sub: '이번 시즌 인기 상품을 가장 좋은 가격에', link: '/shop?sort=sale', cta: '세일 상품 보기', items: data.sale.slice(0, 2) },
      ]
    : []

  return (
    <div className="home">
      {data && <Hero slides={slides} />}
      {!data && !error && <div className="hero-skeleton" />}

      {data && (
        <section className="home-section">
          <SectionHead kicker="Category" title="카테고리" />
          <ul className="cat-tiles">
            {topCategories.map((c) => {
              const img = data.categoryBest[String(c.categoryId)]?.[0]?.mainImageUrl ?? null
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
        </section>
      )}

      {error && <p className="error center">상품을 불러오지 못했습니다.</p>}
      {data && (
        <>
          <Section kicker="Best" title="지금 많이 찾는 옷" more="/shop?sort=best" items={data.best} ranked />
          <CategoryTabs data={data} />
          {maxSale > 0 && (
            <Link to="/shop?sort=sale" className="home-band">
              <span className="home-band-kicker">Season Off</span>
              <b>이번 시즌 인기 상품 최대 {maxSale}% 할인</b>
              <span className="home-band-link">세일 상품 보기</span>
            </Link>
          )}
          <Section kicker="New" title="새로 들어온 옷" more="/shop?sort=new" items={data.newArrivals} />
          <Section kicker="Sale" title="할인 중인 옷" more="/shop?sort=sale" items={data.sale} />
        </>
      )}
    </div>
  )
}

/** 큰 배너: 왼쪽 글, 오른쪽 사진 두 장. 6초마다 다음 장, 점을 눌러 이동 */
function Hero({ slides }: { slides: Slide[] }) {
  const [i, setI] = useState(0)
  useEffect(() => {
    const t = setInterval(() => setI((x) => (x + 1) % slides.length), 6000)
    return () => clearInterval(t)
  }, [slides.length])
  const s = slides[i]
  return (
    <section className="hero" aria-roledescription="carousel">
      <div className="hero-copy" key={i}>
        <p className="hero-kicker">{s.kicker}</p>
        <h1 className="hero-title">{s.title}</h1>
        <p className="hero-sub">{s.sub}</p>
        <Link to={s.link} className="hero-link">
          {s.cta}
        </Link>
        <div className="hero-dots">
          {slides.map((x, k) => (
            <button key={x.kicker} type="button" className={k === i ? 'on' : ''} aria-label={`${k + 1}번째 배너`} onClick={() => setI(k)} />
          ))}
          <span className="hero-count">
            {String(i + 1).padStart(2, '0')} / {String(slides.length).padStart(2, '0')}
          </span>
        </div>
      </div>
      <div className="hero-items" key={`items-${i}`}>
        {s.items.map((p) => (
          <Link key={p.productId} to={`/product/${p.productId}`} className="hero-item">
            <ProductImage src={p.mainImageUrl} alt={p.productName} />
            <span className="hero-item-name">{p.productName}</span>
          </Link>
        ))}
      </div>
    </section>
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
    <section className="home-section">
      <SectionHead kicker="Category Best" title="카테고리별 인기" more={`/category/${cur.categoryId}`} />
      <div className="tabs" role="tablist">
        {tabs.map((c) => (
          <button key={c.categoryId} type="button" role="tab" aria-selected={c.categoryId === cur.categoryId} className={c.categoryId === cur.categoryId ? 'on' : ''} onClick={() => setPicked(c.categoryId)}>
            {c.categoryName}
          </button>
        ))}
      </div>
      <ul className="grid">
        {data.categoryBest[String(cur.categoryId)].slice(0, 8).map((p) => (
          <ProductCard key={p.productId} p={p} />
        ))}
      </ul>
    </section>
  )
}

function Section({ kicker, title, more, items, ranked }: { kicker: string; title: string; more: string; items: ProductSummary[]; ranked?: boolean }) {
  if (items.length === 0) return null
  return (
    <section className="home-section">
      <SectionHead kicker={kicker} title={title} more={more} />
      <ul className="grid">
        {items.slice(0, 8).map((p, i) => (
          <ProductCard key={p.productId} p={p} rank={ranked ? i + 1 : undefined} />
        ))}
      </ul>
    </section>
  )
}
