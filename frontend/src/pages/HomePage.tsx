import { useEffect, useState } from 'react'
import { Link } from 'react-router-dom'
import { fetchHome, type Home, type ProductSummary } from '../api/products'
import ProductCard from '../components/ProductCard'
import ProductImage from '../components/ProductImage'
import { useSite } from '../site/useSite'

type Slide = { kicker: string; title: string; sub: string; link: string; tone: string; items: ProductSummary[] }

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
  const slides: Slide[] = data
    ? [
        { kicker: "26 F/W OUTER COLLECTION", title: '겨울을 준비하는\n가장 쉬운 방법', sub: '코트·패딩·블루종, 이번 시즌 새로 나온 아우터', link: outer ? `/category/${outer.categoryId}` : '/shop', tone: 'dark', items: catBest('OUTER').slice(0, 3) },
        { kicker: 'SEASON OFF', title: `최대 ${data.sale[0]?.discountRate ?? 0}%\n시즌오프 세일`, sub: '인기 상품을 가장 좋은 가격에', link: '/shop?sort=sale', tone: 'sand', items: data.sale.slice(0, 3) },
        { kicker: 'NEW ARRIVALS', title: '이번 주\n새로 들어온 상품', sub: '매주 업데이트되는 신상품을 먼저 만나 보세요', link: '/shop?sort=new', tone: 'stone', items: data.newArrivals.slice(0, 3) },
      ]
    : []

  return (
    <>
      {data && <Hero slides={slides} />}
      {!data && !error && <div className="hero-skeleton" />}

      <nav className="cat-circles" aria-label="카테고리 바로가기">
        <Link to="/shop?sort=new">
          <span className="cat-circle text">NEW</span>
          <b>신상품</b>
        </Link>
        <Link to="/shop?sort=best">
          <span className="cat-circle text">BEST</span>
          <b>베스트</b>
        </Link>
        {topCategories.map((c) => {
          const img = data?.categoryBest[String(c.categoryId)]?.[0]?.mainImageUrl ?? null
          return (
            <Link key={c.categoryId} to={`/category/${c.categoryId}`}>
              <span className="cat-circle">
                <ProductImage src={img} alt={c.categoryName} />
              </span>
              <b>{c.categoryName}</b>
            </Link>
          )
        })}
        <Link to="/shop?sort=sale">
          <span className="cat-circle text sale">SALE</span>
          <b>할인</b>
        </Link>
      </nav>

      {error && <p className="error center">상품을 불러오지 못했습니다.</p>}
      {data && (
        <>
          <Section title="TODAY BEST" sub="실시간으로 가장 사랑받는 상품" more="/shop?sort=best" items={data.best} ranked />
          <CategoryTabs data={data} />
          <div className="promo-tiles">
            <Link to="/shop?sort=sale" className="promo dark">
              <span>SEASON OFF</span>
              <b>최대 {data.sale[0]?.discountRate ?? 0}% 할인</b>
              <em>지금 바로 보기 →</em>
            </Link>
            <Link to="/shop?sort=new" className="promo light">
              <span>WEEKLY NEW</span>
              <b>매주 새 상품 업데이트</b>
              <em>신상품 보기 →</em>
            </Link>
          </div>
          <Section title="NEW ARRIVALS" sub="이번 주 새로 들어온 상품" more="/shop?sort=new" items={data.newArrivals} />
          <Section title="SALE" sub="할인 폭이 큰 상품부터" more="/shop?sort=sale" items={data.sale} />
        </>
      )}
    </>
  )
}

/** 큰 배너: 5초마다 다음 장, 점을 눌러 이동 */
function Hero({ slides }: { slides: Slide[] }) {
  const [i, setI] = useState(0)
  useEffect(() => {
    const t = setInterval(() => setI((x) => (x + 1) % slides.length), 5000)
    return () => clearInterval(t)
  }, [slides.length])
  const s = slides[i]
  return (
    <section className={`hero tone-${s.tone}`} aria-roledescription="carousel">
      <div className="hero-copy" key={i}>
        <p className="hero-kicker">{s.kicker}</p>
        <h1 className="hero-title">{s.title}</h1>
        <p className="hero-sub">{s.sub}</p>
        <Link to={s.link} className="hero-link">
          SHOP NOW →
        </Link>
      </div>
      <div className="hero-items" key={`items-${i}`}>
        {s.items.map((p) => (
          <Link key={p.productId} to={`/product/${p.productId}`} className="hero-item">
            <ProductImage src={p.mainImageUrl} alt={p.productName} />
          </Link>
        ))}
      </div>
      <div className="hero-dots">
        {slides.map((x, k) => (
          <button key={x.kicker} type="button" className={k === i ? 'on' : ''} aria-label={`${k + 1}번째 배너`} onClick={() => setI(k)} />
        ))}
        <span className="hero-count">
          {i + 1} / {slides.length}
        </span>
      </div>
    </section>
  )
}

/** 카테고리별 인기 상품: 탭으로 바꿔 봄 */
function CategoryTabs({ data }: { data: Home }) {
  const { topCategories } = useSite()
  const tabs = topCategories.filter((c) => (data.categoryBest[String(c.categoryId)] ?? []).length > 0)
  const [picked, setPicked] = useState<number | null>(null)
  const cur = tabs.find((c) => c.categoryId === picked) ?? tabs[0]
  if (!cur) return null
  return (
    <section className="section">
      <div className="section-head">
        <h2>CATEGORY BEST</h2>
        <p>카테고리별 인기 상품</p>
        <Link to={`/category/${cur.categoryId}`} className="more">
          MORE
        </Link>
      </div>
      <div className="tabs" role="tablist">
        {tabs.map((c) => (
          <button key={c.categoryId} type="button" role="tab" aria-selected={c.categoryId === cur.categoryId} className={c.categoryId === cur.categoryId ? 'on' : ''} onClick={() => setPicked(c.categoryId)}>
            {c.categoryCode}
          </button>
        ))}
      </div>
      <ul className="grid">
        {data.categoryBest[String(cur.categoryId)].map((p) => (
          <ProductCard key={p.productId} p={p} />
        ))}
      </ul>
    </section>
  )
}

function Section({ title, sub, more, items, ranked }: { title: string; sub: string; more: string; items: ProductSummary[]; ranked?: boolean }) {
  if (items.length === 0) return null
  return (
    <section className="section">
      <div className="section-head">
        <h2>{title}</h2>
        <p>{sub}</p>
        <Link to={more} className="more">
          MORE
        </Link>
      </div>
      <ul className="grid">
        {items.map((p, i) => (
          <ProductCard key={p.productId} p={p} rank={ranked ? i + 1 : undefined} />
        ))}
      </ul>
    </section>
  )
}
