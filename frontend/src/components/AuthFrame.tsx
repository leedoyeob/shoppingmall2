import type { ReactNode } from 'react'
import { bigPhoto } from '../motion/bigPhoto'

/** 상품 사진과 같은 곳(Unsplash)의 사진. 사람 없이 베이지 배경인 것만 골라 사이트 색과 맞춤 */
const PHOTOS = {
  shirt: 'https://images.unsplash.com/photo-1713881676551-b16f22ce4719?w=800&h=1067&fit=crop&crop=entropy&q=80&auto=format',
  knit: 'https://images.unsplash.com/photo-1687275160744-6cb5bb16544a?w=800&h=1067&fit=crop&crop=entropy&q=80&auto=format',
}

type Props = { photo: keyof typeof PHOTOS; eyebrow: string; title: string; text: string; children: ReactNode }

/** 로그인·회원가입·계정 찾기의 틀: 왼쪽 사진과 한마디, 오른쪽 입력 칸 (휴대폰은 사진이 위에 낮게) */
export default function AuthFrame({ photo, eyebrow, title, text, children }: Props) {
  return (
    <div className="auth">
      <div className="auth-photo">
        <img src={bigPhoto(PHOTOS[photo], 1000, 1300) ?? undefined} alt="" />
        <div className="auth-say">
          <span>{eyebrow}</span>
          <strong>{title}</strong>
          <p>{text}</p>
        </div>
      </div>
      <div className="auth-body">{children}</div>
    </div>
  )
}
