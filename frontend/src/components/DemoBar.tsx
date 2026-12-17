import { useDemo } from '../api/demo'

/** 공개 데모일 때만: 맨 위에 "포트폴리오 데모" 안내 (결제는 가짜·데이터는 매일 초기화) */
export default function DemoBar() {
  const demo = useDemo()
  if (!demo?.enabled) return null
  return (
    <div className="demo-bar" role="note">
      포트폴리오 데모 사이트입니다. 실제 결제·배송은 없고, 인증번호는 화면에 보여 드립니다.
      {demo.resetNote && <> {demo.resetNote}</>} · 관리자 화면 <a href="/admin/login">/admin</a>
    </div>
  )
}
