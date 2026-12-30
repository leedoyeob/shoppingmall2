import { lazy, Suspense } from 'react'
import { BrowserRouter, Route, Routes } from 'react-router-dom'
import { AuthProvider } from './auth/AuthProvider'
import { SiteProvider } from './site/SiteProvider'
import { CartCountProvider } from './cart/CartCountProvider'
import CartPage from './pages/CartPage'
import OrderSheetPage from './pages/OrderSheetPage'
import PayReturnPage from './pages/PayReturnPage'
import OrdersPage from './pages/OrdersPage'
import OrderDetailPage from './pages/OrderDetailPage'
import ErrorGuard from './components/ErrorGuard'
import Layout from './components/Layout'
import HomePage from './pages/HomePage'
import ShopPage from './pages/ShopPage'
import ProductDetailPage from './pages/ProductDetailPage'
import WishesPage from './pages/WishesPage'
import LoginPage from './pages/LoginPage'
import SignupPage from './pages/SignupPage'
import GuestLookupPage from './pages/GuestLookupPage'
import AddressesPage from './pages/AddressesPage'
import PointsPage from './pages/PointsPage'
import { GradeGuidePage, ShippingGuidePage, TermsPage } from './pages/GuidePages'
import MyNotificationsPage from './pages/MyNotificationsPage'
import ProfilePage from './pages/ProfilePage'
import WithdrawPage from './pages/WithdrawPage'
import MySocialPage from './pages/MySocialPage'
import FindAccountPage from './pages/FindAccountPage'
import MyReviewsPage from './pages/MyReviewsPage'
import MyInquiriesPage from './pages/MyInquiriesPage'
import DormantPage from './pages/DormantPage'

// 관리자 화면은 따로 묶어 /admin에 들어갈 때만 내려받음 (고객 화면 첫 로딩을 가볍게)
const AdminApp = lazy(() => import('./admin/AdminApp'))

// 화면 목록: 고객 구매 흐름(첫 화면·목록 → 상세 → 장바구니 → 주문 → 결제 → 주문내역) + 관리자(/admin, 틀이 따로)
export default function App() {
  return (
    <BrowserRouter>
      <ErrorGuard>
      <Routes>
        <Route
          path="/admin/*"
          element={
            <Suspense fallback={<p className="muted center" style={{ padding: 40 }}>관리자 화면을 불러오는 중…</p>}>
              <AdminApp />
            </Suspense>
          }
        />
        <Route path="*" element={<ShopApp />} />
      </Routes>
      </ErrorGuard>
    </BrowserRouter>
  )
}

function ShopApp() {
  return (
    <AuthProvider>
      <SiteProvider>
        <CartCountProvider>
            <Layout>
              <ErrorGuard>
              <Routes>
                <Route path="/" element={<HomePage />} />
                <Route path="/shop" element={<ShopPage />} />
                <Route path="/category/:categoryId" element={<ShopPage />} />
                <Route path="/search" element={<ShopPage />} />
                <Route path="/product/:productId" element={<ProductDetailPage />} />
                <Route path="/cart" element={<CartPage />} />
                <Route path="/order" element={<OrderSheetPage />} />
                <Route path="/pay/return" element={<PayReturnPage />} />
                <Route path="/mypage/orders" element={<OrdersPage />} />
                <Route path="/mypage/orders/:orderNo" element={<OrderDetailPage />} />
                <Route path="/mypage/addresses" element={<AddressesPage />} />
                <Route path="/mypage/points" element={<PointsPage />} />
                <Route path="/mypage/wishes" element={<WishesPage />} />
                <Route path="/mypage/reviews" element={<MyReviewsPage />} />
                <Route path="/mypage/inquiries" element={<MyInquiriesPage />} />
                <Route path="/mypage/notifications" element={<MyNotificationsPage />} />
                <Route path="/mypage/profile" element={<ProfilePage />} />
                <Route path="/mypage/withdraw" element={<WithdrawPage />} />
                <Route path="/mypage/social" element={<MySocialPage />} />
                <Route path="/find-account" element={<FindAccountPage />} />
                <Route path="/guest/orders" element={<GuestLookupPage />} />
                <Route path="/guest/orders/:orderNo" element={<OrderDetailPage guest />} />
                <Route path="/guide/shipping" element={<ShippingGuidePage />} />
                <Route path="/guide/grades" element={<GradeGuidePage />} />
                <Route path="/terms/:type" element={<TermsPage />} />
                <Route path="/login" element={<LoginPage />} />
                <Route path="/dormant" element={<DormantPage />} />
                <Route path="/signup" element={<SignupPage />} />
                <Route path="/signup/social" element={<SignupPage social />} />
                <Route path="*" element={<p className="center muted">없는 페이지입니다.</p>} />
              </Routes>
              </ErrorGuard>
            </Layout>
        </CartCountProvider>
      </SiteProvider>
    </AuthProvider>
  )
}
