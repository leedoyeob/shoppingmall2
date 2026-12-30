import { useEffect, useRef, useState } from 'react'
import { ApiFailure } from '../api/client'
import {
  EASY_PAYS, GUEST, fetchBanks, fetchCardCompanies, MEMBER, payClaimFee, payDeposit, payOrder,
  type Bank, type CardCompany, type DepositMethod, type EasyPay, type OrderBase, type ShopAccount,
} from '../api/orders'
import { krw } from '../api/products'
import { openTossWindow, tossEasy } from './tossPay'

type Method = 'card' | EasyPay | DepositMethod
const DEPOSITS: DepositMethod[] = ['가상계좌', '무통장입금']
const isDeposit = (m: Method): m is DepositMethod => m === '가상계좌' || m === '무통장입금'

/**
 * 가짜 PG 결제창 (포트폴리오용). 실제 결제·카드 번호 입력 없음.
 * 결제수단: 신용카드 · 간편결제(네이버페이·카카오페이·토스페이, 시험 결제) · 가상계좌 · 무통장입금.
 * 가상계좌·무통장입금은 바로 결제되지 않고 입금할 곳을 받음 → onWaiting (주문 상세에서 입금 안내). 반품 배송비 결제(claimId)는 카드·간편결제만.
 * "거절 시험"은 결제 실패 흐름을 보여 주려고 둔 버튼.
 */
export default function PayModal({ orderNo, amount, onPaid, onClose, onWaiting, base = MEMBER, initialMethod, claimId, depositorName = '' }: {
  orderNo: string
  /** 반품·교환 배송비 따로 결제면 그 신청 */
  claimId?: number
  amount: number
  onPaid: () => void
  onClose: () => void
  /** 가상계좌·무통장입금: 입금할 곳을 받음 (없으면 onClose) */
  onWaiting?: (message: string) => void
  /** 입금자 이름 기본값 (주문자) */
  depositorName?: string
  base?: OrderBase
  initialMethod?: EasyPay | null
}) {
  const [method, setMethod] = useState<Method>(initialMethod ?? 'card')
  const [cards, setCards] = useState<CardCompany[]>([])
  const [card, setCard] = useState('')
  const [months, setMonths] = useState(0)
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<string | null>(null)
  // 결제 요청 번호: 결과가 확실해질 때까지 같은 번호로 보냄 → 연결이 끊겨 다시 눌러도 서버·결제사가 한 번만 처리
  const payKey = useRef(crypto.randomUUID())
  const [checking, setChecking] = useState(false)
  const [ready, setReady] = useState(false)
  const [banks, setBanks] = useState<Bank[]>([])
  const [shop, setShop] = useState<ShopAccount | null>(null)
  // 토스 시험 키가 있으면 토스 결제창으로 (없으면 가짜 결제)
  const [toss, setToss] = useState<string | null>(null)
  const [vbank, setVbank] = useState(false)
  const [bank, setBank] = useState('')
  const [depositor, setDepositor] = useState(depositorName)
  const [receipt, setReceipt] = useState<'' | '소득공제' | '지출증빙'>('')
  const [receiptNo, setReceiptNo] = useState('')

  useEffect(() => {
    fetchCardCompanies()
      .then((c) => {
        setCards(c)
        if (c.length > 0) setCard((cur) => cur || c[0].code)
      })
      .catch(() => setError('카드사 목록을 불러오지 못했습니다.'))
  }, [])

  useEffect(() => {
    fetchBanks()
      .then((b) => {
        setBanks(b.banks)
        setShop(b.shopAccount)
        setToss(b.tossClientKey)
        setVbank(b.virtualAccount)
        if (b.banks.length > 0) setBank((cur) => cur || b.banks[0].code)
      })
      .catch(() => setError('결제수단을 불러오지 못했습니다. 창을 닫고 다시 열어 주세요.'))
      .finally(() => setReady(true))
  }, [])

  const deposit = isDeposit(method)
  const easy = method !== 'card' && !deposit

  /** 결제되지 않은 것이 확실한 응답인지 (연결 끊김·서버 오류·결과 확인 중은 모름) */
  function surelyUnpaid(e: unknown) {
    return e instanceof ApiFailure && (e.error.code === 'PAY_PG_ERROR' || (e.status < 500 && e.error.code !== 'PAY_CHECKING'))
  }

  function failed(e: unknown, message: string) {
    if (surelyUnpaid(e)) {
      payKey.current = crypto.randomUUID()
      setChecking(false)
      const login = e instanceof ApiFailure && e.status === 401
      setError(login ? '로그인이 풀려 결제하지 않았습니다. 주문은 저장돼 있으니, 창을 닫고 다시 로그인(비회원은 주문 조회)한 뒤 결제해 주세요.' : e instanceof ApiFailure ? e.message : message)
    } else {
      setChecking(true)
      setError(e instanceof ApiFailure && e.error.code === 'PAY_CHECKING' ? e.message : '연결이 끊겨 결과를 확인하지 못했습니다. 아래 버튼으로 확인해 주세요. 두 번 결제되지 않습니다.')
    }
  }

  async function issueDeposit() {
    if (!isDeposit(method)) return
    setBusy(true)
    setError(null)
    try {
      const r = await payDeposit(base, orderNo, {
        method,
        bankCode: method === '가상계좌' ? bank : null,
        depositorName: depositor.trim(),
        receiptType: receipt || null,
        receiptNo: receipt ? receiptNo : null,
        idempotencyKey: payKey.current,
      })
      ;(onWaiting ?? onClose)(r.message)
    } catch (e) {
      failed(e, '입금 계좌를 받지 못했습니다.')
    } finally {
      setBusy(false)
    }
  }

  async function pay(simulateDecline: boolean) {
    setBusy(true)
    setError(null)
    if (toss) {
      try {
        await openTossWindow({ clientKey: toss, payKey: payKey.current, orderNo, amount, guest: base === GUEST, claimId, card, months, easy: easy ? (method as EasyPay) : null })
      } catch (e) {   // 창을 닫음·열지 못함: 승인 전이라 결제되지 않음
        payKey.current = crypto.randomUUID()
        const m = (e as { code?: string; message?: string }) ?? {}
        setError(m.code === 'USER_CANCEL' ? '결제창을 닫아 결제하지 않았습니다.' : m.code && m.message ? m.message : '결제창을 열지 못했습니다. 잠시 뒤 다시 시도해 주세요.')
        setBusy(false)
      }
      return
    }
    try {
      const body = {
        cardCompanyCode: easy ? null : card,
        installmentMonths: easy ? 0 : months,
        idempotencyKey: payKey.current,
        simulateDecline,
        easyPayProvider: easy ? (method as EasyPay) : null,
      }
      if (claimId != null) {
        const f = await payClaimFee(base, orderNo, claimId, body)
        if (f.paid >= f.fee) onPaid()
        else unpaid(f)
        return
      }
      const r = await payOrder(base, orderNo, body)
      if (r.paid) onPaid()
      else unpaid(r)
    } catch (e) {
      failed(e, '결제하지 못했습니다.')
    } finally {
      setBusy(false)
    }
  }

  function unpaid(r: { checking: boolean; message: string }) {
    setChecking(r.checking)
    if (!r.checking) payKey.current = crypto.randomUUID()
    setError(r.message)
  }

  // 5만원 이상만 할부 (보통 카드사 기준)
  const canInstall = amount >= 50000

  return (
    <div className="modal-back" role="dialog" aria-modal="true" aria-label="결제">
      <div className="modal">
        <div className="modal-head">
          <b>TEST PAYMENT</b>
          <button type="button" className="text-btn" aria-label="닫기" onClick={onClose} disabled={busy}>
            ✕
          </button>
        </div>
        <p className="notice small">{toss ? '토스페이먼츠 시험 결제입니다. 실제로 돈이 나가지 않습니다.' : '포트폴리오용 시험 결제창입니다. 실제로 돈이 나가지 않고, 카드 번호나 간편결제 계정도 받지 않습니다.'}</p>
        <dl className="pay-info">
          <dt>주문번호</dt>
          <dd>{orderNo}</dd>
          <dt>결제 금액</dt>
          <dd>
            <b>{krw(amount)}</b>
          </dd>
        </dl>
        <div className="pay-methods" role="radiogroup" aria-label="결제수단">
          <button type="button" role="radio" aria-checked={method === 'card'} className={method === 'card' ? 'on' : ''} onClick={() => setMethod('card')} disabled={busy}>
            신용카드
          </button>
          {EASY_PAYS.filter((m) => !toss || tossEasy(m)).map((m) => (
            <button key={m} type="button" role="radio" aria-checked={method === m} className={`easy easy-${m} ${method === m ? 'on' : ''}`} onClick={() => setMethod(m)} disabled={busy}>
              {m}
            </button>
          ))}
          {claimId == null &&
            DEPOSITS.filter((m) => (m === '가상계좌' ? vbank : shop)).map((m) => (
              <button key={m} type="button" role="radio" aria-checked={method === m} className={method === m ? 'on' : ''} onClick={() => setMethod(m)} disabled={busy}>
                {m}
              </button>
            ))}
        </div>
        <div className="form">
          {deposit ? (
            <>
              {method === '가상계좌' ? (
                <>
                  <p className="muted small">이 주문 전용 계좌를 받습니다. 결제기한 안에 정확한 금액을 넣으면 자동으로 결제가 끝납니다 (시험: 주문 상세의 '시험 입금' 버튼).</p>
                  <label>
                    입금할 은행
                    <select value={bank} onChange={(e) => setBank(e.target.value)} disabled={busy || checking}>
                      {banks.map((b) => (
                        <option key={b.code} value={b.code}>
                          {b.name}
                        </option>
                      ))}
                    </select>
                  </label>
                </>
              ) : (
                shop && (
                  <p className="muted small">
                    {shop.bankName} {shop.accountNo} (예금주 {shop.holder}) 으로 입금해 주세요. 입금자 이름이 다르면 확인이 늦어집니다. 판매자가 통장을 확인하면 결제가 끝납니다.
                  </p>
                )
              )}
              <label>
                입금자 이름
                <input value={depositor} maxLength={50} onChange={(e) => setDepositor(e.target.value)} disabled={busy || checking} />
              </label>
              <label>
                현금영수증
                <select value={receipt} onChange={(e) => setReceipt(e.target.value as typeof receipt)} disabled={busy || checking}>
                  <option value="">신청 안 함</option>
                  <option value="소득공제">소득공제 (휴대폰 번호)</option>
                  <option value="지출증빙">지출증빙 (사업자번호)</option>
                </select>
              </label>
              {receipt && (
                <label>
                  {receipt === '소득공제' ? '휴대폰 번호' : '사업자번호'}
                  <input value={receiptNo} inputMode="numeric" maxLength={20} onChange={(e) => setReceiptNo(e.target.value)} disabled={busy || checking} />
                </label>
              )}
            </>
          ) : easy ? (
            <p className="muted small">{toss ? `결제하기를 누르면 ${method} 시험 결제창이 열립니다.` : `${method} 시험 결제: 결제하기를 누르면 바로 승인됩니다 (실제 ${method} 연결 없음).`}</p>
          ) : (
            <>
              <label>
                카드사
                <select value={card} onChange={(e) => setCard(e.target.value)} disabled={busy || checking}>
                  {cards.map((c) => (
                    <option key={c.code} value={c.code}>
                      {c.name}
                    </option>
                  ))}
                </select>
              </label>
              <label>
                할부
                <select value={months} onChange={(e) => setMonths(Number(e.target.value))} disabled={busy || checking || !canInstall}>
                  <option value={0}>일시불</option>
                  {canInstall &&
                    [2, 3, 4, 5, 6, 10, 12].map((m) => (
                      <option key={m} value={m}>
                        {m}개월
                      </option>
                    ))}
                </select>
                {!canInstall && <small className="muted">할부는 50,000원 이상부터</small>}
              </label>
            </>
          )}
          {error && <p className="error">{error}</p>}
          {checking ? (
            <button type="button" className="btn-block" disabled={busy} onClick={() => (deposit ? issueDeposit() : pay(false))}>
              {busy ? '확인 중…' : '결제 결과 확인'}
            </button>
          ) : deposit ? (
            <button type="button" className="btn-block" disabled={busy || !depositor.trim() || (method === '가상계좌' && !bank)} onClick={issueDeposit}>
              {busy ? '처리 중…' : method === '가상계좌' ? `${krw(amount)} 입금할 계좌 받기` : `${krw(amount)} 무통장입금으로 주문`}
            </button>
          ) : (
            <>
              <button type="button" className="btn-block" disabled={busy || !ready || (!easy && !card)} onClick={() => pay(false)}>
                {busy ? '결제 중…' : `${easy ? method + '로 ' : ''}${krw(amount)} 결제하기`}
              </button>
              {!toss && <button type="button" className="link" disabled={busy || (!easy && !card)} onClick={() => pay(true)}>
                거절 시험 ({easy ? '간편결제 거절' : '카드 한도 초과'}로 실패시키기)
              </button>}
            </>
          )}
        </div>
      </div>
    </div>
  )
}
