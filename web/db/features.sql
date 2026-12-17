-- PORTFOLIO 회원·운영 기능용 데이터 (web/db/setup.sh가 benefits.sql 다음에 실행)
--   번호표: 회원가입·로그인이력·약관동의·배송지·교환반품·입고·상품
--   약관: 이용약관·개인정보 수집이용(필수) + 쇼핑정보 수신(선택) 시행중
--   가입축하 쿠폰: 가입하면 자동 발급 (AUTO_ISSUE_CONDITION '가입축하')
SET @admin_id = 'admin02', @access_ip = '10.0.0.2', @load_mode = 0, @delivery_load = 0;

INSERT INTO SEQUENCES (SEQ_NAME, LAST_NO)
SELECT 'SEQ_WEB_MEMBER',        (SELECT IFNULL(MAX(MEMBER_ID), 0) + 100 FROM MEMBER) UNION ALL
SELECT 'SEQ_WEB_LOGIN_HISTORY', (SELECT IFNULL(MAX(LOGIN_HISTORY_ID), 0) + 1000 FROM LOGIN_HISTORY) UNION ALL
SELECT 'SEQ_WEB_TERMS_AGREE',   (SELECT IFNULL(MAX(TERMS_AGREE_ID), 0) + 1000 FROM TERMS_AGREEMENT) UNION ALL
SELECT 'SEQ_WEB_ADDRESS',       (SELECT IFNULL(MAX(ADDRESS_ID), 0) + 1000 FROM ADDRESS_BOOK) UNION ALL
SELECT 'SEQ_WEB_CLAIM',         (SELECT IFNULL(MAX(CLAIM_ID), 0) + 1000 FROM CLAIM) UNION ALL
SELECT 'SEQ_WEB_RECEIPT',       (SELECT IFNULL(MAX(RECEIPT_ID), 0) + 1000 FROM STOCK_RECEIPT) UNION ALL
SELECT 'SEQ_WEB_PRODUCT',       (SELECT IFNULL(MAX(PRODUCT_ID), 0) + 100 FROM PRODUCT) UNION ALL
SELECT 'SEQ_WEB_NONSALE',       (SELECT IFNULL(MAX(NONSALE_STOCK_ID), 0) + 1000 FROM NONSALE_STOCK) UNION ALL
SELECT 'SEQ_WEB_NONSALE_HISTORY', (SELECT IFNULL(MAX(NONSALE_HISTORY_ID), 0) + 1000 FROM NONSALE_STOCK_HISTORY);

-- 약관 본문 (데모 문안: 실제 운영 전에는 법률 검토를 거친 문안으로 바꿔야 함)
UPDATE TERMS SET TERMS_CONTENT = CONCAT(
 '제1조 (목적) 이 약관은 PORTFOLIO(이하 "회사")가 운영하는 온라인 쇼핑몰에서 제공하는 서비스를 이용할 때 회사와 회원의 권리·의무를 정합니다.\n',
 '제2조 (회원가입) 이용자는 이 약관과 개인정보 수집·이용에 동의하고 정해진 양식을 채워 가입을 신청합니다.\n',
 '제3조 (주문과 결제) 회원은 상품을 골라 주문서를 내고 결제합니다. 결제 기한(주문 후 24시간) 안에 결제하지 않으면 주문은 자동 취소됩니다.\n',
 '제4조 (청약철회) 회원은 상품을 받은 날부터 7일 안에 교환·반품을 신청할 수 있습니다. 단순변심 반품의 왕복 배송비는 회원이 냅니다.\n',
 '제5조 (적립금·쿠폰) 적립금은 구매확정 때 쌓이며 1년 뒤 소멸합니다. 쿠폰은 쿠폰마다 정한 조건과 기간 안에서 씁니다.\n',
 '제6조 (회원탈퇴) 회원은 언제든 마이페이지에서 탈퇴할 수 있습니다. 진행 중인 주문이 있으면 끝난 뒤 탈퇴할 수 있습니다.\n',
 '※ 포트폴리오 데모용 문안입니다.')
 WHERE TERMS_TYPE = '이용약관' AND TERMS_VERSION = 1;

INSERT INTO TERMS (TERMS_ID, TERMS_TYPE, TERMS_VERSION, REQUIRED_YN, TERMS_CONTENT, TERMS_STATUS, EFFECTIVE_DATE)
VALUES (4, '개인정보', 1, 'Y', CONCAT(
 '1. 수집 항목: (필수) 아이디, 비밀번호, 이름, 휴대전화, 이메일 / (선택) 생년월일, 성별, 키·몸무게\n',
 '2. 이용 목적: 회원 식별, 주문·배송·교환·반품 처리, 고객 상담, 부정 이용 방지\n',
 '3. 보유 기간: 회원 탈퇴 때까지. 단 전자상거래법에 따라 계약·결제 기록 5년, 소비자 불만·분쟁 기록 3년 보관\n',
 '4. 동의를 거부할 수 있으나, 필수 항목에 동의하지 않으면 가입할 수 없습니다.\n',
 '※ 포트폴리오 데모용 문안입니다.'), '시행중', '2026-11-01');

UPDATE TERMS SET TERMS_STATUS = '시행중', EFFECTIVE_DATE = '2026-11-01',
       TERMS_CONTENT = '신상품·할인·이벤트 소식을 SMS·이메일로 받습니다. 동의하지 않아도 가입할 수 있고, 마이페이지에서 언제든 끌 수 있습니다. (2년마다 다시 확인)'
 WHERE TERMS_TYPE = '쇼핑정보 수신' AND TERMS_VERSION = 1;

-- 가입축하 쿠폰 (가입하면 자동 발급)
INSERT INTO COUPON (COUPON_ID, COUPON_NAME, COUPON_STATUS, AUTO_ISSUE_YN, AUTO_ISSUE_CONDITION, MANUAL_ISSUE_YN, PER_MEMBER_LIMIT, ISSUE_START_AT, ISSUE_END_AT,
                    TARGET_TYPE, STACKABLE_YN, DISCOUNT_TYPE, DISCOUNT_VALUE, MIN_ORDER_AMOUNT, MAX_DISCOUNT_AMOUNT,
                    VALIDITY_TYPE, VALID_DAYS_AFTER_ISSUE, CREATED_BY, UPDATED_BY)
VALUES (16, '[가입축하] 첫 주문 5,000원', '발급중', 'Y', '가입축하', 'N', 1, NOW() - INTERVAL 1 DAY, '2027-12-31',
        '전체', 'Y', '정액', 5000, 30000, NULL, '발급후일수', 30, 'admin02', 'admin02');

SET @admin_id = NULL;
