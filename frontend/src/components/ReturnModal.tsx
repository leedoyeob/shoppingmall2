import { useEffect, useState, type ChangeEvent } from 'react'
import { ApiFailure } from '../api/client'
import {
  fetchExchangeOptions,
  MEMBER,
  type OrderBase,
  previewReturn,
  requestReturn,
  type ExchangeOption,
  type OrderView,
  type ReturnQuote,
  type ReturnReason,
  type ReturnRequest,
  type ReturnType,
  type FeeMethod,
  uploadClaimPhoto,
} from '../api/orders'
import { krw } from '../api/products'

const msg = (e: unknown) => (e instanceof ApiFailure ? e.message : '서버에 연결하지 못했습니다.')

const REASONS: { value: ReturnReason; label: string }[] = [
  { value: '단순변심', label: '단순 변심 (사이즈·색이 마음에 안 듦 등)' },
  { value: '상품불량', label: '상품 불량' },
  { value: '오배송', label: '다른 상품이 왔어요' },
]

/**
 * 받은 뒤 반품·교환 신청. 서버가 귀책·배송비·환불 예상을 계산해 보여 줌 (계산은 서버 한 곳).
 * 신청하면 '접수'만 되고, 판매자가 승인하면 회수 기사가 방문 → 창고 도착·검수 뒤 환불 (교환은 새 상품 발송).
 */
export default function ReturnModal({ view, onDone, onClose, base = MEMBER }: { view: OrderView; onDone: (message: string) => void; onClose: () => void; base?: OrderBase }) {
  const r = view.returns
  const lines = view.lines.filter((l) => (r.returnable[l.orderCode] ?? 0) > 0)
  const [type, setType] = useState<ReturnType>('반품')
  const [reason, setReason] = useState<ReturnReason>('단순변심')
  const [detail, setDetail] = useState('')
  const [feeMethod, setFeeMethod] = useState<FeeMethod>('환불금차감')
  const [photos, setPhotos] = useState<string[]>([])
  const [uploading, setUploading] = useState(false)
  const [qty, setQty] = useState<Record<number, number>>(() => (lines.length === 1 ? { [lines[0].orderCode]: 1 } : {}))
  const [option, setOption] = useState<Record<number, number>>({})
  const [options, setOptions] = useState<Record<string, ExchangeOption[]>>({})
  const [quote, setQuote] = useState<{ key: string; q: ReturnQuote | null; error: string | null } | null>(null)
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<string | null>(null)

  const picked = Object.entries(qty).filter(([, n]) => n > 0)
  const body: ReturnRequest = {
    type,
    reasonType: reason,
    reasonDetail: detail,
    feeMethod: type === '교환' && feeMethod === '환불금차감' ? '동봉' : feeMethod,
    lines: picked.map(([code, n]) => ({ orderCode: Number(code), qty: n, exchangeOptionSeq: type === '교환' ? (option[Number(code)] ?? null) : null })),
  }
  const needDetail = reason !== '단순변심' && detail.trim() === ''
  const needOption = type === '교환' && body.lines.some((l) => l.exchangeOptionSeq == null)
  const ready = picked.length > 0 && !needDetail && !needOption
  const key = JSON.stringify(body)

  // 교환이면 고른 줄마다 받을 수 있는 옵션 (수량이 바뀌면 다시)
  const optKeys = type === '교환' ? picked.map(([code, n]) => `${code}:${n}`) : []
  useEffect(() => {
    for (const k of optKeys) {
      if (options[k]) continue
      const [code, n] = k.split(':').map(Number)
      fetchExchangeOptions(base, view.head.orderNo, code, n)
        .then((list) => setOptions((o) => ({ ...o, [k]: list })))
        .catch(() => setOptions((o) => ({ ...o, [k]: [] })))
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [optKeys.join(','), view.head.orderNo])

  useEffect(() => {
    if (!ready) return
    let stop = false
    const t = setTimeout(() => {
      previewReturn(base, view.head.orderNo, body)
        .then((q) => !stop && setQuote({ key, q, error: null }))
        .catch((e) => !stop && setQuote({ key, q: null, error: msg(e) }))
    }, 250)
    return () => {
      stop = true
      clearTimeout(t)
    }
    // body는 key로 바뀜을 알아챔
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [key, ready, view.head.orderNo])

  const q = ready && quote?.key === key ? quote.q : null
  const seller = reason !== '단순변심'

  async function addPhotos(e: ChangeEvent<HTMLInputElement>) {
    const files = [...(e.target.files ?? [])].slice(0, 3 - photos.length)
    e.target.value = ''
    if (files.length === 0) return
    setUploading(true)
    setError(null)
    try {
      const urls: string[] = []
      for (const f of files) urls.push(await uploadClaimPhoto(base, view.head.orderNo, f))
      setPhotos((p) => [...p, ...urls].slice(0, 3))
    } catch (err) {
      setError(msg(err))
    } finally {
      setUploading(false)
    }
  }

  async function submit() {
    setBusy(true)
    setError(null)
    try {
      const res = await requestReturn(base, view.head.orderNo, { ...body, photos })
      onDone(res.message)
    } catch (e) {
      setError(msg(e))
    } finally {
      setBusy(false)
    }
  }

  return (
    <div className="modal-back" role="dialog" aria-modal="true" aria-label="반품·교환 신청">
      <div className="modal modal-wide">
        <div className="modal-head">
          <b>RETURN · 반품·교환 신청</b>
          <button type="button" className="text-btn" aria-label="닫기" onClick={onClose} disabled={busy}>
            ✕
          </button>
        </div>
        <p className="notice small">
          받은 날부터 {r.days}일 안에 신청할 수 있어요. 판매자가 확인하면 회수 기사가 방문하고, 상품이 창고에 도착해 검수가 끝나면{' '}
          {type === '반품' ? '환불됩니다' : '새 상품을 보내 드립니다'}.
        </p>

        <div className="seg" role="radiogroup" aria-label="반품 또는 교환">
          {(['반품', '교환'] as ReturnType[]).map((t) => (
            <label key={t} className={`seg-item${type === t ? ' on' : ''}`}>
              <input type="radio" name="rtype" checked={type === t} onChange={() => setType(t)} />
              {t === '반품' ? '반품 (환불)' : '교환 (같은 상품 다른 옵션)'}
            </label>
          ))}
        </div>

        <ul className="cancel-picks">
          {lines.map((l) => {
            const max = r.returnable[l.orderCode]
            const v = qty[l.orderCode] ?? 0
            const opts = options[`${l.orderCode}:${v}`]
            return (
              <li key={l.orderCode} className="return-pick">
                <label className="check">
                  <input type="checkbox" checked={v > 0} onChange={(e) => setQty({ ...qty, [l.orderCode]: e.target.checked ? 1 : 0 })} />
                  <span>
                    {l.productName}
                    <span className="muted small"> {l.optionName}</span>
                  </span>
                </label>
                <select
                  aria-label={`${l.productName} 수량`}
                  value={v}
                  disabled={v === 0}
                  onChange={(e) => setQty({ ...qty, [l.orderCode]: Number(e.target.value) })}
                >
                  {v === 0 && <option value={0}>-</option>}
                  {Array.from({ length: max }, (_, i) => i + 1).map((n) => (
                    <option key={n} value={n}>
                      {n}개
                    </option>
                  ))}
                </select>
                {type === '교환' && v > 0 && (
                  <select
                    aria-label={`${l.productName} 교환받을 옵션`}
                    className="ex-option"
                    value={option[l.orderCode] ?? ''}
                    onChange={(e) => setOption({ ...option, [l.orderCode]: Number(e.target.value) })}
                  >
                    <option value="">{opts === undefined ? '옵션 불러오는 중…' : opts.length === 0 ? '교환할 수 있는 옵션 없음' : '받을 옵션 선택'}</option>
                    {opts?.map((o) => (
                      <option key={o.optionSeq} value={o.optionSeq}>
                        {o.optionName}
                        {o.stockLeft !== null && o.stockLeft <= 3 ? ` (${o.stockLeft}개 남음)` : ''}
                      </option>
                    ))}
                  </select>
                )}
              </li>
            )
          })}
        </ul>

        <label className="form">
          <span className="small">사유</span>
          <select value={reason} onChange={(e) => setReason(e.target.value as ReturnReason)}>
            {REASONS.map((x) => (
              <option key={x.value} value={x.value}>
                {x.label}
              </option>
            ))}
          </select>
        </label>
        <label className="form">
          <span className="small">자세한 내용 {seller ? '(필수)' : '(선택)'}</span>
          <textarea
            value={detail}
            onChange={(e) => setDetail(e.target.value)}
            maxLength={500}
            rows={2}
            placeholder={seller ? '어떤 문제가 있는지 적어 주세요 (예: 왼쪽 소매 실밥이 풀림)' : '예: 생각보다 커요'}
          />
        </label>

        <div className="field">
          <span className="small">사진 ({photos.length}/3, 선택{seller ? ' · 불량·오배송이면 붙여 주시면 빨라요' : ''})</span>
          <div className="review-photos">
            {photos.map((u) => (
              <span key={u} className="review-photo">
                <img src={u} alt="올린 사진" />
                <button type="button" className="picked-del" aria-label="사진 빼기" onClick={() => setPhotos(photos.filter((x) => x !== u))}>
                  ✕
                </button>
              </span>
            ))}
            {photos.length < 3 && (
              <label className="review-photo add">
                {uploading ? '올리는 중…' : '+ 사진'}
                <input type="file" accept="image/jpeg,image/png,image/webp" multiple hidden disabled={uploading} onChange={addPhotos} />
              </label>
            )}
          </div>
        </div>

        {!seller && (
          <div className="seg" role="radiogroup" aria-label="배송비 내는 방법">
            {type === '반품' && (
              <label className={`seg-item${feeMethod === '환불금차감' ? ' on' : ''}`}>
                <input type="radio" name="fee" checked={feeMethod === '환불금차감'} onChange={() => setFeeMethod('환불금차감')} />
                환불금에서 빼기
              </label>
            )}
            <label className={`seg-item${body.feeMethod === '동봉' ? ' on' : ''}`}>
              <input type="radio" name="fee" checked={body.feeMethod === '동봉'} onChange={() => setFeeMethod('동봉')} />
              현금을 상자에 동봉
            </label>
            <label className={`seg-item${feeMethod === '별도결제' ? ' on' : ''}`}>
              <input type="radio" name="fee" checked={feeMethod === '별도결제'} onChange={() => setFeeMethod('별도결제')} />
              카드로 따로 결제
            </label>
          </div>
        )}
        {!seller && feeMethod === '별도결제' && <p className="muted small">신청한 뒤 주문 상세에서 배송비를 결제하면 판매자가 승인합니다. 신청을 거두거나 거절되면 결제를 취소해 드려요.</p>}

        {view.lines.some((l) => l.bonus) && (
          <p className="muted small">반품하면 1+1 증정품도 같은 수량을, 주문 상품을 모두 반품하면 사은품도 같이 보내 주세요 (환불 금액은 그대로). 교환은 산 상품만 바꿔 드려요.</p>
        )}
        {picked.length === 0 ? (
          <p className="muted small">상품을 골라 주세요.</p>
        ) : needOption ? (
          <p className="muted small">교환받을 옵션을 골라 주세요.</p>
        ) : needDetail ? (
          <p className="muted small">상품불량·오배송은 어떤 문제인지 적어 주세요.</p>
        ) : quote?.error && quote.key === key ? (
          <p className="error">{quote.error}</p>
        ) : (
          <dl className="pay-info">
            {q && q.lines.some((x) => view.lines.find((l) => l.orderCode === x.orderCode)?.bonus) && (
              <>
                <dt>같이 보낼 증정품</dt>
                <dd>
                  {q.lines
                    .filter((x) => view.lines.find((l) => l.orderCode === x.orderCode)?.bonus)
                    .map((x) => `${x.productName.replace(' (증정)', '')} ${x.qty}개`)
                    .join(', ')}
                </dd>
              </>
            )}
            <dt>누구 사정</dt>
            <dd>{q ? (q.faultParty.startsWith('판매자') ? '판매자 잘못 (배송비 없음)' : '고객 사정') : '…'}</dd>
            <dt>{type === '반품' ? '반품 배송비' : '교환 배송비 (왕복)'}</dt>
            <dd>
              {q ? (q.returnFee > 0 ? krw(q.returnFee) : '무료') : '…'}
              {q && q.returnFee > 0 && (q.feeMethod === '동봉' ? ' · 상자에 동봉' : q.feeMethod === '별도결제' ? ' · 카드로 따로 결제' : ' · 환불금에서 뺌')}
            </dd>
            {type === '반품' && (
              <>
                <dt>상품 환불</dt>
                <dd>{q ? krw(q.lines.reduce((s, l) => s + l.refund, 0)) : '…'}</dd>
                {q && q.shippingRefund > 0 && (
                  <>
                    <dt>배송비 환불</dt>
                    <dd>{krw(q.shippingRefund)}</dd>
                  </>
                )}
                {q && q.shippingDeduction > 0 && (
                  <>
                    <dt>배송비 차감</dt>
                    <dd className="sale">− {krw(q.shippingDeduction)}</dd>
                  </>
                )}
                <dt>
                  <b>환불 예상</b>
                </dt>
                <dd>
                  <b>{q ? krw(q.refundAmount) : '…'}</b>
                </dd>
                {q && q.restoredPoint > 0 && (
                  <>
                    <dt>적립금 복원</dt>
                    <dd>{q.restoredPoint.toLocaleString('ko-KR')}원</dd>
                  </>
                )}
              </>
            )}
            {q && (
              <>
                <dt>회수지</dt>
                <dd>
                  {q.pickup.name} · {q.pickup.phone}
                  <br />
                  <span className="small">
                    ({q.pickup.zipcode}) {q.pickup.address}
                  </span>
                </dd>
              </>
            )}
          </dl>
        )}
        {q && q.shippingDeduction > 0 && (
          <p className="muted small">남은 상품이 무료배송 기준 금액보다 적어져서 처음에 무료였던 배송비를 환불금에서 뺍니다.</p>
        )}
        <p className="muted small">
          회수지가 다르면 고객센터 {r.returnPhone}로 알려 주세요. 검수에서 착용·훼손이 확인되면 반품이 거절되거나 배송비가 달라질 수 있어요.
          {r.extraReturnFee > 0 && ` 제주·도서산간은 회수비 ${krw(r.extraReturnFee)}이 더 듭니다.`}
        </p>

        {error && <p className="error">{error}</p>}
        <button type="button" className="btn-block" disabled={busy || !q} onClick={submit}>
          {busy ? '신청하는 중…' : `${type} 신청하기`}
        </button>
      </div>
    </div>
  )
}
