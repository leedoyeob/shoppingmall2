/** 별점 (별 5개 중 점수만큼 검게, 4.3처럼 소수도 됨). 모양은 index.css의 .stars */
export function Stars({ rating }: { rating: number }) {
  return <span className="stars" style={{ ['--r' as string]: String(rating) }} role="img" aria-label={`5점 만점에 ${rating}점`} />
}
