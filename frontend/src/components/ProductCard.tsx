import type { ReactNode } from 'react'
import { Link } from 'react-router-dom'
import { krw, type ProductSummary } from '../api/products'
import { colorHex } from '../site/colors'
import ProductImage from './ProductImage'

/** children: 카드 아래에 붙는 버튼 (예: 찜 목록의 찜 풀기) */
export default function ProductCard({ p, rank, children }: { p: ProductSummary; rank?: number; children?: ReactNode }) {
  const colors = p.colors ? p.colors.split(',') : []
  return (
    <li className={`card ${p.soldOut ? 'is-soldout' : ''}`}>
      <Link to={`/product/${p.productId}`}>
        <div className={`card-thumb ${p.hoverImageUrl ? 'has-hover' : ''}`}>
          <ProductImage src={p.mainImageUrl} alt={p.productName} />
          {p.hoverImageUrl && <img className="card-hover" src={p.hoverImageUrl} alt="" loading="lazy" aria-hidden="true" />}
          {rank !== undefined && <span className="card-rank">{rank}</span>}
          {p.soldOut && <span className="card-soldout">SOLD OUT</span>}
        </div>
        <div className="card-body">
          {colors.length > 0 && (
            <p className="card-dots" aria-label={`색상 ${colors.join(', ')}`}>
              {colors.slice(0, 7).map((c) => (
                <i key={c} style={{ background: colorHex(c) }} title={c} />
              ))}
              {colors.length > 7 && <span>+{colors.length - 7}</span>}
            </p>
          )}
          <p className="card-name">
            {p.productName}
            {p.colorCount > 1 && <span className="card-colors"> ({p.colorCount}color)</span>}
          </p>
          {p.summary && <p className="card-summary">{p.summary}</p>}
          <p className="card-price">
            {p.discountRate > 0 && <span className="card-rate">{p.discountRate}%</span>}
            <b>{krw(p.salePrice)}</b>
            {p.discountRate > 0 && <s>{krw(p.originalPrice)}</s>}
          </p>
          <p className="card-meta">
            {p.promoLabel && <span className="tag promo-tag">{p.promoLabel}</span>}
            {p.isNew && <span className="tag new">NEW</span>}
            {p.discountRate >= 20 && <span className="tag sale">SALE</span>}
            {p.freeShippingYn === 'Y' && <span className="tag">무료배송</span>}
            {p.reviewCount > 0 && (
              <span>
                리뷰 {p.reviewCount} · ★{p.rating}
              </span>
            )}
          </p>
        </div>
      </Link>
      {children}
    </li>
  )
}
