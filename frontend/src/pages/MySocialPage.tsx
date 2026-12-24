import { useEffect, useState } from 'react'
import { Navigate, useSearchParams } from 'react-router-dom'
import { ApiFailure } from '../api/client'
import { when } from '../api/orders'
import { fetchSocialLinks, PROVIDER_NAME, providerName, socialErrorText, socialStartUrl, unlinkSocial, type SocialLinks } from '../api/social'
import { useAuth } from '../auth/useAuth'
import MypageTabs from '../components/MypageTabs'

/** 소셜 로그인 연결 (2026-12-12): 업체마다 하나 연결·해제. 아이디가 없는 회원은 마지막 연결을 못 끊음 */
export default function MySocialPage() {
  const { member, ready } = useAuth()
  const [params] = useSearchParams()
  const [data, setData] = useState<SocialLinks | null>(null)
  const [version, setVersion] = useState(0)
  const [error, setError] = useState<string | null>(null)
  const linked = params.get('linked')
  const linkError = params.get('error')

  useEffect(() => {
    if (!member) return
    fetchSocialLinks().then(setData).catch((e) => setError(e instanceof ApiFailure ? e.message : '서버에 연결하지 못했습니다.'))
  }, [member, version])

  if (ready && !member) return <Navigate to="/login" replace state={{ from: '/mypage/social' }} />

  async function unlink(p: SocialLinks['links'][number]['provider']) {
    if (!confirm(`${PROVIDER_NAME[p]} 연결을 해제할까요?`)) return
    setError(null)
    try {
      await unlinkSocial(p)
      setVersion((v) => v + 1)
    } catch (e) {
      setError(e instanceof ApiFailure ? e.message : '서버에 연결하지 못했습니다.')
    }
  }

  return (
    <section className="mypage">
      <div className="list-head">
        <h1>SOCIAL</h1>
        <p>소셜 로그인 연결</p>
      </div>
      <MypageTabs />
      {linked && <p className="notice">{providerName(linked) ?? '소셜'} 계정을 연결했습니다. 이제 그 계정으로 로그인할 수 있습니다.</p>}
      {linkError && <p className="error">{socialErrorText(linkError, '연결하지 못했습니다.')}</p>}
      {error && <p className="error">{error}</p>}
      {!data ? (
        <p className="muted">불러오는 중…</p>
      ) : (
        <>
          {!data.hasPassword && <p className="muted small">아이디·비밀번호 없이 소셜 계정으로 가입했습니다. 연결이 하나뿐이면 해제할 수 없습니다.</p>}
          <ul className="social-links">
            {data.available.map((p) => {
              const l = data.links.find((x) => x.provider === p)
              return (
                <li key={p}>
                  <b className={`social-badge ${p.toLowerCase()}`}>{PROVIDER_NAME[p]}</b>
                  {l ? (
                    <>
                      <span className="small">
                        연결됨 · {l.socialEmail ?? l.socialNickname ?? ''} · {when(l.linkedAt, false)}
                        {l.lastSocialLoginAt && ` · 마지막 로그인 ${when(l.lastSocialLoginAt)}`}
                      </span>
                      <button type="button" className="text-btn underline" onClick={() => unlink(p)}>해제</button>
                    </>
                  ) : (
                    <>
                      <span className="small muted">연결 안 됨</span>
                      <a className="line-btn small-btn" href={socialStartUrl(p, { mode: 'link', fakeId: `link${member?.memberId ?? ''}${p.toLowerCase()}` })}>
                        연결하기
                      </a>
                    </>
                  )}
                </li>
              )
            })}
          </ul>
          {data.available.length === 0 && <p className="muted">쓸 수 있는 소셜 로그인이 없습니다.</p>}
        </>
      )}
    </section>
  )
}
