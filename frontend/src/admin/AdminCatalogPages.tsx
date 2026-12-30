import { useEffect, useState, type ChangeEvent, type FormEvent } from 'react'
import { Link } from 'react-router-dom'
import { createCategory, fetchCategoryTree, importProducts, updateCategory, type CategoryRow, type ImportResult } from '../api/adminProducts'
import { msg, n } from './adminFormat'
import { useAdmin } from './useAdmin'
import HiddenNote from './HiddenNote'
import { Loading } from './adminKit'

/** 카테고리 관리 (메뉴 '상품'): 대분류 → 소분류, 이름·순서·숨김. 지우지 않음, 코드는 주소라 못 바꿈 */
export function AdminCategoriesPage() {
  const { admin } = useAdmin()
  const canDo = admin?.menus.상품 === '처리'
  const [rows, setRows] = useState<CategoryRow[] | null>(null)
  const [version, setVersion] = useState(0)
  const [error, setError] = useState<string | null>(null)
  const [done, setDone] = useState<string | null>(null)
  const [busy, setBusy] = useState(false)
  const [add, setAdd] = useState({ parentId: '', code: '', name: '' })
  const [all, setAll] = useState(false)
  const [edit, setEdit] = useState<{ id: number; name: string; sortOrder: string } | null>(null)

  useEffect(() => {
    fetchCategoryTree().then(setRows).catch((e) => setError(msg(e)))
  }, [version])

  async function run(work: () => Promise<void>, ok: string) {
    setBusy(true)
    setError(null)
    setDone(null)
    try {
      await work()
      setDone(ok)
      setVersion((v) => v + 1)
    } catch (e) {
      setError(msg(e))
    } finally {
      setBusy(false)
    }
  }

  function submitAdd(e: FormEvent) {
    e.preventDefault()
    run(async () => {
      await createCategory(add.parentId ? Number(add.parentId) : null, add.code, add.name)
      setAdd({ parentId: add.parentId, code: '', name: '' })
    }, '카테고리를 만들었습니다.')
  }

  // 숨긴 카테고리는 접어 둠. 쓰는 소분류가 남은 대분류는 숨김이어도 보임
  const live = (rows ?? []).filter((r) => r.useYn === 'Y' || (r.depth === 1 && rows?.some((c) => c.parentCategoryId === r.categoryId && c.useYn === 'Y')))
  const shown = all ? (rows ?? []) : live
  const tops = shown.filter((r) => r.depth === 1)
  return (
    <>
      <h1 className="admin-title">
        카테고리
        <Link to="/admin/products" className="line-btn small-btn">상품 목록</Link>
      </h1>
      <p className="muted small">대분류 아래 소분류에 상품을 넣습니다. 카테고리는 지우지 않고 숨깁니다 (판매중 상품이 있으면 못 숨김). 코드는 주소(URL)라 만든 뒤 바꿀 수 없습니다.</p>
      {error && <p className="error">{error}</p>}
      {done && <p className="notice">{done}</p>}
      {canDo && (
        <form className="admin-search" onSubmit={submitAdd}>
          <select value={add.parentId} onChange={(e) => setAdd({ ...add, parentId: e.target.value })} aria-label="상위 카테고리">
            <option value="">대분류로 만들기</option>
            {tops.map((t) => (
              <option key={t.categoryId} value={t.categoryId}>{t.categoryName} 아래 소분류</option>
            ))}
          </select>
          <input value={add.code} onChange={(e) => setAdd({ ...add, code: e.target.value.toUpperCase() })} placeholder="코드 (예 TOP-KNIT)" maxLength={50} required />
          <input value={add.name} onChange={(e) => setAdd({ ...add, name: e.target.value })} placeholder="이름" maxLength={50} required />
          <button type="submit" disabled={busy}>만들기</button>
        </form>
      )}
      <HiddenNote what="쓰지 않는 카테고리" count={(rows ?? []).length - live.length} all={all} onToggle={() => setAll(!all)} />
      {!rows ? (
        <Loading />
      ) : (
        <table className="admin-table">
          <thead>
            <tr>
              <th>이름</th>
              <th>코드</th>
              <th>순서</th>
              <th>상품 (판매중)</th>
              <th>상태</th>
              {canDo && <th />}
            </tr>
          </thead>
          <tbody>
            {shown.map((r) => (
              <tr key={r.categoryId} className={r.useYn === 'N' ? 'muted' : ''}>
                <td style={{ paddingLeft: r.depth === 2 ? 28 : 8 }}>
                  {edit?.id === r.categoryId ? (
                    <input value={edit.name} onChange={(e) => setEdit({ ...edit, name: e.target.value })} maxLength={50} aria-label="이름" />
                  ) : (
                    <>{r.depth === 2 ? "└ " : ""}{r.depth === 1 ? <b>{r.categoryName}</b> : r.categoryName}</>
                  )}
                </td>
                <td>{r.categoryCode}</td>
                <td>
                  {edit?.id === r.categoryId ? (
                    <input value={edit.sortOrder} onChange={(e) => setEdit({ ...edit, sortOrder: e.target.value.replace(/\D/g, '') })} size={4} aria-label="순서" />
                  ) : (
                    r.sortOrder
                  )}
                </td>
                <td>{n(r.products)} ({n(r.selling)})</td>
                <td>{r.useYn === 'Y' ? '사용' : '숨김'}</td>
                {canDo && (
                  <td className="nowrap">
                    {edit?.id === r.categoryId ? (
                      <>
                        <button type="button" className="text-btn underline" disabled={busy}
                          onClick={() => run(async () => { await updateCategory(r.categoryId, { name: edit.name, sortOrder: Number(edit.sortOrder || 0) }); setEdit(null) }, '고쳤습니다.')}>
                          저장
                        </button>{' '}
                        <button type="button" className="text-btn" onClick={() => setEdit(null)}>취소</button>
                      </>
                    ) : (
                      <>
                        <button type="button" className="text-btn underline" onClick={() => setEdit({ id: r.categoryId, name: r.categoryName, sortOrder: String(r.sortOrder) })}>고치기</button>{' '}
                        <button type="button" className="text-btn underline" disabled={busy}
                          onClick={() => run(() => updateCategory(r.categoryId, { use: r.useYn !== 'Y' }), r.useYn === 'Y' ? '숨겼습니다.' : '다시 보이게 했습니다.')}>
                          {r.useYn === 'Y' ? '숨기기' : '보이기'}
                        </button>
                      </>
                    )}
                  </td>
                )}
              </tr>
            ))}
          </tbody>
        </table>
      )}
    </>
  )
}

/** 상품 일괄 등록 (CSV): 양식 내려받기 → 채워서 올리기 → 확인 → 등록. 문제가 하나라도 있으면 아무것도 등록하지 않음 */
export function AdminProductImportPage() {
  const { admin } = useAdmin()
  const canDo = admin?.menus.상품 === '처리'
  const [file, setFile] = useState<File | null>(null)
  const [check, setCheck] = useState<ImportResult | null>(null)
  const [result, setResult] = useState<ImportResult | null>(null)
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<string | null>(null)

  function pick(e: ChangeEvent<HTMLInputElement>) {
    setFile(e.target.files?.[0] ?? null)
    setCheck(null)
    setResult(null)
    setError(null)
  }

  async function send(dryRun: boolean) {
    if (!file) return
    setBusy(true)
    setError(null)
    try {
      const r = await importProducts(file, dryRun)
      if (dryRun) setCheck(r)
      else {
        setResult(r)
        setCheck(null)
      }
    } catch (e) {
      setError(msg(e))
    } finally {
      setBusy(false)
    }
  }

  return (
    <>
      <h1 className="admin-title">
        상품 일괄 등록
        <Link to="/admin/products" className="line-btn small-btn">상품 목록</Link>
      </h1>
      <ol className="small import-steps">
        <li>
          <a href="/api/admin/products/import/template">양식(CSV) 내려받기</a> — 엑셀에서 열고 한 줄에 옵션 하나씩 채웁니다. 같은 상품의 둘째 줄부터는 상품 칸을 비워도 됩니다.
        </li>
        <li>엑셀에서 <b>CSV UTF-8</b>(또는 CSV)로 저장해 올리고 <b>확인</b>을 누릅니다.</li>
        <li>문제가 없으면 <b>등록</b>. 상품은 판매중지·재고 0으로 들어갑니다 → 사진을 올리고 입고한 뒤 판매중으로 바꿔 주세요.</li>
      </ol>
      {!canDo ? (
        <p className="muted">상품 처리 권한이 있어야 올릴 수 있습니다.</p>
      ) : (
        <div className="admin-search">
          <input type="file" accept=".csv,text/csv" onChange={pick} aria-label="CSV 파일" />
          <button type="button" className="line" disabled={!file || busy} onClick={() => send(true)}>확인</button>
          <button type="button" disabled={!file || busy || !check || check.problems.length > 0} onClick={() => send(false)}>
            {busy ? '처리 중…' : '등록'}
          </button>
        </div>
      )}
      {error && <p className="error">{error}</p>}
      {check && (
        check.problems.length === 0 ? (
          <p className="notice">상품 {n(check.products)}개 · 옵션 {n(check.options)}개, 문제 없음. 등록을 누르세요.</p>
        ) : (
          <>
            <p className="error">문제 {n(check.problems.length)}건 — 고쳐서 다시 올려 주세요 (아무것도 등록하지 않았습니다).</p>
            <table className="admin-table">
              <thead><tr><th>줄</th><th>내용</th></tr></thead>
              <tbody>
                {check.problems.map((p, i) => (
                  <tr key={i}><td>{p.line}</td><td>{p.message}</td></tr>
                ))}
              </tbody>
            </table>
          </>
        )
      )}
      {result && (
        <p className="notice">
          상품 {n(result.products)}개 · 옵션 {n(result.options)}개를 등록했습니다.{' '}
          {result.productIds.slice(0, 20).map((id) => (
            <Link key={id} to={`/admin/products/${id}`} className="small" style={{ marginRight: 6 }}>#{id}</Link>
          ))}
        </p>
      )}
    </>
  )
}
