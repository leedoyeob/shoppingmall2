-- 포트폴리오용 샘플 후기 · 상품 Q&A (2026-12-30). 지어낸 글이며 실제 고객이 쓴 것이 아님.
-- 넣은 줄은 CREATED_BY = 'SAMPLE_DEMO' 로 구분. 여러 번 돌려도 한 번만 들어감.
-- 후기: 구매확정한 정상 회원의 주문 줄에만 (DB 트리거가 확인), 한 상품에 회원당 하나.
-- 사용법: mysql --default-character-set=utf8mb4 shop < sql/demo/review_qna_sample.sql
-- 되돌리기: DELETE FROM REVIEW WHERE CREATED_BY = 'SAMPLE_DEMO'; DELETE FROM CONSULTATION WHERE CREATED_BY = 'SAMPLE_DEMO';

DROP TEMPORARY TABLE IF EXISTS TMP_RV, TMP_QA, TMP_LINE, TMP_MEM;
CREATE TEMPORARY TABLE TMP_RV (PRODUCT_ID BIGINT, SEQ INT, RATING INT, SIZE_FEEDBACK VARCHAR(20), HEIGHT INT, WEIGHT INT, CONTENT VARCHAR(500), REPLY VARCHAR(500), PRIMARY KEY (PRODUCT_ID, SEQ));
INSERT INTO TMP_RV VALUES
(101, 1, 5, '정사이즈', 175, 70, '기본 티셔츠 찾다가 샀는데 목 늘어남이 없어서 좋아요. 세 번 빨았는데 그대로예요.', NULL),
(101, 2, 5, '정사이즈', 168, 58, '두께가 적당해서 단독으로 입어도 비치지 않아요. 흰색도 살 생각입니다.', '좋은 후기 감사합니다. 다른 색도 만족하실 거예요.'),
(101, 3, 4, '커요', 164, 52, '면이 부드럽고 편해요. 다만 품이 넉넉해서 딱 맞게 입으려면 한 치수 작게 사세요.', NULL),
(101, 4, 5, '정사이즈', 181, 78, '이 가격에 이 정도면 충분합니다. 집에서도 밖에서도 잘 입고 있어요.', NULL),
(101, 5, 3, '작아요', 178, 82, '건조기 한 번 돌렸더니 조금 줄었어요. 자연 건조하시는 게 좋겠습니다.', '불편을 드려 죄송합니다. 면 100%라 건조기 사용 시 줄어들 수 있어 자연 건조를 권해 드립니다.'),
(101, 6, 5, '정사이즈', 172, 66, '어깨선이 딱 떨어져서 셔츠 안에 받쳐 입기 좋습니다.', NULL),
(101, 7, 4, '정사이즈', 160, 50, '배송이 빨랐고 포장도 깔끔했어요. 색이 화면보다 살짝 어둡습니다.', NULL),
(101, 8, 5, '정사이즈', 176, 73, '재구매예요. 여름에 매일 입을 티셔츠로 이만한 게 없네요.', '다시 찾아 주셔서 감사합니다.'),
(101, 9, 5, '커요', 170, 60, '넉넉하게 입으려고 샀는데 핏이 예쁘게 나와요.', NULL),
(101, 10, 2, '작아요', 183, 88, '평소 입던 치수로 샀는데 가슴이 껴요. 체격 있으신 분은 한 치수 크게 가세요.', '사이즈가 맞지 않아 아쉬우셨겠습니다. 상품 화면의 실측 치수도 함께 확인해 주세요.'),
(101, 11, 4, '정사이즈', 174, 68, '무난한 기본 티입니다. 소매 길이가 적당해서 마음에 들어요.', NULL),
(101, 12, 5, '정사이즈', 166, 55, '가족들 것까지 네 장 샀어요. 다들 편하다고 하네요.', NULL),
(101, 13, 4, '정사이즈', 179, 75, '촉감이 좋고 땀 흡수도 잘돼요. 운동할 때도 입습니다.', NULL),
(101, 14, 5, NULL, NULL, NULL, '선물로 줬는데 부드럽다고 좋아했어요. 다음에 또 살게요.', NULL),
(101, 15, 3, '커요', 162, 49, '재질은 괜찮은데 기장이 저한테는 길어요. 바지 안에 넣어 입고 있어요.', NULL),
(101, 16, 5, '정사이즈', 177, 71, '빨아도 보풀이 안 생겨요. 색깔별로 모으는 중입니다.', NULL),
(101, 17, 4, '정사이즈', 171, 64, '가격 대비 만족합니다. 마감도 깔끔하고 실밥도 없었어요.', NULL),
(101, 18, 5, '정사이즈', 180, 76, '목 부분이 탄탄해서 오래 입을 수 있을 것 같아요.', NULL),
(105, 1, 5, '정사이즈', 176, 70, '출근할 때 입으려고 샀어요. 다림질을 조금만 해도 깔끔해 보입니다.', '감사합니다. 살짝 덜 말랐을 때 다리시면 더 편합니다.'),
(105, 2, 4, '정사이즈', 173, 67, '원단이 톡톡해서 가을부터 봄까지 입기 좋겠어요. 구김은 조금 있습니다.', NULL),
(105, 3, 5, '정사이즈', 182, 77, '어깨랑 소매 길이가 잘 맞아요. 넥타이 없이 입어도 단정합니다.', NULL),
(105, 4, 5, '커요', 169, 61, '살짝 여유 있어서 티셔츠 위에 걸쳐 입기 좋아요.', NULL),
(105, 5, 3, '정사이즈', 175, 72, '옷은 좋은데 여분 단추가 없어서 아쉬웠어요.', '의견 감사합니다. 담당 부서에 전달하겠습니다.'),
(105, 6, 4, '작아요', 178, 83, '가슴둘레가 조금 타이트해요. 단추를 풀고 입으면 괜찮습니다.', NULL),
(105, 7, 5, '정사이즈', 171, 65, '면접 때 입었는데 핏이 좋다는 말을 들었어요. 추천합니다.', NULL),
(105, 8, 5, '정사이즈', 180, 74, '세탁기에 돌려도 형태가 잘 유지돼요. 칼라가 흐물거리지 않아서 좋습니다.', NULL),
(105, 9, 4, '정사이즈', 167, 57, '색감이 차분해서 어떤 바지에나 잘 어울려요.', NULL),
(105, 10, 2, '커요', 165, 54, '저한테는 소매가 많이 길어요. 교환하기 번거로워서 접어 입습니다.', '불편을 드려 죄송합니다. 받으신 뒤 7일 안에는 교환을 신청하실 수 있으니 다음에는 편하게 이용해 주세요.'),
(105, 11, 5, '정사이즈', 177, 73, '니트 안에 받쳐 입으니 딱이에요. 겨울 내내 입을 것 같아요.', NULL),
(105, 12, 4, '정사이즈', 174, 69, '두께감이 있어 비치지 않아요. 처음에는 조금 뻣뻣한데 빨면 부드러워집니다.', NULL),
(102, 1, 4, '정사이즈', 172, 63, '통이 넓은데 부해 보이지 않아요. 허리는 딱 맞습니다.', NULL),
(103, 1, 5, NULL, NULL, NULL, '발목이 조이지 않아서 하루 종일 신어도 편해요.', NULL),
(1001, 1, 5, '정사이즈', 178, 72, '워싱이 자연스러워서 청바지에 걸치기 좋아요. 안감도 매끄럽습니다.', '멋진 후기 감사합니다.'),
(1002, 1, 5, '정사이즈', 180, 75, '가볍고 구김이 덜 가서 출장 갈 때 챙기기 좋아요.', NULL);

CREATE TEMPORARY TABLE TMP_QA (SEQ INT PRIMARY KEY, PRODUCT_ID BIGINT, HOURS_AGO INT, SECRET_YN CHAR(1), QUESTION VARCHAR(500), ANSWER VARCHAR(500));
INSERT INTO TMP_QA VALUES
(1, 101, 150, 'N', '흰색은 안에 입은 옷이 비치나요?', '아주 밝은 색은 살짝 비칠 수 있어 살구색 속옷을 권해 드립니다.'),
(2, 101, 98, 'N', '단체로 20장 정도 사려고 하는데 한 번에 주문할 수 있나요?', '재고가 있는 만큼 한 번에 주문하실 수 있습니다. 옵션별 재고는 상품 화면에서 확인해 주세요.'),
(3, 101, 20, 'N', '건조기에 돌려도 괜찮은가요? 줄어들까 봐 걱정돼요.', NULL),
(4, 102, 140, 'N', '키가 160인데 바지가 끌리지 않을까요?', '상품 화면의 총장 치수를 가지고 계신 바지와 비교해 보시는 것이 가장 정확합니다.'),
(5, 103, 120, 'N', '남자 발 270도 맞나요?', '상품 화면의 사이즈 안내를 확인해 주세요. 늘어나는 소재라 표시된 범위 안이면 편하게 신으실 수 있습니다.'),
(6, 104, 130, 'N', '머리둘레가 큰 편인데 뒤에서 조절되나요?', '실측 치수를 상품 화면에 적어 두었습니다. 머리둘레와 비교해 보시고 골라 주세요.'),
(7, 105, 145, 'N', '한겨울에 단독으로 입기에는 얇을까요?', '한겨울에는 니트나 외투 안에 받쳐 입으시는 것을 권해 드립니다.'),
(8, 105, 76, 'N', '다림질 없이 입을 수 있나요?', '면 100%라 구김이 조금 생깁니다. 세탁 뒤 바로 털어서 널면 구김이 줄어듭니다.'),
(9, 105, 30, 'Y', '선물용인데 가격표를 빼고 보내 주실 수 있을까요?', NULL),
(10, 106, 110, 'N', '허리가 밴딩인가요, 단추인가요?', '상품 화면의 상세 사진과 설명에서 허리 부분을 확인하실 수 있습니다.'),
(11, 1001, 135, 'N', '봄에 입기에도 괜찮은 두께인가요?', '폴리에스터와 레이온이 섞인 소재라 봄가을에 입기 좋습니다.'),
(12, 1001, 60, 'N', '평소 상의 L을 입는데 블레이저도 L로 사면 될까요?', '어깨와 가슴 실측을 가지고 계신 재킷과 비교해 보시고, 안에 두껍게 입으시면 한 치수 크게 권해 드립니다.'),
(13, 1002, 125, 'N', '집에서 물세탁해도 되나요?', '울이 섞인 소재라 드라이클리닝을 권해 드립니다.'),
(14, 1002, 18, 'N', '바지도 같은 원단으로 따로 파나요?', NULL),
(15, 1003, 105, 'N', '캔버스 원단이면 많이 뻣뻣한가요?', '처음에는 조금 탄탄하지만 입을수록 부드러워집니다.'),
(16, 1004, 115, 'N', '데님 물 빠짐이 있나요?', '처음 몇 번은 물이 빠질 수 있어 밝은 옷과 따로 세탁해 주세요.'),
(17, 1005, 90, 'N', '코듀로이라 먼지가 많이 붙지 않나요?', '결 사이에 먼지가 붙을 수 있어 옷솔로 결을 따라 쓸어 주시면 깔끔합니다.'),
(18, 1010, 70, 'N', '오늘 주문하면 오늘 출발하나요?', '당일출고 상품입니다. 주문이 몰리는 날에는 다음 영업일에 출발할 수 있습니다.'),
(19, 1010, 12, 'Y', '회사로 받고 싶은데 토요일에도 배송되나요?', NULL),
(20, 1020, 85, 'N', '코트 길이가 무릎까지 오나요? 키는 178입니다.', '상품 화면의 총장 실측을 확인해 주세요. 어깨에서부터 재시면 길이를 가늠하실 수 있습니다.'),
(21, 1030, 66, 'N', '실내에서 입기에는 더울까요?', '양면 플리스라 꽤 따뜻합니다. 난방이 되는 실내에서는 더우실 수 있습니다.'),
(22, 1050, 52, 'N', '보풀이 잘 생기는 편인가요?', '울과 아크릴이 섞여 마찰이 많은 곳에는 보풀이 생길 수 있습니다. 세탁망에 넣어 약하게 세탁해 주세요.'),
(23, 1080, 44, 'N', '니트 안에 셔츠를 입어도 되는 품인가요?', '어깨가 내려오는 넉넉한 모양이라 얇은 셔츠는 받쳐 입으실 수 있습니다.'),
(24, 1100, 38, 'N', '글자 부분이 세탁하면 벗겨지지 않나요?', '뒤집어서 찬물에 약하게 세탁하고 건조기는 피해 주세요.'),
(25, 1150, 28, 'N', '주머니에 지퍼가 있나요?', NULL),
(26, 1200, 48, 'N', '발볼이 넓은데 한 치수 크게 사야 할까요?', '발볼이 넓으시면 반 치수에서 한 치수 크게 고르시는 분이 많습니다.'),
(27, 1250, 35, 'N', '목에 닿을 때 따갑지 않나요?', '울이 절반 섞여 있어 피부가 예민하시면 살짝 까슬할 수 있습니다.');

-- 후기를 쓸 수 있는 주문 줄 (상품마다 회원 한 명에 한 줄)
CREATE TEMPORARY TABLE TMP_LINE AS
SELECT X.*, ROW_NUMBER() OVER (PARTITION BY X.PRODUCT_ID ORDER BY CRC32(CONCAT(X.MEMBER_ID, 'r')), X.ORDER_NO) AS SEQ
  FROM (SELECT D.ORDER_NO, D.ORDER_CODE, D.PRODUCT_ID, O.MEMBER_ID, D.ITEM_CONFIRMED_AT,
               ROW_NUMBER() OVER (PARTITION BY D.PRODUCT_ID, O.MEMBER_ID ORDER BY D.ORDER_NO, D.ORDER_CODE) AS N
          FROM ORDERS O JOIN ORDER_DETAIL D ON D.ORDER_NO = O.ORDER_NO
          JOIN MEMBER M ON M.MEMBER_ID = O.MEMBER_ID AND M.MEMBER_STATUS = '정상'
         WHERE D.ITEM_CONFIRMED_AT IS NOT NULL AND IFNULL(D.BONUS_YN, 'N') = 'N'
           AND NOT EXISTS (SELECT 1 FROM REVIEW R WHERE R.PRODUCT_ID = D.PRODUCT_ID AND R.MEMBER_ID = O.MEMBER_ID)) X
 WHERE X.N = 1;

CREATE TEMPORARY TABLE TMP_MEM AS
SELECT MEMBER_ID, ROW_NUMBER() OVER (ORDER BY CRC32(CONCAT(MEMBER_ID, 'q'))) AS SEQ
  FROM MEMBER WHERE MEMBER_STATUS = '정상' AND JOINED_AT < NOW() - INTERVAL 7 DAY;

SET @rv_done = (SELECT COUNT(*) FROM REVIEW WHERE CREATED_BY = 'SAMPLE_DEMO');
SET @qa_done = (SELECT COUNT(*) FROM CONSULTATION WHERE CREATED_BY = 'SAMPLE_DEMO');

START TRANSACTION;
INSERT INTO REVIEW (ORDER_NO, ORDER_CODE, PRODUCT_ID, MEMBER_ID, RATING, CONTENT, SIZE_FEEDBACK, HEIGHT, WEIGHT, DISPLAY_STATUS,
                    ADMIN_REPLY, REPLY_ADMIN_ID, CREATED_BY, CREATED_AT, UPDATED_BY, UPDATED_AT)
SELECT L.ORDER_NO, L.ORDER_CODE, L.PRODUCT_ID, L.MEMBER_ID, T.RATING, T.CONTENT, T.SIZE_FEEDBACK, T.HEIGHT, T.WEIGHT, '노출',
       T.REPLY, IF(T.REPLY IS NULL, NULL, 'admin02'), 'SAMPLE_DEMO',
       LEAST(L.ITEM_CONFIRMED_AT + INTERVAL (5 + T.SEQ * 7) HOUR, NOW()), 'SAMPLE_DEMO', NOW()
  FROM TMP_RV T JOIN TMP_LINE L ON L.PRODUCT_ID = T.PRODUCT_ID AND L.SEQ = T.SEQ
 WHERE @rv_done = 0;

INSERT INTO CONSULTATION (MEMBER_ID, PRODUCT_ID, CONSULT_STATUS, ADMIN_ID, STARTED_AT, ENDED_AT, CONSULT_CHANNEL, CONSULT_TYPE, SECRET_YN,
                          INQUIRY_CONTENT, ANSWER_CONTENT, CREATED_BY, CREATED_AT, UPDATED_BY)
SELECT M.MEMBER_ID, T.PRODUCT_ID, IF(T.ANSWER IS NULL, '대기', '완료'), IF(T.ANSWER IS NULL, NULL, 'admin02'),
       NOW() - INTERVAL T.HOURS_AGO HOUR, IF(T.ANSWER IS NULL, NULL, NOW() - INTERVAL (T.HOURS_AGO - 5) HOUR), '게시판', '상품문의', T.SECRET_YN,
       T.QUESTION, T.ANSWER, 'SAMPLE_DEMO', NOW() - INTERVAL T.HOURS_AGO HOUR, 'SAMPLE_DEMO'
  FROM TMP_QA T JOIN TMP_MEM M ON M.SEQ = T.SEQ JOIN PRODUCT P ON P.PRODUCT_ID = T.PRODUCT_ID AND P.PRODUCT_STATUS IN ('판매중', '품절')
 WHERE @qa_done = 0;
COMMIT;

SELECT '후기' AS 종류, PRODUCT_ID, COUNT(*) AS 개수, ROUND(AVG(RATING), 1) AS 평균 FROM REVIEW WHERE CREATED_BY = 'SAMPLE_DEMO' GROUP BY PRODUCT_ID
UNION ALL SELECT CONCAT('Q&A ', CONSULT_STATUS), NULL, COUNT(*), NULL FROM CONSULTATION WHERE CREATED_BY = 'SAMPLE_DEMO' GROUP BY CONSULT_STATUS;
