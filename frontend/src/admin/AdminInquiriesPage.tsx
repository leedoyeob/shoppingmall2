import { useEffect, useState, type FormEvent } from 'react'
import { Link, useSearchParams } from 'react-router-dom'
import {
  answerInquiry, fetchAdminInquiries, takeInquiry, TYPE_LABEL, type AdminInquiry, type AdminInquiryPage,
} from '../api/inquiries'
import { when } from '../api/orders'
import { msg, n } from './adminFormat'
import { Pager, Loading, Avatar, Chip, Count } from './adminKit'
import { Icon } from './AdminLayout'
import { useAdmin } from './useAdmin'

const TABS = [
  { label: '답변 전', status: '답변전' },
  { label: '대기', status: '대기' },
  { label: '진행중', status: '진행중' },
  { label: '완료', status: '완료' },
  { label: '전체', status: '' },
]

/**
 * 문의 응대: 상품문의 = 메뉴 '상품', 주문·배송·취소교환반품 = 메뉴 '주문' (볼 수 있는 종류만 나옴, 처리 권한이 있어야 답변).
 * 답 안 한 것을 오래 기다린 순으로 먼저 보여 줌. 담당하기(대기 → 진행중)는 다른 관리자와 겹치지 않게 할 때만
 */
export default function AdminInquiriesPage() {
  const { admin } = useAdmin()
  const [params, setParams] = useSearchParams()
  const tab = TABS.find((t) => t.label === params.get('tab')) ?? TABS[0]
  const type = params.get('type') ?? ''
  const q = params.get('q') ?? ''
  const page = Number(params.get('page') ?? '1') || 1
  const key = `${tab.label}|${type}|${q}|${page}`
  const [data, setData] = useState<{ key: string; page: AdminInquiryPage } | null>(null)
  const [version, setVersion] = useState(0)
  const [error, setError] = useState<string | null>(null)
  const [input, setInput] = useState(q)

  useEffect(() => {
    let stop = false
    fetchAdminInquiries({ status: tab.status, type, q, page })
      .then((p) => !stop && (setData({ key, page: p }), setError(null)))
      .catch((e) => !stop && setError(msg(e)))
    return () => {
      stop = true
    }
  }, [key, tab.status, type, q, page, version])

  const go = (t: string, ty = type, query = q, p = 1) =>
    setParams({ tab: t, ...(ty ? { type: ty } : {}), ...(query ? { q: query } : {}), ...(p > 1 ? { page: String(p) } : {}) })
  const search = (e: FormEvent) => {
    e.preventDefault()
    go(tab.label, type, input.trim())
  }
  const d = data?.key === key ? data.page : null
  const counts = data?.page.counts
  const rows = d?.rows ?? []
  const canDo = (r: AdminInquiry) => admin?.menus[r.consultType === '상품문의' ? '상품' : '주문'] === '처리'

  return (
    <>
      <h1 className="admin-title">문의 응대</h1>
      <div className="a-flow">
        {([['대기', 'chat', counts?.waiting], ['진행중', 'user', counts?.inProgress]] as const).map(([name, icon, num]) => (
          <button key={name} type="button" aria-pressed={tab.label === name} className={`a-flow-card${tab.label === name ? ' on' : ''}`} onClick={() => go(name)}>
            <span className="a-flow-ico">
              <Icon name={icon} />
            </span>
            <span className="a-flow-name">{name}</span>
            <b>{num === undefined ? '–' : <Count value={num} />}</b>
          </button>
        ))}
        <div className={`a-flow-card${counts?.overdue ? ' hot' : ''}`}>
          <span className="a-flow-ico">
            <Icon name="clock" />
          </span>
          <span className="a-flow-name">24시간 넘게 답 없음</span>
          <b>{counts ? <Count value={counts.overdue} /> : '–'}</b>
        </div>
      </div>
      <div className="admin-tabs" role="tablist">
        {TABS.map((t) => (
          <button key={t.label} type="button" role="tab" aria-selected={t === tab} className={t === tab ? 'on' : ''} onClick={() => go(t.label)}>
            {t.label}
          </button>
        ))}
      </div>
      <form className="admin-search" onSubmit={search}>
        <select value={type} onChange={(e) => go(tab.label, e.target.value)} aria-label="문의 종류">
          <option value="">종류 전체</option>
          {(d?.types ?? []).map((t) => <option key={t} value={t}>{TYPE_LABEL[t]}</option>)}
        </select>
        <input value={input} onChange={(e) => setInput(e.target.value)} placeholder="주문번호 · 회원 아이디 · 상품 이름 · 내용" aria-label="문의 찾기" />
        <button type="submit">찾기</button>
      </form>
      {d && <p className="muted small">볼 수 있는 종류: {d.types.map((t) => TYPE_LABEL[t]).join(', ')}</p>}
      {error && <p className="error">{error}</p>}
      {!d ? (
        !error && <Loading />
      ) : rows.length === 0 ? (
        <p className="empty">{tab.status === '답변전' ? '답변할 문의가 없습니다.' : '문의가 없습니다.'}</p>
      ) : (
        <ul className="admin-inquiries">
          {rows.map((r) => (
            <InquiryCard key={r.consultId} r={r} me={admin?.adminId ?? ''} canDo={canDo(r)} onChanged={() => setVersion((v) => v + 1)} />
          ))}
        </ul>
      )}
      {d && <Pager page={d.page} pages={Math.max(1, Math.ceil(d.total / d.size))} go={(p) => go(tab.label, type, q, p)} />}
    </>
  )
}

function InquiryCard({ r, me, canDo, onChanged }: { r: AdminInquiry; me: string; canDo: boolean; onChanged: () => void }) {
  const [text, setText] = useState(r.answerContent ?? '')
  const [editing, setEditing] = useState(false)
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const takenByOther = r.consultStatus === '진행중' && r.adminId !== me
  const late = r.consultStatus !== '완료' && r.waitHours >= 24

  async function run(f: () => Promise<unknown>) {
    setBusy(true)
    setError(null)
    try {
      await f()
      setEditing(false)
      onChanged()
    } catch (e) {
      setError(msg(e))
    } finally {
      setBusy(false)
    }
  }

  return (
    <li className={`admin-inquiry${late ? ' late' : ''}`}>
      <div className="admin-inquiry-head">
        <Avatar name={r.writer} />
        <Chip s={r.consultStatus} />
        <b>{TYPE_LABEL[r.consultType]}</b>
        {r.secretYn === 'Y' && r.consultType === '상품문의' && <span className="tag">비밀글</span>}
        <span className="small">
          {r.writer ?? '-'}{r.loginId && <span className="muted"> ({r.loginId})</span>}
        </span>
        {r.orderNo && <Link className="small underline" to={`/admin/orders/${r.orderNo}`}>{r.orderNo}</Link>}
        {r.productName && <Link className="small underline" to={`/admin/products/${r.productId}`}>{r.productName}</Link>}
        <span className={`small ${late ? 'error' : 'muted'}`}>
          {when(r.startedAt)} · {r.consultStatus === '완료' ? `${n(r.waitHours)}시간 만에 답변` : `${n(r.waitHours)}시간째 기다림`}
        </span>
      </div>
      <p className="pre admin-inquiry-q">{r.inquiryContent}</p>
      {r.answerContent && !editing && (
        <p className="pre reply">
          └ {r.answerContent} <span className="muted small">— {r.adminName} · {r.endedAt && when(r.endedAt)}</span>
        </p>
      )}
      {r.consultStatus === '진행중' && <p className="muted small">담당: {r.adminName}{takenByOther ? ' (다른 관리자가 맡음)' : ''}</p>}
      {canDo && !takenByOther && (r.consultStatus !== '완료' || editing) && (
        <div className="admin-inquiry-answer">
          <textarea value={text} onChange={(e) => setText(e.target.value)} rows={3} maxLength={2000} placeholder="답변 (고객 화면에 그대로 보임)" aria-label="답변" />
          <div className="admin-inline">
            {r.consultStatus === '대기' && (
              <button type="button" className="line-btn" disabled={busy} onClick={() => run(() => takeInquiry(r.consultId))}>
                담당하기
              </button>
            )}
            {editing && <button type="button" className="line-btn" onClick={() => { setEditing(false); setText(r.answerContent ?? '') }}>취소</button>}
            <button type="button" disabled={busy || text.trim().length < 2} onClick={() => run(() => answerInquiry(r.consultId, text))}>
              {r.consultStatus === '완료' ? '답변 고치기' : '답변 등록'}
            </button>
          </div>
        </div>
      )}
      {canDo && r.consultStatus === '완료' && !editing && (
        <button type="button" className="text-btn underline small" onClick={() => setEditing(true)}>답변 고치기</button>
      )}
      {error && <p className="error small">{error}</p>}
    </li>
  )
}
