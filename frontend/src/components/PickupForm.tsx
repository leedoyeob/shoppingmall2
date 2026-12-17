import { useState, type FormEvent } from 'react'
import { ApiFailure } from '../api/client'
import { changePickup, type OrderBase, type PickupInput } from '../api/orders'
import AddressSearch from './AddressSearch'

/** 회수지 바꾸기 (회수 기사가 가져가기 전, 판매자가 회수를 접수한 뒤). 회수에 실패했을 때도 여기서 고치면 다시 회수할 때 씀 */
export default function PickupForm({ base, orderNo, claimId, onSaved, onCancel }: {
  base: OrderBase
  orderNo: string
  claimId: number
  onSaved: () => void
  onCancel: () => void
}) {
  const [f, setF] = useState<PickupInput>({ name: '', phone: '', zipcode: '', roadAddress: '', addressDetail: '', memo: '' })
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const set = (k: keyof PickupInput, v: string) => setF({ ...f, [k]: v })

  async function save(e: FormEvent) {
    e.preventDefault()
    setBusy(true)
    setError(null)
    try {
      await changePickup(base, orderNo, claimId, f)
      onSaved()
    } catch (err) {
      setError(err instanceof ApiFailure ? err.message : '서버에 연결하지 못했습니다.')
    } finally {
      setBusy(false)
    }
  }

  return (
    <form className="form pickup-form" onSubmit={save}>
      <div className="row">
        <label>
          <span>상품 내어 줄 분 <span className="req">*</span></span>
          <input value={f.name} onChange={(e) => set('name', e.target.value)} maxLength={50} required />
        </label>
        <label>
          <span>연락처 <span className="req">*</span></span>
          <input value={f.phone} onChange={(e) => set('phone', e.target.value)} inputMode="tel" placeholder="010-0000-0000" required />
        </label>
      </div>
      <div className="row">
        <label>
          <span>우편번호 <span className="req">*</span></span>
          <input value={f.zipcode} onChange={(e) => set('zipcode', e.target.value.replace(/\D/g, '').slice(0, 5))} inputMode="numeric" placeholder="5자리" required />
        </label>
        <span className="addr-find">
          <AddressSearch onFound={(a) => setF({ ...f, zipcode: a.zipcode, roadAddress: a.roadAddress, addressDetail: '' })} />
        </span>
      </div>
      <label>
        <span>주소 <span className="req">*</span></span>
        <input value={f.roadAddress} onChange={(e) => set('roadAddress', e.target.value)} maxLength={200} required />
      </label>
      <label>
        상세주소
        <input value={f.addressDetail} onChange={(e) => set('addressDetail', e.target.value)} maxLength={200} />
      </label>
      <label>
        기사님께
        <input value={f.memo} onChange={(e) => set('memo', e.target.value)} maxLength={300} placeholder="예: 경비실에 맡겨 둘게요" />
      </label>
      {error && <p className="error">{error}</p>}
      <div className="row">
        <button type="submit" disabled={busy}>{busy ? '저장 중…' : '회수지 저장'}</button>
        <button type="button" className="line" onClick={onCancel} disabled={busy}>닫기</button>
      </div>
    </form>
  )
}
