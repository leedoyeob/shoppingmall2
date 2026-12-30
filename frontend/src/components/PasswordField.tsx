import { useId, useState, type ReactNode } from 'react'

type Props = {
  label: ReactNode
  value: string
  onChange: (v: string) => void
  autoComplete: 'current-password' | 'new-password'
  required?: boolean
  children?: ReactNode
}

/** 비밀번호 칸 + 넣은 글자 잠깐 보기 */
export default function PasswordField({ label, value, onChange, autoComplete, required, children }: Props) {
  const id = useId()
  const [show, setShow] = useState(false)
  return (
    <div className="field">
      <label htmlFor={id}>
        <span>{label}</span>
      </label>
      <div className="pw-box">
        <input id={id} type={show ? 'text' : 'password'} value={value} onChange={(e) => onChange(e.target.value)} autoComplete={autoComplete} required={required} />
        <button type="button" className="pw-show" aria-pressed={show} aria-label="비밀번호 보기" onClick={() => setShow(!show)}>
          {show ? '숨기기' : '보기'}
        </button>
      </div>
      {children}
    </div>
  )
}
