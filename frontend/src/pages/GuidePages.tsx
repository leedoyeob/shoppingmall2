import { useEffect, useState, type FormEvent } from 'react'
import { Link, useParams, useSearchParams } from 'react-router-dom'
import { api, ApiFailure } from '../api/client'
import { useSite } from '../site/useSite'

// 고객 안내: 배송·반품 안내(제주·도서산간 추가 요금, 우편번호로 확인) · 약관(지난 버전·시행 예정) · 회원 등급 혜택

type Area = { policyType: string; areaName: string; zipcodeFrom: string; zipcodeTo: string; extraFee: number; extraReturnFee: number }
type RemoteFee = { zipcode: string; extraFee: number; extraReturnFee: number; areaName: string | null }
type TermsDoc = { termsId: number; termsType: string; termsVersion: number; requiredYn: string; termsStatus: string; effectiveDate: string; termsContent: string | null }
type TermsPublic = { type: string; current: TermsDoc | null; upcoming: TermsDoc | null; versions: number[] }
type GradeInfo = { gradeName: string; gradeLevel: number; evalMonths: number; upgradeAmount: number; pointRate: number; discountRate: number; freeShipping: boolean }

const won = (v: number) => `${v.toLocaleString('ko-KR')}원`
const day = (s: string) => s.slice(0, 10).replaceAll('-', '.')
const errText = (e: unknown) => (e instanceof ApiFailure ? e.message : '서버에 연결하지 못했습니다.')
const TERMS_TYPES = ['이용약관', '개인정보', '쇼핑정보 수신', '주문고지'] as const
const TERMS_TITLE: Record<string, string> = { 이용약관: '이용약관', 개인정보: '개인정보처리방침', '쇼핑정보 수신': '쇼핑정보 수신 동의', 주문고지: '주문 전 확인 사항' }

export function ShippingGuidePage() {
  const { shipping } = useSite()
  const [areas, setAreas] = useState<Area[] | null>(null)
  const [zip, setZip] = useState('')
  const [fee, setFee] = useState<RemoteFee | null>(null)
  const [error, setError] = useState<string | null>(null)

  useEffect(() => {
    api<Area[]>('/shipping-policy/areas').then(setAreas, (e) => setError(errText(e)))
  }, [])

  async function check(e: FormEvent) {
    e.preventDefault()
    setError(null)
    try {
      setFee(await api<RemoteFee>(`/shipping-policy/fee?zipcode=${encodeURIComponent(zip)}`))
    } catch (err) {
      setFee(null)
      setError(errText(err))
    }
  }

  return (
    <div className="guide">
      <h1>배송·반품 안내</h1>
      {shipping && (
        <table className="notice-table">
          <tbody>
            <tr>
              <th>배송비</th>
              <td>
                {won(shipping.baseFee)} · <b>{won(shipping.freeThreshold)} 이상 구매하면 무료</b>
                <br />
                <span className="muted small">회원 등급에 따라 금액과 상관없이 무료일 수 있어요. 제주·도서산간은 아래 추가 배송비가 붙어요 (무료배송이어도).</span>
              </td>
            </tr>
            <tr>
              <th>출고</th>
              <td>{shipping.shippingGuide ?? '평일 오후 2시 이전 결제 시 당일 출고'}</td>
            </tr>
            <tr>
              <th>반품·교환</th>
              <td>
                {shipping.returnGuide}
                <br />
                단순 변심: 반품 배송비 {won(shipping.returnFee)} (편도) · 교환 배송비 {won(shipping.exchangeFee)} (왕복)
                <br />
                <span className="muted small">상품 불량·오배송이면 배송비를 받지 않아요. 마이페이지 주문내역(비회원은 주문 조회)에서 접수해 주세요.</span>
              </td>
            </tr>
            <tr>
              <th>반품 주소</th>
              <td>
                {shipping.returnAddress} <span className="muted small">(회수 기사가 방문하니 직접 보내지 않아도 돼요)</span>
              </td>
            </tr>
            <tr>
              <th>문의</th>
              <td>{shipping.returnPhone}</td>
            </tr>
          </tbody>
        </table>
      )}

      <h2>제주·도서산간 추가 배송비</h2>
      <form className="guide-zip" onSubmit={check}>
        <input value={zip} onChange={(e) => setZip(e.target.value.replace(/\D/g, '').slice(0, 5))} inputMode="numeric" placeholder="우편번호 5자리" />
        <button type="submit" disabled={zip.length !== 5}>
          내 주소 확인
        </button>
      </form>
      {fee && (
        <p className="notice">
          {fee.extraFee > 0 || fee.extraReturnFee > 0 ? (
            <>
              {fee.zipcode} ({fee.areaName}): 배송비에 <b>{won(fee.extraFee)}</b> 추가, 반품·교환 회수 때 {won(fee.extraReturnFee)} 추가
            </>
          ) : (
            <>{fee.zipcode}: 추가 배송비가 없는 지역이에요.</>
          )}
        </p>
      )}
      {error && <p className="error">{error}</p>}
      {areas && (
        <table className="admin-table">
          <thead>
            <tr>
              <th>지역</th>
              <th>우편번호</th>
              <th className="num">추가 배송비</th>
              <th className="num">반품·교환 추가</th>
            </tr>
          </thead>
          <tbody>
            {areas.map((a) => (
              <tr key={`${a.policyType}-${a.zipcodeFrom}`}>
                <td>
                  {a.areaName} <span className="muted small">{a.policyType}</span>
                </td>
                <td>
                  {a.zipcodeFrom === a.zipcodeTo ? a.zipcodeFrom : `${a.zipcodeFrom} ~ ${a.zipcodeTo}`}
                </td>
                <td className="num">{won(a.extraFee)}</td>
                <td className="num">{won(a.extraReturnFee)}</td>
              </tr>
            ))}
          </tbody>
        </table>
      )}
      <p className="muted small">
        <Link to="/guide/grades">회원 등급 혜택</Link> · <Link to="/terms/이용약관">이용약관</Link>
      </p>
    </div>
  )
}

export function TermsPage() {
  const { type = '이용약관' } = useParams()
  const [params] = useSearchParams()
  const version = params.get('version')
  const [data, setData] = useState<TermsPublic | null>(null)
  const [error, setError] = useState<string | null>(null)

  useEffect(() => {
    api<TermsPublic>(`/terms/${encodeURIComponent(type)}${version ? `?version=${version}` : ''}`).then(
      (d) => (setData(d), setError(null)),
      (e) => (setData(null), setError(errText(e))),
    )
  }, [type, version])

  const cur = data?.current
  return (
    <div className="guide">
      <nav className="guide-tabs">
        {TERMS_TYPES.map((t) => (
          <Link key={t} to={`/terms/${t}`} className={t === type ? 'on' : ''}>
            {TERMS_TITLE[t]}
          </Link>
        ))}
      </nav>
      <h1>{TERMS_TITLE[type] ?? type}</h1>
      {error && <p className="error">{error}</p>}
      {data?.upcoming && !version && (
        <div className="notice">
          {day(data.upcoming.effectiveDate)}부터 바뀐 내용(v{data.upcoming.termsVersion})이 시행됩니다.{' '}
          <details>
            <summary>바뀐 약관 미리 보기</summary>
            <pre className="terms-body">{data.upcoming.termsContent}</pre>
          </details>
        </div>
      )}
      {cur ? (
        <>
          <p className="muted small">
            v{cur.termsVersion} · {day(cur.effectiveDate)} 시행{cur.termsStatus === '종료' && ' (지난 버전)'}
            {data && data.versions.length > 1 && (
              <>
                {' · 다른 버전: '}
                {data.versions
                  .filter((v) => v !== cur.termsVersion)
                  .map((v) => (
                    <Link key={v} to={`/terms/${type}?version=${v}`} className="small">
                      v{v}{' '}
                    </Link>
                  ))}
              </>
            )}
          </p>
          <pre className="terms-body">{cur.termsContent}</pre>
        </>
      ) : (
        data && <p className="muted">시행 중인 약관이 없습니다.</p>
      )}
    </div>
  )
}

export function GradeGuidePage() {
  const [grades, setGrades] = useState<GradeInfo[] | null>(null)
  const [error, setError] = useState<string | null>(null)
  useEffect(() => {
    api<GradeInfo[]>('/grades').then(setGrades, (e) => setError(errText(e)))
  }, [])
  return (
    <div className="guide">
      <h1>회원 등급 혜택</h1>
      <p className="muted">
        최근 구매확정한 금액(취소·반품 뺌)으로 매일 밤 등급을 다시 정해요. 가입하면 가장 첫 등급부터 시작합니다. 내 등급은 <Link to="/mypage/profile">회원정보</Link>에서 볼 수 있어요.
      </p>
      {error && <p className="error">{error}</p>}
      {grades && (
        <table className="admin-table">
          <thead>
            <tr>
              <th>등급</th>
              <th>조건</th>
              <th className="num">적립</th>
              <th className="num">할인</th>
              <th>배송비</th>
            </tr>
          </thead>
          <tbody>
            {grades.map((g) => (
              <tr key={g.gradeName}>
                <td>
                  <b>{g.gradeName}</b>
                </td>
                <td>{g.upgradeAmount === 0 ? '가입하면' : `최근 ${g.evalMonths}개월 ${won(g.upgradeAmount)} 이상`}</td>
                <td className="num">{Number(g.pointRate)}%</td>
                <td className="num">{Number(g.discountRate) > 0 ? `${Number(g.discountRate)}%` : '-'}</td>
                <td>{g.freeShipping ? '늘 무료' : '기준 금액 이상 무료'}</td>
              </tr>
            ))}
          </tbody>
        </table>
      )}
    </div>
  )
}
