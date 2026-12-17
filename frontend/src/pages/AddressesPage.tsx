import { useEffect, useState, type FormEvent } from 'react'
import { Navigate } from 'react-router-dom'
import { ApiFailure } from '../api/client'
import { addAddress, deleteAddress, fetchAddresses, setDefaultAddress, updateAddress, type AddressInput, type SavedAddress } from '../api/mypage'
import { useAuth } from '../auth/useAuth'
import AddressSearch from '../components/AddressSearch'
import MypageTabs from '../components/MypageTabs'

const msg = (e: unknown) => (e instanceof ApiFailure ? e.message : '서버에 연결하지 못했습니다.')
const MAX = 10
const EMPTY: AddressInput = { alias: '', receiverName: '', receiverPhone: '', receiverTel: '', zipcode: '', baseAddress: '', detailAddress: '', makeDefault: false }

/** 마이페이지 배송지: 10곳까지, 기본 배송지 하나 (주문서에 먼저 채워짐) */
export default function AddressesPage() {
  const { member, ready } = useAuth()
  const [list, setList] = useState<SavedAddress[] | null>(null)
  const [error, setError] = useState<string | null>(null)
  // 고치는 중: 새 배송지면 id 0
  const [editing, setEditing] = useState<{ id: number; form: AddressInput } | null>(null)
  const [busy, setBusy] = useState(false)

  useEffect(() => {
    if (!member) return
    fetchAddresses()
      .then(setList)
      .catch((e) => setError(msg(e)))
  }, [member])

  if (ready && !member) return <Navigate to="/login" replace state={{ from: '/mypage/addresses' }} />

  async function run(job: () => Promise<SavedAddress[]>, after?: () => void) {
    setBusy(true)
    setError(null)
    try {
      setList(await job())
      after?.()
    } catch (e) {
      setError(msg(e))
    } finally {
      setBusy(false)
    }
  }

  function save(e: FormEvent) {
    e.preventDefault()
    if (!editing) return
    const { id, form } = editing
    run(() => (id === 0 ? addAddress(form) : updateAddress(id, form)), () => setEditing(null))
  }

  const edit = (a: SavedAddress) =>
    setEditing({
      id: a.addressId,
      form: {
        alias: a.alias ?? '',
        receiverName: a.receiverName,
        receiverPhone: a.receiverPhone,
        receiverTel: a.receiverTel ?? '',
        zipcode: a.zipcode,
        baseAddress: a.baseAddress,
        detailAddress: a.detailAddress ?? '',
        makeDefault: false,
      },
    })
  const set = (k: keyof AddressInput, v: string | boolean) => editing && setEditing({ ...editing, form: { ...editing.form, [k]: v } })
  const full = (list?.length ?? 0) >= MAX

  return (
    <section className="mypage">
      <div className="list-head">
        <h1>ADDRESS</h1>
        <p>배송지 관리</p>
      </div>
      <MypageTabs />
      {error && <p className="error">{error}</p>}
      {!list ? (
        <p className="center muted">불러오는 중…</p>
      ) : (
        <>
          <p className="muted small">
            {list.length} / {MAX}곳 · 기본 배송지가 주문서에 먼저 채워집니다.
          </p>
          {list.length === 0 && <p className="empty">저장한 배송지가 없습니다.</p>}
          <ul className="addr-list">
            {list.map((a) => (
              <li key={a.addressId}>
                <div>
                  <b>{a.alias ?? a.receiverName}</b>
                  {a.isDefault && <span className="tag">기본</span>}
                  <p>
                    {a.receiverName} · {a.receiverPhone}
                    {a.receiverTel && ` · ${a.receiverTel}`}
                  </p>
                  <p className="muted small">
                    ({a.zipcode}) {a.baseAddress} {a.detailAddress ?? ''}
                  </p>
                </div>
                <div className="addr-actions">
                  {!a.isDefault && (
                    <button type="button" className="line-btn" disabled={busy} onClick={() => run(() => setDefaultAddress(a.addressId))}>
                      기본으로
                    </button>
                  )}
                  <button type="button" className="line-btn" disabled={busy} onClick={() => edit(a)}>
                    고치기
                  </button>
                  <button
                    type="button"
                    className="line-btn"
                    disabled={busy}
                    onClick={() => confirm(`${a.alias ?? a.receiverName} 배송지를 지울까요?`) && run(() => deleteAddress(a.addressId))}
                  >
                    지우기
                  </button>
                </div>
              </li>
            ))}
          </ul>
          {!editing && (
            <button type="button" className="btn-block line" disabled={full} onClick={() => setEditing({ id: 0, form: { ...EMPTY, makeDefault: list.length === 0 } })}>
              {full ? `배송지는 ${MAX}곳까지 저장할 수 있습니다` : '+ 새 배송지'}
            </button>
          )}
        </>
      )}

      {editing && (
        <form className="form addr-form" onSubmit={save}>
          <h2 className="sec-title">{editing.id === 0 ? '새 배송지' : '배송지 고치기'}</h2>
          <div className="row">
            <label>
              배송지 이름
              <input value={editing.form.alias} onChange={(e) => set('alias', e.target.value)} maxLength={30} placeholder="예: 집, 회사" />
            </label>
            <label>
              <span>받는 분 <span className="req">*</span></span>
              <input value={editing.form.receiverName} onChange={(e) => set('receiverName', e.target.value)} maxLength={50} required />
            </label>
          </div>
          <div className="row">
            <label>
              <span>휴대폰 <span className="req">*</span></span>
              <input value={editing.form.receiverPhone} onChange={(e) => set('receiverPhone', e.target.value)} inputMode="tel" placeholder="010-0000-0000" required />
            </label>
            <label>
              다른 연락처
              <input value={editing.form.receiverTel} onChange={(e) => set('receiverTel', e.target.value)} inputMode="tel" maxLength={20} placeholder="선택" />
            </label>
          </div>
          <div className="row">
            <label>
              <span>우편번호 <span className="req">*</span></span>
              <input value={editing.form.zipcode} onChange={(e) => set('zipcode', e.target.value.replace(/\D/g, '').slice(0, 5))} inputMode="numeric" placeholder="5자리" required />
            </label>
            <span className="addr-find">
              <AddressSearch onFound={(a) => setEditing({ ...editing, form: { ...editing.form, zipcode: a.zipcode, baseAddress: a.roadAddress, detailAddress: '' } })} />
            </span>
          </div>
          <label>
            <span>주소 <span className="req">*</span></span>
            <input value={editing.form.baseAddress} onChange={(e) => set('baseAddress', e.target.value)} maxLength={200} placeholder="도로명 주소" required />
          </label>
          <label>
            상세주소
            <input value={editing.form.detailAddress} onChange={(e) => set('detailAddress', e.target.value)} maxLength={200} placeholder="동·호수" />
          </label>
          <label className="check-line">
            <input type="checkbox" checked={editing.form.makeDefault} onChange={(e) => set('makeDefault', e.target.checked)} />
            기본 배송지로
          </label>
          <div className="row">
            <button type="button" className="line-btn" onClick={() => setEditing(null)}>
              그만두기
            </button>
            <button type="submit" disabled={busy}>
              {busy ? '저장 중…' : '저장'}
            </button>
          </div>
        </form>
      )}
    </section>
  )
}
