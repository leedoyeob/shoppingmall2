import { useState } from 'react'

/**
 * 상품 사진. 사진 파일이 아직 없으면(샘플 데이터) 회색 자리에 상품 이름을 보여 줌.
 * 진짜처럼 보이는 가짜 사진은 쓰지 않음.
 */
export default function ProductImage({ src, alt, className }: { src: string | null; alt: string; className?: string }) {
  const [failed, setFailed] = useState(false)
  if (!src || failed) {
    return (
      <div className={`img-placeholder ${className ?? ''}`} role="img" aria-label={alt}>
        <span>{alt}</span>
      </div>
    )
  }
  return <img className={className} src={src} alt={alt} loading="lazy" onError={() => setFailed(true)} />
}
