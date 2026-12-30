import { useEffect, useState } from 'react'
import { Link, useParams } from 'react-router-dom'
import * as adminApi from '../api/admin'
import type { AdminBox, AdminOrder, Carrier } from '../api/admin'
import { ApiFailure } from '../api/client'
import { boxLabel, when, type Claim } from '../api/orders'
import { krw } from '../api/products'
import { cleanNote } from './adminFormat'
import { OrderProblems } from './AdminDeliveryProblemsPage'
import { Loading } from './adminKit'

const msg = (e: unknown) => (e instanceof ApiFailure ? e.message : '서버에 연결하지 못했습니다.')

/**
 * 관리자 주문 상세. 보내기: 상품을 상자에 담기 → 운송장 넣기(배송대기) → 발송(배송중) → 배송완료.
 * 주문상태(배송중·배송완료)는 DB가 상자 상태로 맞춤. 실패한 카드 승인취소는 여기서 다시 함.
 * 처리 버튼은 메뉴 권한(배송·결제·주문 처리)이 있을 때만 보임 — 서버도 다시 확인.
 */
export default function AdminOrderDetailPage() {
  const orderNo = useParams().orderNo ?? ''
  const [loaded, setLoaded] = useState<{ no: string; v: number; o: AdminOrder } | null>(null)
  const [version, setVersion] = useState(0)
  const [error, setError] = useState<string | null>(null)
  const [notice, setNotice] = useState<string | null>(null)
  const [busy, setBusy] = useState(false)

  useEffect(() => {
    let stop = false
    adminApi
      .fetchAdminOrder(orderNo)
      .then((o) => !stop && setLoaded({ no: orderNo, v: version, o }))
      .catch((e) => !stop && setError(msg(e)))
    return () => {
      stop = true
    }
  }, [orderNo, version])

  /** 처리 하나: 성공하면 안내를 띄우고 다시 읽음 */
  async function act(work: () => Promise<unknown>, done: string) {
    setBusy(true)
    setError(null)
    setNotice(null)
    try {
      await work()
      setNotice(done)
      setVersion((v) => v + 1)
    } catch (e) {
      setError(msg(e))
    } finally {
      setBusy(false)
    }
  }

  const o = loaded?.no === orderNo ? loaded.o : null
  if (!o) return error ? <p className="error">{error}</p> : <Loading />
  const h = o.head
  const p = o.orderer
  const lineName = (code: number) => o.lines.find((l) => l.orderCode === code)?.productName ?? `${code}번 줄`
  const timeline = [
    ...o.history.map((x) => ({ at: x.occurredAt, who: x.adminId ?? x.actor ?? '', what: `${x.historyType}${x.orderCode ? ` (${lineName(x.orderCode)})` : ''}`, change: arrow(x.beforeValue, x.afterValue), note: cleanNote(x.reason) })),
    ...o.shipLog.map((x) => ({ at: x.occurredAt, who: x.adminId ?? x.source, what: `상자 #${x.dispatchId ?? '-'}`, change: arrow(x.oldStatus, x.newStatus), note: cleanNote(x.content) })),
  ].sort((a, b) => a.at.localeCompare(b.at))

  return (
    <>
      <p className="small">
        <Link to="/admin/orders" className="muted">
          ← 주문 목록
        </Link>
      </p>
      <h1 className="admin-title">
        {h.orderNo} <span className="admin-status">{h.orderStatus}</span> <span className="admin-status line">{h.payStatus}</span>
      </h1>
      <p className="muted small">
        {when(h.orderedAt)} 주문{h.paidAt && ` · ${when(h.paidAt)} 결제`}
        {h.canceledAt && ` · ${when(h.canceledAt)} 취소 (${h.cancelType})`}
        {p.promisedShipDate && h.orderStatus === '상품준비중' && ` · 발송 약속 ${when(p.promisedShipDate, false)}`}
      </p>
      {notice && <p className="notice">{notice}</p>}
      {error && <p className="error">{error}</p>}

      <div className="detail-cols">
        <section>
          <h2 className="sec-title">ORDERER · 주문자</h2>
          <table className="notice-table">
            <tbody>
              <tr>
                <th>이름</th>
                <td>
                  {p.name} <span className="muted small">{p.loginId ? `회원 ${p.loginId}` : '비회원'}</span>
                </td>
              </tr>
              <tr>
                <th>연락처</th>
                <td>
                  {p.phone}
                  {p.email && <span className="muted"> · {p.email}</span>}
                </td>
              </tr>
              {p.orderMemo && (
                <tr>
                  <th>주문 메모</th>
                  <td>{p.orderMemo}</td>
                </tr>
              )}
            </tbody>
          </table>
        </section>
        <section>
          <h2 className="sec-title">RECEIVER · 받는 곳</h2>
          <table className="notice-table">
            <tbody>
              <tr>
                <th>받는 분</th>
                <td>
                  {h.receiverName} · {h.receiverPhone}
                </td>
              </tr>
              <tr>
                <th>{p.receiptMethod === '방문수령' ? '받는 방법' : '주소'}</th>
                <td>{p.receiptMethod === '방문수령' ? '창고 방문수령' : `(${h.zipcode}) ${h.roadAddress} ${h.addressDetail ?? ''}`}</td>
              </tr>
              {h.deliveryMessage && (
                <tr>
                  <th>배송 메모</th>
                  <td>{h.deliveryMessage}</td>
                </tr>
              )}
            </tbody>
          </table>
        </section>
      </div>

      <Items key={JSON.stringify(o.unsent)} o={o} busy={busy} act={act} />

      <h2 className="sec-title">BOXES · 발송 상자</h2>
      {o.boxes.length === 0 ? (
        <p className="muted small">아직 만든 상자가 없습니다.</p>
      ) : (
        <div className="box-list">
          {o.boxes.map((b) => (
            <BoxCard key={`${b.dispatchId}-${b.shipmentStatus}-${b.trackingNo}`} b={b} carriers={o.carriers} canShip={o.can.ship} busy={busy} act={act} />
          ))}
        </div>
      )}

      <OrderProblems orderNo={o.head.orderNo} boxes={o.boxes} canDo={o.can.ship} />

      {o.claims.length > 0 && (
        <>
          <h2 className="sec-title">CLAIMS · 취소·반품·교환</h2>
          <div className="box-list">
            {o.claims.map((c) => (
              <ClaimCard key={`${c.claimId}-${c.claimStatus}-${c.receivedAt}`} c={c} o={o} busy={busy} act={act} />
            ))}
          </div>
        </>
      )}

      <div className="detail-cols">
        <section>
          <h2 className="sec-title">PAYMENT · 결제</h2>
          <dl className="pay-info">
            <dt>상품 금액</dt>
            <dd>{krw(h.productAmount)}</dd>
            {h.couponDiscount > 0 && (
              <>
                <dt>쿠폰 할인</dt>
                <dd className="sale">− {krw(h.couponDiscount)}</dd>
              </>
            )}
            {h.gradeDiscount > 0 && (
              <>
                <dt>등급 할인 ({h.gradeName})</dt>
                <dd className="sale">− {krw(h.gradeDiscount)}</dd>
              </>
            )}
            {h.usedPoint > 0 && (
              <>
                <dt>적립금</dt>
                <dd className="sale">− {krw(h.usedPoint)}</dd>
              </>
            )}
            <dt>배송비</dt>
            <dd>
              {krw(h.deliveryFee + h.remoteAreaFee)}
              {h.freeShippingReason && <span className="muted small"> ({h.freeShippingReason})</span>}
            </dd>
            <dt>
              <b>결제 금액</b>
            </dt>
            <dd>
              <b>{krw(h.finalAmount)}</b>
            </dd>
            {h.payMethod && (
              <>
                <dt>결제 수단</dt>
                <dd>
                  {h.payMethod === '간편결제'
                    ? `간편결제 · ${h.cardName ?? ''}`
                    : h.payMethod === '카드'
                      ? `${h.cardName ?? '카드'} ${h.maskedCardNo ?? ''} ${h.installmentMonths ? `${h.installmentMonths}개월` : '일시불'}`
                      : h.payMethod}
                  {h.approvalNo && <span className="muted small"> · 승인 {h.approvalNo}</span>}
                </dd>
              </>
            )}
          </dl>
          {o.refunds.length > 0 && (
            <table className="admin-table refund-table">
              <thead>
                <tr>
                  <th>환불</th>
                  <th className="num">금액</th>
                  <th>상태</th>
                  <th />
                </tr>
              </thead>
              <tbody>
                {o.refunds.map((r) => (
                  <tr key={r.paymentCancelId}>
                    <td>
                      #{r.paymentCancelId} <span className="muted small">{r.requestedBy} · {r.cancelMethod}</span>
                      <br />
                      <span className="muted small">{when(r.canceledAt ?? r.createdAt)}</span>
                    </td>
                    <td className="num">{krw(r.amount)}</td>
                    <td className={r.status === '실패' ? 'error' : ''}>
                      {r.status}
                      {r.failReason && <div className="small">{r.failReason}</div>}
                    </td>
                    <td>
                      {r.retryable &&
                        (o.can.refund ? (
                          <button type="button" className="line-btn" disabled={busy} onClick={() => act(() => retry(r.paymentCancelId), '환불을 다시 했습니다.')}>
                            다시 하기
                          </button>
                        ) : (
                          <span className="muted small">결제 처리 권한 필요</span>
                        ))}
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          )}
        </section>
        <Memo key={`${o.orderer.adminMemo}`} o={o} busy={busy} act={act} />
      </div>

      <h2 className="sec-title">HISTORY · 처리 기록</h2>
      <table className="admin-table">
        <tbody>
          {timeline.map((t, i) => (
            <tr key={i}>
              <td className="small nowrap">{when(t.at)}</td>
              <td className="small">{t.who}</td>
              <td>{t.what}</td>
              <td>{t.change}</td>
              <td className="muted small">{t.note}</td>
            </tr>
          ))}
        </tbody>
      </table>
    </>
  )
}

const arrow = (a: string | null, b: string | null) => (a ? `${a} → ${b ?? ''}` : (b ?? ''))

/** 다시 하기는 실패해도 서버가 결과 문장을 돌려줌 → 실패면 오류로 */
async function retry(id: number) {
  const r = await adminApi.retryRefund(id)
  if (!r.ok) throw new ApiFailure(409, { code: 'REFUND_RETRY_FAILED', rule: null, message: r.message })
}

type Act = (work: () => Promise<unknown>, done: string) => Promise<void>

/** 상품 줄 + 상자에 담기 (아직 안 보낸 수량만큼) */
function Items({ o, busy, act }: { o: AdminOrder; busy: boolean; act: Act }) {
  const [qty, setQty] = useState<Record<number, number>>(() => ({ ...o.unsent }) as unknown as Record<number, number>)
  const picks = Object.entries(qty)
    .filter(([, n]) => n > 0)
    .map(([code, n]) => ({ orderCode: Number(code), qty: n }))
  const canBox = o.can.ship && Object.keys(o.unsent).length > 0
  return (
    <>
      <h2 className="sec-title">ITEMS · 상품</h2>
      <table className="admin-table">
        <thead>
          <tr>
            <th>#</th>
            <th>상품</th>
            <th className="num">판매가</th>
            <th className="num">수량</th>
            <th className="num">취소</th>
            <th className="num">결제 몫</th>
            <th>상태</th>
            {canBox && <th>상자에 담기</th>}
          </tr>
        </thead>
        <tbody>
          {o.lines.map((l) => {
            const max = o.unsent[l.orderCode] ?? 0
            const canceled = o.claims.filter((c) => c.orderCode === l.orderCode && c.claimType === '취소' && c.claimStatus === '완료').reduce((s, c) => s + c.claimQty, 0)
            return (
              <tr key={l.orderCode} className={l.itemStatus === '취소' ? 'is-off' : ''}>
                <td>{l.orderCode}</td>
                <td>
                  {l.productName} <span className="muted small">{l.optionName}</span>
                  {l.promoType && <span className="tag promo-tag" title={l.promoName ?? ''}>{l.bonus ? (l.promoType === '1+1' ? `1+1 증정 (${l.parentOrderCode}번)` : '사은품') : l.promoType}</span>}
                </td>
                <td className="num">{krw(l.salePrice)}</td>
                <td className="num">{l.quantity}</td>
                <td className="num">{canceled || ''}</td>
                <td className="num">{krw(l.itemPayAmount)}</td>
                <td>{l.itemStatus}</td>
                {canBox && (
                  <td>
                    {max > 0 ? (
                      <select aria-label={`${l.productName} 담을 수량`} value={qty[l.orderCode] ?? 0} onChange={(e) => setQty({ ...qty, [l.orderCode]: Number(e.target.value) })}>
                        {Array.from({ length: max + 1 }, (_, n) => (
                          <option key={n} value={n}>
                            {n === 0 ? '안 담음' : `${n}개${n === max ? ' (남은 전부)' : ''}`}
                          </option>
                        ))}
                      </select>
                    ) : (
                      <span className="muted small">다 담음</span>
                    )}
                  </td>
                )}
              </tr>
            )
          })}
        </tbody>
      </table>
      {canBox && (
        <div className="cancel-line">
          <span className="muted small">
            고른 상품으로 상자(운송장 한 장)를 만듭니다. 상자에 담은 수량은 고객이 바로 취소할 수 없게 됩니다.
            {o.orderer.receiptMethod === '방문수령' && ' 고객이 방문수령을 골라 방문수령 상자로 만듭니다.'}
            {o.lines.some((l) => l.bonus && (o.unsent[l.orderCode] ?? 0) > 0) && ' 증정품(1+1·사은품)은 따로 고르지 않아도 같이 담깁니다 (1+1은 원래 상품 수량만큼, 사은품은 이번 상자에).'}
          </span>
          <button type="button" disabled={busy || picks.length === 0} onClick={() => act(() => adminApi.createBox(o.head.orderNo, picks), '상자를 만들었습니다. 운송장을 넣어 주세요.')}>
            상자 만들기
          </button>
        </div>
      )}
      {!o.can.ship && Object.keys(o.unsent).length > 0 && <p className="muted small">보낼 상품이 있지만 배송 처리 권한이 없습니다.</p>}
    </>
  )
}

/** 상자 하나와 그 상태에서 할 수 있는 일 */
function BoxCard({ b, carriers, canShip, busy, act }: { b: AdminBox; carriers: Carrier[]; canShip: boolean; busy: boolean; act: Act }) {
  const couriers = carriers.filter((c) => c.carrierType === '택배' && c.contracted)
  const [carrier, setCarrier] = useState(b.carrierCode ?? couriers[0]?.carrierCode ?? '')
  const [tracking, setTracking] = useState(b.trackingNo ?? '')
  const pickup = b.deliveryMethod === '방문수령'
  const open = ['배송준비중', '배송대기', '배송보류'].includes(b.shipmentStatus)
  const editTracking = canShip && !pickup && (b.shipmentStatus === '배송준비중' || b.shipmentStatus === '배송대기')

  return (
    <div className={`box-card${b.shipmentStatus === '배송취소' ? ' is-off' : ''}`}>
      <div className="box-head">
        <b>상자 #{b.dispatchId}</b>
        <span className="admin-status">{b.shipmentStatus}</span>
        <span className="muted small">
          {b.shipmentType} · {b.deliveryMethod}{b.shipmentType === '출고' && <> · 고객에게 &quot;{boxLabel(b.shipmentStatus)}&quot;</>}
        </span>
      </div>
      <ul className="box-items">
        {b.items.map((i) => (
          <li key={i.dispatchItemId}>
            {i.productName} <span className="muted small">{i.optionName}</span> · {i.quantity}개
          </li>
        ))}
      </ul>
      <p className="small">
        {b.trackingNo ? (
          <>
            {b.carrierName} {b.trackingNo}
            {b.trackingUrl && (
              <>
                {' · '}
                <a href={b.trackingUrl} target="_blank" rel="noreferrer" className="underline">
                  배송 조회
                </a>
              </>
            )}
          </>
        ) : (
          !pickup && b.shipmentStatus !== '배송취소' && <span className="muted">운송장 없음</span>
        )}
        {b.shippedAt && <span className="muted"> · {when(b.shippedAt)} 발송</span>}
        {b.deliveredAt && <span className="muted"> · {when(b.deliveredAt)} {pickup ? '건넴' : b.shipmentType === '회수' ? '창고 도착' : '배송완료'}</span>}
        {b.adminId && <span className="muted"> · 담당 {b.adminId}</span>}
      </p>
      {canShip && (
        <div className="box-actions">
          {editTracking && (
            <form
              className="tracking-form"
              onSubmit={(e) => {
                e.preventDefault()
                act(() => adminApi.setTracking(b.dispatchId, carrier, tracking), '운송장을 넣었습니다. 택배사가 가져가면 발송 처리해 주세요.')
              }}
            >
              <select aria-label="택배사" value={carrier} onChange={(e) => setCarrier(e.target.value)}>
                {couriers.map((c) => (
                  <option key={c.carrierCode} value={c.carrierCode}>
                    {c.carrierName}
                  </option>
                ))}
              </select>
              <input aria-label="운송장번호" value={tracking} onChange={(e) => setTracking(e.target.value)} placeholder="운송장번호" inputMode="numeric" />
              <button type="submit" className="line-btn" disabled={busy || !tracking.trim() || !carrier}>
                {b.trackingNo ? '운송장 고치기' : '운송장 넣기'}
              </button>
            </form>
          )}
          {b.shipmentStatus === '배송대기' && (
            <button type="button" disabled={busy} onClick={() => act(() => adminApi.shipBox(b.dispatchId), b.shipmentType === '회수' ? '회수 기사가 가져갔습니다. 신청은 회수중이 됩니다.' : '발송 처리했습니다. 고객 주문은 배송중이 됩니다.')}>
              발송 처리
            </button>
          )}
          {b.shipmentStatus === '배송중' && (
            <button type="button" disabled={busy} onClick={() => act(() => adminApi.deliverBox(b.dispatchId), b.shipmentType === '회수' ? '창고 도착으로 바꿨습니다. 검수해 주세요.' : '배송완료로 바꿨습니다.')}>
              {b.shipmentType === '회수' ? '창고 도착 처리' : '배송완료 처리'}
            </button>
          )}
          {pickup && b.shipmentStatus === '배송준비중' && (
            <button type="button" disabled={busy} onClick={() => act(() => adminApi.deliverBox(b.dispatchId), '고객에게 건넸습니다.')}>
              건넴 처리
            </button>
          )}
          {open && (
            <button
              type="button"
              className="line-btn"
              disabled={busy}
              onClick={() => confirm(`상자 #${b.dispatchId}를 취소할까요? 담았던 상품은 다시 담을 수 있게 됩니다.`) && act(() => adminApi.cancelBox(b.dispatchId), '상자를 취소했습니다.')}
            >
              상자 취소
            </button>
          )}
        </div>
      )}
      {b.shipmentStatus === '배송중' && <p className="muted small">택배사 조회 연동 전이라 고객이 받으면 직접 배송완료로 바꿔 주세요.</p>}
    </div>
  )
}

/** 관리자 메모 (고객에게 안 보임) */
function Memo({ o, busy, act }: { o: AdminOrder; busy: boolean; act: Act }) {
  const [memo, setMemo] = useState(o.orderer.adminMemo ?? '')
  return (
    <section>
      <h2 className="sec-title">MEMO · 관리자 메모</h2>
      <p className="muted small">고객에게 보이지 않습니다. 고객 연락·특이사항을 남겨 다른 관리자와 나눕니다.</p>
      {o.can.memo ? (
        <div className="form">
          <textarea className="memo" value={memo} onChange={(e) => setMemo(e.target.value)} maxLength={1000} rows={4} aria-label="관리자 메모" />
          <button type="button" className="line-btn" disabled={busy || memo === (o.orderer.adminMemo ?? '')} onClick={() => act(() => adminApi.saveMemo(o.head.orderNo, memo), '메모를 저장했습니다.')}>
            메모 저장
          </button>
        </div>
      ) : (
        <p className="pre">{o.orderer.adminMemo ?? <span className="muted">메모 없음 (주문 처리 권한이 있어야 고칠 수 있음)</span>}</p>
      )}
    </section>
  )
}

const RESULTS = ['정상', '불량', '오염·훼손', '구성품누락']

/**
 * 반품·교환 한 건과 다음 할 일. 접수 → 승인(주문 처리) → 회수 상자(배송 처리) → 창고 도착 → 검수(배송 처리)
 * → 반품: 완료·환불(결제 처리) / 교환: 재발송 상자 → 고객이 받으면 자동 완료. 취소 신청은 기록만.
 */
function ClaimCard({ c, o, busy, act }: { c: Claim; o: AdminOrder; busy: boolean; act: Act }) {
  const [reject, setReject] = useState('')
  const [result, setResult] = useState('정상')
  const [grade, setGrade] = useState(o.grades[0]?.gradeCode ?? 'A')
  const inspections = o.inspections.filter((i) => i.claimId === c.claimId)
  const inspected = inspections.reduce((s, i) => s + i.inspectedQty, 0)
  const boxes = o.boxes.filter((b) => b.shipmentStatus !== '배송취소' && b.items.some((i) => i.claimId === c.claimId))
  const pickup = boxes.find((b) => b.shipmentType === '회수' && b.shipmentStatus !== '배송실패')
  const resend = boxes.find((b) => b.shipmentType === '재발송' && b.shipmentStatus !== '배송실패')
  const arrived = boxes.filter((b) => b.shipmentType === '회수' && b.shipmentStatus === '배송완료').reduce((s, b) => s + b.items.reduce((t, i) => t + i.quantity, 0), 0)
  const left = arrived - inspected
  const [restock, setRestock] = useState(left)
  const [quarantine, setQuarantine] = useState(0)
  const [memo, setMemo] = useState('')
  const [fault, setFault] = useState<'' | 'seller' | 'customer'>('')
  const seller = c.faultParty?.startsWith('판매자')
  const restockOk = result === '정상' && o.grades.find((g) => g.gradeCode === grade)?.restockYn === 'Y'
  const open = c.claimType !== '취소' && ['접수', '승인', '회수중'].includes(c.claimStatus)

  return (
    <div className={`box-card${['철회', '거절'].includes(c.claimStatus) ? ' is-off' : ''}`}>
      <div className="box-head">
        <b>
          신청 #{c.claimId} {c.claimType}
        </b>
        <span className="admin-status">{c.claimStatus}</span>
        <span className="muted small">
          {when(c.requestedAt)} 신청{c.completedAt && ` · ${when(c.completedAt)} ${c.claimStatus === '거절' ? '거절' : '완료'}`}
        </span>
      </div>
      <p className="small">
        {c.productName} <span className="muted">{c.optionName}</span> · {c.claimQty}개
        {c.exchangeOptionName && <b> → {c.exchangeOptionName}</b>}
        {c.claimType !== '취소' && (
          <>
            <br />
            {c.reasonType}
            {c.reasonDetail && ` — ${c.reasonDetail}`} · 귀책 <b>{c.faultParty}</b>
            {c.returnFee + c.remoteReturnFee > 0 && ` · 배송비 ${krw(c.returnFee + c.remoteReturnFee)} (${c.feeMethod})`}
            {c.feeMethod === '별도결제' && (c.feePaid >= c.returnFee + c.remoteReturnFee ? ' · 결제함' : <span className="warn"> · 고객 결제 전 (승인 불가)</span>)}
            {c.pickupAddress && <><br />회수지 (고객이 바꿈): {c.pickupAddress}</>}
            {c.returnDueDate && ` · 회수 기한 ${when(c.returnDueDate, false)}`}
            {c.receivedAt && ` · ${when(c.receivedAt)} 창고 도착`}
          </>
        )}
        <br />
        {c.claimType === '교환' ? '환불 없음' : `${c.claimStatus === '완료' || c.claimType === '취소' ? '환불' : '환불 예상(신청 때)'} ${krw(c.refundAmount)}`}
        {c.restoredPoint > 0 && ` · 적립금 ${c.restoredPoint.toLocaleString('ko-KR')}`}
        {c.refundStatus && <span className={c.refundStatus === '실패' ? 'error' : ''}> · 카드 승인취소 {c.refundStatus}</span>}
        {c.rejectReason && <span className="warn"> · 거절 사유: {c.rejectReason}</span>}
      </p>
      {[c.photo1, c.photo2, c.photo3].some(Boolean) && (
        <p className="claim-photos">
          {[c.photo1, c.photo2, c.photo3].filter((u): u is string => !!u).map((u) => (
            <a key={u} href={u} target="_blank" rel="noreferrer"><img src={u} alt="고객 첨부 사진" /></a>
          ))}
        </p>
      )}
      {inspections.length > 0 && (
        <ul className="box-items">
          {inspections.map((i) => (
            <li key={i.inspectionNo} className="small">
              검수 {i.inspectionNo}: {i.result} · {i.grade}등급 · {i.inspectedQty}개 (다시 팔기 {i.restockQty} · 격리 {i.quarantineQty}){i.memo && ` · ${i.memo}`}
              <span className="muted">
                {' '}
                · {i.adminId} {when(i.inspectedAt)}
              </span>
            </li>
          ))}
        </ul>
      )}

      {open && (
        <div className="box-actions claim-actions">
          {c.claimStatus === '접수' && o.can.memo && (
            <button type="button" disabled={busy} onClick={() => act(() => adminApi.approveClaim(c.claimId), `승인했습니다.${c.claimType === '교환' ? ' 교환 옵션 재고를 뺐습니다.' : ''} 회수 상자를 만들어 주세요.`)}>
              승인
            </button>
          )}
          {c.claimStatus === '승인' && !pickup && o.can.ship && (
            <button type="button" disabled={busy} onClick={() => act(() => adminApi.createPickup(c.claimId), '회수 상자를 만들었습니다. 위 발송 상자에서 운송장을 넣어 주세요.')}>
              회수 상자 만들기
            </button>
          )}
          {['접수', '승인'].includes(c.claimStatus) && o.can.memo && (
            <form
              className="tracking-form"
              onSubmit={(e) => {
                e.preventDefault()
                act(() => adminApi.rejectClaim(c.claimId, reject), '거절했습니다. 고객 주문 상세에 사유가 보입니다.')
              }}
            >
              <input aria-label="거절 사유" value={reject} onChange={(e) => setReject(e.target.value)} maxLength={300} placeholder="거절 사유 (고객에게 보임)" />
              <button type="submit" className="line-btn" disabled={busy || !reject.trim()}>
                거절
              </button>
            </form>
          )}
          {c.claimStatus === '회수중' && !c.receivedAt && <p className="muted small">회수 상자 #{pickup?.dispatchId}가 창고에 도착하면 상자에서 &quot;창고 도착 처리&quot;를 눌러 주세요.</p>}
          {c.claimStatus === '회수중' && c.receivedAt && left > 0 && o.can.ship && (
            <form
              className="inspect-form"
              onSubmit={(e) => {
                e.preventDefault()
                act(
                  () =>
                    adminApi.inspectClaim(c.claimId, {
                      result,
                      grade,
                      restockQty: restockOk ? restock : 0,
                      quarantineQty: restockOk ? quarantine : left,
                      memo,
                      sellerFault: fault === '' ? null : fault === 'seller',
                    }),
                  '검수를 기록했습니다.',
                )
              }}
            >
              <b className="small">검수 ({left}개 남음)</b>
              <select aria-label="검수 결과" value={result} onChange={(e) => setResult(e.target.value)}>
                {RESULTS.map((r) => (
                  <option key={r}>{r}</option>
                ))}
              </select>
              <select aria-label="등급" value={grade} onChange={(e) => setGrade(e.target.value)}>
                {o.grades.map((g) => (
                  <option key={g.gradeCode} value={g.gradeCode}>
                    {g.gradeName}
                  </option>
                ))}
              </select>
              {restockOk ? (
                <>
                  <label className="small">
                    다시 팔기 <input type="number" min={0} max={left} value={restock} onChange={(e) => setRestock(Number(e.target.value))} />
                  </label>
                  <label className="small">
                    격리 <input type="number" min={0} max={left} value={quarantine} onChange={(e) => setQuarantine(Number(e.target.value))} />
                  </label>
                </>
              ) : (
                <span className="small">{left}개 모두 격리 (비판매 재고)</span>
              )}
              <select aria-label="귀책" value={fault} onChange={(e) => setFault(e.target.value as typeof fault)}>
                <option value="">귀책 그대로 ({seller ? '판매자' : '고객'})</option>
                <option value="seller">판매자 잘못으로 (배송비 없음)</option>
                <option value="customer">고객 사정으로</option>
              </select>
              <input aria-label="검수 메모" value={memo} onChange={(e) => setMemo(e.target.value)} placeholder="메모 (예: 택 그대로)" maxLength={300} />
              <button type="submit" disabled={busy || (restockOk && restock + quarantine < 1)}>
                검수 기록
              </button>
            </form>
          )}
          {c.claimStatus === '회수중' && c.receivedAt && left === 0 && inspected >= c.claimQty && c.claimType === '반품' &&
            (o.can.refund ? (
              <button
                type="button"
                disabled={busy}
                onClick={() =>
                  confirm('반품을 완료하고 카드 승인취소를 할까요? 금액은 귀책 기준으로 다시 계산합니다.') &&
                  act(() => adminApi.completeClaim(c.claimId), '반품을 완료했습니다. 환불 결과는 아래 결제에서 확인하세요.')
                }
              >
                반품 완료 · 환불
              </button>
            ) : (
              <p className="muted small">검수가 끝났습니다. 환불은 결제 처리 권한이 있는 관리자가 합니다.</p>
            ))}
          {c.claimStatus === '회수중' && c.receivedAt && inspected >= c.claimQty && c.claimType === '교환' &&
            (resend ? (
              <p className="muted small">재발송 상자 #{resend.dispatchId}를 고객이 받으면 교환이 자동으로 완료됩니다.</p>
            ) : (
              o.can.ship && (
                <button type="button" disabled={busy} onClick={() => act(() => adminApi.createResend(c.claimId), '재발송 상자를 만들었습니다. 운송장을 넣어 보내 주세요.')}>
                  교환 상품 보내기 (재발송 상자)
                </button>
              )
            ))}
        </div>
      )}
    </div>
  )
}
