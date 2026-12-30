import { useEffect, useState, type FormEvent } from 'react'
import { Link, useSearchParams } from 'react-router-dom'
import { when } from '../api/orders'
import { fetchAdminProducts, fetchCategories, pagesOf, PRODUCT_STATUS, type Category, type Page, type ProductRow } from '../api/adminProducts'
import { msg, n } from './adminFormat'
import { Pager } from './adminKit'
import { useAdmin } from './useAdmin'
import HiddenNote from './HiddenNote'
import ProductImage from '../components/ProductImage'

/** 상품 목록 (메뉴 '상품'): 찾기 · 카테고리 · 판매상태 · 안전재고 이하 */
export default function AdminProductsPage() {
  const { admin } = useAdmin()
  const canDo = admin?.menus.상품 === '처리'
  const [params, setParams] = useSearchParams()
  const f = {
    q: params.get('q') ?? '',
    categoryId: params.get('categoryId') ?? '',
    status: params.get('status') ?? '',
    saleType: params.get('saleType') ?? '',
    low: params.get('low') === 'true',
    all: params.get('all') === 'true',
    page: Number(params.get('page') ?? '1') || 1,
  }
  const key = JSON.stringify(f)
  const [data, setData] = useState<{ key: string; page: Page<ProductRow>; off: number } | null>(null)
  const [cats, setCats] = useState<Category[]>([])
  const [error, setError] = useState<string | null>(null)
  const [input, setInput] = useState(f.q)

  useEffect(() => {
    fetchCategories().then(setCats).catch(() => {})
  }, [])
  useEffect(() => {
    let stop = false
    // 처음 목록에서는 판매중지를 접어 둠. 찾기·안전재고·상태를 고르면 판매중지도 함께 나옴
    const { all, ...cond } = JSON.parse(key) as typeof f
    const canHide = !cond.status && !cond.q && !cond.low
    Promise.all([
      fetchAdminProducts({ ...cond, hideOff: canHide && !all }),
      canHide ? fetchAdminProducts({ ...cond, status: '판매중지', page: 1 }).then((p) => p.total) : 0,
    ])
      .then(([p, off]) => !stop && (setData({ key, page: p, off }), setError(null)))
      .catch((e) => !stop && setError(msg(e)))
    return () => {
      stop = true
    }
  }, [key])

  const go = (patch: Partial<typeof f>) => {
    const next = { ...f, page: 1, ...patch }
    setParams(Object.fromEntries(Object.entries(next).filter(([k, v]) => v !== '' && v !== false && !(k === 'page' && v === 1)).map(([k, v]) => [k, String(v)])))
  }
  const search = (e: FormEvent) => {
    e.preventDefault()
    go({ q: input.trim() })
  }
  const d = data?.key === key ? data.page : null

  return (
    <>
      <h1 className="admin-title">
        상품
        {canDo && (
          <Link to="/admin/products/new" className="line-btn small-btn">
            상품 등록
          </Link>
        )}
        <Link to="/admin/categories" className="line-btn small-btn">카테고리</Link>
        {canDo && <Link to="/admin/products/import" className="line-btn small-btn">일괄 등록</Link>}
      </h1>
      <div className="admin-tabs" role="tablist">
        {['', ...PRODUCT_STATUS].map((s) => (
          <button key={s} type="button" role="tab" aria-selected={f.status === s} className={f.status === s ? 'on' : ''} onClick={() => go({ status: s, all: false })}>
            {s || '전체'}
          </button>
        ))}
      </div>
      <form className="admin-search" onSubmit={search}>
        <select value={f.categoryId} onChange={(e) => go({ categoryId: e.target.value })} aria-label="카테고리">
          <option value="">카테고리 전체</option>
          {cats.map((c) => (
            <option key={c.categoryId} value={c.categoryId}>
              {c.parentName} › {c.categoryName}
            </option>
          ))}
        </select>
        <select value={f.saleType} onChange={(e) => go({ saleType: e.target.value })} aria-label="판매구분">
          <option value="">판매·비매품</option>
          <option value="판매">판매</option>
          <option value="비매품">비매품</option>
        </select>
        <input value={input} onChange={(e) => setInput(e.target.value)} placeholder="상품코드 · 상품 이름" aria-label="상품 찾기" />
        <button type="submit">찾기</button>
        <label className="check small">
          <input type="checkbox" checked={f.low} onChange={(e) => go({ low: e.target.checked })} /> 안전재고 이하
        </label>
      </form>
      {error && <p className="error">{error}</p>}
      {d && <HiddenNote what="판매중지 상품" count={data?.off ?? 0} all={f.all} onToggle={() => go({ all: !f.all })} />}
      {!d ? (
        !error && <p className="muted">불러오는 중…</p>
      ) : d.rows.length === 0 ? (
        <p className="empty">상품이 없습니다.</p>
      ) : (
        <>
          <p className="muted small">{n(d.total)}개</p>
          <table className="admin-table">
            <thead>
              <tr>
                <th />
                <th>상품</th>
                <th>카테고리</th>
                <th>상태</th>
                <th className="num">정가</th>
                <th className="num">판매가</th>
                <th className="num">옵션</th>
                <th className="num">재고</th>
                <th>바뀐 때</th>
              </tr>
            </thead>
            <tbody>
              {d.rows.map((p) => (
                <tr key={p.productId} className={p.productStatus === '판매중지' ? 'is-off' : ''}>
                  <td>{p.mainImage ? <ProductImage src={p.mainImage} alt="" className="admin-thumb" /> : <span className="admin-thumb empty-thumb">사진 없음</span>}</td>
                  <td>
                    <Link to={`/admin/products/${p.productId}`} className="underline">
                      {p.productName}
                    </Link>
                    <div className="muted small">
                      {p.productCode}
                      {p.saleType === '비매품' && ' · 비매품'}
                    </div>
                  </td>
                  <td className="small">{p.categoryName}</td>
                  <td>
                    <span className={`admin-status ${p.productStatus === '판매중' ? '' : 'line'}`}>{p.productStatus}</span>
                  </td>
                  <td className="num">{n(p.originalPrice)}</td>
                  <td className="num">{n(p.salePrice)}</td>
                  <td className="num">{p.optionCount}</td>
                  <td className="num">
                    {n(p.totalStock)}
                    {p.lowStock > 0 && <div className="error small">안전재고 이하 {p.lowStock}</div>}
                  </td>
                  <td className="small">{when(p.updatedAt)}</td>
                </tr>
              ))}
            </tbody>
          </table>
          <Pager page={f.page} pages={pagesOf(d)} go={(p) => go({ page: p })} />
        </>
      )}
    </>
  )
}
