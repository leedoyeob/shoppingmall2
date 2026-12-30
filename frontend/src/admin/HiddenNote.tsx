import { n } from './adminFormat'

/** 목록에서 접어 둔 것이 몇 개인지 알려 주고, 눌러서 다시 보기 (지우지 않는 자료라 숨기기만 함) */
export default function HiddenNote({ what, count, all, onToggle }: { what: string; count: number; all: boolean; onToggle: () => void }) {
  if (count === 0) return null
  return (
    <p className="muted small hidden-note">
      {what} {n(count)}개{all ? '까지 보는 중' : '는 숨겼습니다'}{' '}
      <button type="button" className="text-btn underline" onClick={onToggle}>
        {all ? '숨기기' : '모두 보기'}
      </button>
    </p>
  )
}
