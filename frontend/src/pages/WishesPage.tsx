import { useEffect, useState } from 'react'
import { Link, Navigate } from 'react-router-dom'
import { ApiFailure } from '../api/client'
import { fetchWishes, setWish, type ProductSummary } from '../api/products'
import { useAuth } from '../auth/useAuth'
import MypageTabs from '../components/MypageTabs'
import ProductCard from '../components/ProductCard'

/** 마이페이지 찜: 최근에 찜한 순. 판매를 멈춘 상품은 안 보임 (다시 팔면 다시 보임) */
export default function WishesPage() {
  const { member, ready } = useAuth()
  const [list, setList] = useState<ProductSummary[] | null>(null)
  const [error, setError] = useState<string | null>(null)

  useEffect(() => {
    if (!member) return
    fetchWishes()
      .then(setList)
      .catch((e) => setError(e instanceof ApiFailure ? e.message : '서버에 연결하지 못했습니다.'))
  }, [member])

  async function remove(productId: number) {
    try {
      await setWish(productId, false)
      setList((l) => l?.filter((p) => p.productId !== productId) ?? null)
    } catch (e) {
      setError(e instanceof ApiFailure ? e.message : '찜을 풀지 못했습니다.')
    }
  }

  if (ready && !member) return <Navigate to="/login" replace state={{ from: '/mypage/wishes' }} />

  return (
    <section className="mypage">
      <div className="list-head">
        <h1>WISH LIST</h1>
        <p>찜한 상품 {list && list.length > 0 && `${list.length}개`}</p>
      </div>
      <MypageTabs />
      {error && <p className="error">{error}</p>}
      {!list ? (
        !error && <p className="center muted">불러오는 중…</p>
      ) : list.length === 0 ? (
        <div className="empty">
          <p>찜한 상품이 없습니다. 상품 화면의 ♡ 찜 버튼으로 담아 두세요.</p>
          <Link to="/" className="hero-link dark">
            SHOP →
          </Link>
        </div>
      ) : (
        <ul className="grid">
          {list.map((p) => (
            <ProductCard key={p.productId} p={p}>
              <button type="button" className="link small wish-del" onClick={() => remove(p.productId)}>
                ♥ 찜 풀기
              </button>
            </ProductCard>
          ))}
        </ul>
      )}
    </section>
  )
}
