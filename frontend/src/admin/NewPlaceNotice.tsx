import { useEffect, useState } from 'react'
import { Link } from 'react-router-dom'
import { api } from '../api/client'
import { when } from '../api/orders'

type NewPlace = { adminLogId: number; occurredAt: string; adminId: string; adminName: string; accessIp: string }

/**
 * 내 계정이 최근 7일 안에 처음 보는 곳(90일 동안 안 쓰던 IP 대역)에서 로그인한 기록이 있으면 화면 위에 안내 (2026-12-22).
 * 본인이면 '내가 맞아요'로 닫음 (이 브라우저에 가장 최근 기록 번호를 기억 → 새 기록이 생기면 다시 보임).
 * 본인이 아니면 비밀번호를 바꾸고 다른 관리자에게 인증 앱 초기화를 부탁하게 안내
 */
export default function NewPlaceNotice({ adminId }: { adminId: string }) {
  const key = `admin-new-place-seen:${adminId}`
  const [rows, setRows] = useState<NewPlace[]>([])
  const [seen, setSeen] = useState(() => Number(localStorage.getItem(key) ?? 0))
  useEffect(() => {
    let stop = false
    api<NewPlace[]>('/admin/auth/new-place-logins').then((r) => !stop && setRows(r)).catch(() => {})
    return () => { stop = true }
  }, [adminId])
  const latest = rows[0]
  if (!latest || latest.adminLogId <= seen) return null
  const fresh = rows.filter((r) => r.adminLogId > seen)
  return (
    <div className="admin-notice" role="alert">
      <span className="admin-notice-icon" aria-hidden>!</span>
      <div>
        <b>처음 보는 곳에서 내 계정으로 로그인했습니다</b>
        <span className="small"> · {when(latest.occurredAt)} · IP {latest.accessIp}{fresh.length > 1 ? ` 외 ${fresh.length - 1}건 (최근 7일)` : ''}</span>
        <p className="small muted">
          본인이 아니면 바로 <Link to="/admin/my-password">비밀번호를 바꾸고</Link>, 다른 관리자에게 인증 앱 초기화를 부탁하세요.{' '}
          <Link to={`/admin/logs?adminId=${encodeURIComponent(adminId)}&type=%EB%A1%9C%EA%B7%B8%EC%9D%B8`}>내 로그인 기록 보기</Link>
        </p>
      </div>
      <button type="button" className="line-btn" onClick={() => { localStorage.setItem(key, String(latest.adminLogId)); setSeen(latest.adminLogId) }}>
        내가 맞아요
      </button>
    </div>
  )
}
