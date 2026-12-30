/** 큰 화면용 사진 주소: Unsplash 사진은 크기를 주소로 정하므로 필요한 크기로 바꿔 받음. 직접 올린 사진은 그대로 */
export function bigPhoto(url: string | null, w: number, h: number): string | null {
  if (!url?.startsWith('https://images.unsplash.com/')) return url
  const u = new URL(url)
  u.searchParams.set('w', String(w))
  u.searchParams.set('h', String(h))
  return u.toString()
}
