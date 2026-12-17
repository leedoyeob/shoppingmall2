import { BrowserRouter, Route, Routes } from 'react-router-dom'
import { AuthProvider } from './auth/AuthProvider'
import { SiteProvider } from './site/SiteProvider'
import { CartCountProvider } from './cart/CartCountProvider'
import CartPage from './pages/CartPage'
import OrderSheetPage from './pages/OrderSheetPage'
import OrdersPage from './pages/OrdersPage'
import OrderDetailPage from './pages/OrderDetailPage'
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
import { AdminProvider } from './admin/AdminProvider'
import AdminLayout from './admin/AdminLayout'
import AdminLoginPage from './admin/AdminLoginPage'
import AdminOrdersPage from './admin/AdminOrdersPage'
import AdminOrderDetailPage from './admin/AdminOrderDetailPage'
import AdminReviewsPage from './admin/AdminReviewsPage'
import AdminDashboardPage from './admin/AdminDashboardPage'
import AdminInquiriesPage from './admin/AdminInquiriesPage'
import { AdminMemberDetailPage, AdminMembersPage } from './admin/AdminMembersPage'
import { AdminCouponsPage } from './admin/AdminCouponsPage'
import AdminNotificationsPage from './admin/AdminNotificationsPage'
import AdminPaymentsPage from './admin/AdminPaymentsPage'
import AdminCostsPage from './admin/AdminCostsPage'
import AdminAccountsPage, { AdminLogsPage, AdminMyPasswordPage } from './admin/AdminAccountsPage'
import { AdminGradesPage, AdminShippingPage, AdminTermsPage } from './admin/AdminSettingsPages'
import { GradeGuidePage, ShippingGuidePage, TermsPage } from './pages/GuidePages'
import AdminPromosPage from './admin/AdminPromosPage'
import AdminDeliveryProblemsPage, { AdminDeliveryProblemPage } from './admin/AdminDeliveryProblemsPage'
import MyNotificationsPage from './pages/MyNotificationsPage'
import { AdminHome } from './admin/AdminLayout'
import AdminProductsPage from './admin/AdminProductsPage'
import AdminProductEditPage from './admin/AdminProductEditPage'
import { AdminCategoriesPage, AdminProductImportPage } from './admin/AdminCatalogPages'
import { AdminMovesPage, AdminNonsalePage, AdminReceiptPage, AdminReceiptsPage, AdminStockPage, AdminStocktakePage, AdminStocktakesPage } from './admin/AdminStockPages'
import ProfilePage from './pages/ProfilePage'
import WithdrawPage from './pages/WithdrawPage'
import MySocialPage from './pages/MySocialPage'
import FindAccountPage from './pages/FindAccountPage'
import MyReviewsPage from './pages/MyReviewsPage'
import MyInquiriesPage from './pages/MyInquiriesPage'
import DormantPage from './pages/DormantPage'

// 화면 목록: 고객 구매 흐름(첫 화면·목록 → 상세 → 장바구니 → 주문 → 결제 → 주문내역) + 관리자(/admin, 틀이 따로)
export default function App() {
  return (
    <BrowserRouter>
      <Routes>
        <Route path="/admin/*" element={<AdminApp />} />
        <Route path="*" element={<ShopApp />} />
      </Routes>
    </BrowserRouter>
  )
}

function AdminApp() {
  return (
    <AdminProvider>
      <Routes>
        <Route path="login" element={<AdminLoginPage />} />
        <Route
          path="*"
          element={
            <AdminLayout>
              <Routes>
                <Route path="dashboard" element={<AdminDashboardPage />} />
                <Route path="orders" element={<AdminOrdersPage />} />
                <Route path="orders/:orderNo" element={<AdminOrderDetailPage />} />
                <Route path="reviews" element={<AdminReviewsPage />} />
                <Route path="inquiries" element={<AdminInquiriesPage />} />
                <Route path="members" element={<AdminMembersPage />} />
                <Route path="members/:id" element={<AdminMemberDetailPage />} />
                <Route path="coupons" element={<AdminCouponsPage />} />
                <Route path="notifications" element={<AdminNotificationsPage />} />
                <Route path="payments" element={<AdminPaymentsPage />} />
                <Route path="costs" element={<AdminCostsPage />} />
                <Route path="admins" element={<AdminAccountsPage />} />
                <Route path="logs" element={<AdminLogsPage />} />
                <Route path="my-password" element={<AdminMyPasswordPage />} />
                <Route path="grades" element={<AdminGradesPage />} />
                <Route path="terms" element={<AdminTermsPage />} />
                <Route path="shipping" element={<AdminShippingPage />} />
                <Route path="promotions" element={<AdminPromosPage />} />
                <Route path="delivery-problems" element={<AdminDeliveryProblemsPage />} />
                <Route path="delivery-problems/:id" element={<AdminDeliveryProblemPage />} />
                <Route path="products" element={<AdminProductsPage />} />
                <Route path="products/import" element={<AdminProductImportPage />} />
                <Route path="categories" element={<AdminCategoriesPage />} />
                <Route path="products/:id" element={<AdminProductEditPage />} />
                <Route path="stock" element={<AdminStockPage />} />
                <Route path="stock/:pid/:seq" element={<AdminMovesPage />} />
                <Route path="receipts" element={<AdminReceiptsPage />} />
                <Route path="receipts/:id" element={<AdminReceiptPage />} />
                <Route path="nonsale" element={<AdminNonsalePage />} />
                <Route path="stocktakes" element={<AdminStocktakesPage />} />
                <Route path="stocktakes/:id" element={<AdminStocktakePage />} />
                <Route path="*" element={<AdminHome />} />
              </Routes>
            </AdminLayout>
          }
        />
      </Routes>
    </AdminProvider>
  )
}

function ShopApp() {
  return (
    <AuthProvider>
      <SiteProvider>
        <CartCountProvider>
            <Layout>
              <Routes>
                <Route path="/" element={<HomePage />} />
                <Route path="/shop" element={<ShopPage />} />
                <Route path="/category/:categoryId" element={<ShopPage />} />
                <Route path="/search" element={<ShopPage />} />
                <Route path="/product/:productId" element={<ProductDetailPage />} />
                <Route path="/cart" element={<CartPage />} />
                <Route path="/order" element={<OrderSheetPage />} />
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
            </Layout>
        </CartCountProvider>
      </SiteProvider>
    </AuthProvider>
  )
}
