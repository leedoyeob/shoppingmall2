"""학습 문장 만들기 → data/train.tsv(1차)·train2.tsv, data/valid.txt(1차, 그대로 둠)·valid2.txt (채점문장과 같은 형식)
   python make_data.py
   - 스타일·핏 표현을 학습용/검증용으로 먼저 가른 뒤 문장을 만듦 → 검증에는 학습 때 못 본 표현만 나옴
   - 채점문장.txt는 읽지 않음. 난수 씨앗을 고정해 늘 같은 문장이 나옴
   라벨 기준: 데이트·소개팅·남친룩 = 미니멀 / 출근·면접·경조사 = 포멀 / 아메카지·워크웨어·밀리터리 = 빈티지
              스타일을 말하지 않았거나 "말고"로 빼기만 했으면 모름"""
import random
import re
from pathlib import Path

from expressions import MORE, MORE_FIT, PLACE, VIBE

HERE = Path(__file__).parent
R = random.Random(20261224)

STYLE = {
    '미니멀': '깔끔한|심플한|군더더기 없는|로고 없는|장식 없이 단순한|차분한 느낌의|소개팅 나갈 때 입을|데이트할 때 입을|남친룩으로 입을|어디에나 잘 어울리는|유행 안 타는|오래 입을 수 있는 기본|정갈한|올드머니 느낌의|무늬 없는|꾸민 듯 안 꾸민 듯한|절제된 느낌의|담백한|세련된|단색으로 깨끗한|도시적인|수수한|화려하지 않은|은은하게 고급스러운|미니멀한|잔잔한 느낌의|모노톤으로 맞추기 좋은|북유럽 감성의|단정해 보이는|여자친구가 좋아할 만한 깔끔한',
    '캐주얼': '편하게 막 입을|주말에 입기 좋은|동네 마실 갈 때 입을|학교 갈 때 입을|대학생이 입을 만한|매일 입기 좋은|집 앞 나갈 때 걸칠|카페 갈 때 입을|친구 만날 때 입을|여행 갈 때 입을|놀러 갈 때 입을|소풍 갈 때 입을|장 보러 갈 때 입을|자주 손이 가는|부담 없이 입을|수업 들을 때 입을|도서관 갈 때 입을|영화 보러 갈 때 입을|일상용으로 입을|교복처럼 매일 입을|새내기가 입을|산책할 때 입을|애들이랑 놀아 줄 때 입을|쉬는 날 입을|데일리로 입을|캐주얼한|놀이공원 갈 때 입을|막 굴려도 되는|엠티 갈 때 입을|편안한 평상시용',
    '포멀': '하객룩으로 입을|결혼식 갈 때 입을|면접 볼 때 입을|출근할 때 입을|회사에서 입을|거래처 미팅 때 입을|발표하는 날 입을|상견례 자리에 입을|장례식 갈 때 입을|조문 갈 때 입을|졸업식 때 입을|격식 있는 자리에 입을|첫 출근 날 입을|돌잔치 갈 때 입을|시상식 때 입을|정장 느낌의|사무실에서 입을|임원 회의 때 입을|증명사진 찍을 때 입을|예의 갖춰야 하는 자리에 입을|비즈니스 미팅에 입을|신입사원이 입을|호텔 식사 자리에 입을|포멀한|점잖은|신사 같은 느낌의|양복이랑 맞출|프레젠테이션 할 때 입을|교수님 뵐 때 입을|공식 행사에 입을',
    '스트릿': '힙한|스트릿 느낌의|래퍼 같은|홍대 갈 때 입을|성수동 느낌의|클럽 갈 때 입을|페스티벌 갈 때 입을|스케이트보드 탈 때 어울리는|그래피티 느낌의|개성 강한|유니크한|눈에 확 튀는|요즘 애들이 입는|인싸 느낌의|간지나는|그래픽 크게 들어간|콘서트 갈 때 입을|댄서 같은|고프코어 느낌의|테크웨어 느낌의|존재감 있는|로고 크게 박힌|남들이 안 입는|엠지스러운|아이돌 연습생 같은|버스킹할 때 입을|반항적인 느낌의|크루끼리 맞춰 입을|디제이 같은|트렌디하고 과감한',
    '빈티지': '레트로한|구제샵에서 산 것 같은|90년대 느낌의|오래 입은 듯한|물 빠진 느낌의|낡은 느낌의|워싱 들어간|할아버지 옷장에서 꺼낸 듯한|올드스쿨 느낌의|아메카지 느낌의|워크웨어 느낌의|밀리터리 느낌의|옛날 감성의|색이 바랜 듯한|복고풍의|앤틱한|필름 카메라 감성의|세월이 느껴지는|80년대 스타일의|동묘에서 팔 것 같은|아빠 젊을 때 입던 것 같은|카우보이 같은|헌 옷 같은 멋이 있는|해진 느낌의|미군 군복 같은|엘피바 갈 때 입을|손때 묻은 느낌의|서부 영화에 나올 것 같은|뉴트로한|빈티지한',
    '스포티': '헬스장에서 입을|러닝할 때 입을|등산 갈 때 입을|축구할 때 입을|농구할 때 입을|땀 흘려도 되는|자전거 탈 때 입을|골프 칠 때 입을|테니스 칠 때 입을|요가할 때 입을|클라이밍할 때 입을|마라톤 나갈 때 입을|조깅할 때 입을|체육대회 때 입을|운동하러 갈 때 입을|땀 잘 마르는|뛰어다니기 좋은|배드민턴 칠 때 입을|스키장 갈 때 입을|크로스핏할 때 입을|피티 받을 때 입을|야구할 때 입을|운동선수 같은|스포티한|애슬레저 느낌의|홈트할 때 입을|줄넘기할 때 입을|풋살할 때 입을|트래킹 갈 때 입을|스트레칭하기 편한',
}
NONE = '따뜻한|가벼운|겨울에 입을|여름에 입을|봄에 입기 좋은|환절기에 입을|세일하는|인기 많은|후기 좋은|잘 나가는|새로 나온|선물용|아빠 선물로 줄|남동생 줄|면 100%|울 들어간|방수되는|구김 없는|세탁기 돌려도 되는|두꺼운|얇은|비 오는 날 쓸|품절 안 된|오늘 출발하는|튼튼한|가성비 좋은|보풀 안 나는|주머니 많은|안감 있는|키 큰 사람이 입을|사이즈 많은|지퍼 달린|할인 중인|제일 많이 팔린|무료배송 되는|보온 잘 되는|부드러운|털 안 빠지는|물빨래 되는|고급 소재로 된|냄새 안 배는|30대가 입을|저렴한|통기성 좋은'
NEG = {
    '포멀': '정장 느낌 말고|출근용 말고|격식 차린 거 말고', '스트릿': '힙한 거 말고|너무 튀는 거 말고|스트릿 말고', '스포티': '운동복 말고|운동용 말고|스포티한 거 빼고',
    '빈티지': '빈티지 말고|구제 느낌 말고|레트로한 거 빼고', '캐주얼': '캐주얼한 거 말고|너무 편한 거 말고', '미니멀': '심플한 거 말고|너무 무난한 거 말고',
}
# 끝의 t = 상의·아우터에만, b = 하의에만. 넉넉 = 하의는 와이드(통), 나머지는 오버(품)
FIT = {
    '슬림': '딱 붙는|몸에 착 감기는|라인 살려 주는|타이트한|몸매 드러나는|달라붙는|슬림한|스키니한|몸에 피트되는|실루엣이 날렵한|부해 보이지 않는|쫀쫀하게 잡아 주는|날씬해 보이게 잡아 주는|통 좁은b|다리에 붙는b|발목으로 갈수록 좁아지는b|근육 돋보이는t|허리 들어간t',
    '레귤러': '기본핏|정사이즈로 딱 맞는|너무 크지도 작지도 않은|적당히 맞는|정핏|보통 핏의|표준 핏의|내 사이즈에 딱 맞는|평범한 핏의|붙지도 헐렁하지도 않은|딱 적당한 품의|노멀한 핏의|레귤러한|일자로 떨어지는b|스트레이트로 떨어지는b|어깨선 딱 맞는t|교복 셔츠처럼 딱 맞는t',
    '넉넉': '박시한|넉넉한|헐렁한|크게 입는|여유 있는|루즈한|벙벙한|낙낙한|품이 큰|체형 가려 주는|살집 가려 주는|안 조이는|펑퍼짐한|포대자루 같은|한 치수 크게 나온|숨통 트이는|오버핏|어깨 내려오는t|엉덩이 덮는t|형 옷 뺏어 입은 듯 큰t|안에 껴입어도 되는 큼직한t|통 넓은b|통 큰b|와이드한b|바닥에 끌릴 만큼 넓은b|허벅지 여유 있는b|펄럭이는b|나팔처럼 퍼지는b|다리 굵은 거 가려 주는b|밑단까지 넓은b',
}
TOP = ['티셔츠', '반팔', '긴팔티', '셔츠', '니트', '맨투맨', '후드티', '자켓', '코트', '패딩', '점퍼', '가디건', '집업', '아우터', '상의']
BOTTOM = ['바지', '슬랙스', '청바지', '면바지', '데님', '조거팬츠', '트레이닝 바지', '하의', '카고바지']
ETC = ['운동화', '스니커즈', '구두', '로퍼', '부츠', '가방', '백팩', '모자', '비니', '양말', '벨트', '머플러', '신발']
COLOR = ['블랙', '검정', '흰색', '네이비', '회색', '베이지', '브라운', '카키', '아이보리', '차콜', '버건디', '파란색']
PRICE = ['10만원 이하', '5만원대', '3만원 안쪽', '7만원 이하로', '십만원 안 넘는', '2~4만원', '15만원까지', '만원대']
END = {
    'train': ['추천해줘', '추천', '찾아줘', '있어?', '있나요?', '보여줘', '뭐가 좋아?', '좀 골라줘', '하나 사고 싶어', '찾고 있어요', '', '', '추천좀', '잇나요', '사려는데', '어떤 게 나아?'],
    'valid': ['추천 부탁드려요', '없을까요', '구경하고 싶어', '하나만 골라 줄래?', '', '알려줘', '찾는 중'],
}


def split_words(s, share=0.2):
    """표현 목록을 학습/검증으로 가름"""
    words = s.split('|')
    assert len(words) == len(set(words)), '같은 표현이 두 번'
    R.shuffle(words)
    k = max(1, round(len(words) * share))
    return {'valid': words[:k], 'train': words[k:]}


style = {k: split_words(v) for k, v in STYLE.items()}
none = split_words(NONE)
neg = {k: split_words(v, 0.34) for k, v in NEG.items()}
fit = {k: split_words(v) for k, v in FIT.items()}


def noisy(s):
    r = R.random()
    if r < 0.08:
        return s.replace(' ', '')
    if r < 0.20 and ' ' in s:   # 띄어쓰기 하나 빠짐
        i = R.choice([i for i, c in enumerate(s) if c == ' '])
        return s[:i] + s[i + 1:]
    if r < 0.26 and len(s) > 6:  # 글자 하나 빠짐 (오탈자)
        i = R.randrange(1, len(s) - 1)
        return s[:i] + s[i + 1:]
    return s


def sentence(part, label):
    parts, excluded = [], ''
    kind = R.choices(['상의', '하의', '기타', ''], [46, 30, 16, 8])[0]
    noun = R.choice({'상의': TOP, '하의': BOTTOM, '기타': ETC, '': ['옷', '거', '스타일', '코디']}[kind])
    if label != '모름':
        parts.append(R.choice(style[label][part]))
    if R.random() < (0.55 if label == '모름' else 0.15):
        parts.append(R.choice(none[part]))
    if R.random() < (0.16 if label == '모름' else 0.08):
        excluded = R.choice([k for k in NEG if k != label])
        parts.insert(0, R.choice(neg[excluded][part]))
    fit_label = '모름'
    if kind != '기타' and R.random() < 0.42:
        key = R.choice(list(FIT))
        mark = {'상의': 'b', '하의': 't', '': 'bt'}[kind]
        phrase = R.choice([w for w in fit[key][part] if w[-1] not in mark] or [None])
        if phrase:
            parts.append(phrase.rstrip('bt'))
            fit_label = key if key != '넉넉' else '와이드' if kind == '하의' else '오버'
    if not excluded:
        R.shuffle(parts)
    if R.random() < 0.35:
        parts.append(R.choice(COLOR))
    if R.random() < 0.25:
        parts.insert(0, R.choice(PRICE))
    text = ' '.join([*parts, noun, R.choice(END[part])]).strip()
    return noisy(text), label, fit_label, excluded


def build(part, per_style, n_none):
    rows, seen = [], set()
    for label, n in [*((s, per_style) for s in STYLE), ('모름', n_none)]:
        made = 0
        while made < n:
            row = sentence(part, label)
            if row[0] in seen:
                continue
            seen.add(row[0])
            rows.append(row)
            made += 1
    R.shuffle(rows)
    return rows


def write(name, rows):
    (HERE / 'data' / name).write_text('# 학습에 안 쓴 표현으로만 만든 검증 문장. 문장 | 핏 | 스타일\n' + '\n'.join(
        f"{t} | {'' if f == '모름' else f} | {('/!' + x if x else '') if s == '모름' else s}" for t, s, f, x in rows) + '\n', encoding='utf-8')


# 어느 스타일에나 붙는 말이라 겹쳐도 되는 낱말
COMMON = set('때 입을 갈 느낌의 같은 것 듯한 듯 안 볼 할 좋은 나는 있는 없는 입고 입는 옷 핏의 떨어지는 맞는 붙는 넓은 크게 딱 거 통 날'.split())


def words_of(e):
    return {w for w in re.split(r'\s+', e.rstrip('bt')) if len(w) > 1} - COMMON


def add(old, items, where, share=0.15):
    """새 표현을 학습/검증2로 가름. 1차 검증 표현과 낱말이 겹치면 버림 → 1차 검증 점수를 그대로 비교할 수 있게"""
    held = set().union(*(words_of(e) for e in where))
    keep = [e for e in dict.fromkeys(items) if e not in old['train'] and not words_of(e) & held]
    R.shuffle(keep)
    k = max(1, round(len(keep) * share))
    # 검증2 표현과 낱말이 겹치는 학습 표현도 버림
    held2 = set().union(*(words_of(e) for e in keep[:k]))
    train2 = [e for e in old['train'] + keep[k:] if not words_of(e) & held2]
    return {'valid': keep[:k], 'train': train2}, len(items) - len(keep)


if __name__ == '__main__':
    out = HERE / 'data'
    out.mkdir(exist_ok=True)
    train, valid = build('train', 110, 340), build('valid', 30, 90)
    (out / 'train.tsv').write_text('\n'.join('\t'.join(r[:3]) for r in train) + '\n', encoding='utf-8')
    write('valid.txt', valid)

    # ── 2차: 표현을 늘림. 틀에 넣기 전의 낱말로 가르므로 "캠핑 갈 때"와 "캠핑룩"이 양쪽으로 나뉘지 않음
    frames = {}
    dropped = 0
    for name, group in MORE.items():
        old = none if name == '모름' else style[name]
        for kind, forms in [('곳', PLACE), ('분위기', VIBE), ('그대로', ['{}'])]:
            for w in group[kind].split('|'):
                frames[w] = forms
        items = [w for kind in ('곳', '분위기', '그대로') for w in group[kind].split('|')]
        new, d = add(old, items, old['valid'])
        dropped += d
        old.update(new)
        if name == '모름':
            none.update(new)
    for name, items in MORE_FIT.items():
        new, d = add(fit[name], items.split('|'), fit[name]['valid'])
        dropped += d
        fit[name].update(new)
    pick = R.choice
    R.choice = lambda seq: pick(frames[w]).format(w) if isinstance(w := pick(seq), str) and w in frames else w
    train2, valid2 = build('train', 260, 840), build('valid', 40, 160)
    old_valid = {r[0] for r in valid}
    train2 = [r for r in train2 if r[0] not in old_valid]
    assert not {r[0] for r in train2} & {r[0] for r in valid2}
    (out / 'train2.tsv').write_text('\n'.join('\t'.join(r[:3]) for r in train2) + '\n', encoding='utf-8')
    write('valid2.txt', valid2)
    print(f'1차 학습 {len(train)} · 검증 {len(valid)} / 2차 학습 {len(train2)} · 검증2 {len(valid2)} · 겹쳐서 버린 표현 {dropped}')
    print('학습 표현 수', {k: len(v['train']) for k, v in [*style.items(), ('모름', none), *fit.items()]})
