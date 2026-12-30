import type { ReactNode } from 'react'
import { Link, useNavigate } from 'react-router-dom'
import { openWithPhoto } from '../motion/photoMove'
import { krw, type ProductSummary } from '../api/products'
import { colorHex } from '../site/colors'
import ProductImage from './ProductImage'

/**
 * 상품 카드 (2026-12-21 미니멀): 사진 · 이름 · 가격 한 줄 · 작은 글자 표시. 네모 표시 대신 글자만.
 * children: 카드 아래에 붙는 버튼 (예: 찜 목록의 찜 풀기)
 */
export default function ProductCard({ p, rank, children }: { p: ProductSummary; rank?: number; children?: ReactNode }) {
  const navigate = useNavigate()
  const colors = p.colors ? p.colors.split(',') : []
  const marks = [p.promoLabel, p.isNew ? 'NEW' : null, p.freeShippingYn === 'Y' ? '무료배송' : null].filter(Boolean)
  return (
    <li className={`card ${p.soldOut ? 'is-soldout' : ''}`}>
      <Link to={`/product/${p.productId}`} onClick={(e) => openWithPhoto(e, e.currentTarget.querySelector<HTMLElement>('.card-thumb'), p.productId, navigate)}>
        <div className={`card-thumb ${p.hoverImageUrl ? 'has-hover' : ''}`}>
          <ProductImage src={p.mainImageUrl} alt={p.productName} />
          {p.hoverImageUrl && <img className="card-hover" src={p.hoverImageUrl} alt="" loading="lazy" aria-hidden="true" />}
          {rank !== undefined && <span className="card-rank">{String(rank).padStart(2, '0')}</span>}
          {p.soldOut && <span className="card-soldout">품절</span>}
          <span className="card-go" aria-hidden="true">바로 보기</span>
        </div>
        <div className="card-body">
          <p className="card-name">{p.productName}</p>
          {p.summary && <p className="card-summary">{p.summary}</p>}
          <p className="card-price">
            {p.discountRate > 0 && <span className="card-rate">{p.discountRate}%</span>}
            <b>{krw(p.salePrice)}</b>
            {p.discountRate > 0 && <s>{krw(p.originalPrice)}</s>}
          </p>
          {colors.length > 1 && (
            <p className="card-dots" aria-label={`색상 ${colors.join(', ')}`}>
              {colors.slice(0, 6).map((c) => (
                <i key={c} style={{ background: colorHex(c) }} title={c} />
              ))}
              {colors.length > 6 && <span>+{colors.length - 6}</span>}
            </p>
          )}
          {(marks.length > 0 || p.reviewCount > 0) && (
            <p className="card-meta">
              {marks.map((m) => (
                <span key={m} className={m === p.promoLabel ? 'promo-tag' : m === 'NEW' ? 'mark-new' : ''}>
                  {m}
                </span>
              ))}
              {p.reviewCount > 0 && (
                <span>
                  리뷰 {p.reviewCount} · ★{p.rating}
                </span>
              )}
            </p>
          )}
        </div>
      </Link>
      {children}
    </li>
  )
}
