# 의류 쇼핑몰 (MySQL 8.4 · Spring Boot · React)

[![CI](https://github.com/leedoyeob/shoppingmall2/actions/workflows/ci.yml/badge.svg)](https://github.com/leedoyeob/shoppingmall2/actions/workflows/ci.yml)

![마지막 재고 1개를 두 사람이 같은 순간에 결제](docs/media/race_last_stock.gif)

<sub>**마지막 재고 1개를 두 브라우저가 같은 순간에 결제** → 둘 다 카드 승인까지 받지만, 재고 잠금에서 한 명만 통과. 다른 한 명은 **카드 승인이 자동 취소**되고 주문은 품절취소, 재고는 음수가 되지 않음. 같은 장면을 `tests/api/race_smoke.sh`가 매번 시험 (녹화: `tools/race_gif`)</sub>

의류 쇼핑몰 한 곳의 데이터베이스를 영역별로 설계하고 제약조건·트리거·검증 쿼리로 무결성을 확인한 뒤, 그 DB 위에 쇼핑몰을 만든 프로젝트.

- **지금 쓰는 앱: `backend/`(Spring Boot 4.1 + MyBatis, Java 21) + `frontend/`(React 19 + TypeScript + Vite)** — 고객 사이트와 관리자 화면. 자세한 기능·API·정책은 `docs/구현_실행방법.md`
- 고객·관리자 모두 React 화면 하나(`frontend/`), 서버는 Spring 하나(`backend/`). 예전 Thymeleaf 데모(`web/`)는 2026-12-17에 지움 (git 기록에 남음)
- 업무 규칙은 DB에 있음 (트리거·CHECK·UNIQUE·FK). 앱은 같은 규칙을 다시 만들지 않고, DB가 막으면 `{code, rule, message}`로 돌려줌

## 차별점 — 화면이 아니라, 데이터를 지키는 쇼핑몰

> 결제 버튼을 열 번 눌러도 주문은 한 건. 가짜 결제 알림은 문 앞에서 돌려보내고, 같은 알림이 다시 와도 돈은 한 번만 움직임.
> 관리자가 DB에 직접 들어가도 끝난 환불은 고칠 수 없음.
> **주장이 아니라, push할 때마다 CI가 다시 확인하는 시험 결과입니다.**

| 트리거 | CHECK 제약 | 외래키 | DB가 막아야 할 입력 | API 흐름 시험 | 남의 주문 두드려 보기 |
|:---:|:---:|:---:|:---:|:---:|:---:|
| **260** | **327** | **168** | **384건** | **36묶음** | **74번** |

- 🏁 **마지막 1개를 둘이 동시에 결제해도 한 명만** — 늦은 쪽은 카드 승인 자동 취소 + 품절취소, 재고는 0에서 멈춤 (`race_smoke`, 위 GIF)
- 👥 **100명이 재고 10개에 한꺼번에 몰려도 정확히 10명** — 결제 100건을 동시에 보내 성공 10 · 품절 90, 남은 카드 승인 0건을 PG 대사로 확인 (`load_smoke`)
- 💰 **결제 회사와 장부를 맞춤 (PG 대사)** — 승인을 받고 서버가 기록 전에 죽어 결제 회사에만 남은 승인은 자동 취소, 금액이 다르거나 결제 회사에 없는 건은 관리자가 확인 (`recon_smoke`)
- 🧑‍🤝‍🧑 **환불을 만든 관리자는 송금을 승인할 수 없음** — 관리자 손으로 돈이 나가는 계좌 환불은 두 사람이 필요, DB 트리거가 막음 (`-20611`)
- 🧪 **시험을 시험함** — DB가 내는 오류 코드 192개를 시험이 모두 일부러 일으킴(100%). 규칙을 하나씩 꺼 보면 시험 125/126이 실패 (나머지 1개는 앞 규칙이 먼저 막는 2중 방어) → [규칙 커버리지](docs/규칙_커버리지.md)
- 🧾 **버튼 연타에도 주문·결제는 한 번** — 중복 방지 키 6종을 DB UNIQUE가 최종 보장 (`order_smoke`)
- 🛡️ **가짜·중복 결제 알림 차단** — 서명 틀리면 401, 같은 알림은 한 번만, 금액이 안 맞으면 '실패'로 관리자에게 (`deposit_smoke`)
- 🕵️ **주문번호를 알아도 남의 주문은 못 봄** — 회원·비회원 주소 30개를 다른 사람으로 두드려 74개 확인 (`idor_smoke`)
- 🔗 **DB root가 기록을 고쳐도 들킴** — 관리자기록을 앞 기록과 이어 봉인하고 키는 DB 밖에. 트리거를 끄고 고치기·지우기·끝 자르기까지 해 보고 모두 찾아냄 (`log_tamper`)
- 🔒 **기록은 DB가 지킴** — 관리자 작업·주문·적립금·로그인 이력은 트리거가 수정·삭제를 거부
- ⏰ **6개월 뒤 버그를 지금 잡음** — DB 시각만 미래로 돌려 같은 시험 384건을 다시 돌림 (`FAKE_NOW`)
- 🗝️ **앱이 뚫려도 테이블은 못 날림** — 앱 DB 계정에 테이블 삭제·구조 변경 권한이 없음. 전체 API 시험을 그 계정으로 돌려 통과
- 💸 **책임에 따라 환불을 다시 계산** — 쿠폰·적립금·등급할인·배송비를 줄 단위로 나눠, 고객 변심인지 판매자 잘못인지에 따라
- 🏭 **운영 업무까지** — 관리자 메뉴 19개: 상자·운송장·배송 문제·택배계약·재고 실사·입금 확인·계좌 환불·권한·2차 인증

### 보안 — 서버를 사기 전에 공격부터 해 봄

- 🧱 **한 겹이 뚫려도 다음이 막음** — 앱과 DB는 인터넷이 없는 내부망에 있고, 웹은 DB에 닿지 못함. 앱 컨테이너는 특권 0
- 🚀 **빈 서버에 명령 하나** — 방화벽·SSH·자동 업데이트·비밀값·암호화 백업까지 `server_setup.sh` 하나로. 빈 Ubuntu에서 재부팅·복구·SSH 무차별 접속까지 리허설 (`server_rehearsal`)
- 🔍 **밖에서 확인** — 포트·TLS·헤더·쿠키·권한·요청 제한을 외부에서 두드려 결과표로 (`live_check`)
- 🎣 **가짜 로그인 사이트에 속아도** — 관리자 패스키는 진짜 도메인에서만 서명. 등록하면 6자리로는 못 들어옴 (`passkey_attack` 23가지)
- 🔀 **환불 계좌 바꿔치기** — 암호문이 그 환불 건에 묶여 있어, DB에서 남의 계좌로 바꿔 넣으면 안 풀리고 송금도 막힘 (`deposit_smoke`)
- 🚨 **사고도 연습** — 관리자 계정 탈취는 36초 만에 차단, 지워진 DB는 암호화 백업에서 72초 만에 복구

👉 위협별 방어와 증거 한 장: **[docs/보안.md](docs/보안.md)**

**일부러 안 한 것** — 배송 생성·재고 차감·카드 승인 같은 **흐름은 트리거로 만들지 않았습니다.** 흐름은 앱의 한 트랜잭션이 정하고, 트리거는 막기·이력 남기기·숫자 맞추기만 합니다. 되돌릴 수 없는 바깥 호출(카드 승인)은 DB 트랜잭션 밖에 둡니다. → [왜 그렇게 정했나](docs/결제완료_배송생성_트랜잭션.md)

👉 장면별 설명과 재현 시험: **[docs/차별점.md](docs/차별점.md)** · 보안 기준서 항목별 대조(미구현 포함): [docs/보안_기준서_대비_점검.md](docs/보안_기준서_대비_점검.md)

## 실행 (backend + frontend)

필요한 것: Docker, Java 21, Node 22 이상, Git Bash(Windows) 또는 bash

```bash
# 1) DB: MySQL 8.4 컨테이너 (포트 3307, 한국 시간)
docker run -d --name mysql84 -p 3307:3306 -e MYSQL_ROOT_PASSWORD=root -e TZ=Asia/Seoul mysql:8.4 \
  --character-set-server=utf8mb4 --collation-server=utf8mb4_0900_as_cs --default-time-zone=+09:00
bash tests/mysql/run.sh          # 스키마 + 샘플 데이터 + DB 시험 (DB shop을 처음부터 다시 만듦)
bash tools/load_catalog.sh       # 상품 250개 (사진은 Unsplash 주소라 인터넷이 되어야 보임)

# 2) 백엔드 http://localhost:8081  (local 프로필: 휴대폰 인증번호·1원 인증 코드를 응답으로 받음, 가짜 PG·은행·알림 업체)
cd backend && ./mvnw spring-boot:run -Dspring-boot.run.profiles=local

# 3) 프론트 http://localhost:5173  (다른 창, /api는 백엔드로 넘김)
cd frontend && npm install && npm run dev
```

- 관리자: http://localhost:5173/admin — 샘플 관리자 `admin02` / `admin1234!` (local 프로필이 시작할 때 이 비밀번호로 맞춤. DB를 다시 만들면 백엔드도 다시 시작). 관리자는 2차 인증(인증 앱 6자리)도 넣음: 처음 로그인하면 QR로 인증 앱을 등록, local 프로필은 지금 번호를 화면에 보여 줌
- 고객: 화면에서 가입 (local 프로필은 인증번호를 화면에 보여 줌)

- 운영 실행에 꼭 필요한 환경 변수: `SHOP_CRYPTO_KEY`(연락처 암호화 키), `SHOP_AUDIT_KEY`(관리자기록 봉인 키), `PG_WEBHOOK_SECRET`(PG 알림 서명), DB는 `DB_URL`·`DB_USER`·`DB_PASSWORD`, 포트 `PORT`. 공개 데모 배포 묶음은 `deploy/` (Docker: MySQL + 백엔드 demo 프로필 + React 화면·Caddy HTTPS, `deploy/README.md`)

### 주요 기능
| 고객 | 관리자 |
|---|---|
| 상품 목록·검색·상세(사이즈·후기·Q&A), 찜, 장바구니 | 대시보드·통계(매출·손익·전환·재고 추이), 기타비용, 관리자 계정·권한·작업 기록 (2차 인증) |
| 주문서(쿠폰·적립금·등급할인·도서산간), 카드·간편결제·가상계좌·무통장입금, 비회원 주문, 방문수령 | 주문관리(상자·운송장·발송·배송완료), 배송 문제 처리 |
| 취소·반품·교환(사진·배송비 결제·회수지), 환불 계좌 1원 인증, 구매확정·후기 | 반품·교환 승인·검수, 무통장 입금 확인·계좌 환불 송금, PG 알림 |
| 프로모션 표시(특가·1+1·사은품) | 상품·카테고리·CSV 일괄 등록, 재고(입고·실사·비판매), 프로모션 |
| 회원가입·소셜 로그인·휴면·탈퇴, 배송지, 적립금, 알림·수신 동의, 1:1 문의 | 회원·쿠폰, 후기·문의 답변, 알림 발송 |
| 배송·반품 안내(우편번호로 도서산간 요금 확인), 약관(지난 버전·시행 예정), 회원 등급 혜택 | 회원 등급 기준, 약관 버전·시행 예약, 배송비 정책·제주/도서산간 요금 |

## 시험

| 무엇 | 명령 | 필요한 것 |
|---|---|---|
| DB 규칙 (스키마·샘플·매일 점검·잘못된 입력 384개·재고 통계 9개) | `bash tests/mysql/run.sh` | 컨테이너 mysql84 |
| 규칙 커버리지 · 규칙을 하나씩 꺼 보기 | `node tools/coverage/rule_coverage.mjs` · `DB=shopmut bash tests/mysql/run.sh && node tools/coverage/mutation.mjs` | 컨테이너 mysql84 (시험용 DB shopmut) |
| 백엔드 단위 시험 | `cd backend && ./mvnw test` | DB (스프링 시작 확인) |
| 프론트 린트·빌드 | `cd frontend && npm run lint && npm run build` | |
| API 흐름 시험 37묶음 (100명 동시 구매 `load_smoke`, 결제 vs 결제기한 자동취소 `timeout_race_smoke` 포함) | `bash tests/api/run_all.sh` (하나만: `bash tests/api/promo_smoke.sh`) | 백엔드 8081 local + 상품 250개 |
| 화면 시험 (브라우저로 직접 누름) | `tests/ui/README.md` | 백엔드 + 프론트 개발 서버, Edge |

GitHub에 push하면 `.github/workflows/ci.yml`이 위의 DB → 단위 → 프론트 → API 시험을 새 DB에서 차례로 돌림 (화면 시험은 빼고). 서버에 올라갈 컨테이너 이미지는 `images.yml`이 따로, 이미지가 바뀔 때와 매주 검사함.
API 시험은 시험 상품 재고를 묶음마다 맞추고(`tests/api/reset_stock.sh`) 주문을 계속 만들므로, 깨끗하게 하려면 DB를 다시 만듦.
MySQL 8.4만 씀.

## 바로 보기

| 보고 싶은 것 | 열 파일 |
|---|---|
| 전체 ERD (영역별 표·컬럼 설명·관계, 브라우저에서 바로 열림) | `erd/index.html` |
| 영역별 ERD 그림 | `drawio/○○_ERD.drawio` (draw.io에서 열기) |
| 설계 원본 (테이블·컬럼·규칙 설명) | `mmd/○○.mmd` (Mermaid erDiagram, 타입은 MySQL 표기) |
| MySQL 스키마 (테이블당 파일) | `sql/mysql/tables/<영역>/<표>.sql` |

## 영역

| 영역 | 표 수 | 내용 |
|---|---|---|
| 회원 | 21 | 회원(계정·기본정보)과 주문마다 새로 만드는 비회원 · 쿠폰·적립금·등급 · 계좌 인증·환불 계좌 |
| 상품 | 10 | 상품(스타일) → 옵션(판매 단위)과 재고·가격·판매상태 이력 |
| 주문 | 7 | 주문 1건 → 상품 줄 → 취소·교환·반품 신청과 상태 기록 |
| 결제 | 9 | 주문 1:1 결제 → 수단·시도별 결제상세 → 부분취소 · PG 웹훅·대조 |
| 배송 | 10 | 주문 1건의 배송 → 상자(발송) → 상자에 든 상품 줄 · 배송 문제 처리 |
| 알림 | 2 | 고객 알림(알림톡·SMS·이메일) 템플릿과 발송 기록 · 중복 발송 방지·재시도·업체 결과 확인 |
| 관리·통계 | 31 | 관리자 계정·메뉴 권한·감사 기록 · 기타비용·이력 · 통계 (일별 요약 표 + 보통 뷰) · 관리자 화면 뷰 |

## 폴더

```
backend/   Spring Boot API 서버 (com.shop.*: auth·member·product·cart·order·admin·notify·…, MyBatis 매퍼 resources/mapper)
frontend/  React 화면 (pages·components 고객, admin/ 관리자, api/ 서버 호출)
deploy/    배포 묶음 (docker-compose·Caddy, deploy/README.md)
mmd/       설계 원본 (영역별 Mermaid ERD, 컬럼마다 영문명·필수·규칙 설명)
drawio/    mmd에서 만든 영역별 ERD 그림
erd/       mmd에서 만든 ERD 뷰어 (index.html 한 파일)
sql/mysql/ MySQL 8.4 스키마 (빌드 순서대로)
             01_tables.sql          테이블 72개 (mmd에서 자동 생성, 고치지 않음. 표·칸을 바꾸려면 mmd를 고침)
             02_constraints.sql     FK·UNIQUE·CHECK·인덱스
             00_base.sql            공통: NEXTVAL 함수(번호 발급), @load_mode(이관 모드) 등 세션 변수
             03_*.sql               트리거·프로시저 (03_triggers → 03_auto → 03b_manual 순서, 같은 이름은 뒤의 것이 남음 · 03c_rules 새 규칙)
             04_stats_*.sql         통계 요약 표 + PR_REFRESH_STATS + EVENT 1시간, 보통 뷰·관리자 화면 뷰
             06_ref_data.sql        기준 데이터 (금융기관 등)
             tables/                테이블당 파일 72개 + 00_공통.sql + install.sh (perl tools/mysql_per_table.pl로 만듦)
docs/      설계 문서
             결제_무결성_검증조건.md          결제 영역 무결성 조건 목록
             결제완료_배송생성_트랜잭션.md     결제 완료 ↔ 배송 생성 트랜잭션 설계
             무결성_점검_2026-12-02.md        전체 무결성 점검 결과와 남은 문제
             데이터_무결성_검증조건.md          데이터를 넣어 확인한 문제 + 전체 검증 조건 목록 (DB 규칙 151 · 매일 검증 52)
             화면설계/                        주문서·주문내역·취소교환반품 신청·관리자 주문관리 화면
tests/api/  API 흐름 시험 (*_smoke.sh, run_all.sh) · tests/ui/ 화면 시험
tests/mysql/ 시험 (Docker mysql84)
             run.sh                 통합 시험: 빌드 → 샘플 데이터 6묶음 → 통계 → 매일 점검 → 잘못된 입력 384개
             admin_sample·notify_codes·delivery_codes·master·link_sample·flow.sql   샘플 데이터 (넣는 순서대로)
             checks.sql             매일 점검 65개 (0이어야 정상. 운영에서도 매일 돌릴 쿼리)
             negative_cases.sql     잘못된 입력 시험 사례 (새 규칙을 만들면 여기에 막히는 사례·통과 사례 추가, 실행 SQL negative.sql은 run.sh가 만듦)
             area_all.sh·area_run.sh·area/  영역별 시험 (관리자·배송·통계·주문결제 연결·옛 결제, 영역마다 따로 DB)
             bulk_run.sh·bulk.sql   대량 데이터 (회원·상품·주문 수를 정해 업무 순서대로 넣고 점검·중복 검사)
tools/     생성기 (mmd → MySQL 테이블·drawio·ERD 뷰어, 시험 사례 → 실행 SQL, 빌드 mysql_build.sh)
```

## DB 설계 다시 만들기

```
bash tools/mysql_build.sh                                                                # MySQL 스키마 shop (오류 0줄이어야 함)
bash tests/mysql/run.sh                                                                  # 통합 시험
bash tests/mysql/area_all.sh                                                             # 영역별 시험
perl tools/mysql_per_table.pl                                                            # 테이블당 파일 다시 만들기
perl tools/mmd2drawio.pl mmd/주문.mmd tools/drawio_cfg/주문.pl > drawio/주문_ERD.drawio   # 영역 ERD 그림
perl tools/erd_page.pl                                                                   # erd/index.html
```

시험에는 Docker 컨테이너 `mysql84`가 필요함:

```
docker run -d --name mysql84 -e MYSQL_ROOT_PASSWORD=root -e TZ=Asia/Seoul mysql:8.4 --character-set-server=utf8mb4 --collation-server=utf8mb4_0900_as_cs --default-time-zone=+09:00
```

전제
- DB 서버 시간대 = 한국 표준시. 현재 시각(NOW()) 기준 규칙(광고 야간 금지·결제기한·휴면 6개월·출고지연·통계 기준일)은 모두 한국 시간이라고 가정함.
- 프로그램이 DB에 접속할 때 `SET NAMES utf8mb4 COLLATE utf8mb4_0900_as_cs` (기본 ai_ci로 접속하면 세션 변수와 칸을 비교할 때 오류 1267).
- 미결제 자동취소 EVENT는 꺼진 채로 만듦. 운영 배포 때 `ALTER EVENT EV_ORDER_TIMEOUT ENABLE`.
