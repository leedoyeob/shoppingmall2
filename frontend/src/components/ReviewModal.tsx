import { useEffect, useState, type ChangeEvent } from 'react'
import { fetchProfile } from '../api/account'
import { ApiFailure } from '../api/client'
import {
  MAX_CONTENT,
  MIN_CONTENT,
  photosOf,
  SIZES,
  updateReview,
  uploadReviewPhoto,
  writeReview,
  type MyReview,
  type SizeFeedback,
} from '../api/reviews'
import ProductImage from './ProductImage'

const msg = (e: unknown) => (e instanceof ApiFailure ? e.message : '서버에 연결하지 못했습니다.')

/** 후기 대상 줄 (새로 쓰기) 또는 내 후기 (고치기) */
export type ReviewTarget = { orderNo: string; orderCode: number; productName: string; optionName: string; imageUrl: string | null }

/** 후기 쓰기·고치기: 별점 · 글(10자 이상) · 사이즈 느낌 · 키·몸무게 · 사진 3장 */
export default function ReviewModal({
  target,
  existing,
  onDone,
  onClose,
}: {
  target: ReviewTarget
  existing?: MyReview
  onDone: (r: MyReview) => void
  onClose: () => void
}) {
  const [rating, setRating] = useState(existing?.rating ?? 0)
  const [content, setContent] = useState(existing?.content ?? '')
  const [size, setSize] = useState<SizeFeedback | null>(existing?.sizeFeedback ?? null)
  const [height, setHeight] = useState(existing?.height ? String(existing.height) : '')
  const [weight, setWeight] = useState(existing?.weight ? String(existing.weight) : '')
  const [photos, setPhotos] = useState<string[]>(existing ? photosOf(existing) : [])
  const [uploading, setUploading] = useState(false)
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<string | null>(null)

  // 새 후기면 내 정보의 키·몸무게를 미리 채움 (비워 두면 후기에 안 보임)
  useEffect(() => {
    if (existing) return
    fetchProfile()
      .then((p) => {
        setHeight((h) => h || (p.height ? String(p.height) : ''))
        setWeight((w) => w || (p.weight ? String(p.weight) : ''))
      })
      .catch(() => {})
  }, [existing])
  const len = content.trim().length
  const ok = rating >= 1 && len >= MIN_CONTENT && len <= MAX_CONTENT && !busy && !uploading

  async function addPhotos(e: ChangeEvent<HTMLInputElement>) {
    const files = [...(e.target.files ?? [])].slice(0, 3 - photos.length)
    e.target.value = ''
    if (files.length === 0) return
    setUploading(true)
    setError(null)
    try {
      const urls: string[] = []
      for (const f of files) urls.push(await uploadReviewPhoto(f))
      setPhotos((p) => [...p, ...urls].slice(0, 3))
    } catch (err) {
      setError(msg(err))
    } finally {
      setUploading(false)
    }
  }

  async function save() {
    setBusy(true)
    setError(null)
    const body = {
      orderNo: target.orderNo,
      orderCode: target.orderCode,
      rating,
      content: content.trim(),
      sizeFeedback: size,
      height: height ? Number(height) : null,
      weight: weight ? Number(weight) : null,
      photos,
    }
    try {
      onDone(existing ? await updateReview(existing.reviewId, body) : await writeReview(body))
    } catch (err) {
      setError(msg(err))
      setBusy(false)
    }
  }

  return (
    <div className="modal-back" role="dialog" aria-modal="true" aria-label={existing ? '후기 고치기' : '후기 쓰기'}>
      <div className="modal modal-wide review-modal">
        <div className="modal-head">
          <h2>{existing ? 'EDIT REVIEW · 후기 고치기' : 'REVIEW · 후기 쓰기'}</h2>
          <button type="button" className="text-btn" aria-label="닫기" onClick={onClose} disabled={busy}>
            ✕
          </button>
        </div>
        <div className="review-target">
          <span className="cart-thumb">
            <ProductImage src={target.imageUrl} alt={target.productName} />
          </span>
          <span>
            {target.productName}
            <span className="muted small"> · {target.optionName}</span>
          </span>
        </div>

        <div className="form">
          <div className="field">
            <span>
              별점 <span className="req">*</span>
            </span>
            <div className="stars-input" role="radiogroup" aria-label="별점">
              {[1, 2, 3, 4, 5].map((n) => (
                <button key={n} type="button" role="radio" aria-checked={rating === n} aria-label={`${n}점`} className={n <= rating ? 'on' : ''} onClick={() => setRating(n)}>
                  ★
                </button>
              ))}
              <span className="muted small">{rating ? `${rating}점` : '골라 주세요'}</span>
            </div>
          </div>
          <label>
            <span>
              후기 <span className="req">*</span>
            </span>
            <textarea value={content} onChange={(e) => setContent(e.target.value)} maxLength={MAX_CONTENT} rows={6} placeholder={`${MIN_CONTENT}자 이상 써 주세요. 소재·핏·색감 등`} />
            <small className={len > 0 && len < MIN_CONTENT ? 'error' : 'muted'}>
              {len.toLocaleString('ko-KR')} / {MAX_CONTENT.toLocaleString('ko-KR')}자{len > 0 && len < MIN_CONTENT && ` (${MIN_CONTENT}자 이상)`}
            </small>
          </label>
          <div className="field">
            <span>사이즈 느낌</span>
            <div className="chips">
              {SIZES.map((s) => (
                <button key={s} type="button" className={`chip ${size === s ? 'on' : ''}`} aria-pressed={size === s} onClick={() => setSize(size === s ? null : s)}>
                  {s}
                </button>
              ))}
            </div>
          </div>
          <div className="row">
            <label>
              키 (cm)
              <input value={height} onChange={(e) => setHeight(e.target.value.replace(/\D/g, '').slice(0, 3))} inputMode="numeric" placeholder="선택" />
            </label>
            <label>
              몸무게 (kg)
              <input value={weight} onChange={(e) => setWeight(e.target.value.replace(/\D/g, '').slice(0, 3))} inputMode="numeric" placeholder="선택" />
            </label>
          </div>
          <div className="field">
            <span>사진 ({photos.length}/3)</span>
            <div className="review-photos">
              {photos.map((u) => (
                <span key={u} className="review-photo">
                  <img src={u} alt="올린 사진" />
                  <button type="button" className="picked-del" aria-label="사진 빼기" onClick={() => setPhotos(photos.filter((x) => x !== u))}>
                    ✕
                  </button>
                </span>
              ))}
              {photos.length < 3 && (
                <label className="review-photo add">
                  {uploading ? '올리는 중…' : '+ 사진'}
                  <input type="file" accept="image/jpeg,image/png,image/webp" multiple hidden disabled={uploading} onChange={addPhotos} />
                </label>
              )}
            </div>
            <small className="muted">JPG·PNG·WEBP, 한 장에 5MB까지</small>
          </div>
          {existing?.displayStatus === '숨김' && <p className="warn small">이 후기는 운영 정책에 따라 숨김 처리되어 다른 고객에게 보이지 않습니다.</p>}
          {error && <p className="error">{error}</p>}
          <button type="button" className="btn-block" disabled={!ok} onClick={save}>
            {busy ? '저장 중…' : existing ? '고친 내용 저장' : '후기 올리기'}
          </button>
        </div>
      </div>
    </div>
  )
}
