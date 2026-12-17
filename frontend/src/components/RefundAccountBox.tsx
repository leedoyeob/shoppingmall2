import { useEffect, useState } from 'react'
import { ApiFailure } from '../api/client'
import { fetchBanks, requestRefundAccount, verifyRefundAccount, type Bank, type OrderBase, type RefundInfo } from '../api/orders'
import { krw } from '../api/products'

const msg = (e: unknown) => (e instanceof ApiFailure ? e.message : '서버에 연결하지 못했습니다.')
const time = (s: string) => new Date(s).toLocaleTimeString('ko-KR', { hour: '2-digit', minute: '2-digit' })

/**
 * 가상계좌·무통장입금으로 낸 돈을 돌려받을 계좌 (1원 인증).
 * ① 은행·계좌번호·예금주 → 1원 보내기 (입금자 칸에 '쇼핑' + 4자리) ② 통장에서 본 4자리 입력 → 확인되면
 * 가상계좌는 바로 환불, 무통장입금은 판매자가 3영업일 안에 송금. 예금주는 주문하신 분과 같아야 함.
 */
export default function RefundAccountBox({ base, orderNo, info, ordererName, onChanged }: {
  base: OrderBase
  orderNo: string
  info: RefundInfo
  ordererName: string
  onChanged: (message: string) => void
}) {
  const [banks, setBanks] = useState<Bank[]>([])
  const [bank, setBank] = useState('')
  const [accountNo, setAccountNo] = useState('')
  const [holder, setHolder] = useState(ordererName)
  const [code, setCode] = useState('')
  const [devCode, setDevCode] = useState<string | null>(null)
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const [retype, setRetype] = useState(false)

  useEffect(() => {
    fetchBanks()
      .then((b) => {
        setBanks(b.banks)
        if (b.banks.length > 0) setBank((cur) => cur || b.banks[0].code)
      })
      .catch(() => setError('은행 목록을 불러오지 못했습니다.'))
  }, [])

  if (!info.needAccount) {
    return (
      <div className="notice refund-box">
        <b>환불 계좌 확인 완료</b>
        <p className="small">
          {krw(info.waitingAmount)}을 확인된 계좌로 보내 드립니다 (3영업일 안). 보내면 알림으로 알려 드려요.
        </p>
      </div>
    )
  }

  async function send() {
    setBusy(true)
    setError(null)
    try {
      const r = await requestRefundAccount(base, orderNo, { bankCode: bank, accountNo, holderName: holder.trim() })
      setDevCode(r.devCode ?? null)
      setCode('')
      setRetype(false)
      onChanged('1원을 보냈습니다. 통장 입금 내역의 입금자 칸에 있는 숫자 4자리를 적어 주세요.')
    } catch (e) {
      setError(msg(e))
    } finally {
      setBusy(false)
    }
  }

  async function verify() {
    setBusy(true)
    setError(null)
    try {
      const r = await verifyRefundAccount(base, orderNo, code)
      onChanged(r.message)
    } catch (e) {
      setError(msg(e))
      onChanged('')
    } finally {
      setBusy(false)
    }
  }

  const v = info.verifying
  return (
    <div className="notice refund-box">
      <b>환불 받을 계좌를 알려 주세요</b>
      <p className="small">
        입금으로 결제하신 {krw(info.waitingAmount)}을 돌려 드릴 계좌가 필요합니다. 1원을 보내 계좌 주인을 확인해요 (주문하신 분 명의 계좌만).
      </p>
      {v && !retype ? (
        <div className="form">
          <p className="small">
            <b>{v.bankName} {v.maskedAccountNo}</b> ({v.holderName})로 1원을 보냈습니다. 입금자 칸의 <b>쇼핑○○○○</b> 숫자 4자리를 {time(v.expiresAt)}까지 적어 주세요.
          </p>
          {devCode && <p className="muted small">시험용 확인 코드: {devCode} (실제 은행이 없어 화면에 보여 줌)</p>}
          <label>
            확인 코드 4자리
            <input value={code} inputMode="numeric" maxLength={4} onChange={(e) => setCode(e.target.value.replace(/\D/g, ''))} disabled={busy} />
          </label>
          {error && <p className="error">{error}</p>}
          <div className="pay-wait-buttons">
            <button type="button" onClick={verify} disabled={busy || code.length !== 4}>
              {busy ? '확인 중…' : '확인'}
            </button>
            <button type="button" className="line-btn" onClick={() => setRetype(true)} disabled={busy}>
              다른 계좌로
            </button>
          </div>
        </div>
      ) : (
        <div className="form">
          <label>
            은행
            <select value={bank} onChange={(e) => setBank(e.target.value)} disabled={busy}>
              {banks.map((b) => (
                <option key={b.code} value={b.code}>
                  {b.name}
                </option>
              ))}
            </select>
          </label>
          <label>
            계좌번호
            <input value={accountNo} inputMode="numeric" maxLength={30} placeholder="숫자만" onChange={(e) => setAccountNo(e.target.value)} disabled={busy} />
          </label>
          <label>
            예금주
            <input value={holder} maxLength={50} onChange={(e) => setHolder(e.target.value)} disabled={busy} />
          </label>
          <p className="muted small">시험: 계좌번호가 0000으로 끝나면 없는 계좌, 9999로 끝나면 다른 사람 계좌로 나옵니다.</p>
          {error && <p className="error">{error}</p>}
          <button type="button" onClick={send} disabled={busy || !bank || accountNo.replace(/\D/g, '').length < 10 || !holder.trim()}>
            {busy ? '보내는 중…' : '1원 보내기'}
          </button>
        </div>
      )}
    </div>
  )
}
