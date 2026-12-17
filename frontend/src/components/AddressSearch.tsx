import { useState } from 'react'

/**
 * 주소 찾기 (카카오(다음) 우편번호 서비스, 키 없이 씀). 고르면 우편번호·도로명 주소를 넘겨 줌.
 * 스크립트를 못 불러오면(인터넷 없음 등) 알리고 손으로 넣게 둠.
 */
const SCRIPT = 'https://t1.daumcdn.net/mapjsapi/bundle/postcode/prod/postcode.v2.js'

type PostcodeData = { zonecode: string; roadAddress: string; jibunAddress: string; buildingName: string; apartment: 'Y' | 'N' }
type PostcodeCtor = new (o: { oncomplete: (d: PostcodeData) => void }) => { open: () => void }
declare global {
  interface Window {
    daum?: { Postcode: PostcodeCtor }
  }
}

let loading: Promise<PostcodeCtor> | null = null
function load(): Promise<PostcodeCtor> {
  if (window.daum?.Postcode) return Promise.resolve(window.daum.Postcode)
  loading ??= new Promise<PostcodeCtor>((ok, fail) => {
    const s = document.createElement('script')
    s.src = SCRIPT
    s.async = true
    s.onload = () => (window.daum?.Postcode ? ok(window.daum.Postcode) : fail(new Error('no postcode')))
    s.onerror = () => fail(new Error('load failed'))
    document.head.appendChild(s)
  }).catch((e) => {
    loading = null   // 다음에 다시 시도
    throw e
  })
  return loading
}

export type FoundAddress = { zipcode: string; roadAddress: string }

export default function AddressSearch({ onFound, label = '주소 찾기' }: { onFound: (a: FoundAddress) => void; label?: string }) {
  const [msg, setMsg] = useState<string | null>(null)
  async function open() {
    setMsg(null)
    try {
      const Postcode = await load()
      new Postcode({
        oncomplete: (d) => {
          // 도로명 주소 + (아파트 등 건물 이름)
          const extra = d.buildingName && d.apartment === 'Y' ? ` (${d.buildingName})` : ''
          onFound({ zipcode: d.zonecode, roadAddress: (d.roadAddress || d.jibunAddress) + extra })
        },
      }).open()
    } catch {
      setMsg('주소 찾기를 열지 못했습니다. 우편번호와 주소를 직접 넣어 주세요.')
    }
  }
  return (
    <>
      <button type="button" className="line" onClick={open}>{label}</button>
      {msg && <span className="error small">{msg}</span>}
    </>
  )
}
