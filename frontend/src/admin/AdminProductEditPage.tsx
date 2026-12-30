import { useEffect, useState, type FormEvent, type ReactNode } from 'react'
import { Link, useNavigate, useParams } from 'react-router-dom'
import { when } from '../api/orders'
import {
  addOption,
  createProduct,
  deleteImage,
  fetchAdminProduct,
  fetchCategories,
  IMAGE_TYPES,
  OPTION_STATUS,
  PRODUCT_STATUS,
  setProductStatus,
  updateImage,
  updateOption,
  updateProduct,
  uploadImage,
  type Category,
  type Image,
  type Option,
  type OptionForm,
  type ProductDetail,
  type ProductForm,
} from '../api/adminProducts'
import { msg, n } from './adminFormat'
import { useAdmin } from './useAdmin'
import ProductImage from '../components/ProductImage'
import { Loading } from './adminKit'

const EMPTY: ProductForm = {
  productCode: '',
  categoryId: null,
  saleType: '판매',
  productName: '',
  summary: '',
  gender: '공용',
  seasonCode: '',
  productDesc: '',
  originalPrice: null,
  salePrice: null,
  freeShipping: false,
  material: '',
  madeIn: '',
  manufacturer: '',
  madeYm: '',
  careInstruction: '',
  qualityGuarantee: '관련 법 및 소비자분쟁해결기준에 따름',
  asPhone: '',
  modelHeight: null,
  modelWeight: null,
  modelTopSize: '',
  modelBottomSize: '',
  modelShoeSize: null,
  modelWearSize: '',
}
const NEW_OPTION: OptionForm = { optionCode: '', colorName: '', sizeName: '', addPrice: 0, purchaseCost: 0, safetyStock: 5 }
/** 비워 둔 옵션코드: 상품코드-색상-사이즈. 옵션코드는 영문·숫자만 되므로 한글 색상·사이즈는 C1·S1처럼 순서 번호로 */
function autoCode(code: string, o: OptionForm, all: OptionForm[]) {
  const part = (k: 'colorName' | 'sizeName', mark: string) => {
    const v = o[k].trim().toUpperCase()
    return /^[A-Z0-9]+$/.test(v) ? v : mark + ([...new Set(all.map((x) => x[k].trim().toUpperCase()))].indexOf(v) + 1)
  }
  return `${code}-${part('colorName', 'C')}-${part('sizeName', 'S')}`
}
const num = (s: string) => (s.trim() === '' ? null : Number(s))

/** 상품 등록·고치기: 기본 정보 · 판매상태 · 옵션 · 사진 · 가격·상태 이력. 등록은 판매중지로 시작 (대표 사진을 올린 뒤 판매중) */
export default function AdminProductEditPage() {
  const { id } = useParams()
  const isNew = id === 'new'
  const pid = isNew ? 0 : Number(id)
  const { admin } = useAdmin()
  const canDo = admin?.menus.상품 === '처리'
  const nav = useNavigate()
  const [cats, setCats] = useState<Category[]>([])
  const [detail, setDetail] = useState<ProductDetail | null>(null)
  const [version, setVersion] = useState(0)
  const [error, setError] = useState<string | null>(null)
  const [done, setDone] = useState<string | null>(null)
  const reload = (text = '저장했습니다.') => {
    setDone(`${text} (${new Date().toLocaleTimeString('ko-KR')})`)
    setVersion((v) => v + 1)
  }

  useEffect(() => {
    fetchCategories().then(setCats).catch(() => {})
  }, [])
  useEffect(() => {
    if (isNew) return
    let stop = false
    fetchAdminProduct(pid)
      .then((d) => !stop && (setDetail(d), setError(null)))
      .catch((e) => !stop && setError(msg(e)))
    return () => {
      stop = true
    }
  }, [isNew, pid, version])

  if (!isNew && !detail) return error ? <p className="error">{error}</p> : <Loading />
  const p = detail?.product

  return (
    <>
      <p className="small">
        <Link to="/admin/products" className="underline">
          ← 상품 목록
        </Link>
      </p>
      <h1 className="admin-title">
        {p ? p.productName : '상품 등록'}
        {p && <span className={`admin-status ${p.productStatus === '판매중' ? '' : 'line'}`}>{p.productStatus}</span>}
        {p && p.productStatus === '판매중' && (
          <a href={`/product/${p.productId}`} target="_blank" rel="noreferrer" className="muted small">
            고객 화면 ↗
          </a>
        )}
      </h1>
      {!canDo && <p className="muted small">상품 메뉴 조회 권한만 있어 바꿀 수 없습니다.</p>}
      {p && canDo && <StatusBar id={p.productId} status={p.productStatus} hasMain={detail!.images.some((i) => i.imageType === '대표')} onDone={() => reload('판매상태를 바꿨습니다.')} />}
      {done && <p className="notice" role="status">{done}</p>}
      <Section title="기본 정보">
        <InfoForm
          key={p ? p.updatedAt : 'new'}
          cats={cats}
          initial={p ? { ...EMPTY, ...Object.fromEntries(Object.entries(p).map(([k, v]) => [k, v ?? (typeof EMPTY[k as keyof ProductForm] === 'string' ? '' : null)])) } : EMPTY}
          productId={pid}
          isNew={isNew}
          canDo={canDo}
          onSaved={(newId) => (isNew ? nav(`/admin/products/${newId}`, { replace: true }) : reload())}
        />
      </Section>
      {detail && (
        <>
          <Section title="옵션 (색상·사이즈)">
            <Options id={pid} options={detail.options} canDo={canDo} onDone={() => reload('옵션을 저장했습니다.')} />
          </Section>
          <Section title="사진">
            <Photos id={pid} images={detail.images} colors={[...new Set(detail.options.map((o) => o.colorName))]} canDo={canDo} onDone={() => reload('사진을 저장했습니다.')} />
          </Section>
          <Section title="가격·판매상태 이력">
            {detail.history.length === 0 ? (
              <p className="muted small">이력이 없습니다.</p>
            ) : (
              <table className="admin-table">
                <thead>
                  <tr>
                    <th>때</th>
                    <th>종류</th>
                    <th>내용</th>
                    <th>이유</th>
                    <th>누가</th>
                  </tr>
                </thead>
                <tbody>
                  {detail.history.map((h) => (
                    <tr key={h.productHistoryId}>
                      <td className="small">{when(h.occurredAt)}</td>
                      <td>
                        {h.historyType}
                        {h.optionName && <div className="muted small">{h.optionName}</div>}
                      </td>
                      <td>
                        {h.historyType === '가격'
                          ? `정가 ${n(h.originalPrice)} · 판매가 ${n(h.salePrice)}`
                          : `${h.beforeStatus ?? '(처음)'} → ${h.afterStatus}`}
                      </td>
                      <td className="small">{h.reason}</td>
                      <td className="small">{h.adminId ?? '시스템'}</td>
                    </tr>
                  ))}
                </tbody>
              </table>
            )}
          </Section>
        </>
      )}
    </>
  )
}

function Section({ title, children }: { title: string; children: ReactNode }) {
  return (
    <section className="admin-section">
      <h2>{title}</h2>
      {children}
    </section>
  )
}

function StatusBar({ id, status, hasMain, onDone }: { id: number; status: string; hasMain: boolean; onDone: () => void }) {
  const [reason, setReason] = useState('')
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<string | null>(null)
  async function change(s: string) {
    setBusy(true)
    setError(null)
    try {
      await setProductStatus(id, s, reason)
      setReason('')
      onDone()
    } catch (e) {
      setError(msg(e))
    } finally {
      setBusy(false)
    }
  }
  return (
    <div className="admin-statusbar">
      <span className="small">판매상태 바꾸기</span>
      <input value={reason} onChange={(e) => setReason(e.target.value)} placeholder="이유 (이력에 남음, 선택)" maxLength={500} />
      {PRODUCT_STATUS.filter((s) => s !== status).map((s) => (
        <button key={s} type="button" className="line-btn" disabled={busy} onClick={() => change(s)}>
          {s}으로
        </button>
      ))}
      {!hasMain && <span className="muted small">대표 사진을 올려야 판매중으로 둘 수 있습니다.</span>}
      {error && <p className="error small">{error}</p>}
    </div>
  )
}

function InfoForm({
  cats,
  initial,
  productId,
  isNew,
  canDo,
  onSaved,
}: {
  cats: Category[]
  initial: ProductForm
  productId: number
  isNew: boolean
  canDo: boolean
  onSaved: (id: number) => void
}) {
  const [f, setF] = useState<ProductForm>(initial)
  const [opts, setOpts] = useState<OptionForm[]>([{ ...NEW_OPTION }])
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const priceChanged = !isNew && (f.originalPrice !== initial.originalPrice || f.salePrice !== initial.salePrice)
  const set = <K extends keyof ProductForm>(k: K, v: ProductForm[K]) => setF((x) => ({ ...x, [k]: v }))
  const text = (k: keyof ProductForm, label: string, props: Record<string, unknown> = {}) => (
    <label>
      {label}
      <input value={(f[k] as string) ?? ''} onChange={(e) => set(k, e.target.value as never)} disabled={!canDo} {...props} />
    </label>
  )
  const number = (k: keyof ProductForm, label: string) => (
    <label>
      {label}
      <input type="number" min={0} value={(f[k] as number | null) ?? ''} onChange={(e) => set(k, num(e.target.value) as never)} disabled={!canDo} />
    </label>
  )

  async function submit(e: FormEvent) {
    e.preventDefault()
    setBusy(true)
    setError(null)
    try {
      if (isNew) {
        const code = f.productCode.trim()
        const r = await createProduct({ ...f, productCode: code, options: opts.map((o) => ({ ...o, optionCode: o.optionCode || autoCode(code, o, opts) })) })
        onSaved(r.productId)
      } else {
        await updateProduct(productId, f)
        onSaved(0)
      }
    } catch (err) {
      setError(msg(err))
    } finally {
      setBusy(false)
    }
  }

  return (
    <form className="form admin-form" onSubmit={submit}>
      <div className="grid3">
        {text('productCode', '상품코드 (바꿀 수 없음)', { disabled: !isNew || !canDo, placeholder: 'TS010', required: true })}
        <label>
          카테고리
          <select value={f.categoryId ?? ''} onChange={(e) => set('categoryId', num(e.target.value))} disabled={!canDo} required>
            <option value="">고르기</option>
            {cats.map((c) => (
              <option key={c.categoryId} value={c.categoryId}>
                {c.parentName} › {c.categoryName}
              </option>
            ))}
          </select>
        </label>
        <label>
          판매구분
          <select value={f.saleType} onChange={(e) => set('saleType', e.target.value)} disabled={!canDo}>
            <option>판매</option>
            <option>비매품</option>
          </select>
        </label>
      </div>
      {text('productName', '상품명', { required: true, maxLength: 200 })}
      {text('summary', '한줄설명 (선택)', { maxLength: 200 })}
      <div className="grid3">
        <label>
          성별
          <select value={f.gender} onChange={(e) => set('gender', e.target.value)} disabled={!canDo}>
            <option>공용</option>
            <option>남성</option>
            <option>여성</option>
          </select>
        </label>
        {text('seasonCode', '시즌 (선택, 26FW)', { maxLength: 4 })}
        <label className="check">
          <input type="checkbox" checked={f.freeShipping} onChange={(e) => set('freeShipping', e.target.checked)} disabled={!canDo} /> 무료배송 상품
        </label>
      </div>
      <div className="grid3">
        {number('originalPrice', '정가')}
        {number('salePrice', '판매가 (정가 이하)')}
        {priceChanged && text('priceReason', '가격을 바꾼 이유 (필수)', { required: true, maxLength: 200 })}
      </div>
      <label>
        상세설명 (선택)
        <textarea value={f.productDesc} onChange={(e) => set('productDesc', e.target.value)} rows={4} maxLength={4000} disabled={!canDo} />
      </label>
      <h3 className="small">상품정보 고시</h3>
      <div className="grid3">
        {text('material', '소재', { required: true })}
        {text('madeIn', '제조국', { required: true })}
        {text('manufacturer', '제조사', { required: true })}
        {text('madeYm', '제조연월 (2026-09)', { required: true, placeholder: '2026-09' })}
        {text('asPhone', 'A/S 연락처', { required: true, maxLength: 20 })}
        {text('qualityGuarantee', '품질보증기준', { required: true })}
      </div>
      {text('careInstruction', '세탁방법', { required: true })}
      <h3 className="small">모델 정보 (선택)</h3>
      <div className="grid3">
        {number('modelHeight', '키 (cm)')}
        {number('modelWeight', '몸무게 (kg)')}
        {text('modelWearSize', '착용 사이즈')}
        {text('modelTopSize', '평소 상의')}
        {text('modelBottomSize', '평소 하의')}
        {number('modelShoeSize', '신발 (mm)')}
      </div>
      {isNew && (
        <>
          <h3 className="small">옵션 — 색상·사이즈는 등록 뒤 바꿀 수 없습니다 (안 팔면 숨김). 옵션코드를 비우면 상품코드-색상-사이즈로 만듭니다 (한글 색상은 C1, C2…)</h3>
          <table className="admin-table">
            <thead>
              <tr>
                <th>색상</th>
                <th>사이즈</th>
                <th>옵션코드</th>
                <th>추가금</th>
                <th>매입원가</th>
                <th>안전재고</th>
                <th />
              </tr>
            </thead>
            <tbody>
              {opts.map((o, i) => (
                <tr key={i}>
                  {(['colorName', 'sizeName', 'optionCode'] as const).map((k) => (
                    <td key={k}>
                      <input
                        value={o[k]}
                        required={k !== 'optionCode'}
                        onChange={(e) => setOpts((x) => x.map((y, j) => (j === i ? { ...y, [k]: k === 'optionCode' ? e.target.value.toUpperCase() : e.target.value } : y)))}
                        aria-label={k}
                      />
                    </td>
                  ))}
                  {(['addPrice', 'purchaseCost', 'safetyStock'] as const).map((k) => (
                    <td key={k}>
                      <input type="number" min={0} value={o[k]} onChange={(e) => setOpts((x) => x.map((y, j) => (j === i ? { ...y, [k]: Number(e.target.value) } : y)))} aria-label={k} />
                    </td>
                  ))}
                  <td>
                    {opts.length > 1 && (
                      <button type="button" className="line-btn" onClick={() => setOpts((x) => x.filter((_, j) => j !== i))}>
                        빼기
                      </button>
                    )}
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
          <button type="button" className="line-btn" onClick={() => setOpts((x) => [...x, { ...NEW_OPTION, colorName: x[x.length - 1]?.colorName ?? '' }])}>
            옵션 더하기
          </button>
        </>
      )}
      {error && <p className="error">{error}</p>}
      {canDo && (
        <button type="submit" disabled={busy}>
          {isNew ? '등록 (판매중지로 시작)' : '저장'}
        </button>
      )}
    </form>
  )
}

function Options({ id, options, canDo, onDone }: { id: number; options: Option[]; canDo: boolean; onDone: () => void }) {
  const [adding, setAdding] = useState<OptionForm | null>(null)
  const [error, setError] = useState<string | null>(null)
  async function add(e: FormEvent) {
    e.preventDefault()
    if (!adding) return
    setError(null)
    try {
      await addOption(id, adding)
      setAdding(null)
      onDone()
    } catch (err) {
      setError(msg(err))
    }
  }
  return (
    <>
      <p className="muted small">
        팔 수 있는 수 = 재고. 재고는 입고·실사·비판매 처리로만 바뀝니다. 안 나간 수 = 결제됐지만 아직 출고 안 된 수 (선반에 아직 있음).
      </p>
      <table className="admin-table">
        <thead>
          <tr>
            <th>옵션</th>
            <th>상태</th>
            <th className="num">순서</th>
            <th className="num">추가금</th>
            <th className="num">매입원가</th>
            <th className="num">안전재고</th>
            <th className="num">재고</th>
            <th className="num">안 나간 수</th>
            <th className="num">비판매</th>
            <th className="num">입고 예정</th>
            <th />
          </tr>
        </thead>
        <tbody>
          {options.map((o) => (
            <OptionRow key={`${o.optionSeq}-${o.optionStatus}-${o.sortOrder}-${o.addPrice}-${o.purchaseCost}-${o.safetyStock}`} id={id} o={o} canDo={canDo} onDone={onDone} />
          ))}
        </tbody>
      </table>
      {canDo &&
        (adding ? (
          <form className="admin-inline" onSubmit={add}>
            <input value={adding.colorName} onChange={(e) => setAdding({ ...adding, colorName: e.target.value })} placeholder="색상" required />
            <input value={adding.sizeName} onChange={(e) => setAdding({ ...adding, sizeName: e.target.value })} placeholder="사이즈" required />
            <input value={adding.optionCode} onChange={(e) => setAdding({ ...adding, optionCode: e.target.value.toUpperCase() })} placeholder="옵션코드" required />
            <input type="number" min={0} value={adding.addPrice} onChange={(e) => setAdding({ ...adding, addPrice: Number(e.target.value) })} aria-label="추가금" />
            <input type="number" min={0} value={adding.purchaseCost} onChange={(e) => setAdding({ ...adding, purchaseCost: Number(e.target.value) })} aria-label="매입원가" />
            <input type="number" min={0} value={adding.safetyStock} onChange={(e) => setAdding({ ...adding, safetyStock: Number(e.target.value) })} aria-label="안전재고" />
            <button type="submit">더하기</button>
            <button type="button" className="line-btn" onClick={() => setAdding(null)}>
              그만두기
            </button>
          </form>
        ) : (
          <button type="button" className="line-btn" onClick={() => setAdding({ ...NEW_OPTION })}>
            옵션 더하기
          </button>
        ))}
      {error && <p className="error small">{error}</p>}
    </>
  )
}

function OptionRow({ id, o, canDo, onDone }: { id: number; o: Option; canDo: boolean; onDone: () => void }) {
  const [v, setV] = useState({ optionStatus: o.optionStatus, sortOrder: o.sortOrder, addPrice: o.addPrice, purchaseCost: o.purchaseCost, safetyStock: o.safetyStock })
  const [error, setError] = useState<string | null>(null)
  const dirty = (Object.keys(v) as (keyof typeof v)[]).some((k) => v[k] !== o[k])
  async function save() {
    setError(null)
    const reason = v.optionStatus !== o.optionStatus ? prompt('판매상태를 바꾸는 이유 (이력에 남음, 선택)') ?? '' : ''
    try {
      await updateOption(id, o.optionSeq, { ...v, expectedShipDate: o.expectedShipDate, delayNotice: o.delayNotice, reason })
      onDone()
    } catch (e) {
      setError(msg(e))
    }
  }
  const numCell = (k: 'sortOrder' | 'addPrice' | 'purchaseCost' | 'safetyStock') => (
    <td className="num">
      {canDo ? <input type="number" min={0} className="num-input" value={v[k]} onChange={(e) => setV({ ...v, [k]: Number(e.target.value) })} aria-label={k} /> : n(o[k])}
    </td>
  )
  const low = o.optionStatus !== '숨김' && o.stockQty <= o.safetyStock
  return (
    <tr className={o.optionStatus === '숨김' ? 'is-off' : ''}>
      <td>
        {o.colorName} / {o.sizeName}
        <div className="muted small">{o.optionCode}</div>
      </td>
      <td>
        {canDo ? (
          <select value={v.optionStatus} onChange={(e) => setV({ ...v, optionStatus: e.target.value })}>
            {OPTION_STATUS.map((s) => (
              <option key={s}>{s}</option>
            ))}
          </select>
        ) : (
          o.optionStatus
        )}
      </td>
      {numCell('sortOrder')}
      {numCell('addPrice')}
      {numCell('purchaseCost')}
      {numCell('safetyStock')}
      <td className={`num ${low ? 'error' : ''}`}>
        <Link to={`/admin/stock/${id}/${o.optionSeq}`} className="underline">
          {n(o.stockQty)}
        </Link>
      </td>
      <td className="num">{n(o.unshippedQty)}</td>
      <td className="num">{n(o.nonsaleQty)}</td>
      <td className="num">{n(o.incomingQty)}</td>
      <td>
        {dirty && (
          <button type="button" className="line-btn" onClick={save}>
            저장
          </button>
        )}
        {error && <div className="error small">{error}</div>}
      </td>
    </tr>
  )
}

function Photos({ id, images, colors, canDo, onDone }: { id: number; images: Image[]; colors: string[]; canDo: boolean; onDone: () => void }) {
  const [type, setType] = useState<string>(images.some((i) => i.imageType === '대표') ? '추가' : '대표')
  const [color, setColor] = useState('')
  const [alt, setAlt] = useState('')
  const [file, setFile] = useState<File | null>(null)
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<string | null>(null)

  async function run(job: () => Promise<void>) {
    setBusy(true)
    setError(null)
    try {
      await job()
      onDone()
    } catch (e) {
      setError(msg(e))
    } finally {
      setBusy(false)
    }
  }
  async function upload(e: FormEvent) {
    e.preventDefault()
    if (!file) return
    await run(async () => {
      await uploadImage(id, file, type, type === '컬러' ? color : '', alt)
      setFile(null)
      setAlt('')
      ;(e.target as HTMLFormElement).reset()
    })
  }

  return (
    <>
      <p className="muted small">대표는 하나: 다시 올리면 바뀝니다. 판매중인 상품의 대표는 지우거나 숨길 수 없습니다. 컬러 사진은 옵션에 있는 색만.</p>
      {images.length === 0 ? (
        <p className="muted small">사진이 없습니다.</p>
      ) : (
        <ul className="admin-photos">
          {images.map((i) => (
            <li key={`${i.imageSeq}-${i.imageUrl}-${i.displayYn}-${i.sortOrder}`} className={i.displayYn === 'Y' ? '' : 'is-off'}>
              <a href={i.imageUrl} target="_blank" rel="noreferrer">
                <ProductImage src={i.imageUrl} alt={i.altText ?? ''} />
              </a>
              <span className="small">
                <b>{i.imageType}</b>
                {i.colorName && ` · ${i.colorName}`} · {i.sortOrder}번째{i.displayYn === 'Y' ? '' : ' · 숨김'}
              </span>
              {canDo && i.imageType !== '대표' && (
                <span className="addr-actions left">
                  <button
                    type="button"
                    className="line-btn"
                    disabled={busy}
                    onClick={() => run(() => updateImage(id, i.imageSeq, { colorName: i.colorName, altText: i.altText, sortOrder: i.sortOrder, display: i.displayYn !== 'Y' }))}
                  >
                    {i.displayYn === 'Y' ? '숨기기' : '보이기'}
                  </button>
                  <button type="button" className="line-btn" disabled={busy} onClick={() => confirm('사진을 지울까요?') && run(() => deleteImage(id, i.imageSeq))}>
                    지우기
                  </button>
                </span>
              )}
            </li>
          ))}
        </ul>
      )}
      {canDo && (
        <form className="admin-inline" onSubmit={upload}>
          <select value={type} onChange={(e) => setType(e.target.value)} aria-label="사진 종류">
            {IMAGE_TYPES.map((t) => (
              <option key={t}>{t}</option>
            ))}
          </select>
          {type === '컬러' && (
            <select value={color} onChange={(e) => setColor(e.target.value)} required aria-label="색상">
              <option value="">색상</option>
              {colors.map((c) => (
                <option key={c}>{c}</option>
              ))}
            </select>
          )}
          <input value={alt} onChange={(e) => setAlt(e.target.value)} placeholder="사진 설명 (선택)" maxLength={200} />
          <input type="file" accept="image/jpeg,image/png,image/webp" onChange={(e) => setFile(e.target.files?.[0] ?? null)} required aria-label="사진 파일" />
          <button type="submit" disabled={busy || !file}>
            {type === '대표' && images.some((i) => i.imageType === '대표') ? '대표 바꾸기' : '올리기'}
          </button>
        </form>
      )}
      {error && <p className="error small">{error}</p>}
    </>
  )
}
