import { useEffect, useState } from 'react'
import { Link, useSearchParams } from 'react-router-dom'
import {
  confirmDeposit, fetchDepositWaiting, fetchRefundTransfers, fetchWebhooks, finishRefundTransfer, retryWebhook,
  type DepositWaiting, type PgWebhook, type RefundTransfer,
} from '../api/adminPayments'
import { when } from '../api/orders'
import { msg, won } from './adminFormat'
import { useAdmin } from './useAdmin'

const TABS = [
  ['deposits', '무통장 입금 확인'],
  ['transfers', '계좌 환불 송금'],
  ['webhooks', 'PG 알림'],
] as const

/**
 * 결제 (메뉴 '결제'): 무통장 입금 확인 · 계좌로 직접 돌려주는 환불 · PG 알림(웹훅) 확인.
 * 가상계좌 입금은 PG 알림으로 자동 처리되고, 실패한 알림만 여기서 보고 다시 처리함.
 */
export default function AdminPaymentsPage() {
  const { admin } = useAdmin()
  const canDo = admin?.menus.결제 === '처리'
  const [params, setParams] = useSearchParams()
  const tab = params.get('tab') ?? 'deposits'
  const [done, setDone] = useState<string | null>(null)

  return (
    <>
      <h1 className="admin-title">결제</h1>
      <p className="muted small">
        무통장입금은 통장을 보고 여기서 입금을 맞춥니다. 가상계좌 입금은 결제대행사 알림으로 자동 확인됩니다. 가상계좌·무통장입금 주문의 환불은 고객이 1원 인증한 계좌로만 보냅니다.
      </p>
      <nav className="admin-tabs">
        {TABS.map(([k, label]) => (
          <a
            key={k}
            href="#"
            className={tab === k ? 'active' : ''}
            onClick={(e) => {
              e.preventDefault()
              setDone(null)
              setParams(k === 'deposits' ? {} : { tab: k })
            }}
          >
            {label}
          </a>
        ))}
      </nav>
      {done && <p className="notice">{done}</p>}
      {tab === 'deposits' && <Deposits canDo={canDo} onDone={setDone} />}
      {tab === 'transfers' && <Transfers canDo={canDo} onDone={setDone} />}
      {tab === 'webhooks' && <Webhooks canDo={canDo} onDone={setDone} />}
    </>
  )
}

function Deposits({ canDo, onDone }: { canDo: boolean; onDone: (m: string) => void }) {
  const [rows, setRows] = useState<DepositWaiting[] | null>(null)
  const [error, setError] = useState<string | null>(null)
  const [version, setVersion] = useState(0)
  const [open, setOpen] = useState<string | null>(null)
  const [amount, setAmount] = useState('')
  const [name, setName] = useState('')
  const [at, setAt] = useState('')
  const [busy, setBusy] = useState(false)

  useEffect(() => {
    fetchDepositWaiting().then(setRows).catch((e) => setError(msg(e)))
  }, [version])

  function start(r: DepositWaiting) {
    setOpen(r.orderNo)
    setAmount(String(r.amount))
    setName(r.depositorName)
    setAt('')
    setError(null)
  }

  async function submit(orderNo: string) {
    setBusy(true)
    setError(null)
    try {
      await confirmDeposit(orderNo, { amount: Number(amount), depositorName: name.trim(), depositedAt: at ? `${at}:00` : null })
      onDone(`${orderNo} 입금을 확인했습니다. 결제가 완료되어 발송할 주문으로 넘어갔습니다.`)
      setOpen(null)
      setVersion((v) => v + 1)
    } catch (e) {
      setError(msg(e))
    } finally {
      setBusy(false)
    }
  }

  if (!rows) return <p className="muted">{error ?? '불러오는 중…'}</p>
  return (
    <>
      {error && <p className="error">{error}</p>}
      {rows.length === 0 ? (
        <p className="muted">입금을 기다리는 무통장입금 주문이 없습니다.</p>
      ) : (
        <table className="admin-table">
          <thead>
            <tr>
              <th>주문</th>
              <th>주문자</th>
              <th>입금자 이름</th>
              <th>받을 계좌</th>
              <th className="num">금액</th>
              <th>입금 기한</th>
              <th />
            </tr>
          </thead>
          <tbody>
            {rows.map((r) => (
              <tr key={r.orderNo}>
                <td>
                  <Link to={`/admin/orders/${r.orderNo}`}>{r.orderNo}</Link>
                  <br />
                  <span className="muted small">{when(r.orderedAt)}</span>
                </td>
                <td>{r.ordererName ?? '-'}</td>
                <td>{r.depositorName}</td>
                <td className="small">
                  {r.bankName} {r.accountNo}
                </td>
                <td className="num">{won(r.amount)}</td>
                <td className={r.expired ? 'error' : ''}>{when(r.dueAt)}{r.expired && ' (지남)'}</td>
                <td>
                  {canDo && open !== r.orderNo && (
                    <button type="button" className="small-btn" onClick={() => start(r)}>
                      입금 확인
                    </button>
                  )}
                  {open === r.orderNo && (
                    <div className="inline-form">
                      <label>
                        통장 입금액
                        <input type="number" min={1} value={amount} onChange={(e) => setAmount(e.target.value)} disabled={busy} />
                      </label>
                      <label>
                        통장 입금자
                        <input value={name} maxLength={50} onChange={(e) => setName(e.target.value)} disabled={busy} />
                      </label>
                      <label>
                        입금 시각 (비우면 지금)
                        <input type="datetime-local" value={at} onChange={(e) => setAt(e.target.value)} disabled={busy} />
                      </label>
                      <button type="button" className="small-btn" onClick={() => submit(r.orderNo)} disabled={busy || !amount || !name.trim()}>
                        {busy ? '처리 중…' : '확인'}
                      </button>
                      <button type="button" className="link" onClick={() => setOpen(null)} disabled={busy}>
                        닫기
                      </button>
                    </div>
                  )}
                </td>
              </tr>
            ))}
          </tbody>
        </table>
      )}
    </>
  )
}

function Transfers({ canDo, onDone }: { canDo: boolean; onDone: (m: string) => void }) {
  const [rows, setRows] = useState<RefundTransfer[] | null>(null)
  const [error, setError] = useState<string | null>(null)
  const [version, setVersion] = useState(0)
  const [nos, setNos] = useState<Record<number, string>>({})
  const [busy, setBusy] = useState(false)

  useEffect(() => {
    fetchRefundTransfers().then(setRows).catch((e) => setError(msg(e)))
  }, [version])

  async function finish(r: RefundTransfer) {
    const no = (nos[r.paymentCancelId] ?? '').trim()
    if (!confirm(`${r.bankName} ${r.accountNo} (${r.holderName})로 ${won(r.amount)}을 보냈나요?\n송금번호 ${no}`)) return
    setBusy(true)
    setError(null)
    try {
      await finishRefundTransfer(r.paymentCancelId, no)
      onDone(`${r.orderNo} 환불 ${won(r.amount)}을 완료로 바꿨습니다. 고객에게 환불완료 알림이 갑니다.`)
      setVersion((v) => v + 1)
    } catch (e) {
      setError(msg(e))
    } finally {
      setBusy(false)
    }
  }

  if (!rows) return <p className="muted">{error ?? '불러오는 중…'}</p>
  return (
    <>
      <p className="muted small">무통장입금 주문의 환불입니다. 은행에서 고객 계좌로 보낸 뒤 은행 송금번호를 넣어 완료하세요. 계좌가 아직 없으면 고객이 주문 상세에서 1원 인증을 해야 합니다.</p>
      {error && <p className="error">{error}</p>}
      {rows.length === 0 ? (
        <p className="muted">보낼 계좌 환불이 없습니다.</p>
      ) : (
        <table className="admin-table">
          <thead>
            <tr>
              <th>주문</th>
              <th>주문자</th>
              <th className="num">금액</th>
              <th>보낼 계좌</th>
              <th>환불 기한</th>
              <th />
            </tr>
          </thead>
          <tbody>
            {rows.map((r) => (
              <tr key={r.paymentCancelId}>
                <td>
                  <Link to={`/admin/orders/${r.orderNo}`}>{r.orderNo}</Link>
                  <br />
                  <span className="muted small">{when(r.requestedAt)} 요청</span>
                </td>
                <td>{r.ordererName ?? '-'}</td>
                <td className="num">{won(r.amount)}</td>
                <td className="small">
                  {r.accountReady ? (
                    <>
                      {r.bankName} <b>{r.accountNo}</b>
                      <br />
                      예금주 {r.holderName}
                    </>
                  ) : (
                    <span className="warn">고객 계좌 인증 전</span>
                  )}
                </td>
                <td>{when(r.refundDueDate, false)}</td>
                <td>
                  {canDo && r.accountReady && (
                    <div className="inline-form">
                      <input
                        placeholder="은행 송금번호"
                        maxLength={50}
                        value={nos[r.paymentCancelId] ?? ''}
                        onChange={(e) => setNos({ ...nos, [r.paymentCancelId]: e.target.value })}
                        disabled={busy}
                      />
                      <button type="button" className="small-btn" onClick={() => finish(r)} disabled={busy || !(nos[r.paymentCancelId] ?? '').trim()}>
                        송금 완료
                      </button>
                    </div>
                  )}
                </td>
              </tr>
            ))}
          </tbody>
        </table>
      )}
    </>
  )
}

const WEBHOOK_STATUSES = ['', '실패', '처리완료', '무시', '수신'] as const

function Webhooks({ canDo, onDone }: { canDo: boolean; onDone: (m: string) => void }) {
  const [status, setStatus] = useState<string>('실패')
  const [rows, setRows] = useState<PgWebhook[] | null>(null)
  const [error, setError] = useState<string | null>(null)
  const [version, setVersion] = useState(0)
  const [busy, setBusy] = useState(false)

  useEffect(() => {
    fetchWebhooks(status).then(setRows).catch((e) => setError(msg(e)))
  }, [status, version])

  async function retry(w: PgWebhook) {
    setBusy(true)
    setError(null)
    try {
      const r = await retryWebhook(w.webhookEventId)
      onDone(`알림 ${w.eventId}: ${r.message}`)
      setVersion((v) => v + 1)
    } catch (e) {
      setError(msg(e))
    } finally {
      setBusy(false)
    }
  }

  return (
    <>
      <p className="muted small">결제대행사가 보낸 알림(가상계좌 입금 등)입니다. 서명이 틀린 알림은 '무시'로 남깁니다. '실패'는 원인을 고친 뒤(예: 재고를 채움) 다시 처리하거나, 들어온 돈을 고객에게 돌려주세요.</p>
      <div className="admin-filters">
        {WEBHOOK_STATUSES.map((s) => (
          <button key={s || 'all'} type="button" className={`chip${status === s ? ' on' : ''}`} onClick={() => setStatus(s)}>
            {s || '전체'}
          </button>
        ))}
      </div>
      {error && <p className="error">{error}</p>}
      {!rows ? (
        <p className="muted">불러오는 중…</p>
      ) : rows.length === 0 ? (
        <p className="muted">알림이 없습니다.</p>
      ) : (
        <table className="admin-table">
          <thead>
            <tr>
              <th>받은 때</th>
              <th>알림</th>
              <th>주문</th>
              <th>상태</th>
              <th>이유</th>
              <th />
            </tr>
          </thead>
          <tbody>
            {rows.map((w) => (
              <tr key={w.webhookEventId}>
                <td className="small">{when(w.createdAt)}</td>
                <td className="small">
                  {w.eventType}
                  <br />
                  <span className="muted">{w.eventId}</span>
                </td>
                <td>{w.orderNo ? <Link to={`/admin/orders/${w.orderNo}`}>{w.orderNo}</Link> : '-'}</td>
                <td className={w.processStatus === '실패' ? 'error' : ''}>
                  {w.processStatus}
                  {w.retryCount > 0 && <span className="muted small"> · 다시 {w.retryCount}번</span>}
                </td>
                <td className="small">{w.lastError ?? ''}</td>
                <td>
                  {canDo && w.processStatus === '실패' && (
                    <button type="button" className="small-btn" onClick={() => retry(w)} disabled={busy}>
                      다시 처리
                    </button>
                  )}
                </td>
              </tr>
            ))}
          </tbody>
        </table>
      )}
    </>
  )
}
