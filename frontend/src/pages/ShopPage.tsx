import { useEffect, useState } from 'react'
import { Link, useLocation, useParams, useSearchParams } from 'react-router-dom'
import { fetchProducts, type ProductSummary, type Sort } from '../api/products'
import ProductCard from '../components/ProductCard'
import { useSite } from '../site/useSite'

const SORTS: { key: Sort; label: string }[] = [
  { key: 'new', label: '신상품' },
  { key: 'best', label: '인기순' },
  { key: 'sale', label: '할인율' },
  { key: 'price_asc', label: '낮은 가격' },
  { key: 'price_desc', label: '높은 가격' },
  { key: 'review', label: '리뷰 많은 순' },
]
/** 한 번에 보여 주는 상품 수 (더보기를 누르면 이만큼 더) */
const PAGE = 24

/** 상품 목록: /shop (전체) · /category/:id (카테고리와 하위) · /search?q= (검색) + 정렬 */
export default function ShopPage() {
  const { categoryId } = useParams()
  const { pathname } = useLocation()
  const [params, setParams] = useSearchParams()
  const searching = pathname === '/search'
  const q = searching ? (params.get('q') ?? '').trim() : ''
  const sort = (SORTS.find((s) => s.key === params.get('sort'))?.key ?? (searching ? 'best' : 'new')) as Sort
  const id = categoryId ? Number(categoryId) : null
  const { categories } = useSite()
  // 결과에 요청 키를 붙여 둠: 카테고리·정렬·검색어가 바뀌면 예전 결과는 안 보이고 "불러오는 중"
  const reqKey = `${id}|${sort}|${q}`
  const [res, setRes] = useState<{ key: string; items: ProductSummary[] | null; error: boolean } | null>(null)
  const [shown, setShown] = useState<{ key: string; n: number }>({ key: '', n: PAGE })

  useEffect(() => {
    let alive = true
    const key = `${id}|${sort}|${q}`
    if (searching && !q) return   // 검색어가 없으면 부르지 않음 (아래에서 빈 목록)
    fetchProducts(id, sort, q || undefined)
      .then((items) => alive && setRes({ key, items, error: false }))
      .catch(() => alive && setRes({ key, items: null, error: true }))
    return () => {
      alive = false
    }
  }, [id, sort, q, searching])
  const items = searching && !q ? [] : res?.key === reqKey ? res.items : null
  const error = res?.key === reqKey && res.error
  const limit = shown.key === reqKey ? shown.n : PAGE

  const current = categories.find((c) => c.categoryId === id)
  const parent = current?.parentCategoryId ? categories.find((c) => c.categoryId === current.parentCategoryId) : current
  const subs = parent ? categories.filter((c) => c.parentCategoryId === parent.categoryId) : []
  const title = searching ? 'SEARCH' : current ? current.categoryCode.split('-')[0] : sort === 'best' ? 'BEST' : sort === 'sale' ? 'SALE' : 'NEW'
  const subtitle = searching
    ? q ? `‘${q}’ 검색 결과` : '검색어를 입력해 주세요'
    : current ? current.categoryName : sort === 'best' ? '지금 가장 많이 찾는 상품' : sort === 'sale' ? '할인 중인 상품' : '전체 상품'
  const pages = items ? Math.max(1, Math.ceil(items.length / PAGE)) : 1
  const page = Math.min(pages, Math.ceil(limit / PAGE))

  return (
    <section className="section list-page">
      <div className="list-head">
        <h1>{parent && parent !== current ? parent.categoryCode : title}</h1>
        <p>{subtitle}</p>
      </div>

      {subs.length > 0 && parent && (
        <nav className="sub-cats">
          <Link to={`/category/${parent.categoryId}`} className={current === parent ? 'on' : ''}>
            ALL
          </Link>
          {subs.map((s) => (
            <Link key={s.categoryId} to={`/category/${s.categoryId}`} className={s.categoryId === id ? 'on' : ''}>
              {s.categoryName}
            </Link>
          ))}
        </nav>
      )}

      {searching && <SearchBox key={q} initial={q} onSearch={(word) => setParams({ q: word })} />}

      <div className="list-tools">
        <span>
          {items ? (
            <>
              <b className="count">{items.length}</b>개 상품
            </>
          ) : (
            '불러오는 중…'
          )}
        </span>
        <div className="sorts">
          {SORTS.map((s) => (
            <button
              key={s.key}
              type="button"
              className={s.key === sort ? 'on' : ''}
              onClick={() =>
                setParams((p) => {
                  p.set('sort', s.key)
                  return p
                })
              }
            >
              {s.label}
            </button>
          ))}
        </div>
      </div>

      {error && <p className="error center">상품을 불러오지 못했습니다.</p>}
      {items && items.length === 0 && (
        <p className="empty">{searching && q ? `‘${q}’에 맞는 상품이 없습니다. 다른 낱말로 찾아 보세요.` : '아직 상품이 없습니다.'}</p>
      )}
      {items && (
        <ul className="grid">
          {items.slice(0, limit).map((p) => (
            <ProductCard key={p.productId} p={p} />
          ))}
        </ul>
      )}
      {items && items.length > limit && (
        <div className="more-wrap">
          <button type="button" className="more-btn" onClick={() => setShown({ key: reqKey, n: limit + PAGE })}>
            상품 더보기 <span>{page} / {pages}</span>
          </button>
        </div>
      )}
    </section>
  )
}

function SearchBox({ initial, onSearch }: { initial: string; onSearch: (q: string) => void }) {
  const [v, setV] = useState(initial)
  return (
    <form
      className="search-form inline"
      onSubmit={(e) => {
        e.preventDefault()
        if (v.trim()) onSearch(v.trim())
      }}
    >
      <input value={v} onChange={(e) => setV(e.target.value)} placeholder="상품명·카테고리로 찾기" aria-label="검색어" />
      <button type="submit">검색</button>
    </form>
  )
}
