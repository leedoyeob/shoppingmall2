import { Fragment, useEffect, useState, type FormEvent } from 'react'
import {
  addCarrier,
  addContract,
  deleteContract,
  fetchCarriers,
  saveCarrier,
  saveContract,
  type CarrierForm,
  type CarrierRow,
  type CarrierView,
  type Contract,
  type ContractForm,
} from '../api/adminCarriers'
import { when } from '../api/orders'
import { msg, n, won } from './adminFormat'

const day = (s: string | null) => (s ? s.slice(0, 10).replaceAll('-', '.') : '')
const addDays = (iso: string, d: number) => {
  const t = new Date(`${iso}T00:00:00`)
  t.setDate(t.getDate() + d)
  return t.toLocaleDateString('sv-SE')
}
const daysBetween = (a: string, b: string) => Math.round((new Date(`${b}T00:00:00`).getTime() - new Date(`${a}T00:00:00`).getTime()) / 86_400_000)

type Status = '지금' | '예정' | '끝'
const statusOf = (k: Contract, today: string): Status => (k.startDate > today ? '예정' : k.endDate && k.endDate < today ? '끝' : '지금')

/** 숫자 칸은 입력 중 빈칸을 허용하려고 문자열로 들고 있다가 보낼 때 숫자로 */
type ContractDraft = Record<keyof ContractForm, string>
const blankContract = (start: string): ContractDraft => ({
  startDate: start,
  endDate: '',
  boxFare: '',
  pickupFare: '',
  jejuExtraFare: '0',
  islandExtraFare: '0',
  pickupCutoff: '16:00',
  pickupVisitDays: '2',
  lossLimit: '500000',
  settleCycle: '월말',
  managerName: '',
  managerPhone: '',
  memo: '',
})
const toDraft = (k: Contract): ContractDraft => ({
  startDate: k.startDate,
  endDate: k.endDate ?? '',
  boxFare: String(k.boxFare),
  pickupFare: String(k.pickupFare),
  jejuExtraFare: String(k.jejuExtraFare),
  islandExtraFare: String(k.islandExtraFare),
  pickupCutoff: k.pickupCutoff,
  pickupVisitDays: String(k.pickupVisitDays),
  lossLimit: String(k.lossLimit),
  settleCycle: k.settleCycle,
  managerName: k.managerName,
  managerPhone: k.managerPhone,
  memo: k.memo ?? '',
})
const num = (v: string) => (v.trim() === '' ? null : Number(v))
const fromDraft = (d: ContractDraft) =>
  ({
    ...d,
    endDate: d.endDate || null,
    boxFare: num(d.boxFare),
    pickupFare: num(d.pickupFare),
    jejuExtraFare: num(d.jejuExtraFare),
    islandExtraFare: num(d.islandExtraFare),
    pickupVisitDays: num(d.pickupVisitDays),
    lossLimit: num(d.lossLimit),
    memo: d.memo || null,
  }) as unknown as ContractForm

const blankCarrier: CarrierForm = { carrierCode: '', carrierName: '', carrierType: '택배', csPhone: '', trackingUrlTemplate: '', useYn: 'Y' }

/**
 * 택배사 · 택배계약 (메뉴 '배송').
 * 계약택배로 보내려면 그날 유효한 계약이 있어야 함. 시작한 계약의 운임·조건은 고치지 않고 새 계약을 넣음 (지난 기간 비용을 그때 조건으로 보려고).
 */
export default function AdminCarriersPage() {
  const [data, setData] = useState<CarrierView | null>(null)
  const [version, setVersion] = useState(0)
  const [open, setOpen] = useState<string | null>(null)
  const [carrier, setCarrier] = useState<{ form: CarrierForm; isNew: boolean } | null>(null)
  const [contract, setContract] = useState<{ code: string; id: number | null; started: boolean; draft: ContractDraft } | null>(null)
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const [done, setDone] = useState<string | null>(null)

  useEffect(() => {
    fetchCarriers()
      .then((d) => (setData(d), setError(null)))
      .catch((e) => setError(msg(e)))
  }, [version])

  async function run(work: () => Promise<unknown>, message: string) {
    setBusy(true)
    setError(null)
    setDone(null)
    try {
      await work()
      setDone(message)
      setVersion((v) => v + 1)
      return true
    } catch (e) {
      setError(msg(e))
      return false
    } finally {
      setBusy(false)
    }
  }

  async function submitCarrier(e: FormEvent) {
    e.preventDefault()
    if (!carrier) return
    const f = { ...carrier.form, csPhone: carrier.form.csPhone || null, trackingUrlTemplate: carrier.form.trackingUrlTemplate || null }
    const ok = await run(() => (carrier.isNew ? addCarrier(f) : saveCarrier(f.carrierCode, f)), `${f.carrierName} 택배사를 저장했습니다.`)
    if (ok) setCarrier(null)
  }

  async function submitContract(e: FormEvent) {
    e.preventDefault()
    if (!contract) return
    const body = fromDraft(contract.draft)
    const ok = await run(
      () => (contract.id == null ? addContract(contract.code, body) : saveContract(contract.id, body)),
      contract.id == null ? `${day(body.startDate)}부터 쓰는 새 계약을 넣었습니다. 이어지던 계약은 그 전날로 끝냈습니다.` : `계약 #${contract.id}를 저장했습니다.`,
    )
    if (ok) setContract(null)
  }

  const canDo = data?.canDo ?? false
  const today = data?.today ?? ''
  const rows = data?.carriers ?? []
  const parcel = rows.filter((r) => r.carrier.carrierType === '택배')
  const noContract = parcel.filter((r) => r.carrier.useYn === 'Y' && r.currentContractId == null)
  const ending = parcel.flatMap((r) => {
    const k = r.contracts.find((c) => c.contractId === r.currentContractId)
    if (!k?.endDate) return []
    const left = daysBetween(today, k.endDate)
    const next = r.contracts.some((c) => c.startDate > k.endDate!)
    return left <= 30 && !next ? [{ r, k, left }] : []
  })

  const setC = (k: keyof CarrierForm) => (e: { target: { value: string } }) => carrier && setCarrier({ ...carrier, form: { ...carrier.form, [k]: e.target.value } })
  const setK = (k: keyof ContractDraft) => (e: { target: { value: string } }) => contract && setContract({ ...contract, draft: { ...contract.draft, [k]: e.target.value } })
  const locked = contract?.started ?? false

  function newContract(r: CarrierRow) {
    const cur = r.contracts.find((c) => c.contractId === r.currentContractId)
    const start = cur?.endDate && cur.endDate >= today ? addDays(cur.endDate, 1) : addDays(today, 1)
    const draft = cur ? { ...toDraft(cur), startDate: start, endDate: '', memo: '' } : blankContract(start)
    setOpen(r.carrier.carrierCode)
    setCarrier(null)
    setContract({ code: r.carrier.carrierCode, id: null, started: false, draft })
  }

  return (
    <>
      <h1 className="admin-title">택배사 · 택배계약</h1>
      <p className="muted small">
        계약택배(택배사 API로 송장 발급)로 보내려면 그날 유효한 계약이 있어야 합니다. 운임·조건이 바뀌면 지난 계약을 고치지 않고 <b>새 계약</b>을 넣어요 — 이어지던 계약은 새 계약 시작 전날로 자동으로 끝납니다. 시작한 계약은 계약끝일·담당자·메모만 고칠 수 있고, 시작 전 계약은 고치거나 지울 수 있습니다.
      </p>
      {done && <p className="notice small">{done}</p>}
      {error && <p className="error">{error}</p>}

      {data && (noContract.length > 0 || ending.length > 0) && (
        <div className="notice small">
          {noContract.map((r) => (
            <div key={r.carrier.carrierCode}>
              <b>{r.carrier.carrierName}</b>: 오늘 유효한 계약이 없어 계약택배로 보낼 수 없습니다 (개인택배로는 가능).
            </div>
          ))}
          {ending.map(({ r, k, left }) => (
            <div key={k.contractId}>
              <b>{r.carrier.carrierName}</b> 계약이 {day(k.endDate)}에 끝납니다 ({left === 0 ? '오늘' : `${left}일 뒤`}). 이어서 쓸 계약이 아직 없어요.
            </div>
          ))}
        </div>
      )}

      {canDo && !carrier && (
        <button type="button" className="line-btn" onClick={() => (setContract(null), setCarrier({ form: { ...blankCarrier }, isNew: true }))}>
          택배사 추가
        </button>
      )}
      {carrier && (
        <form className="problem-form" onSubmit={submitCarrier}>
          <b className="wide">{carrier.isNew ? '새 택배사' : `${carrier.form.carrierName} 고치기`}</b>
          <label>
            택배사코드 (배송조회 번호)
            <input value={carrier.form.carrierCode} maxLength={10} disabled={!carrier.isNew} onChange={setC('carrierCode')} placeholder="예 04" />
          </label>
          <label>
            이름
            <input value={carrier.form.carrierName} maxLength={50} onChange={setC('carrierName')} />
          </label>
          <label>
            종류
            <select value={carrier.form.carrierType} disabled={!carrier.isNew} onChange={setC('carrierType')}>
              <option>택배</option>
              <option>퀵</option>
            </select>
          </label>
          <label>
            고객센터 번호
            <input value={carrier.form.csPhone ?? ''} maxLength={20} onChange={setC('csPhone')} />
          </label>
          <label>
            사용
            <select value={carrier.form.useYn} onChange={setC('useYn')}>
              <option value="Y">사용</option>
              <option value="N">멈춤 (새 상자에 못 고름)</option>
            </select>
          </label>
          <label className="wide">
            배송조회 주소 (운송장번호 자리에 {'{운송장번호}'})
            <input value={carrier.form.trackingUrlTemplate ?? ''} maxLength={500} onChange={setC('trackingUrlTemplate')} placeholder="https://…?no={운송장번호}" />
          </label>
          <button type="submit" disabled={busy}>
            {busy ? '저장 중…' : '저장'}
          </button>
          <button type="button" className="link" onClick={() => setCarrier(null)}>
            그만두기
          </button>
        </form>
      )}

      {data && (
        <table className="admin-table">
          <thead>
            <tr>
              <th>택배사</th>
              <th>종류</th>
              <th>고객센터</th>
              <th>지금 계약</th>
              <th className="num">상자 운임</th>
              <th className="num">회수 운임</th>
              <th>집하 마감</th>
              <th className="num">배송 중 상자</th>
              <th />
            </tr>
          </thead>
          <tbody>
            {rows.map((r) => {
              const c = r.carrier
              const cur = r.contracts.find((k) => k.contractId === r.currentContractId)
              const isOpen = open === c.carrierCode
              return (
                <Fragment key={c.carrierCode}>
                  <tr className={c.useYn === 'Y' ? '' : 'is-off'}>
                    <td>
                      <b>{c.carrierName}</b> <span className="muted small">{c.carrierCode}</span>
                      {c.useYn === 'N' && <span className="tag">멈춤</span>}
                    </td>
                    <td>{c.carrierType}</td>
                    <td>{c.csPhone ?? '-'}</td>
                    <td className="small">
                      {c.carrierType === '퀵' ? (
                        <span className="muted">계약 없음 (퀵)</span>
                      ) : cur ? (
                        <>
                          #{cur.contractId} {day(cur.startDate)}~{day(cur.endDate)}
                        </>
                      ) : (
                        <span className="error">없음</span>
                      )}
                    </td>
                    <td className="num">{cur ? won(cur.boxFare) : '-'}</td>
                    <td className="num">{cur ? won(cur.pickupFare) : '-'}</td>
                    <td>{cur?.pickupCutoff ?? '-'}</td>
                    <td className="num">{n(c.activeDispatchCount)}</td>
                    <td className="actions">
                      {c.carrierType === '택배' && (
                        <button type="button" className="link" onClick={() => setOpen(isOpen ? null : c.carrierCode)}>
                          계약 {r.contracts.length}건 {isOpen ? '닫기' : '보기'}
                        </button>
                      )}
                      {canDo && (
                        <>
                          {c.carrierType === '택배' && ' · '}
                          <button type="button" className="link" onClick={() => (setContract(null), setCarrier({ form: { ...c }, isNew: false }))}>
                            고치기
                          </button>
                        </>
                      )}
                    </td>
                  </tr>
                  {isOpen && (
                    <tr>
                      <td colSpan={9}>
                        <ContractTable
                          row={r}
                          today={today}
                          canDo={canDo}
                          busy={busy}
                          onNew={() => newContract(r)}
                          onEdit={(k) => (setCarrier(null), setContract({ code: c.carrierCode, id: k.contractId, started: k.startDate <= today, draft: toDraft(k) }))}
                          onDelete={(k) =>
                            confirm(`${c.carrierName} 계약 #${k.contractId} (${day(k.startDate)}부터)를 지웁니다.`) &&
                            run(() => deleteContract(k.contractId), `계약 #${k.contractId}를 지웠습니다.`)
                          }
                        />
                        {contract?.code === c.carrierCode && (
                          <form className="problem-form" onSubmit={submitContract}>
                            <b className="wide">
                              {contract.id == null ? `${c.carrierName} 새 계약` : `계약 #${contract.id} 고치기`}
                              {locked && <span className="muted small"> — 시작한 계약이라 계약끝일·담당자·메모만 고칠 수 있어요</span>}
                            </b>
                            <label>
                              시작일
                              <input type="date" value={contract.draft.startDate} disabled={locked} onChange={setK('startDate')} />
                            </label>
                            <label>
                              끝일 (비우면 계속)
                              <input type="date" value={contract.draft.endDate} onChange={setK('endDate')} />
                            </label>
                            <label>
                              상자당 운임 (원)
                              <input type="number" min={0} value={contract.draft.boxFare} disabled={locked} onChange={setK('boxFare')} />
                            </label>
                            <label>
                              회수 운임 (원)
                              <input type="number" min={0} value={contract.draft.pickupFare} disabled={locked} onChange={setK('pickupFare')} />
                            </label>
                            <label>
                              제주 추가 (원)
                              <input type="number" min={0} value={contract.draft.jejuExtraFare} disabled={locked} onChange={setK('jejuExtraFare')} />
                            </label>
                            <label>
                              도서산간 추가 (원)
                              <input type="number" min={0} value={contract.draft.islandExtraFare} disabled={locked} onChange={setK('islandExtraFare')} />
                            </label>
                            <label>
                              집하 마감 시각
                              <input value={contract.draft.pickupCutoff} maxLength={5} disabled={locked} onChange={setK('pickupCutoff')} placeholder="16:00" />
                            </label>
                            <label>
                              회수 방문 (며칠 안)
                              <input type="number" min={1} max={30} value={contract.draft.pickupVisitDays} disabled={locked} onChange={setK('pickupVisitDays')} />
                            </label>
                            <label>
                              분실 보상 한도 (원)
                              <input type="number" min={0} value={contract.draft.lossLimit} disabled={locked} onChange={setK('lossLimit')} />
                            </label>
                            <label>
                              정산 주기
                              <select value={contract.draft.settleCycle} disabled={locked} onChange={setK('settleCycle')}>
                                <option>월말</option>
                                <option>보름</option>
                              </select>
                            </label>
                            <label>
                              담당자
                              <input value={contract.draft.managerName} maxLength={50} onChange={setK('managerName')} />
                            </label>
                            <label>
                              담당자 연락처
                              <input value={contract.draft.managerPhone} maxLength={20} onChange={setK('managerPhone')} />
                            </label>
                            <label className="wide">
                              메모 (위 칸에 없는 조건)
                              <input value={contract.draft.memo} maxLength={500} onChange={setK('memo')} />
                            </label>
                            <button type="submit" disabled={busy}>
                              {busy ? '저장 중…' : '저장'}
                            </button>
                            <button type="button" className="link" onClick={() => setContract(null)}>
                              그만두기
                            </button>
                          </form>
                        )}
                      </td>
                    </tr>
                  )}
                </Fragment>
              )
            })}
          </tbody>
        </table>
      )}
    </>
  )
}

function ContractTable(p: {
  row: CarrierRow
  today: string
  canDo: boolean
  busy: boolean
  onNew: () => void
  onEdit: (k: Contract) => void
  onDelete: (k: Contract) => void
}) {
  const { row, today, canDo, busy } = p
  return (
    <>
      <h2 className="admin-sub">
        {row.carrier.carrierName} 계약
        {canDo && (
          <button type="button" className="line-btn" onClick={p.onNew}>
            새 계약 넣기
          </button>
        )}
      </h2>
      {row.contracts.length === 0 ? (
        <p className="muted small">계약이 없습니다.</p>
      ) : (
        <table className="admin-table">
          <thead>
            <tr>
              <th>#</th>
              <th>기간</th>
              <th>상태</th>
              <th className="num">상자</th>
              <th className="num">회수</th>
              <th className="num">제주 / 도서산간</th>
              <th>마감</th>
              <th>회수 방문</th>
              <th className="num">분실 한도</th>
              <th>정산</th>
              <th>담당자</th>
              <th>고친 때</th>
              <th />
            </tr>
          </thead>
          <tbody>
            {row.contracts.map((k) => {
              const st = statusOf(k, today)
              return (
                <tr key={k.contractId} className={st === '끝' ? 'is-off' : ''}>
                  <td>{k.contractId}</td>
                  <td>
                    {day(k.startDate)}~{day(k.endDate)}
                  </td>
                  <td>{st === '지금' ? <b>지금</b> : st}</td>
                  <td className="num">{won(k.boxFare)}</td>
                  <td className="num">{won(k.pickupFare)}</td>
                  <td className="num">
                    +{won(k.jejuExtraFare)} / +{won(k.islandExtraFare)}
                  </td>
                  <td>{k.pickupCutoff}</td>
                  <td>{k.pickupVisitDays}일 안</td>
                  <td className="num">{won(k.lossLimit)}</td>
                  <td>{k.settleCycle}</td>
                  <td className="small">
                    {k.managerName} {k.managerPhone}
                    {k.memo && <div className="muted">{k.memo}</div>}
                  </td>
                  <td className="small muted">
                    {when(k.updatedAt)} {k.updatedBy}
                  </td>
                  <td className="actions">
                    {canDo && st !== '끝' && (
                      <button type="button" className="link" onClick={() => p.onEdit(k)}>
                        고치기
                      </button>
                    )}
                    {canDo && st === '예정' && (
                      <>
                        {' · '}
                        <button type="button" className="link" disabled={busy} onClick={() => p.onDelete(k)}>
                          지우기
                        </button>
                      </>
                    )}
                  </td>
                </tr>
              )
            })}
          </tbody>
        </table>
      )}
    </>
  )
}
