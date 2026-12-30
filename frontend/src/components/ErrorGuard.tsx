import { Component, type ReactNode } from 'react'
import { useLocation } from 'react-router-dom'

type Props = { path: string; home: string; children: ReactNode }

class Guard extends Component<Props, { broken: boolean; path: string }> {
  state = { broken: false, path: this.props.path }
  static getDerivedStateFromError() {
    return { broken: true }
  }
  /** 다른 화면으로 가면 다시 그려 봄 */
  static getDerivedStateFromProps(p: Props, s: { path: string }) {
    return p.path === s.path ? null : { broken: false, path: p.path }
  }
  render() {
    if (!this.state.broken) return this.props.children
    return (
      <div className="empty" role="alert">
        <p>화면을 보여 드리지 못했습니다.</p>
        <p className="muted small">주문·결제 중이었다면 다시 결제하기 전에 주문내역을 먼저 확인해 주세요.</p>
        <button type="button" className="line-btn" onClick={() => window.location.reload()}>
          새로고침
        </button>
        <p className="small">
          <a href={this.props.home}>첫 화면으로</a>
        </p>
      </div>
    )
  }
}

/** 화면을 그리다 예상 못 한 오류가 나도 하얗게 되지 않게 안내를 보여 줌. 메뉴는 그대로 쓸 수 있게 본문만 감쌈 */
export default function ErrorGuard({ home = '/', children }: { home?: string; children: ReactNode }) {
  return (
    <Guard path={useLocation().pathname} home={home}>
      {children}
    </Guard>
  )
}
