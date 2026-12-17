// 운영처럼 보이는 상품 목록 (대분류 5개 × 50개 = 250개). 이름·가격·옵션·재고·실측·원단·연관상품을 정해진 씨앗으로 만듦
//   같은 씨앗 → 언제 돌려도 같은 결과 (SQL과 그림 파일이 서로 맞음)

// ── 정해진 난수 (mulberry32)
export function rng(seed) {
  let a = seed >>> 0
  const next = () => {
    a = (a + 0x6d2b79f5) >>> 0
    let t = a
    t = Math.imul(t ^ (t >>> 15), t | 1)
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61)
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296
  }
  return {
    next,
    int: (lo, hi) => lo + Math.floor(next() * (hi - lo + 1)),
    pick: (arr) => arr[Math.floor(next() * arr.length)],
    chance: (p) => next() < p,
    shuffle: (arr) => {
      const a2 = [...arr]
      for (let i = a2.length - 1; i > 0; i--) {
        const j = Math.floor(next() * (i + 1))
        ;[a2[i], a2[j]] = [a2[j], a2[i]]
      }
      return a2
    },
  }
}

// ── 색 (이름 → 옵션코드 두 글자 · 그림 색)
export const COLORS = {
  블랙: ['BK', '#262626'], 화이트: ['WH', '#f6f5f1'], 아이보리: ['IV', '#ece5d2'], 크림: ['CR', '#eee2c6'], 오트밀: ['OM', '#d8cbb2'],
  베이지: ['BE', '#cbb592'], 카멜: ['CM', '#ad8250'], 브라운: ['BR', '#664734'], 모카: ['MC', '#7b604f'], 카키: ['KH', '#6a6847'],
  올리브: ['OL', '#5a6037'], 그린: ['GN', '#3c5846'], 네이비: ['NV', '#242e47'], 블루: ['BL', '#3f62a0'], 스카이블루: ['SB', '#a7c1dd'],
  차콜: ['CH', '#3b3c40'], 그레이: ['GR', '#8e9094'], 멜란지: ['MG', '#b8b8b7'], 버건디: ['BG', '#6a2833'], 연청: ['LB', '#93adcb'],
  중청: ['MB', '#5a79a1'], 진청: ['DB', '#2c3f5e'], 흑청: ['BB', '#2b2f37'], 실버: ['SV', '#c3c5c8'], 레드: ['RD', '#a83a35'],
  머스타드: ['MS', '#c49a3c'], 라벤더: ['LV', '#b1a9cd'], 핑크: ['PK', '#dfb5b7'], 다크브라운: ['DK', '#3f2c22'], 탄: ['TN', '#a87b4f'],
}

const BASIC = ['블랙', '화이트', '멜란지', '네이비', '차콜', '아이보리', '베이지', '그레이']
const EARTH = ['블랙', '차콜', '네이비', '베이지', '카멜', '브라운', '카키', '올리브', '오트밀', '그레이', '아이보리', '모카']
const KNIT = ['아이보리', '오트밀', '베이지', '그레이', '차콜', '블랙', '네이비', '브라운', '버건디', '그린', '머스타드', '스카이블루', '라벤더']
const SHIRT = ['화이트', '스카이블루', '블루', '아이보리', '베이지', '블랙', '그레이', '카키', '네이비', '핑크']
const DENIM = ['연청', '중청', '진청', '흑청', '블랙']
const SHOE = ['블랙', '화이트', '브라운', '다크브라운', '베이지', '그레이', '탄', '네이비']
const LEATHER = ['블랙', '다크브라운', '브라운', '탄']

const TOP_SIZES = [['S', 'M', 'L', 'XL'], ['M', 'L', 'XL'], ['M', 'L', 'XL', '2XL']]
const PANT_SIZES = [['S', 'M', 'L', 'XL'], ['28', '30', '32', '34', '36'], ['M', 'L', 'XL']]
const SHOE_SIZES = [['250', '255', '260', '265', '270', '275', '280'], ['250', '260', '270', '280'], ['255', '260', '265', '270', '275', '280']]

// 원단 느낌: thick 0~3, sheer 0~2, stretch 0~2, lining 0~2, touch 0~2, 계절
const F = (thick, sheer, stretch, lining, touch, seasons) => ({ thick, sheer, stretch, lining, touch, seasons })

/**
 * 대분류 → 소분류 → 종류(noun) 목록. 종류마다 그림 모양·옵션·가격 범위·소재
 *   kind: [이름, 그림(shape, opt), 가격[최소,최대], 소재, 원단, 색 목록, 사이즈 목록 후보, 세탁]
 */
const CARE = {
  cotton: '30℃ 이하 찬물 단독 세탁 · 뒤집어서 세탁망 사용 · 건조기 사용 금지 (수축 우려)',
  wool: '드라이클리닝 권장 · 옷걸이에 걸어 그늘에 보관 · 보풀은 보풀제거기로 가볍게',
  poly: '30℃ 이하 중성세제 손세탁 또는 울코스 · 비틀어 짜지 말 것 · 그늘에 건조',
  denim: '첫 세탁은 뒤집어서 단독 찬물 세탁 (이염 주의) · 건조기 사용 금지',
  down: '전문 세탁 업체 드라이클리닝 권장 · 압축 보관 금지 · 가볍게 두드려 볼륨 회복',
  leather: '물기·열을 피하고 마른 천으로 닦기 · 전용 크림으로 관리 · 통풍이 잘 되는 곳에 보관',
  shoes: '젖었을 때 신문지를 넣어 그늘에 건조 · 직사광선·고온 피함 · 전용 클리너 사용',
  acc: '오염 부위만 중성세제로 가볍게 닦기 · 세탁기 사용 금지 · 그늘에 건조',
}

export const TREE = [
  {
    id: 4, code: 'OUTER', name: '아우터', sort: 1,
    subs: [
      {
        id: 41, code: 'OUTER-JK', name: '자켓·블레이저', prefix: 'JK', n: 14, sizes: [['M', 'L', 'XL'], ['S', 'M', 'L', 'XL']],
        adj: ['테일러드', '오버핏', '세미오버', '릴랙스', '헤비', '빈티지 워싱', '컴포트', '브러시드', '클래식', '언스트럭쳐드', '미니멀', '울혼방', '스탠다드', '투웨이'],
        kinds: [
          ['싱글 블레이저', { shape: 'jacket' }, [89000, 159000], '폴리에스터 65% 레이온 32% 스판덱스 3%', F(2, 0, 1, 2, 1, ['봄', '가을']), EARTH, CARE.wool],
          ['더블 블레이저', { shape: 'jacket', opt: { double: true } }, [99000, 169000], '울 30% 폴리에스터 70%', F(2, 0, 0, 2, 1, ['봄', '가을']), EARTH, CARE.wool],
          ['워크 자켓', { shape: 'workjacket' }, [79000, 129000], '면 100% (캔버스)', F(2, 0, 0, 1, 2, ['봄', '가을']), EARTH, CARE.cotton],
          ['트러커 자켓', { shape: 'workjacket', opt: { denim: true, pattern: 'denim' } }, [69000, 109000], '면 100% (12oz 데님)', F(2, 0, 0, 0, 2, ['봄', '가을']), DENIM, CARE.denim],
          ['코듀로이 셔츠자켓', { shape: 'workjacket', opt: { pattern: 'corduroy' } }, [69000, 99000], '면 100% (8웨일 코듀로이)', F(2, 0, 0, 0, 0, ['가을', '겨울']), EARTH, CARE.cotton],
          ['스웨이드 블루종', { shape: 'blouson' }, [119000, 189000], '폴리에스터 100% (인조 스웨이드)', F(2, 0, 1, 2, 0, ['가을']), ['브라운', '카멜', '블랙', '카키', '베이지'], CARE.poly],
          ['레더 자켓', { shape: 'blouson' }, [139000, 229000], '폴리우레탄 100% (비건 레더)', F(2, 0, 0, 2, 2, ['가을', '겨울']), LEATHER, CARE.leather],
        ],
      },
      {
        id: 42, code: 'OUTER-CT', name: '코트', prefix: 'CT', n: 10, sizes: [['M', 'L', 'XL'], ['S', 'M', 'L', 'XL']],
        adj: ['캐시미어 블렌드', '울 70%', '오버핏', '로브', '클래식', '미니멀', '헤링본', '멜톤', '핸드메이드', '하프'],
        kinds: [
          ['싱글 롱코트', { shape: 'coat' }, [149000, 259000], '울 70% 폴리에스터 30%', F(3, 0, 0, 2, 0, ['겨울']), EARTH, CARE.wool],
          ['더블 롱코트', { shape: 'coat', opt: { double: true } }, [159000, 279000], '울 70% 나일론 30%', F(3, 0, 0, 2, 0, ['겨울']), EARTH, CARE.wool],
          ['발마칸 코트', { shape: 'coat', opt: { hidden: true } }, [139000, 239000], '울 60% 폴리에스터 40%', F(3, 0, 0, 2, 0, ['가을', '겨울']), EARTH, CARE.wool],
          ['벨티드 코트', { shape: 'coat', opt: { belt: true } }, [149000, 249000], '울 50% 폴리에스터 50%', F(2, 0, 0, 2, 0, ['가을', '겨울']), EARTH, CARE.wool],
          ['헤링본 코트', { shape: 'coat', opt: { pattern: 'herringbone' } }, [159000, 259000], '울 80% 나일론 20% (헤링본)', F(3, 0, 0, 2, 1, ['겨울']), ['그레이', '차콜', '베이지', '브라운'], CARE.wool],
        ],
      },
      {
        id: 43, code: 'OUTER-PD', name: '패딩·점퍼', prefix: 'PD', n: 14, sizes: [['M', 'L', 'XL'], ['M', 'L', 'XL', '2XL']],
        adj: ['구스다운', '덕다운', '경량', '헤비', '오버핏', '글로시', '매트', '크롭', '2레이어', '퀼팅', '리버시블', '보아'],
        kinds: [
          ['숏패딩', { shape: 'padding' }, [129000, 239000], '겉감 나일론 100% / 충전재 덕다운 80% 깃털 20%', F(3, 0, 0, 2, 0, ['겨울']), ['블랙', '아이보리', '네이비', '카키', '베이지', '차콜', '브라운'], CARE.down],
          ['후드 패딩', { shape: 'padding', opt: { hood: true } }, [149000, 259000], '겉감 나일론 100% / 충전재 구스다운 90% 깃털 10%', F(3, 0, 0, 2, 0, ['겨울']), ['블랙', '아이보리', '네이비', '카키', '그레이'], CARE.down],
          ['글로시 패딩', { shape: 'padding', opt: { glossy: true } }, [139000, 229000], '겉감 폴리에스터 100% / 충전재 웰론', F(3, 0, 0, 2, 2, ['겨울']), ['블랙', '실버', '네이비', '카키', '크림'], CARE.down],
          ['MA-1 항공점퍼', { shape: 'blouson', opt: { patch: true } }, [79000, 129000], '나일론 100% / 충전재 폴리에스터', F(2, 0, 0, 2, 2, ['가을', '겨울']), ['블랙', '카키', '네이비', '올리브'], CARE.poly],
          ['바시티 점퍼', { shape: 'blouson', opt: { letter: 'P' } }, [99000, 159000], '울 50% 폴리에스터 50%', F(2, 0, 0, 2, 1, ['가을', '겨울']), ['네이비', '블랙', '버건디', '그린', '그레이'], CARE.wool],
          ['플리스 점퍼', { shape: 'zipup', opt: { pattern: 'fleece' } }, [59000, 99000], '폴리에스터 100% (양면 플리스)', F(2, 0, 1, 0, 0, ['가을', '겨울']), ['아이보리', '오트밀', '차콜', '브라운', '블랙'], CARE.poly],
        ],
      },
      {
        id: 44, code: 'OUTER-CD', name: '가디건·집업', prefix: 'CD', n: 12, sizes: [['M', 'L', 'XL'], ['FREE'], ['S', 'M', 'L', 'XL']],
        adj: ['램스울', '케이블', '와플', '모헤어 터치', '루즈핏', '크롭', '도톰', '소프트', '베이직', '투웨이', '브러시드', '하찌'],
        kinds: [
          ['라운드 가디건', { shape: 'cardigan', opt: { pattern: 'knit' } }, [49000, 89000], '아크릴 60% 울 20% 나일론 20%', F(1, 1, 2, 0, 0, ['봄', '가을']), KNIT, CARE.wool],
          ['포켓 가디건', { shape: 'cardigan', opt: { pattern: 'knit', pocket: true } }, [55000, 95000], '울 30% 아크릴 50% 나일론 20%', F(2, 0, 2, 0, 0, ['가을', '겨울']), KNIT, CARE.wool],
          ['후드 집업', { shape: 'zipup', opt: { hood: true } }, [45000, 79000], '면 80% 폴리에스터 20% (기모)', F(2, 0, 1, 0, 0, ['봄', '가을', '겨울']), BASIC, CARE.cotton],
          ['스웨트 집업', { shape: 'zipup' }, [42000, 69000], '면 100% (쭈리)', F(1, 0, 1, 0, 0, ['봄', '가을']), BASIC, CARE.cotton],
          ['니트 집업', { shape: 'zipup', opt: { pattern: 'knit' } }, [59000, 99000], '울 40% 아크릴 60%', F(2, 0, 2, 0, 0, ['가을', '겨울']), KNIT, CARE.wool],
        ],
      },
    ],
  },
  {
    id: 1, code: 'TOP', name: '상의', sort: 2,
    subs: [
      {
        id: 11, code: 'TOP-TS', name: '티셔츠', prefix: 'TS', n: 14, sizes: TOP_SIZES,
        adj: ['헤비 코튼', '20수', '30수', '수피마', '피그먼트', '와플', '슬럽', '머슬핏', '루즈핏', '데일리', '기모', '빈티지', '실켓', '오가닉'],
        kinds: [
          ['오버핏 반팔티', { shape: 'tee' }, [19000, 39000], '면 100% (20수 싱글)', F(1, 1, 1, 0, 0, ['봄', '여름']), BASIC, CARE.cotton],
          ['포켓 반팔티', { shape: 'tee', opt: { pocket: true } }, [19000, 35000], '면 100%', F(1, 1, 1, 0, 0, ['여름']), BASIC, CARE.cotton],
          ['레터링 반팔티', { shape: 'tee', opt: { print: 'DAILY' } }, [24000, 39000], '면 100% (실크 프린팅)', F(1, 1, 1, 0, 0, ['여름']), BASIC, CARE.cotton],
          ['긴팔티', { shape: 'long' }, [19000, 39000], '면 100%', F(1, 0, 1, 0, 0, ['봄', '가을']), BASIC, CARE.cotton],
          ['헨리넥 티셔츠', { shape: 'long', opt: { neck: 'henley' } }, [25000, 42000], '면 95% 스판덱스 5%', F(1, 0, 2, 0, 0, ['봄', '가을']), BASIC, CARE.cotton],
          ['스트라이프 긴팔티', { shape: 'long', opt: { pattern: 'stripe' } }, [25000, 45000], '면 100%', F(1, 0, 1, 0, 0, ['봄', '가을']), ['화이트', '아이보리', '네이비', '블랙'], CARE.cotton],
          ['터틀넥 티셔츠', { shape: 'long', opt: { neck: 'turtle' } }, [22000, 39000], '면 60% 모달 35% 스판덱스 5%', F(1, 0, 2, 0, 0, ['가을', '겨울']), BASIC, CARE.cotton],
        ],
      },
      {
        id: 12, code: 'TOP-SH', name: '셔츠', prefix: 'SH', n: 12, sizes: [['M', 'L', 'XL'], ['S', 'M', 'L', 'XL'], ['FREE']],
        adj: ['오버핏', '레귤러핏', '벌룬핏', '세미오버', '워싱', '브러시드', '클래식', '투포켓', '버튼다운', '데일리', '빅', '스탠다드'],
        kinds: [
          ['옥스포드 셔츠', { shape: 'shirt' }, [35000, 59000], '면 100% (옥스포드)', F(1, 1, 0, 0, 2, ['봄', '가을']), SHIRT, CARE.cotton],
          ['체크 셔츠', { shape: 'shirt', opt: { pattern: 'check' } }, [39000, 64000], '면 100% (플란넬)', F(1, 0, 0, 0, 0, ['가을', '겨울']), ['레드', '네이비', '그린', '베이지', '그레이', '브라운'], CARE.cotton],
          ['스트라이프 셔츠', { shape: 'shirt', opt: { pattern: 'stripe' } }, [35000, 55000], '면 100% (브로드)', F(0, 1, 0, 0, 1, ['봄', '여름']), ['화이트', '스카이블루', '아이보리'], CARE.cotton],
          ['린넨 셔츠', { shape: 'shirt' }, [39000, 62000], '린넨 55% 면 45%', F(0, 2, 0, 0, 2, ['여름']), ['화이트', '아이보리', '베이지', '스카이블루', '카키', '블랙'], CARE.cotton],
          ['데님 셔츠', { shape: 'shirt', opt: { denim: true, pattern: 'denim', twoPocket: true } }, [45000, 69000], '면 100% (8oz 데님)', F(1, 0, 0, 0, 2, ['봄', '가을']), ['연청', '중청', '진청'], CARE.denim],
          ['코듀로이 셔츠', { shape: 'shirt', opt: { pattern: 'corduroy', twoPocket: true } }, [45000, 69000], '면 100% (14웨일 코듀로이)', F(2, 0, 0, 0, 0, ['가을', '겨울']), EARTH, CARE.cotton],
        ],
      },
      {
        id: 13, code: 'TOP-KN', name: '니트', prefix: 'KN', n: 12, sizes: [['M', 'L', 'XL'], ['FREE'], ['S', 'M', 'L', 'XL']],
        adj: ['램스울', '울 50%', '소프트', '헤비', '루즈핏', '크롭', '모헤어 터치', '캐시미어 블렌드', '드롭숄더', '와이드 립', '데일리', '하찌'],
        kinds: [
          ['라운드 니트', { shape: 'knit', opt: { pattern: 'knit' } }, [39000, 79000], '아크릴 50% 울 30% 나일론 20%', F(2, 0, 2, 0, 0, ['가을', '겨울']), KNIT, CARE.wool],
          ['브이넥 니트', { shape: 'knit', opt: { pattern: 'knit', neck: 'v' } }, [39000, 75000], '울 50% 아크릴 50%', F(1, 0, 2, 0, 0, ['가을', '겨울']), KNIT, CARE.wool],
          ['터틀넥 니트', { shape: 'knit', opt: { pattern: 'knit', neck: 'turtle' } }, [42000, 79000], '울 30% 아크릴 70%', F(2, 0, 2, 0, 0, ['겨울']), KNIT, CARE.wool],
          ['케이블 니트', { shape: 'knit', opt: { pattern: 'knit', cable: true } }, [49000, 89000], '울 60% 나일론 40%', F(3, 0, 1, 0, 2, ['겨울']), KNIT, CARE.wool],
          ['하프집업 니트', { shape: 'knit', opt: { pattern: 'knit', halfzip: true } }, [49000, 85000], '울 40% 아크릴 60%', F(2, 0, 2, 0, 1, ['가을', '겨울']), KNIT, CARE.wool],
        ],
      },
      {
        id: 14, code: 'TOP-SW', name: '맨투맨·후드', prefix: 'SW', n: 12, sizes: TOP_SIZES,
        adj: ['헤비 기모', '쭈리', '피그먼트', '오버핏', '빈티지', '베이직', '투톤', '루즈핏', '특양면', '와플', '스티치', '데일리'],
        kinds: [
          ['맨투맨', { shape: 'sweat' }, [29000, 55000], '면 80% 폴리에스터 20% (기모)', F(2, 0, 1, 0, 0, ['봄', '가을', '겨울']), BASIC, CARE.cotton],
          ['레터링 맨투맨', { shape: 'sweat', opt: { print: 'PORTFOLIO' } }, [35000, 59000], '면 100% (쭈리)', F(2, 0, 1, 0, 0, ['봄', '가을']), BASIC, CARE.cotton],
          ['후드티', { shape: 'hoodie' }, [35000, 65000], '면 80% 폴리에스터 20% (기모)', F(2, 0, 1, 0, 0, ['가을', '겨울']), BASIC, CARE.cotton],
          ['로고 후드티', { shape: 'hoodie', opt: { print: 'PF.' } }, [39000, 69000], '면 100% (헤비 쭈리)', F(3, 0, 1, 0, 0, ['가을', '겨울']), BASIC, CARE.cotton],
          ['하프집업 맨투맨', { shape: 'sweat', opt: { halfzip: true } }, [39000, 62000], '면 70% 폴리에스터 30%', F(2, 0, 1, 0, 0, ['봄', '가을']), BASIC, CARE.cotton],
        ],
      },
    ],
  },
  {
    id: 2, code: 'BOTTOM', name: '하의', sort: 3,
    subs: [
      {
        id: 21, code: 'BOTTOM-PT', name: '팬츠', prefix: 'PT', n: 20, sizes: PANT_SIZES,
        adj: ['텐션', '울 혼방', '기모', '스트레이트', '테이퍼드', '와이드', '데일리', '사이드 밴딩', '핀턱', '링클프리', '하이웨스트', '컴포트', '세미'],
        kinds: [
          ['와이드 슬랙스', { shape: 'pants', opt: { cut: 'wide', crease: true } }, [35000, 59000], '폴리에스터 80% 레이온 17% 스판덱스 3%', F(1, 0, 1, 0, 1, ['봄', '가을']), EARTH, CARE.poly],
          ['원턱 슬랙스', { shape: 'pants', opt: { cut: 'slacks', crease: true, pleat: true } }, [39000, 62000], '폴리에스터 70% 레이온 25% 스판덱스 5%', F(1, 0, 1, 0, 1, ['봄', '가을']), EARTH, CARE.poly],
          ['밴딩 슬랙스', { shape: 'pants', opt: { cut: 'straight', crease: true, elastic: true } }, [32000, 52000], '폴리에스터 75% 레이온 20% 스판덱스 5%', F(1, 0, 2, 0, 0, ['봄', '가을']), EARTH, CARE.poly],
          ['치노 팬츠', { shape: 'pants', opt: { cut: 'straight' } }, [35000, 55000], '면 98% 스판덱스 2% (치노)', F(1, 0, 1, 0, 1, ['봄', '가을']), ['베이지', '카키', '네이비', '블랙', '아이보리', '올리브'], CARE.cotton],
          ['카고 팬츠', { shape: 'pants', opt: { cut: 'wide', cargo: true } }, [45000, 69000], '면 100% (립스탑)', F(2, 0, 0, 0, 2, ['봄', '가을']), ['카키', '블랙', '베이지', '올리브', '차콜'], CARE.cotton],
          ['코듀로이 팬츠', { shape: 'pants', opt: { cut: 'wide', pattern: 'corduroy' } }, [39000, 62000], '면 100% (8웨일 코듀로이)', F(2, 0, 0, 0, 0, ['가을', '겨울']), EARTH, CARE.cotton],
        ],
      },
      {
        id: 22, code: 'BOTTOM-DN', name: '데님', prefix: 'DN', n: 16, sizes: [['28', '30', '32', '34', '36'], ['S', 'M', 'L', 'XL'], ['28', '30', '32', '34']],
        adj: ['샌드워싱', '원워싱', '빈티지 워싱', '생지', '컷팅', '스톤워싱', '논페이드', '기모', '스판', '라이트', '헤비', '데일리'],
        kinds: [
          ['와이드 데님팬츠', { shape: 'pants', opt: { cut: 'wide', denim: true, pattern: 'denim' } }, [39000, 69000], '면 100% (13.5oz 데님)', F(2, 0, 0, 0, 2, ['봄', '가을', '겨울']), DENIM, CARE.denim],
          ['스트레이트 데님팬츠', { shape: 'pants', opt: { cut: 'straight', denim: true, pattern: 'denim' } }, [39000, 65000], '면 99% 스판덱스 1%', F(2, 0, 1, 0, 2, ['봄', '가을', '겨울']), DENIM, CARE.denim],
          ['세미부츠컷 데님팬츠', { shape: 'pants', opt: { cut: 'bootcut', denim: true, pattern: 'denim' } }, [39000, 69000], '면 98% 스판덱스 2%', F(2, 0, 1, 0, 2, ['봄', '가을']), DENIM, CARE.denim],
          ['테이퍼드 데님팬츠', { shape: 'pants', opt: { cut: 'tapered', denim: true, pattern: 'denim' } }, [39000, 62000], '면 98% 스판덱스 2%', F(2, 0, 1, 0, 2, ['봄', '가을']), DENIM, CARE.denim],
        ],
      },
      {
        id: 23, code: 'BOTTOM-TR', name: '트레이닝·조거', prefix: 'TR', n: 14, sizes: [['M', 'L', 'XL'], ['S', 'M', 'L', 'XL'], ['FREE']],
        adj: ['헤비 기모', '쭈리', '와이드', '투웨이', '더블 후리스', '캠퍼', '라인', '스트링', '릴렉스', '데일리', '나일론', '쿨링'],
        kinds: [
          ['조거 팬츠', { shape: 'pants', opt: { cut: 'jogger', elastic: true } }, [29000, 49000], '면 80% 폴리에스터 20% (기모)', F(2, 0, 2, 0, 0, ['가을', '겨울']), BASIC, CARE.cotton],
          ['트레이닝 팬츠', { shape: 'pants', opt: { cut: 'wide', elastic: true } }, [29000, 45000], '면 100% (쭈리)', F(1, 0, 2, 0, 0, ['봄', '가을']), BASIC, CARE.cotton],
          ['트랙 팬츠', { shape: 'pants', opt: { cut: 'straight', elastic: true, sideLine: '#f1efe8' } }, [35000, 55000], '폴리에스터 100% (저지)', F(1, 0, 2, 0, 2, ['봄', '가을']), ['블랙', '네이비', '그린', '버건디'], CARE.poly],
          ['나일론 팬츠', { shape: 'pants', opt: { cut: 'wide', elastic: true } }, [35000, 52000], '나일론 100% (발수)', F(0, 0, 1, 1, 2, ['봄', '여름', '가을']), ['블랙', '카키', '차콜', '베이지'], CARE.poly],
        ],
      },
    ],
  },
  {
    id: 5, code: 'SHOES', name: '신발', sort: 4,
    subs: [
      {
        id: 51, code: 'SHOES-SN', name: '스니커즈', prefix: 'SN', n: 20, sizes: SHOE_SIZES,
        adj: ['클래식', '미니멀', '데일리', '청키', '쿠션', '빈티지', '올화이트', '스웨이드', '레트로', '라이트', '소프트', '베이직'],
        kinds: [
          ['로우 스니커즈', { shape: 'sneaker' }, [49000, 89000], '겉감 소가죽 / 안감 합성피혁 / 밑창 고무', F(2, 0, 0, 2, 1, ['봄', '여름', '가을', '겨울']), SHOE, CARE.shoes],
          ['캔버스 스니커즈', { shape: 'sneaker', opt: { pattern: 'denim' } }, [39000, 59000], '겉감 면 캔버스 / 밑창 고무', F(1, 0, 0, 1, 2, ['봄', '여름', '가을']), ['블랙', '아이보리', '네이비', '베이지', '그레이'], CARE.shoes],
          ['하이탑 스니커즈', { shape: 'hightop' }, [49000, 79000], '겉감 면 캔버스 / 밑창 고무', F(1, 0, 0, 1, 2, ['봄', '가을']), ['블랙', '아이보리', '네이비', '그레이'], CARE.shoes],
          ['러닝화', { shape: 'runner' }, [69000, 119000], '겉감 메쉬·합성피혁 / 밑창 EVA·고무', F(1, 1, 1, 1, 0, ['봄', '여름', '가을']), ['그레이', '블랙', '화이트', '네이비', '베이지'], CARE.shoes],
          ['슬립온', { shape: 'slipon' }, [39000, 59000], '겉감 면 캔버스 / 밑창 고무', F(1, 0, 1, 1, 2, ['봄', '여름']), ['블랙', '아이보리', '베이지', '네이비'], CARE.shoes],
        ],
      },
      {
        id: 52, code: 'SHOES-DR', name: '구두·로퍼', prefix: 'DR', n: 16, sizes: SHOE_SIZES,
        adj: ['클래식', '청키', '소프트 레더', '스웨이드', '글로시', '라운드토', '쿠션', '핸드메이드', '미니멀', '이탈리안', '데일리', '경량'],
        kinds: [
          ['페니 로퍼', { shape: 'loafer' }, [59000, 109000], '겉감 소가죽 / 안감 돈피 / 밑창 고무', F(2, 0, 0, 2, 2, ['봄', '가을', '겨울']), LEATHER, CARE.leather],
          ['테슬 로퍼', { shape: 'loafer', opt: { tassel: true } }, [62000, 115000], '겉감 소가죽 / 안감 돈피 / 밑창 고무', F(2, 0, 0, 2, 2, ['봄', '가을']), LEATHER, CARE.leather],
          ['더비 슈즈', { shape: 'derby' }, [59000, 119000], '겉감 소가죽 / 안감 돈피 / 밑창 고무', F(2, 0, 0, 2, 2, ['봄', '가을', '겨울']), LEATHER, CARE.leather],
          ['몽크 스트랩', { shape: 'derby', opt: { strap: true } }, [69000, 129000], '겉감 소가죽 / 안감 돈피 / 밑창 고무', F(2, 0, 0, 2, 2, ['봄', '가을']), LEATHER, CARE.leather],
        ],
      },
      {
        id: 53, code: 'SHOES-BT', name: '부츠', prefix: 'BT', n: 14, sizes: SHOE_SIZES,
        adj: ['청키', '레더', '스웨이드', '미들', '클래식', '트랙솔', '쿠션', '방수', '빈티지', '미니멀', '경량', '데일리'],
        kinds: [
          ['첼시 부츠', { shape: 'chelsea' }, [79000, 149000], '겉감 소가죽 / 안감 합성피혁 / 밑창 고무', F(2, 0, 1, 2, 2, ['가을', '겨울']), LEATHER, CARE.leather],
          ['트랙솔 첼시부츠', { shape: 'chelsea', opt: { chunky: true } }, [89000, 159000], '겉감 소가죽 / 밑창 TPR', F(3, 0, 1, 2, 2, ['가을', '겨울']), ['블랙', '다크브라운'], CARE.leather],
          ['워커 부츠', { shape: 'worker', opt: { chunky: true } }, [89000, 159000], '겉감 소가죽 / 안감 합성피혁 / 밑창 고무', F(3, 0, 0, 2, 2, ['가을', '겨울']), LEATHER, CARE.leather],
          ['사이드집 부츠', { shape: 'worker', opt: { side: true } }, [89000, 149000], '겉감 소가죽 / 밑창 고무', F(3, 0, 0, 2, 2, ['겨울']), LEATHER, CARE.leather],
        ],
      },
    ],
  },
  {
    id: 3, code: 'ACC', name: '잡화', sort: 5,
    subs: [
      {
        id: 31, code: 'ACC-SC', name: '양말·모자', prefix: 'HT', n: 18, sizes: [['FREE']],
        adj: ['워싱', '코튼', '울', '데일리', '레터링', '자수', '무지', '골지', '캠프', '베이직', '빈티지', '소프트'],
        kinds: [
          ['볼캡', { shape: 'cap' }, [19000, 35000], '면 100%', F(1, 0, 0, 0, 1, ['봄', '여름', '가을', '겨울']), ['블랙', '네이비', '베이지', '아이보리', '카키', '차콜', '브라운'], CARE.acc],
          ['비니', { shape: 'beanie', opt: { pattern: 'knit' } }, [15000, 29000], '아크릴 100%', F(2, 0, 2, 0, 0, ['가을', '겨울']), KNIT, CARE.wool],
          ['버킷햇', { shape: 'bucket' }, [22000, 39000], '면 100% (워싱 트윌)', F(1, 0, 0, 0, 2, ['봄', '여름', '가을']), ['블랙', '베이지', '카키', '네이비', '아이보리'], CARE.acc],
          ['양말 3팩', { shape: 'socks', opt: { line: '#2b3a5c' } }, [9900, 15900], '면 80% 폴리에스터 18% 스판덱스 2%', F(1, 0, 2, 0, 0, ['봄', '여름', '가을', '겨울']), ['화이트', '블랙', '그레이', '아이보리'], CARE.cotton],
          ['장목 양말', { shape: 'socks' }, [4900, 8900], '면 75% 나일론 23% 스판덱스 2%', F(1, 0, 2, 0, 0, ['봄', '여름', '가을', '겨울']), ['블랙', '화이트', '멜란지', '베이지', '차콜', '네이비'], CARE.cotton],
        ],
      },
      {
        id: 32, code: 'ACC-BG', name: '가방', prefix: 'BG', n: 16, sizes: [['FREE']],
        adj: ['캔버스', '나일론', '레더', '미니멀', '데일리', '투웨이', '멀티포켓', '빅', '미니', '왁스드', '경량', '스퀘어'],
        kinds: [
          ['토트백', { shape: 'tote' }, [29000, 69000], '면 100% (20수 캔버스)', F(2, 0, 0, 1, 2, ['봄', '여름', '가을', '겨울']), ['아이보리', '블랙', '베이지', '네이비', '카키'], CARE.acc],
          ['로고 에코백', { shape: 'tote', opt: { print: 'PF.' } }, [19000, 32000], '면 100% (10수 캔버스)', F(2, 0, 0, 0, 2, ['봄', '여름', '가을', '겨울']), ['아이보리', '블랙', '오트밀'], CARE.acc],
          ['백팩', { shape: 'backpack' }, [49000, 99000], '나일론 100% (코듀라)', F(2, 0, 0, 2, 2, ['봄', '여름', '가을', '겨울']), ['블랙', '네이비', '차콜', '카키', '베이지'], CARE.acc],
          ['크로스백', { shape: 'cross' }, [35000, 79000], '나일론 100%', F(1, 0, 0, 2, 2, ['봄', '여름', '가을', '겨울']), ['블랙', '네이비', '카키', '그레이', '브라운'], CARE.acc],
        ],
      },
      {
        id: 33, code: 'ACC-ETC', name: '벨트·머플러', prefix: 'AC', n: 16, sizes: [['FREE']],
        adj: ['소가죽', '클래식', '미니멀', '캐시미어 터치', '울', '램스울', '빈티지', '데일리', '리버시블', '베이직', '소프트', '스퀘어'],
        kinds: [
          ['레더 벨트', { shape: 'belt' }, [25000, 59000], '소가죽 100% / 버클 아연합금', F(1, 0, 0, 0, 2, ['봄', '여름', '가을', '겨울']), LEATHER, CARE.leather],
          ['웨빙 벨트', { shape: 'belt', opt: { buckle: '#2b2b2b', pattern: 'denim' } }, [15000, 29000], '폴리에스터 100% (웨빙)', F(1, 0, 0, 0, 2, ['봄', '여름', '가을']), ['블랙', '카키', '네이비', '베이지'], CARE.acc],
          ['머플러', { shape: 'muffler', opt: { pattern: 'knit' } }, [25000, 49000], '아크릴 70% 울 30%', F(2, 0, 1, 0, 0, ['겨울']), KNIT, CARE.wool],
          ['체크 머플러', { shape: 'muffler', opt: { pattern: 'check' } }, [29000, 55000], '울 50% 아크릴 50%', F(2, 0, 1, 0, 0, ['겨울']), ['베이지', '그레이', '레드', '네이비', '카멜', '그린'], CARE.wool],
        ],
      },
    ],
  },
]

const BADGES = ['[자체제작] ', '[당일출고] ', '[기획] ', '[프리미엄] ', '[MD추천] ']
const SUMMARIES = {
  common: ['🚚 오후 2시 전 주문 시 당일 출고', '한 사이즈 크게 입는 걸 추천해요', '정사이즈로 편하게 입기 좋아요', '먼저 담는 사람이 임자! 재고 소진 임박', '누적 판매 1만 장 돌파 🔥', '리뷰가 증명하는 스테디셀러', '이번 시즌 새로 나온 컬러 추가', 'MD가 직접 입어 보고 고른 상품', '가격 대비 퀄리티 최고', '어떤 코디에도 잘 어울리는 기본템'],
  OUTER: ['찬 바람 막아 주는 든든한 아우터', '가볍지만 따뜻한 데일리 아우터', '한 벌로 완성되는 겨울 코디'],
  TOP: ['혼자 입어도 레이어드해도 좋아요', '세탁해도 목이 늘어나지 않는 탄탄한 원단', '드롭숄더로 자연스러운 오버핏'],
  BOTTOM: ['다리가 길어 보이는 핏', '허리 밴딩으로 하루 종일 편하게', '구김이 적어 관리가 쉬워요'],
  SHOES: ['하루 종일 걸어도 편한 쿠션', '깔끔한 디자인으로 어디에나 매치', '정사이즈 추천 (발볼 넓으면 반 사이즈 업)'],
  ACC: ['코디의 완성은 소품', '선물하기 좋은 데일리 아이템', '가볍게 툭 걸치기 좋은 포인트'],
}
const POINTS = {
  OUTER: ['어깨선이 자연스럽게 떨어지는 패턴으로 체형에 상관없이 편안한 실루엣을 만듭니다.', '안쪽에 숨은 포켓을 더해 지갑·휴대폰을 넣어도 앞판이 처지지 않아요.', '단추와 지퍼는 내구성이 좋은 부자재만 골라 오래 입을 수 있습니다.', '니트·후드티 위에 레이어드해도 답답하지 않도록 품과 암홀을 넉넉하게 잡았어요.'],
  TOP: ['목둘레 시보리를 두 번 박음질해 세탁 후에도 늘어나지 않습니다.', '어깨선을 살짝 내린 드롭숄더 패턴으로 자연스러운 핏을 만듭니다.', '피부에 닿는 면이 부드럽도록 원사부터 직접 골랐어요.', '단독으로도, 아우터 안 이너로도 활용도가 높은 기본 디자인입니다.'],
  BOTTOM: ['허리 안쪽 밴딩으로 앉았다 일어날 때도 편안합니다.', '허벅지는 여유 있고 밑단으로 갈수록 떨어지는 핏으로 다리가 길어 보여요.', '구김이 잘 생기지 않는 원단이라 출근·여행 모두 편하게 입을 수 있습니다.', '뒷주머니 위치를 살짝 올려 뒷모습까지 깔끔합니다.'],
  SHOES: ['쿠션 인솔을 넣어 오래 걸어도 발바닥이 편합니다.', '앞코를 너무 뾰족하지 않게 잡아 캐주얼·포멀 모두 어울려요.', '밑창은 미끄럼 방지 고무를 사용해 비 오는 날에도 안전합니다.', '발볼이 넓은 한국인 발 모양에 맞춘 라스트를 사용했습니다.'],
  ACC: ['데일리로 쓰기 좋은 무게와 크기로 만들었습니다.', '마감 부분을 한 번 더 박음질해 오래 써도 풀리지 않아요.', '어떤 옷에도 튀지 않는 차분한 색감으로 골랐습니다.', '선물용 포장이 가능한 상자에 담아 보내 드려요.'],
}

const pricey = (r, lo, hi) => {
  const v = lo + (hi - lo) * r.next()
  const k = Math.round(v / 1000) * 1000
  return r.chance(0.3) ? k - 100 : k   // 39,900 처럼 끝이 900인 가격도 섞음
}

// ── 실측 (사이즈마다 단계적으로 커짐)
const TOP_STEP = { S: -1, M: 0, L: 1, XL: 2, '2XL': 3, FREE: 1 }
const PANT_STEP = { S: -1, M: 0, L: 1, XL: 2, '28': -1, '30': 0, '32': 1, '34': 2, '36': 3, FREE: 1 }
function sizeSpec(shape, opt, size) {
  const tops = ['tee', 'long', 'sweat', 'hoodie', 'knit', 'cardigan', 'zipup', 'shirt', 'jacket', 'workjacket', 'blouson', 'coat', 'padding']
  if (tops.includes(shape)) {
    const k = TOP_STEP[size] ?? 0
    const base = { tee: [70, 56, 52, 22], long: [70, 56, 52, 60], sweat: [69, 60, 56, 58], hoodie: [71, 62, 58, 58], knit: [68, 58, 54, 58], cardigan: [70, 59, 55, 59], zipup: [70, 60, 56, 60], shirt: [76, 60, 53, 61], jacket: [74, 60, 49, 61], workjacket: [72, 61, 52, 61], blouson: [68, 62, 54, 62], coat: [108, 62, 51, 62], padding: [70, 66, 58, 63] }[shape]
    return { TOTAL_LENGTH: base[0] + k * 2, CHEST: base[1] + k * 2.5, SHOULDER: base[2] + k * 2, SLEEVE: base[3] + k * 1 }
  }
  if (shape === 'pants') {
    const k = PANT_STEP[size] ?? 0
    const cut = opt.cut ?? 'slacks'
    const thigh = { wide: 35, slacks: 32, straight: 31, bootcut: 31, tapered: 30, jogger: 32 }[cut]
    const hem = { wide: 27, slacks: 22, straight: 21, bootcut: 24, tapered: 17, jogger: 13 }[cut]
    return { TOTAL_LENGTH: 102 + k * 1, WAIST: (opt.elastic ? 36 : 39) + k * 2.5, THIGH: thigh + k * 1, RISE: 30 + k * 0.5, HEM: hem + k * 0.5 }
  }
  return null
}

/** 상품 250개 */
export function buildCatalog() {
  const r = rng(20261208)
  const products = []
  let pid = 1001
  const now = new Date('2026-12-08T10:00:00+09:00')
  for (const top of TREE) {
    for (const sub of top.subs) {
      // 이름 조합(형용사 × 종류) 중 겹치지 않게 n개
      const combos = r.shuffle(sub.kinds.flatMap((k) => sub.adj.map((a) => [a, k])))
      // 종류가 고루 나오도록: 종류별로 돌아가며 뽑음
      const byKind = sub.kinds.map((k) => combos.filter((c) => c[1] === k))
      const chosen = []
      for (let i = 0; chosen.length < sub.n; i++) {
        const list = byKind[i % byKind.length]
        if (list.length) chosen.push(list.shift())
      }
      chosen.forEach(([adj, kind], idx) => {
        const [noun, item, [lo, hi], material, fabric, palette, care] = kind
        const code = `${sub.prefix}${String(2001 + idx).padStart(4, '0')}`
        const badge = r.chance(0.22) ? r.pick(BADGES) : ''
        const baseName = `${adj} ${noun}`
        const nColors = Math.min(palette.length, r.int(2, 6))
        const colorNames = r.shuffle(palette).slice(0, nColors)
        const sizes = r.pick(sub.sizes)
        const sale = pricey(r, lo, hi)
        const discounted = r.chance(0.42)
        const original = discounted ? Math.round((sale / (1 - r.int(5, 35) / 100)) / 1000) * 1000 : sale
        const createdDays = r.int(0, 150)
        const created = new Date(now.getTime() - createdDays * 86400000 - r.int(0, 86399) * 1000)
        const isApparel = !['SHOES', 'ACC'].includes(top.code)
        const isShoe = top.code === 'SHOES'
        const summaryPool = [...SUMMARIES.common, ...SUMMARIES[top.code]]
        const madeIn = isShoe ? r.pick(['대한민국', '대한민국', '중국', '베트남']) : r.pick(['대한민국', '대한민국', '중국', '베트남'])
        const self = badge === '[자체제작] ' || madeIn === '대한민국'
        // 옵션: 색 × 사이즈. 품절·재고 적음·출고 지연이 조금씩 섞임
        const options = []
        let seq = 1
        for (const cn of colorNames) {
          for (const sz of sizes) {
            const roll = r.next()
            const stock = roll < 0.07 ? 0 : roll < 0.17 ? r.int(1, 9) : r.int(12, 90)
            options.push({
              seq, code: `${code}-${COLORS[cn][0]}-${sz}`, color: cn, size: sz,
              status: stock === 0 ? '품절' : '판매중', sort: seq,
              add: ['2XL', '36'].includes(sz) ? 2000 : 0,
              cost: Math.round((sale * (0.32 + r.next() * 0.12)) / 100) * 100,
              stock, safety: isShoe ? 2 : 5,
              delay: stock > 0 && r.chance(0.012) ? r.int(5, 14) : null,
            })
            seq++
          }
        }
        const p = {
          id: pid++, code, catId: sub.id, top: top.code, sub: sub.name,
          name: badge + baseName, baseName, item, noun,
          summary: r.pick(summaryPool),
          original, sale, freeShip: sale >= 70000 || r.chance(0.12) ? 'Y' : 'N',
          material, madeIn, manufacturer: self ? '아워브랜드(자체제작)' : '아워브랜드 협력사',
          madeYm: `2026-${String(Math.max(1, Math.min(11, 11 - Math.floor(createdDays / 30) - r.int(0, 1)))).padStart(2, '0')}`,
          care, season: fabric.seasons.includes('겨울') || fabric.seasons.includes('가을') ? '26FW' : '26SS',
          fabric, created, options,
          colors: colorNames.map((n) => ({ name: n, key: COLORS[n][0].toLowerCase(), hex: COLORS[n][1] })),
          model: isApparel
            ? { h: r.int(178, 186), w: r.int(64, 74), top: r.pick(['L', 'L', 'XL']), bottom: r.pick(['30', '31', '32']), wear: sizes.includes('FREE') ? 'FREE' : sizes.includes('L') ? 'L' : sizes[Math.floor(sizes.length / 2)] }
            : isShoe ? { shoe: 270, wear: sizes.includes('270') ? '270' : sizes[Math.floor(sizes.length / 2)] } : null,
          kicker: `PORTFOLIO · ${top.code} · ${fabric.seasons.includes('겨울') || fabric.seasons.includes('가을') ? '26 F/W' : '26 S/S'}`,
          tagline: r.pick(SUMMARIES[top.code]),
          points: r.shuffle(POINTS[top.code]).slice(0, 3),
          specs: [],
        }
        for (const sz of sizes) {
          const sp = sizeSpec(item.shape, item.opt ?? {}, sz)
          if (sp) p.specs.push({ size: sz, ...sp })
        }
        products.push(p)
      })
    }
  }
  // 품절 상품 몇 개 (옵션은 남겨 두고 상품만 품절)
  for (const i of [7, 63, 121, 188, 240]) products[i].soldOut = true
  // 함께 코디하기 좋은 상품: 다른 대분류에서 4개 + 같은 소분류에서 비슷한 상품 4개
  const byTop = Object.groupBy(products, (p) => p.top)
  const byCat = Object.groupBy(products, (p) => p.catId)
  const pair = { OUTER: ['TOP', 'BOTTOM', 'SHOES', 'ACC'], TOP: ['OUTER', 'BOTTOM', 'SHOES', 'ACC'], BOTTOM: ['TOP', 'OUTER', 'SHOES', 'ACC'], SHOES: ['BOTTOM', 'TOP', 'OUTER', 'ACC'], ACC: ['TOP', 'OUTER', 'BOTTOM', 'SHOES'] }
  for (const p of products) {
    p.related = pair[p.top].map((t) => ({ id: r.pick(byTop[t]).id, type: '코디상품' }))
    const same = r.shuffle(byCat[p.catId].filter((q) => q.id !== p.id)).slice(0, 4)
    p.related.push(...same.map((q) => ({ id: q.id, type: '비슷한상품' })))
  }
  return products
}

/** 상세 설명 글 (PRODUCT_DESC) */
export function describe(p) {
  const lines = [
    `${p.baseName}`,
    '',
    p.tagline,
    '',
    ...p.points.map((t, i) => `POINT ${i + 1}. ${t}`),
    '',
    `소재: ${p.material}`,
    `색상: ${p.colors.map((c) => c.name).join(' · ')}`,
  ]
  return lines.join('\n')
}
