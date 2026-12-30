# 말로 찾기 (AI 스타일리스트) — 규칙·사전과 채점

"10만원 이하 블랙 오버핏 코트"를 검색 조건으로 바꿈. 상품·가격·재고는 정하지 않음 (DB가 정함).
아직 쇼핑몰(backend·frontend·DB)에는 연결하지 않음.

| 파일 | 하는 일 |
|---|---|
| `dictionary.json` | 낱말 → 종류·색·핏·스타일 |
| `rules.mjs` | 문장 → 조건. 가격 계산, "말고"·"않은" 처리 |
| `try.mjs` | 한 문장 해 보기 |
| `dev.mjs` | 규칙을 만들면서 보는 개발용 문장. **여기 점수는 실력이 아님** |
| `check_db.mjs` | 사전이 DB의 색·소분류와 맞는지 (읽기만) |
| `score.mjs` | 사용자가 직접 쓴 `채점문장.txt`로 채점 |
| `채점문장_양식.txt` | 채점 문장 쓰는 법 |
| `make_data.py` · `expressions.py` | 학습·검증 문장 만들기 (`data/`)와 표현 목록. 검증에는 학습에 없는 표현만 나옴 |
| `train.py` | KoELECTRA-small에 스타일·핏을 가르침 → `models/` (GitHub에 안 올림) |
| `predict.py` | 문장 파일 → 모델 답. `score.mjs --모델`이 읽음 |
| `common.py` | 라벨 순서, 모델 이름과 버전 |

정한 것 (2026-12-24)
- 핏 4개: 하의는 통, 상의는 품. "넉넉한 바지"는 와이드, "넉넉한 셔츠"는 오버. 신발·가방·잡화는 핏 없음
- 스타일 6개, 문장마다 대표 1개
- 그냥 "5만원"은 5만원 이하, "정도"는 ±20%, "10만원대"는 10만~199,999
- 채택 기준: 종류·색·가격은 95% 이상. 모델은 "핏·스타일 둘 다 맞음"이 규칙보다 10문장 이상 많아야 씀. 한 문장 0.2초 이하

## 학습하기 (Python 3.15, CPU)

```bash
cd tools/stylist
py -3.15 -m venv .venv && .venv/Scripts/python -m pip install --only-binary :all: -r requirements.txt
export PYTHONUTF8=1
.venv/Scripts/python make_data.py
.venv/Scripts/python train.py --out v4          # 약 9분
.venv/Scripts/python predict.py data/valid.txt models/v4 models/v4/valid.tsv
node score.mjs data/valid.txt --모델 models/v4/valid.tsv
```

- 바탕 모델: [KoELECTRA-small-v3](https://github.com/monologg/KoELECTRA) (Apache-2.0)를 추가 학습함. 처음부터 만든 모델이 아님
- 검증 점수는 Claude가 만든 문장으로 잰 것이라 조정용. 채택은 사용자가 쓴 채점 문장으로만 정함

## 학습 기록 (2026-12-24, 둘 다 맞은 비율)

| | valid.txt 270문장 | valid2.txt 400문장 |
|---|---|---|
| 규칙만 | 36.3% | 31.0% |
| v2: 표현 24개씩, 첫 칸 | 39.3% (규칙+모델 48.5%) | 34.5% (37.8%) |
| v3: 표현 70~81개씩, 첫 칸 | 실패. 스타일을 전부 "모름"이라고 답함 | 32.5% (35.0%) |
| **v4: 표현 70~81개씩, 문장 평균, 끝부분 학습 속도 따로** | **47.4% (53.7%)** | **59.0% (58.0%)** |

- v4는 valid2.txt 점수가 가장 좋은 반복을 골랐으므로 valid2 점수는 조금 후함. valid.txt는 고르는 데 안 씀
- v1~v3은 모델 모양이 달라 지금 predict.py로 못 읽음 (지움)
