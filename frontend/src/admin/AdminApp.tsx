// 관리자 화면 (/admin/*). App.tsx가 lazy로 불러와 고객 화면 번들과 따로 내려받음
import { Route, Routes } from 'react-router-dom'
import { AdminProvider } from './AdminProvider'
import AdminLayout from './AdminLayout'
import AdminLoginPage from './AdminLoginPage'
import AdminOrdersPage from './AdminOrdersPage'
import AdminOrderDetailPage from './AdminOrderDetailPage'
import AdminReviewsPage from './AdminReviewsPage'
import AdminDashboardPage from './AdminDashboardPage'
import AdminInquiriesPage from './AdminInquiriesPage'
import { AdminMemberDetailPage, AdminMembersPage } from './AdminMembersPage'
import { AdminCouponsPage } from './AdminCouponsPage'
import AdminNotificationsPage from './AdminNotificationsPage'
import AdminPaymentsPage from './AdminPaymentsPage'
import AdminCostsPage from './AdminCostsPage'
import AdminAccountsPage, { AdminLogsPage, AdminMyPasswordPage } from './AdminAccountsPage'
import { AdminGradesPage, AdminShippingPage, AdminTermsPage } from './AdminSettingsPages'
import AdminPromosPage from './AdminPromosPage'
import AdminDeliveryProblemsPage, { AdminDeliveryProblemPage } from './AdminDeliveryProblemsPage'
import AdminCarriersPage from './AdminCarriersPage'
import { AdminHome } from './AdminLayout'
import AdminProductsPage from './AdminProductsPage'
import AdminProductEditPage from './AdminProductEditPage'
import { AdminCategoriesPage, AdminProductImportPage } from './AdminCatalogPages'
import { AdminMovesPage, AdminNonsalePage, AdminReceiptPage, AdminReceiptsPage, AdminStockPage, AdminStocktakePage, AdminStocktakesPage } from './AdminStockPages'

export default function AdminApp() {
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
                <Route path="carriers" element={<AdminCarriersPage />} />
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
