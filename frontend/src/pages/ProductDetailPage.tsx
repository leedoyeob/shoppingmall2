import { useEffect, useMemo, useState } from 'react'
import { Link, useNavigate, useParams } from 'react-router-dom'
import { EASY_PAYS, saveCheckout, savePick, until, type Checkout } from '../api/orders'
import { useAuth } from '../auth/useAuth'
import { addToCart } from '../api/cart'
import { useCartCount } from '../cart/useCartCount'
import { fetchProduct, fetchWishIds, krw, setWish, type ProductDetail, type ProductOption, type ProductSummary, type SizeSpec } from '../api/products'
import { ApiFailure } from '../api/client'
import ProductImage from '../components/ProductImage'
import ProductCard from '../components/ProductCard'
import ProductReviews from '../components/ProductReviews'
import ProductQna from '../components/ProductQna'
import RestockAsk from '../components/RestockAsk'

type Picked = { optionSeq: number; qty: number }

const won = (n: number) => n.toLocaleString('ko-KR')

export default function ProductDetailPage() {
  const productId = useParams().productId ?? ''
  // 고른 값(색·사진·옵션)은 상품 번호와 같이 둠 → 다른 상품으로 가면 저절로 처음 상태
  const [res, setRes] = useState<{ id: string; d: ProductDetail | null; error: string | null } | null>(null)
  const [cartMsg, setCartMsg] = useState<{ ok: boolean; text: string; login?: boolean; cart?: boolean } | null>(null)
  const [need, setNeed] = useState<string | null>(null)
  const { member } = useAuth()
  // 찜한 상품 번호들 (회원만, 처음 한 번 불러옴)
  const [wishIds, setWishIds] = useState<number[]>([])
  const [wishBusy, setWishBusy] = useState(false)
  const [adding, setAdding] = useState(false)
  const { refresh: refreshCart } = useCartCount()
  const navigate = useNavigate()
  const [sel, setSel] = useState<{ id: string; color: string | null; imageIdx: number; picked: Picked[] } | null>(null)

  useEffect(() => {
    let alive = true
    window.scrollTo(0, 0)
    fetchProduct(Number(productId))
      .then((d) => alive && setRes({ id: productId, d, error: null }))
      .catch((e) => alive && setRes({ id: productId, d: null, error: e instanceof ApiFailure ? e.message : '상품을 불러오지 못했습니다.' }))
    return () => {
      alive = false
    }
  }, [productId])

  useEffect(() => {
    if (!member) return
    let alive = true
    fetchWishIds()
      .then((ids) => alive && setWishIds(ids))
      .catch(() => {})
    return () => {
      alive = false
    }
  }, [member])

  const mine = res !== null && res.id === productId ? res : null
  const d = mine?.d ?? null
  const error = mine?.error ?? null
  const defaultColor = d ? ((d.options.find((o) => o.buyable) ?? d.options[0])?.colorName ?? null) : null
  const cur: { id: string; color: string | null; imageIdx: number; picked: Picked[] } =
    sel !== null && sel.id === productId ? sel : { id: productId, color: defaultColor, imageIdx: 0, picked: [] }
  const color = cur.color
  const imageIdx = cur.imageIdx
  const picked = cur.picked
  const setColor = (c: string) => setSel({ ...cur, color: c, imageIdx: 0 })
  const setImageIdx = (i: number) => setSel({ ...cur, imageIdx: i })
  const setPicked = (f: (l: Picked[]) => Picked[]) => setSel({ ...cur, picked: f(cur.picked) })

  const colors = useMemo(() => [...new Set(d?.options.map((o) => o.colorName) ?? [])], [d])
  // 고른 색의 사진이 있으면 그 사진들, 없으면 대표 + 색 공통 추가 사진
  const images = useMemo(() => {
    if (!d) return []
    const gallery = d.images.filter((i) => i.imageType !== '상세')
    const ofColor = gallery.filter((i) => i.imageType !== '대표' && i.colorName === color)
    return ofColor.length > 0 ? ofColor : gallery.filter((i) => i.colorName === null)
  }, [d, color])
  const detailImages = useMemo(() => (d ? d.images.filter((i) => i.imageType === '상세') : []), [d])

  if (error)
    return (
      <div className="empty">
        <p>{error}</p>
        <Link to="/shop?sort=new" className="hero-link dark">
          다른 상품 보기 →
        </Link>
      </div>
    )
  if (!d) return <p className="center muted">불러오는 중…</p>
  const p = d.product
  const sizes = d.options.filter((o) => o.colorName === color)
  const optionOf = (seq: number) => d.options.find((o) => o.optionSeq === seq)!
  const total = picked.reduce((s, x) => s + (p.salePrice + optionOf(x.optionSeq).addPrice) * x.qty, 0)
  const qtyTotal = picked.reduce((s, x) => s + x.qty, 0)
  const colorSoldOut = (c: string) => !d.options.some((o) => o.colorName === c && o.buyable)
  const allSoldOut = p.productStatus === '품절' || !d.options.some((o) => o.buyable)

  const wished = member !== null && wishIds.includes(p.productId)

  function pick(o: ProductOption) {
    if (!o.buyable) return
    setNeed(null)
    setPicked((list) => (list.some((x) => x.optionSeq === o.optionSeq) ? list : [...list, { optionSeq: o.optionSeq, qty: 1 }]))
  }
  function setQty(seq: number, qty: number) {
    const max = optionOf(seq).stockLeft ?? 99
    setPicked((list) => list.map((x) => (x.optionSeq === seq ? { ...x, qty: Math.min(Math.max(1, qty), max) } : x)))
  }

  /** 고른 옵션이 없으면 안내만 */
  function ready() {
    if (picked.length > 0) return true
    setNeed(colors.length > 1 ? '색상과 사이즈를 골라 주세요.' : '사이즈를 골라 주세요.')
    return false
  }

  async function addCart() {
    if (!ready()) return
    setAdding(true)
    setCartMsg(null)
    try {
      await addToCart(picked.map((x) => ({ productId: p.productId, optionSeq: x.optionSeq, quantity: x.qty })))
      setCartMsg({ ok: true, text: '장바구니에 담았습니다.', cart: true })
      setPicked(() => [])
      refreshCart()
    } catch (e) {
      setCartMsg({ ok: false, text: e instanceof ApiFailure ? e.message : '담지 못했습니다.' })
    } finally {
      setAdding(false)
    }
  }

  /** 바로 구매 · 간편결제 · 선물하기: 주문서에서 결제수단·선물을 미리 골라 둠 */
  function buyNow(checkout: Checkout) {
    if (!ready()) return
    savePick({ items: picked.map((x) => ({ productId: p.productId, optionSeq: x.optionSeq, quantity: x.qty })) })
    saveCheckout(checkout)
    navigate('/order')   // 로그인 안 했으면 주문서가 로그인으로 보내고, 로그인 뒤 다시 주문서로
  }

  async function toggleWish() {
    if (!member) {
      setCartMsg({ ok: false, text: '찜은 회원만 할 수 있습니다.', login: true })
      return
    }
    setWishBusy(true)
    try {
      const r = await setWish(p.productId, !wished)
      setWishIds((ids) => (r.wished ? [...ids.filter((x) => x !== r.productId), r.productId] : ids.filter((x) => x !== r.productId)))
      setCartMsg({ ok: true, text: r.wished ? '찜했습니다. 마이페이지 찜 목록에서 볼 수 있어요.' : '찜을 풀었습니다.' })
    } catch (e) {
      setCartMsg({ ok: false, text: e instanceof ApiFailure ? e.message : '찜하지 못했습니다.' })
    } finally {
      setWishBusy(false)
    }
  }

  const freeShip = p.freeShippingYn === 'Y'
  const notice: [string, string | null][] = [
    ['상품코드', p.productCode],
    ['소재', p.material],
    ['색상', colors.join(', ')],
    ['치수', [...new Set(d.options.map((o) => o.sizeName))].join(', ')],
    ['제조국', p.madeIn],
    ['제조사', p.manufacturer],
    ['제조연월', p.madeYm],
    ['세탁 방법·취급 주의', p.careInstruction],
    ['품질보증기준', p.qualityGuarantee],
    ['A/S 책임자·전화', p.asPhone],
  ]
  const model = [
    p.modelHeight && `키 ${p.modelHeight}cm`,
    p.modelWeight && `몸무게 ${p.modelWeight}kg`,
    p.modelTopSize && `평소 상의 ${p.modelTopSize}`,
    p.modelBottomSize && `평소 하의 ${p.modelBottomSize}`,
    p.modelShoeSize && `평소 신발 ${p.modelShoeSize}`,
    p.modelWearSize && `착용 사이즈 ${p.modelWearSize}`,
  ].filter(Boolean) as string[]
  const desc = (p.productDesc ?? '').split('\n')
  const points = desc.filter((l) => l.startsWith('POINT'))
  const descRest = desc.filter((l) => !l.startsWith('POINT') && l.trim() !== '' && l !== p.productName && !p.productName.endsWith(l))

  return (
    <article className="detail" data-id={productId}>
      <div className="detail-top">
        <div className="gallery">
          {images.length > 1 && (
            <div className="gallery-thumbs">
              {images.map((im, i) => (
                <button key={im.imageSeq} type="button" className={i === imageIdx ? 'on' : ''} onClick={() => setImageIdx(i)} aria-label={`${i + 1}번째 사진`}>
                  <ProductImage src={im.imageUrl} alt={im.altText ?? p.productName} />
                </button>
              ))}
            </div>
          )}
          <div className="gallery-main">
            <ProductImage src={images[imageIdx]?.imageUrl ?? null} alt={images[imageIdx]?.altText ?? p.productName} />
            {images.length > 1 && (
              <>
                <button type="button" className="gallery-nav prev" aria-label="이전 사진" onClick={() => setImageIdx((imageIdx - 1 + images.length) % images.length)}>
                  ‹
                </button>
                <button type="button" className="gallery-nav next" aria-label="다음 사진" onClick={() => setImageIdx((imageIdx + 1) % images.length)}>
                  ›
                </button>
              </>
            )}
          </div>
        </div>

        <div className="buybox pdp">
          <p className="pdp-crumb">
            <Link to="/">PORTFOLIO</Link>
            {p.parentCategoryId && (
              <>
                {' / '}
                <Link to={`/category/${p.parentCategoryId}`}>{p.parentCategoryName}</Link>
              </>
            )}
            {' / '}
            <Link to={`/category/${p.categoryId}`}>{p.categoryName}</Link>
          </p>
          <h1 className="pdp-name">{p.productName}</h1>
          <p className="pdp-price">
            <b>{won(p.salePrice)}원</b>
            {p.discountRate > 0 && (
              <>
                <s>{won(p.originalPrice)}원</s>
                <em>{p.discountRate}%</em>
              </>
            )}
          </p>
          {d.promotions.length > 0 && (
            <ul className="pdp-promos">
              {d.promotions.map((x) => (
                <li key={x.promotionId}>
                  <span className="tag promo-tag">{x.type}</span>{' '}
                  {x.type === '특가'
                    ? `${x.name} · 평소 ${won(p.normalPrice)}원 → ${won(x.specialPrice ?? p.salePrice)}원`
                    : x.type === '1+1'
                      ? `${x.name} · 1개 사면 같은 옵션 1개 더 (수량만큼)`
                      : `상품 ${won(x.minOrderAmount ?? 0)}원 이상 사면 ${x.giftName} 1개를 드려요`}
                  <span className="muted small"> · {until(x.endAt, false)}</span>
                </li>
              ))}
            </ul>
          )}
          {p.summary && <p className="pdp-hl">{p.summary}</p>}
          {p.reviewCount > 0 && (
            <a href="#reviews" className="muted rating-link">
              <span className="stars" style={{ ['--r' as string]: String(p.rating ?? 0) }} aria-hidden="true" /> {p.rating} · 리뷰 {p.reviewCount}개
            </a>
          )}

          <dl className="pdp-rows">
            <dt>배송비</dt>
            <dd>
              {freeShip ? '무료배송' : `${won(d.shipping.baseFee)}원 (${won(d.shipping.freeThreshold)}원 이상 무료)`}
              <span className="muted"> · {d.shipping.shippingGuide}</span>
            </dd>
            {model.length > 0 && (
              <>
                <dt>모델</dt>
                <dd>{model.join(' · ')}</dd>
              </>
            )}
          </dl>

          <div className="pdp-opt">
            <span className="pdp-opt-name">색상</span>
            <div className="pdp-boxes">
              {colors.map((c) => (
                <button key={c} type="button" aria-pressed={c === color} className={`${c === color ? 'on' : ''} ${colorSoldOut(c) ? 'off' : ''}`} onClick={() => setColor(c)}>
                  {c}
                </button>
              ))}
            </div>
          </div>
          <div className="pdp-opt">
            <span className="pdp-opt-name">
              사이즈
              {d.sizeSpecs.length > 0 && (
                <a href="#size" className="size-guide-link">
                  사이즈 가이드
                </a>
              )}
            </span>
            <div className="pdp-boxes">
              {sizes.map((o) => (
                <button
                  key={o.optionSeq}
                  type="button"
                  className={`${picked.some((x) => x.optionSeq === o.optionSeq) ? 'on' : ''} ${o.buyable ? '' : 'off'}`}
                  disabled={!o.buyable}
                  title={!o.buyable ? '품절' : o.stockLeft !== null ? `${o.stockLeft}개 남음` : undefined}
                  onClick={() => pick(o)}
                >
                  {o.sizeName}
                  {o.addPrice > 0 && <small> +{won(o.addPrice)}</small>}
                </button>
              ))}
            </div>
          </div>
          {sizes.some((o) => o.buyable && o.stockLeft !== null) && (
            <p className="pdp-left">
              {sizes
                .filter((o) => o.buyable && o.stockLeft !== null)
                .map((o) => `${o.sizeName} ${o.stockLeft}개 남음`)
                .join(' · ')}
            </p>
          )}
          <RestockAsk productId={p.productId} soldOut={sizes.filter((o) => !o.buyable)} path={`/product/${p.productId}`} />
          {sizes.some((o) => o.delayNotice) && <p className="notice small">{sizes.find((o) => o.delayNotice)?.delayNotice}</p>}

          {picked.length > 0 && (
            <ul className="picked">
              {picked.map((x) => {
                const o = optionOf(x.optionSeq)
                return (
                  <li key={x.optionSeq}>
                    <span className="picked-name">
                      {o.colorName} / {o.sizeName}
                    </span>
                    <span className="stepper">
                      <button type="button" aria-label="수량 줄이기" onClick={() => setQty(x.optionSeq, x.qty - 1)}>
                        −
                      </button>
                      <input value={x.qty} inputMode="numeric" aria-label="수량" onChange={(e) => setQty(x.optionSeq, Number(e.target.value) || 1)} />
                      <button type="button" aria-label="수량 늘리기" onClick={() => setQty(x.optionSeq, x.qty + 1)}>
                        +
                      </button>
                    </span>
                    <span className="picked-price">{krw((p.salePrice + o.addPrice) * x.qty)}</span>
                    <button type="button" className="picked-del" aria-label="빼기" onClick={() => setPicked((l) => l.filter((y) => y.optionSeq !== x.optionSeq))}>
                      ✕
                    </button>
                  </li>
                )
              })}
            </ul>
          )}

          <p className="total">
            <span>총 상품 금액 {qtyTotal > 0 && <em>({qtyTotal}개)</em>}</span>
            <b>{won(total)}원</b>
          </p>

          {allSoldOut ? (
            <button type="button" className="btn-block" disabled>
              품절
            </button>
          ) : (
            <>
              <div className="buy-buttons">
                <button type="button" className="btn-block line" disabled={adding} onClick={addCart}>
                  장바구니 담기
                </button>
                <button type="button" className="btn-block" onClick={() => buyNow({})}>
                  바로 구매
                </button>
              </div>

              <div className="easy-box">
                <p className="easy-head">
                  <b>간편결제로 바로 구매</b>
                  <span>시험 결제 · 실제로 돈이 나가지 않음</span>
                </p>
                <div className="easy-row">
                  {EASY_PAYS.map((m) => (
                    <button key={m} type="button" className={`easy-btn easy-${m}`} onClick={() => buyNow({ payWith: m })}>
                      {m}
                    </button>
                  ))}
                  <button type="button" className={`wish-btn ${wished ? 'on' : ''}`} aria-pressed={wished} disabled={wishBusy} onClick={toggleWish}>
                    {wished ? '♥' : '♡'} 찜
                  </button>
                </div>
                <p className="easy-tip">간편결제로 사도 구매확정 때 적립금이 똑같이 쌓여요</p>
              </div>

              <button type="button" className="gift-btn" onClick={() => buyNow({ gift: true })}>
                선물하기
              </button>
            </>
          )}
          {need && <p className="error small">{need}</p>}
          {cartMsg && (
            <p className={cartMsg.ok ? 'notice' : 'error'}>
              {cartMsg.text} {cartMsg.cart && <Link to="/cart" className="underline">장바구니 보기 →</Link>}
              {cartMsg.login && (
                <Link to="/login" state={{ from: `/product/${p.productId}` }} className="underline">
                  로그인 →
                </Link>
              )}
            </p>
          )}

          {d.sizeSpecs.length > 0 && (
            <a href="#size" className="myfit-row">
              <b>MY FIT</b>
              <span>내 사이즈 찾기</span>
              <em>정보 입력 ›</em>
            </a>
          )}
        </div>
      </div>

      {d.coordinates.length > 0 && <Strip title="같이 착용한 아이템" sub="함께 코디하면 좋은 상품" items={d.coordinates} />}

      <nav className="detail-tabs" aria-label="상세 정보 바로가기">
        <a href="#detail">상품상세</a>
        {d.sizeSpecs.length > 0 && <a href="#size">사이즈</a>}
        <a href="#reviews">리뷰 {p.reviewCount > 0 && <span>({p.reviewCount})</span>}</a>
        <a href="#qna">Q&amp;A</a>
        <a href="#info">구매정보</a>
      </nav>

      <section className="detail-section" id="detail">
        <h2>DETAIL</h2>
        <div className="detail-body">
          {descRest[0] && <p className="detail-lead">{descRest[0]}</p>}
          {points.length > 0 && (
            <ol className="detail-points">
              {points.map((l) => {
                const [head, ...rest] = l.split('. ')
                return (
                  <li key={l}>
                    <b>{head}</b>
                    <span>{rest.join('. ')}</span>
                  </li>
                )
              })}
            </ol>
          )}
          {detailImages.map((im) => (
            <img key={im.imageSeq} className="detail-img" src={im.imageUrl} alt={im.altText ?? ''} loading="lazy" />
          ))}
          {!points.length && !detailImages.length && <p className="pre">{p.productDesc ?? '상품 설명을 준비하고 있습니다.'}</p>}
          {model.length > 0 && (
            <div className="model-box">
              <b>MODEL INFO</b>
              <span>{model.join(' · ')}</span>
            </div>
          )}
          <ul className="disclaimers">
            <li>측정 방법에 따라 실측 사이즈는 1~3cm 차이가 날 수 있습니다.</li>
            <li>모니터 설정에 따라 실제 색상과 조금 다르게 보일 수 있습니다.</li>
            <li>상품 사진은 Unsplash 무료 사진(옷 종류별 예시)이라 고른 색상·디자인과 다를 수 있습니다.</li>
          </ul>
        </div>
      </section>

      {d.sizeSpecs.length > 0 && (
        <section className="detail-section" id="size">
          <h2>SIZE</h2>
          <SizeTable specs={d.sizeSpecs} />
          <SizeHelper specs={d.sizeSpecs} />
        </section>
      )}

      <div id="reviews">
        <ProductReviews productId={p.productId} />
      </div>

      <ProductQna productId={p.productId} />

      <section className="detail-section" id="info">
        <h2>INFORMATION</h2>
        <table className="notice-table">
          <tbody>
            {notice.map(([k, v]) => (
              <tr key={k}>
                <th>{k}</th>
                <td>{v || '상세 설명 참고'}</td>
              </tr>
            ))}
          </tbody>
        </table>
      </section>

      <section className="detail-section">
        <h2>DELIVERY · RETURN</h2>
        <table className="notice-table">
          <tbody>
            <tr>
              <th>배송</th>
              <td>
                {d.shipping.shippingGuide} · 배송비 {d.shipping.baseFee.toLocaleString('ko-KR')}원 ({d.shipping.freeThreshold.toLocaleString('ko-KR')}원 이상 무료)
                <br />
                <span className="muted">주문 폭주·원단 수급에 따라 출고가 늦어질 수 있으며, 늦어지면 미리 알려 드립니다.</span>
              </td>
            </tr>
            <tr>
              <th>교환·반품</th>
              <td>
                {d.shipping.returnGuide} · 반품 배송비 {d.shipping.returnFee.toLocaleString('ko-KR')}원 · 교환 배송비 {d.shipping.exchangeFee.toLocaleString('ko-KR')}원
                <br />
                <span className="muted">마이페이지 → 주문내역에서 접수해 주세요. 상품 불량·오배송은 배송비를 저희가 부담합니다.</span>
              </td>
            </tr>
            <tr>
              <th>교환·반품이 안 되는 경우</th>
              <td>
                착용·세탁 흔적이 있거나 택을 뗀 경우 · 향수·담배 냄새 등으로 상품 가치가 떨어진 경우 · 받은 날부터 7일이 지난 경우
                <br />
                <span className="muted">초크 자국·실밥·데님 물빠짐은 제작 과정에서 생기는 것으로 불량이 아닙니다.</span>
              </td>
            </tr>
            <tr>
              <th>보낼 곳</th>
              <td>
                {d.shipping.returnAddress} ({d.shipping.returnPhone})
              </td>
            </tr>
          </tbody>
        </table>
      </section>

      {d.similar.length > 0 && <Strip title="비슷한 상품" sub={`${p.categoryName}에서 함께 많이 본 상품`} items={d.similar} />}
    </article>
  )
}

function Strip({ title, sub, items }: { title: string; sub: string; items: ProductSummary[] }) {
  return (
    <section className="section">
      <div className="section-head">
        <h2>{title}</h2>
        <p>{sub}</p>
      </div>
      <ul className="grid">
        {items.map((x) => (
          <ProductCard key={x.productId} p={x} />
        ))}
      </ul>
    </section>
  )
}

const COLS: [keyof SizeSpec, string][] = [
  ['totalLength', '총장'],
  ['chest', '가슴단면'],
  ['shoulder', '어깨너비'],
  ['sleeve', '소매길이'],
  ['waist', '허리단면'],
  ['thigh', '허벅지단면'],
  ['rise', '밑위'],
  ['hem', '밑단단면'],
]

function SizeTable({ specs }: { specs: SizeSpec[] }) {
  const cols = COLS.filter(([k]) => specs.some((s) => s[k] !== null))
  return (
    <>
      <div className="table-scroll">
        <table className="size-table">
          <thead>
            <tr>
              <th>사이즈 (cm)</th>
              {cols.map(([, label]) => (
                <th key={label}>{label}</th>
              ))}
            </tr>
          </thead>
          <tbody>
            {specs.map((s) => (
              <tr key={s.sizeName}>
                <th>{s.sizeName}</th>
                {cols.map(([k]) => (
                  <td key={k}>{s[k] ?? '-'}</td>
                ))}
              </tr>
            ))}
          </tbody>
        </table>
      </div>
      <p className="muted small">단면은 옷을 바닥에 펼쳐 놓고 잰 값입니다. 측정 방법에 따라 1~3cm 차이가 날 수 있습니다.</p>
    </>
  )
}

/**
 * 사이즈 추천 (참고용): 키·몸무게로 대략의 체형 단계를 정하고, 상품 사이즈 중 가장 가까운 것
 *   상의: 몸무게 기준 S(~60)·M(~68)·L(~76)·XL(~84)·2XL   하의 숫자 사이즈: 28(~60)·30(~68)·32(~76)·34(~84)·36
 */
function SizeHelper({ specs }: { specs: SizeSpec[] }) {
  const [h, setH] = useState('')
  const [w, setW] = useState('')
  const [fit, setFit] = useState<'regular' | 'over'>('regular')
  const height = Number(h)
  const weight = Number(w)
  const valid = height >= 140 && height <= 210 && weight >= 35 && weight <= 150
  let rec: string | null = null
  if (valid) {
    // 몸무게로 단계(0~4) + 키가 크면 한 단계 위, 오버핏이면 한 단계 위
    let step = weight <= 60 ? 0 : weight <= 68 ? 1 : weight <= 76 ? 2 : weight <= 84 ? 3 : 4
    if (height >= 185) step += 1
    if (fit === 'over') step += 1
    const names = specs.map((s) => s.sizeName)
    const ladder = names.every((n) => /^\d+$/.test(n)) ? ['28', '30', '32', '34', '36'] : ['S', 'M', 'L', 'XL', '2XL']
    const want = ladder[Math.min(step, ladder.length - 1)]
    const order = (n: string) => (ladder.indexOf(n) >= 0 ? ladder.indexOf(n) : 1)
    rec = names.includes('FREE') ? 'FREE' : [...names].sort((a, b) => Math.abs(order(a) - order(want)) - Math.abs(order(b) - order(want)))[0]
  }
  return (
    <div className="size-helper">
      <b>MY FIT</b>
      <span className="muted small">키와 몸무게를 넣으면 맞을 만한 사이즈를 알려 드려요 (참고용)</span>
      <div className="size-helper-row">
        <label>
          키 <input value={h} onChange={(e) => setH(e.target.value.replace(/\D/g, '').slice(0, 3))} inputMode="numeric" placeholder="175" /> cm
        </label>
        <label>
          몸무게 <input value={w} onChange={(e) => setW(e.target.value.replace(/\D/g, '').slice(0, 3))} inputMode="numeric" placeholder="68" /> kg
        </label>
        <div className="seg">
          <button type="button" className={fit === 'regular' ? 'on' : ''} onClick={() => setFit('regular')}>
            딱 맞게
          </button>
          <button type="button" className={fit === 'over' ? 'on' : ''} onClick={() => setFit('over')}>
            여유 있게
          </button>
        </div>
      </div>
      {rec && (
        <p className="size-rec">
          추천 사이즈 <b>{rec}</b>
        </p>
      )}
      {h && w && !valid && <p className="error small">키 140~210cm, 몸무게 35~150kg 사이로 넣어 주세요.</p>}
    </div>
  )
}
