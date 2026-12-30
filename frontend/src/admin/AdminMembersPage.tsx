import { useEffect, useState, type FormEvent } from 'react'
import { Link, useParams, useSearchParams } from 'react-router-dom'
import {
  fetchGrades, fetchMember, fetchMembers, grantPoint, MEMBER_STATUSES, resumeMember, suspendMember, unlockMember,
  type Grade, type MemberDetail, type MemberRow, type Page,
} from '../api/adminMembers'
import { leftText, when } from '../api/orders'
import { msg, n } from './adminFormat'
import { Avatar, Count, Loading, Pager, Chip } from './adminKit'
import { Icon } from './AdminLayout'
import { useAdmin } from './useAdmin'

/** 회원 목록 (메뉴 '회원'): 아이디·이름·휴대폰·이메일로 찾기, 상태·등급 거르기. 휴대폰·이메일은 가려서 */
export function AdminMembersPage() {
  const [params, setParams] = useSearchParams()
  const q = params.get('q') ?? ''
  const status = params.get('status') ?? ''
  const gradeId = params.get('grade') ?? ''
  const page = Number(params.get('page') ?? '1') || 1
  const key = `${q}|${status}|${gradeId}|${page}`
  const [data, setData] = useState<{ key: string; page: Page<MemberRow> } | null>(null)
  const [grades, setGrades] = useState<Grade[]>([])
  const [error, setError] = useState<string | null>(null)
  const [input, setInput] = useState(q)

  useEffect(() => {
    fetchGrades().then(setGrades).catch(() => setGrades([]))
  }, [])
  useEffect(() => {
    let stop = false
    fetchMembers({ q, status, gradeId, page })
      .then((p) => !stop && (setData({ key, page: p }), setError(null)))
      .catch((e) => !stop && setError(msg(e)))
    return () => {
      stop = true
    }
  }, [key, q, status, gradeId, page])

  const go = (o: { q?: string; status?: string; grade?: string; page?: number }) => {
    const next = { q, status, grade: gradeId, page: 1, ...o }
    setParams(Object.fromEntries(Object.entries(next).filter(([k, v]) => v !== '' && !(k === 'page' && v === 1)).map(([k, v]) => [k, String(v)])))
  }
  const d = data?.key === key ? data.page : null

  return (
    <>
      <h1 className="admin-title">
        회원 <span className="muted small">{d && `${n(d.total)}명`}</span>
      </h1>
      {grades.length > 0 && <GradeCards grades={grades} on={gradeId} pick={(id) => go({ grade: id === gradeId ? '' : id })} />}
      <form className="admin-search" onSubmit={(e: FormEvent) => { e.preventDefault(); go({ q: input.trim() }) }}>
        <select value={status} onChange={(e) => go({ status: e.target.value })} aria-label="상태">
          <option value="">상태 전체</option>
          {MEMBER_STATUSES.map((s) => <option key={s} value={s}>{s}</option>)}
        </select>
        <select value={gradeId} onChange={(e) => go({ grade: e.target.value })} aria-label="등급">
          <option value="">등급 전체</option>
          {grades.map((g) => <option key={g.gradeId} value={g.gradeId}>{g.gradeName}</option>)}
        </select>
        <input value={input} onChange={(e) => setInput(e.target.value)} placeholder="아이디(앞부분) · 이름 · 휴대폰 · 이메일 · 닉네임" aria-label="회원 찾기" />
        <button type="submit">찾기</button>
      </form>
      {error && <p className="error">{error}</p>}
      {!d ? (
        !error && <Loading />
      ) : d.rows.length === 0 ? (
        <p className="empty">회원이 없습니다.</p>
      ) : (
        <table className="admin-table">
          <thead>
            <tr>
              <th>아이디 · 이름</th><th>휴대폰 · 이메일</th><th>등급</th><th>상태</th><th className="num">주문</th>
              <th className="num">결제 금액</th><th className="num">적립금</th><th>가입 · 마지막 로그인</th>
            </tr>
          </thead>
          <tbody>
            {d.rows.map((m) => (
              <tr key={m.memberId} className={m.memberStatus === '탈퇴' ? 'is-off' : ''}>
                <td>
                  <div className="a-who">
                    <Avatar name={m.memberName} />
                    <span>
                      <Link to={`/admin/members/${m.memberId}`} className="underline">{m.loginId ?? `(탈퇴 #${m.memberId})`}</Link>
                      <span className="small a-who-sub">{m.memberName}</span>
                    </span>
                  </div>
                </td>
                <td className="small">{m.phoneMasked ?? '-'}<div className="muted">{m.emailMasked ?? ''}</div></td>
                <td>{m.gradeName}</td>
                <td>
                  <Chip s={m.memberStatus} />
                  {m.locked && <span className="admin-status hot"> 잠김</span>}
                </td>
                <td className="num">{n(m.orderCount)}</td>
                <td className="num">{n(m.paidAmount)}</td>
                <td className="num">{n(m.totalPoint)}</td>
                <td className="small">{m.joinedAt ? when(m.joinedAt, false) : '-'}<div className="muted">{m.lastLoginAt ? when(m.lastLoginAt) : '로그인 없음'}</div></td>
              </tr>
            ))}
          </tbody>
        </table>
      )}
      {d && <Pager page={d.page} pages={Math.max(1, Math.ceil(d.total / d.size))} go={(p) => go({ page: p })} />}
    </>
  )
}

/** 등급별 회원 수: 누르면 그 등급만 봄 (한 번 더 누르면 풀림) */
function GradeCards({ grades, on, pick }: { grades: Grade[]; on: string; pick: (id: string) => void }) {
  const all = grades.reduce((s, g) => s + g.memberCount, 0)
  return (
    <div className="a-flow">
      {grades.map((g) => {
        const share = all ? (g.memberCount / all) * 100 : 0
        return (
          <button key={g.gradeId} type="button" aria-pressed={on === String(g.gradeId)} className={`a-flow-card${on === String(g.gradeId) ? ' on' : ''}`} onClick={() => pick(String(g.gradeId))}>
            <span className="a-flow-ico">
              <Icon name="medal" />
            </span>
            <span className="a-flow-name">{g.gradeName}</span>
            <b>
              <Count value={g.memberCount} />
              <small>명</small>
            </b>
            <span className="a-flow-sub">
              적립 {g.pointRate}%{g.discountRate ? ` · 할인 ${g.discountRate}%` : ''} · 전체의 {share.toFixed(1)}%
            </span>
            <span className="a-flow-bar" aria-hidden="true">
              {share > 0 && <i style={{ width: `${share}%` }} />}
            </span>
          </button>
        )
      })}
    </div>
  )
}

/** 회원 상세: 개인정보 전부(볼 때마다 관리자기록) + 잠금 풀기·정지/해제·적립금 지급 + 주문·쿠폰·적립금·이력·로그인 */
export function AdminMemberDetailPage() {
  const { id } = useParams()
  const memberId = Number(id)
  const { admin } = useAdmin()
  const canDo = admin?.menus.회원 === '처리'
  const [d, setD] = useState<MemberDetail | null>(null)
  const [version, setVersion] = useState(0)
  const [error, setError] = useState<string | null>(null)
  const [done, setDone] = useState<string | null>(null)

  useEffect(() => {
    let stop = false
    fetchMember(memberId).then((x) => !stop && setD(x)).catch((e) => !stop && setError(msg(e)))
    return () => {
      stop = true
    }
  }, [memberId, version])

  const run = async (f: () => Promise<unknown>, ok: string) => {
    setError(null)
    setDone(null)
    try {
      await f()
      setDone(ok)
      setVersion((v) => v + 1)
      return true
    } catch (e) {
      setError(msg(e))
      return false
    }
  }

  if (!d) return error ? <p className="error">{error}</p> : <Loading />
  const m = d.member
  return (
    <>
      <p className="small"><Link to="/admin/members" className="underline">← 회원 목록</Link></p>
      <h1 className="admin-title">
        {m.memberName} <span className="muted small">{m.loginId ?? '(탈퇴)'} · #{m.memberId}</span>
        <Chip s={m.memberStatus} />
        {m.lockedAt && <span className="admin-status hot">잠김</span>}
      </h1>
      <p className="muted small">개인정보를 볼 때마다 관리자기록에 남습니다.</p>
      {done && <p className="notice small">{done}</p>}
      {error && <p className="error">{error}</p>}

      <dl className="admin-kv">
        <dt>휴대폰</dt><dd>{m.memberPhone ?? '-'}</dd>
        <dt>이메일</dt><dd>{m.memberEmail ?? '-'}</dd>
        <dt>닉네임</dt><dd>{m.nickname ?? '-'}</dd>
        <dt>생일 · 성별</dt><dd>{m.birthDate ?? '-'} · {m.gender ?? '-'}</dd>
        <dt>등급</dt><dd>{m.gradeName}</dd>
        <dt>가입</dt><dd>{m.joinedAt ? when(m.joinedAt) : '-'} ({m.joinPath})</dd>
        <dt>마지막 로그인</dt><dd>{m.lastLoginAt ? when(m.lastLoginAt) : '-'}{m.loginFailCount > 0 && <span className="error"> · 비밀번호 {m.loginFailCount}번 틀림</span>}</dd>
        <dt>주문 · 결제</dt><dd>{n(m.orderCount)}건 · {n(m.paidAmount)}원 (구매확정 {n(m.confirmedAmount)}원)</dd>
        <dt>적립금</dt><dd><b>{n(m.totalPoint)}원</b></dd>
        {m.memberStatus === '정지' && (<><dt>정지</dt><dd className="error">{m.suspendStartAt && when(m.suspendStartAt)} ~ {m.suspendEndAt ? when(m.suspendEndAt, false) : '무기한'} · {m.suspendReason}</dd></>)}
        {m.withdrawnAt && (<><dt>탈퇴</dt><dd>{when(m.withdrawnAt)}</dd></>)}
      </dl>

      {canDo && m.memberStatus !== '탈퇴' && <MemberActions m={m} run={run} />}
      {!canDo && <p className="muted small">회원 메뉴 조회 권한만 있어 바꿀 수 없습니다.</p>}

      <section className="admin-section">
        <h2>최근 주문</h2>
        {d.orders.length === 0 ? <p className="muted small">주문이 없습니다.</p> : (
          <table className="admin-table">
            <thead><tr><th>주문번호</th><th>주문일</th><th>상품</th><th>상태</th><th className="num">금액</th></tr></thead>
            <tbody>
              {d.orders.map((o) => (
                <tr key={o.orderNo}>
                  <td><Link to={`/admin/orders/${o.orderNo}`} className="underline">{o.orderNo}</Link></td>
                  <td className="small">{when(o.orderedAt)}</td>
                  <td>{o.firstProductName}{o.lineCount > 1 && <span className="muted"> 외 {o.lineCount - 1}</span>}</td>
                  <td>{o.orderStatus}</td>
                  <td className="num">{n(o.finalAmount)}</td>
                </tr>
              ))}
            </tbody>
          </table>
        )}
      </section>

      <div className="admin-two">
        <section className="admin-section">
          <h2>쿠폰</h2>
          {d.coupons.length === 0 ? <p className="muted small">받은 쿠폰이 없습니다.</p> : (
            <table className="admin-table">
              <thead><tr><th>쿠폰</th><th>상태</th><th>받은 날 · 만료</th></tr></thead>
              <tbody>
                {d.coupons.map((c) => (
                  <tr key={c.memberCouponId} className={c.holdStatus === '사용가능' ? '' : 'is-off'}>
                    <td>{c.couponName}<div className="muted small">{c.issuePath}</div></td>
                    <td>{c.holdStatus}</td>
                    <td className="small">{when(c.issuedAt, false)} ~ {when(c.expiresAt, false)}{c.holdStatus === '사용가능' && leftText(c.expiresAt) && <div className="muted">{leftText(c.expiresAt)}</div>}</td>
                  </tr>
                ))}
              </tbody>
            </table>
          )}
        </section>
        <section className="admin-section">
          <h2>적립금 내역</h2>
          {d.points.length === 0 ? <p className="muted small">내역이 없습니다.</p> : (
            <table className="admin-table">
              <thead><tr><th>일시</th><th>종류</th><th className="num">금액</th><th className="num">잔액</th><th>이유</th></tr></thead>
              <tbody>
                {d.points.map((p) => (
                  <tr key={p.pointHistoryId}>
                    <td className="small">{when(p.occurredAt)}</td>
                    <td>{p.pointType}</td>
                    <td className="num">{p.pointAmount > 0 ? '+' : ''}{n(p.pointAmount)}</td>
                    <td className="num">{n(p.balanceAfter)}</td>
                    <td className="small">{p.reason ?? p.orderNo ?? '-'}</td>
                  </tr>
                ))}
              </tbody>
            </table>
          )}
        </section>
      </div>

      <div className="admin-two">
        <section className="admin-section">
          <h2>회원 이력</h2>
          {d.history.length === 0 ? <p className="muted small">이력이 없습니다.</p> : (
            <table className="admin-table">
              <thead><tr><th>일시</th><th>바뀐 것</th><th>누가</th></tr></thead>
              <tbody>
                {d.history.map((h, i) => (
                  <tr key={i}>
                    <td className="small">{when(h.occurredAt)}</td>
                    <td className="small">{h.targetItem ?? h.historyType}: {h.beforeValue ?? '-'} → {h.afterValue ?? '-'}</td>
                    <td className="small">{h.actor}{h.adminId && ` (${h.adminId})`}</td>
                  </tr>
                ))}
              </tbody>
            </table>
          )}
        </section>
        <section className="admin-section">
          <h2>최근 로그인</h2>
          {d.logins.length === 0 ? <p className="muted small">기록이 없습니다.</p> : (
            <table className="admin-table">
              <thead><tr><th>일시</th><th>결과</th><th>IP</th></tr></thead>
              <tbody>
                {d.logins.map((l, i) => (
                  <tr key={i}>
                    <td className="small">{when(l.loginAt)}</td>
                    <td className={l.loginSuccessYn === 'Y' ? 'small' : 'small error'}>{l.loginSuccessYn === 'Y' ? '성공' : `실패 (${l.failReason ?? '-'})`}</td>
                    <td className="small muted">{l.accessIp ?? '-'}</td>
                  </tr>
                ))}
              </tbody>
            </table>
          )}
        </section>
      </div>
    </>
  )
}

function MemberActions({ m, run }: { m: MemberDetail['member']; run: (f: () => Promise<unknown>, ok: string) => Promise<boolean> }) {
  const [amount, setAmount] = useState('')
  const [pointReason, setPointReason] = useState('')
  const [reason, setReason] = useState('')
  const [until, setUntil] = useState('')
  return (
    <section className="admin-section">
      <h2>처리</h2>
      {m.lockedAt && (
        <div className="admin-statusbar">
          <span className="small">비밀번호를 여러 번 틀려 잠긴 계정 ({when(m.lockedAt)})</span>
          <button type="button" className="line-btn" onClick={() => run(() => unlockMember(m.memberId), '잠금을 풀었습니다.')}>잠금 풀기</button>
        </div>
      )}
      {m.memberStatus === '정상' && (
        <div className="admin-statusbar">
          <span className="small">적립금 지급</span>
          <input type="number" min={1} max={1000000} value={amount} onChange={(e) => setAmount(e.target.value)} placeholder="금액" aria-label="지급 금액" style={{ maxWidth: 120 }} />
          <input value={pointReason} onChange={(e) => setPointReason(e.target.value)} maxLength={100} placeholder="이유 (관리자만 봄)" aria-label="지급 이유" />
          <button type="button" className="line-btn" disabled={!Number(amount) || pointReason.trim().length < 2}
            onClick={async () => { if (await run(() => grantPoint(m.memberId, Number(amount), pointReason), `적립금 ${n(Number(amount))}원을 지급했습니다.`)) { setAmount(''); setPointReason('') } }}>
            지급
          </button>
        </div>
      )}
      {(m.memberStatus === '정상' || m.memberStatus === '정지') && (
        <div className="admin-statusbar">
          <span className="small">{m.memberStatus === '정상' ? '이용 정지' : '정지 해제'}</span>
          <input value={reason} onChange={(e) => setReason(e.target.value)} maxLength={500} placeholder="이유 (관리자기록에 남음)" aria-label="이유" />
          {m.memberStatus === '정상' && (
            <label className="small">끝나는 날 <input type="date" value={until} onChange={(e) => setUntil(e.target.value)} aria-label="정지 끝나는 날" /> <span className="muted">(비우면 무기한)</span></label>
          )}
          <button type="button" className="line-btn" disabled={reason.trim().length < 2}
            onClick={async () => {
              const ok = m.memberStatus === '정상'
                ? confirm(`${m.memberName} 회원을 정지할까요? 로그인할 수 없게 됩니다.`) && (await run(() => suspendMember(m.memberId, reason, until || null), '이용을 정지했습니다.'))
                : await run(() => resumeMember(m.memberId, reason), '정지를 풀었습니다.')
              if (ok) { setReason(''); setUntil('') }
            }}>
            {m.memberStatus === '정상' ? '정지' : '해제'}
          </button>
        </div>
      )}
    </section>
  )
}
