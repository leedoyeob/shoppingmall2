# 의류 쇼핑몰 (MySQL 8.4 · Spring Boot · React)

[![CI](https://github.com/leedoyeob/shoppingmall2/actions/workflows/ci.yml/badge.svg)](https://github.com/leedoyeob/shoppingmall2/actions/workflows/ci.yml)

의류 쇼핑몰 한 곳의 데이터베이스를 영역별로 설계하고 제약조건·트리거·검증 쿼리로 무결성을 확인한 뒤, 그 DB 위에 쇼핑몰을 만든 프로젝트.

- **지금 쓰는 앱: `backend/`(Spring Boot 4.1 + MyBatis, Java 21) + `frontend/`(React 19 + TypeScript + Vite)** — 고객 사이트와 관리자 화면. 자세한 기능·API·정책은 `docs/구현_실행방법.md`
- `web/`은 먼저 만든 Thymeleaf 데모 (DB `shopweb`, `web/README.md`). DB 설계(`sql/mysql`)는 두 앱이 같이 씀
- 업무 규칙은 DB에 있음 (트리거·CHECK·UNIQUE·FK). 앱은 같은 규칙을 다시 만들지 않고, DB가 막으면 `{code, rule, message}`로 돌려줌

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
### 소비자는 web/, 관리자는 React로 같이 쓰기 (2026-12-17~ 이 방향으로 옮기는 중)

두 앱이 DB `shopweb` 하나를 같이 씀 (web/에서 한 주문을 React 관리자가 처리 → web/ 마이페이지에 반영). 시험용 `shop`은 그대로.

```bash
bash web/db/setup.sh                       # DB shopweb 처음 상태로 (지금 설계 + 데모 데이터)
WEB_PORT=8090 bash web/run.sh              # 소비자 http://localhost:8090  (user1 / user1234)
cd backend && DB_URL='jdbc:mysql://localhost:3307/shopweb?serverTimezone=Asia/Seoul&characterEncoding=UTF-8&connectionCollation=utf8mb4_0900_as_cs' \
  ./mvnw spring-boot:run -Dspring-boot.run.profiles=local
cd frontend && npm run dev                 # 관리자 http://localhost:5173/admin  (admin02 / admin1234!)
```

- 비밀번호 해시는 두 앱 모두 `{bcrypt}$2a$…`로 저장하고, 접두어 없는 예전 `$2a$…`도 읽음. 관리자 비밀번호는 백엔드(DevAdminPasswords)만 넣고 web/은 회원 데모 비밀번호만 넣음
- 백엔드를 `shopweb`에 붙여 둔 채로 `tests/api` 시험을 돌리면 안 됨 (시험은 `shop`을 직접 조회함)

- 운영 실행에 꼭 필요한 환경 변수: `SHOP_CRYPTO_KEY`(연락처 암호화 키), `PG_WEBHOOK_SECRET`(PG 알림 서명), DB는 `DB_URL`·`DB_USER`·`DB_PASSWORD`, 포트 `PORT`. 배포 묶음은 `deploy/`

### 주요 기능
| 고객 | 관리자 |
|---|---|
| 상품 목록·검색·상세(사이즈·후기·Q&A), 찜, 장바구니 | 대시보드·통계(매출·손익·전환), 기타비용, 관리자 계정·권한·작업 기록 (2차 인증) |
| 주문서(쿠폰·적립금·등급할인·도서산간), 카드·간편결제·가상계좌·무통장입금, 비회원 주문, 방문수령 | 주문관리(상자·운송장·발송·배송완료), 배송 문제 처리 |
| 취소·반품·교환(사진·배송비 결제·회수지), 환불 계좌 1원 인증, 구매확정·후기 | 반품·교환 승인·검수, 무통장 입금 확인·계좌 환불 송금, PG 알림 |
| 프로모션 표시(특가·1+1·사은품) | 상품·카테고리·CSV 일괄 등록, 재고(입고·실사·비판매), 프로모션 |
| 회원가입·소셜 로그인·휴면·탈퇴, 배송지, 적립금, 알림·수신 동의, 1:1 문의 | 회원·쿠폰, 후기·문의 답변, 알림 발송 |
| 배송·반품 안내(우편번호로 도서산간 요금 확인), 약관(지난 버전·시행 예정), 회원 등급 혜택 | 회원 등급 기준, 약관 버전·시행 예약, 배송비 정책·제주/도서산간 요금 |

## 시험

| 무엇 | 명령 | 필요한 것 |
|---|---|---|
| DB 규칙 (스키마·샘플·매일 점검·잘못된 입력 328개) | `bash tests/mysql/run.sh` | 컨테이너 mysql84 |
| 백엔드 단위 시험 | `cd backend && ./mvnw test` | DB (스프링 시작 확인) |
| 프론트 린트·빌드 | `cd frontend && npm run lint && npm run build` | |
| API 흐름 시험 30묶음 | `bash tests/api/run_all.sh` (하나만: `bash tests/api/promo_smoke.sh`) | 백엔드 8081 local + 상품 250개 |
| 화면 시험 (브라우저로 직접 누름) | `tests/ui/README.md` | 백엔드 + 프론트 개발 서버, Edge |

GitHub에 push하면 `.github/workflows/ci.yml`이 위의 DB → 단위 → 프론트 → API 시험을 새 DB에서 차례로 돌림 (화면 시험은 빼고).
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
             run.sh                 통합 시험: 빌드 → 샘플 데이터 6묶음 → 통계 → 매일 점검 → 잘못된 입력 328개
             admin_sample·notify_codes·delivery_codes·master·link_sample·flow.sql   샘플 데이터 (넣는 순서대로)
             checks.sql             매일 점검 65개 (0이어야 정상. 운영에서도 매일 돌릴 쿼리)
             negative_cases.sql     잘못된 입력 시험 사례 (새 규칙을 만들면 여기에 막히는 사례·통과 사례 추가, 실행 SQL negative.sql은 run.sh가 만듦)
             area_all.sh·area_run.sh·area/  영역별 시험 (관리자·배송·통계·주문결제 연결·옛 결제, 영역마다 따로 DB)
             bulk_run.sh·bulk.sql   대량 데이터 (회원·상품·주문 수를 정해 업무 순서대로 넣고 점검·중복 검사)
web/       먼저 만든 Thymeleaf 데모 (고객 사이트 + 관리자, DB shopweb) — web/README.md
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
