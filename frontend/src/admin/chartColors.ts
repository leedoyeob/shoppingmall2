/**
 * 통계 차트 색 (역할로만 씀, 글자는 글자색). 고객 화면 톤에 맞춘 색 (2026-12-22): 계열 1 바다색 · 2 테라코타 (색 구분 검증 통과, 주황은 바탕 대비가 낮아 표·풍선으로 값을 같이 보여 줌)
 * ORDINAL = 순서 있는 단계(주문 흐름·등급)용 파랑 한 색 진하기 5단계 (밝은 쪽도 흰 바탕 대비 2:1 넘음, 검증함). 단계 밖(취소·비회원)은 회색
 */
export const SERIES = { s1: '#1f78a8', s2: '#c86a3a', grid: '#efebe6', axis: '#b1aca5' }
export const ORDINAL = ['#86b8d6', '#5a9fc8', '#2c82b3', '#1d6590', '#154a6b']
/** 대분류는 이름마다 색을 정해 둠 (순위가 바뀌어도 같은 색). 색 구분 검사 통과. 없는 이름은 회색 */
export const CATEGORY_COLORS: Record<string, string> = { 아우터: '#1f78a8', 상의: '#c86a3a', 하의: '#5b63b8', 신발: '#b88a1e', 잡화: '#a8508a' }
export const OUTSIDE = '#c9c2b9'
