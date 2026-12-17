import { useEffect, useState, type FormEvent } from 'react'
import { Link, Navigate } from 'react-router-dom'
import * as accountApi from '../api/account'
import type { WithdrawInfo } from '../api/account'
import { ApiFailure } from '../api/client'
import { useAuth } from '../auth/useAuth'
import MypageTabs from '../components/MypageTabs'

const msg = (e: unknown) => (e instanceof ApiFailure ? e.message : '서버에 연결하지 못했습니다.')
const REASONS = ['자주 쓰지 않아요', '원하는 상품이 없어요', '배송·교환·반품이 불편해요', '개인정보가 걱정돼요', '다른 계정을 써요', '기타']

/** 회원 탈퇴: 사라지는 것 안내 → 주문 중이면 막음 → 이유 + 비밀번호 + 확인 */
export default function WithdrawPage() {
  const { member, ready, reload } = useAuth()
  const [info, setInfo] = useState<WithdrawInfo | null>(null)
  const [reason, setReason] = useState('')
  const [detail, setDetail] = useState('')
  const [password, setPassword] = useState('')
  const [agree, setAgree] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const [busy, setBusy] = useState(false)
  const [done, setDone] = useState(false)

  useEffect(() => {
    if (!member) return
    accountApi.fetchWithdrawInfo().then(setInfo).catch((e) => setError(msg(e)))
  }, [member])

  if (done) {
    return (
      <section className="form narrow">
        <h1>탈퇴했습니다</h1>
        <p className="notice">그동안 이용해 주셔서 고맙습니다. 주문 내역은 법에 따라 정해진 기간 동안 보관한 뒤 지웁니다.</p>
        <Link className="btn-block" to="/">
          홈으로
        </Link>
      </section>
    )
  }
  if (ready && !member) return <Navigate to="/login" replace state={{ from: '/mypage/withdraw' }} />

  const blocked = info != null && (info.openOrders.length > 0 || info.openClaims.length > 0)

  async function onSubmit(e: FormEvent) {
    e.preventDefault()
    setBusy(true)
    setError(null)
    try {
      const why = reason === '기타' ? detail.trim() || '기타' : reason
      await accountApi.withdraw(password, why)
      setDone(true)
      await reload() // 세션이 끝남 → 로그아웃 상태로
    } catch (err) {
      setError(msg(err))
      if (err instanceof ApiFailure && err.error.code === 'WITHDRAW_BLOCKED') accountApi.fetchWithdrawInfo().then(setInfo)
    } finally {
      setBusy(false)
    }
  }

  return (
    <section className="mypage">
      <div className="list-head">
        <h1>WITHDRAW</h1>
        <p>회원 탈퇴</p>
      </div>
      <MypageTabs />
      {!info ? (
        <p className="center muted">{error ?? '불러오는 중…'}</p>
      ) : (
        <form className="form withdraw" onSubmit={onSubmit}>
          <h2>탈퇴하면</h2>
          <ul className="withdraw-lose">
            <li>
              적립금 <strong>{info.totalPoint.toLocaleString('ko-KR')}원</strong>이 사라지고 되살릴 수 없습니다.
            </li>
            <li>
              쓸 수 있는 쿠폰 <strong>{info.coupons}장</strong>이 사라집니다.
            </li>
            <li>배송지·장바구니·찜·재입고 알림이 지워집니다.</li>
            <li>같은 아이디로 다시 가입할 수 없습니다.</li>
            <li>주문·결제 기록은 전자상거래법에 따라 정해진 기간 동안 보관합니다. 쓴 후기는 남으니 지우려면 먼저 지워 주세요.</li>
          </ul>

          {blocked ? (
            <div className="withdraw-blocked">
              <p className="error">끝나지 않은 주문이나 처리 중인 취소·반품 신청이 있어 지금은 탈퇴할 수 없습니다.</p>
              <ul>
                {[...new Set([...info.openOrders, ...info.openClaims])].map((no) => (
                  <li key={no}>
                    <Link to={`/mypage/orders/${no}`}>{no}</Link>
                  </li>
                ))}
              </ul>
              <small className="muted">구매확정되거나 처리가 끝난 뒤 다시 와 주세요.</small>
            </div>
          ) : (
            <>
              <label>
                <span>탈퇴 이유 <small className="muted">(선택)</small></span>
                <select value={reason} onChange={(e) => setReason(e.target.value)}>
                  <option value="">고르지 않음</option>
                  {REASONS.map((r) => (
                    <option key={r}>{r}</option>
                  ))}
                </select>
              </label>
              {reason === '기타' && <input value={detail} onChange={(e) => setDetail(e.target.value)} maxLength={200} placeholder="이유를 적어 주세요" />}
              {member?.loginId === null ? (
                <p className="notice small">소셜 로그인 회원은 비밀번호 대신, 소셜 로그인한 지 10분 안에만 탈퇴할 수 있습니다. 시간이 지났으면 로그아웃하고 소셜 로그인을 다시 해 주세요.</p>
              ) : (
                <label>
                  비밀번호 확인
                  <input type="password" value={password} onChange={(e) => setPassword(e.target.value)} autoComplete="current-password" />
                </label>
              )}
              <label className="check">
                <input type="checkbox" checked={agree} onChange={(e) => setAgree(e.target.checked)} />
                위 내용을 모두 확인했고 탈퇴합니다.
              </label>
              {error && <p className="error">{error}</p>}
              <button type="submit" className="danger" disabled={busy || !agree || (member?.loginId !== null && !password)}>
                {busy ? '처리 중…' : '탈퇴하기'}
              </button>
            </>
          )}
          <Link to="/mypage/profile" className="muted">
            ← 내 정보로
          </Link>
        </form>
      )}
    </section>
  )
}
