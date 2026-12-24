// 관리자 패스키 (WebAuthn): 서버가 준 문제를 기기(지문·얼굴·PIN)에 물어 서명을 받아 옴. 서명은 글자(JSON)로 서버에
import { api } from './client'
import type { LoginStep } from './admin'

export type Passkey = { passkeyId: number; name: string; createdAt: string; lastUsedAt: string | null }

const post = (body?: unknown) => ({ method: 'POST', body: body === undefined ? undefined : JSON.stringify(body) })

export const passkeySupported = () =>
  typeof PublicKeyCredential !== 'undefined' && 'parseRequestOptionsFromJSON' in PublicKeyCredential && 'parseCreationOptionsFromJSON' in PublicKeyCredential

/** 기기 창을 닫음·시간 초과는 흔한 일 → 알아듣기 쉬운 말로 */
export class PasskeyCancelled extends Error {}

async function device(ask: () => Promise<Credential | null>): Promise<string> {
  if (!passkeySupported()) throw new PasskeyCancelled('이 브라우저는 패스키를 쓸 수 없습니다. 최신 Chrome·Edge·Safari·Firefox로 해 주세요.')
  try {
    const c = await ask()
    if (!c) throw new PasskeyCancelled('패스키 확인을 취소했습니다.')
    return JSON.stringify((c as PublicKeyCredential).toJSON())
  } catch (e) {
    if (e instanceof PasskeyCancelled) throw e
    const name = e instanceof DOMException ? e.name : ''
    if (name === 'InvalidStateError') throw new PasskeyCancelled('이 기기는 이미 등록되어 있습니다.')
    if (name === 'SecurityError') throw new PasskeyCancelled('이 주소에서는 패스키를 쓸 수 없습니다. 주소를 확인해 주세요.')
    throw new PasskeyCancelled('패스키 확인을 취소했거나 시간이 지났습니다.')
  }
}

async function sign(optionsPath: string): Promise<string> {
  const o = await api<PublicKeyCredentialRequestOptionsJSON>(optionsPath, post())
  return device(() => navigator.credentials.get({ publicKey: PublicKeyCredential.parseRequestOptionsFromJSON(o) }))
}

export async function passkeyLogin(): Promise<LoginStep> {
  return api<LoginStep>('/admin/auth/passkey', post({ credential: await sign('/admin/auth/passkey/options') }))
}

export async function passkeyStepUp(): Promise<void> {
  await api('/admin/auth/step-up/passkey', post({ credential: await sign('/admin/auth/step-up/passkey/options') }))
}

export const fetchPasskeys = () => api<Passkey[]>('/admin/auth/passkeys')
export const deletePasskey = (id: number) => api<void>(`/admin/auth/passkeys/${id}`, { method: 'DELETE' })
export async function registerPasskey(name: string): Promise<void> {
  const o = await api<PublicKeyCredentialCreationOptionsJSON>('/admin/auth/passkeys/options', post())
  const credential = await device(() => navigator.credentials.create({ publicKey: PublicKeyCredential.parseCreationOptionsFromJSON(o) }))
  await api('/admin/auth/passkeys', post({ name, credential }))
}
