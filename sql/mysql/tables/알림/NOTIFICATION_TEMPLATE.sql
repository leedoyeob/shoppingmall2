-- ============================================================================
-- 알림템플릿 (NOTIFICATION_TEMPLATE) · 알림 영역
--   문자·알림톡·메일 문구 틀 하나를 부르는 이름 (예 ORDER_PAID_KAKAO)
-- 이 표를 가리키는 표:
--   알림발송(NOTIFICATION).TEMPLATE_CODE → TEMPLATE_CODE   [FKO_NOTI_TEMPLATE]
-- 칸 설명은 각 칸 COMMENT (이름 · 왜 있는지), 규칙은 CHECK·UNIQUE·FK와 아래 트리거. 원본: mmd/알림.mmd
-- ============================================================================
SET NAMES utf8mb4 COLLATE utf8mb4_0900_as_cs;
SET FOREIGN_KEY_CHECKS = 0;
SET SESSION sql_mode = CONCAT(@@SESSION.sql_mode, ',PIPES_AS_CONCAT');

DROP TABLE IF EXISTS `NOTIFICATION_TEMPLATE`;
CREATE TABLE `NOTIFICATION_TEMPLATE` (
  `TEMPLATE_CODE` varchar(40) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '템플릿코드 · 문자·알림톡·메일 문구 틀 하나를 부르는 이름 (예 ORDER_PAID_KAKAO)',
  `EVENT_TYPE` varchar(30) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '언제보내나 · 어떤 일이 생겼을 때 보내는 틀인지 (결제완료·발송·환불완료 등)',
  `CHANNEL` varchar(10) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '채널 · 알림톡·문자·이메일 중 무엇으로 보내는지',
  `MESSAGE_KIND` varchar(10) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '정보광고구분 · 꼭 알려야 하는 안내(정보성)인지 광고인지',
  `TITLE` varchar(200) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '제목 · 이메일 제목',
  `BODY` varchar(2000) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '본문 · 보낼 문구 틀',
  `KAKAO_TEMPLATE_CODE` varchar(50) COLLATE utf8mb4_0900_as_cs DEFAULT NULL COMMENT '카카오승인코드 · 알림톡은 카카오가 미리 승인한 문구만 보낼 수 있어서 그 승인 번호',
  `USE_YN` char(1) COLLATE utf8mb4_0900_as_cs NOT NULL COMMENT '사용여부 · 더 이상 안 쓰는 틀을 지우지 않고 멈추려고 (예전 발송 기록이 이 틀을 가리킴)',
  `CREATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '만든사람 · 이 행을 누가 만들었는지 (문제가 생기면 따라가 보려고)',
  `CREATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '만든일시 · 이 행을 언제 만들었는지',
  `UPDATED_BY` varchar(50) COLLATE utf8mb4_0900_as_cs NOT NULL DEFAULT 'SYSTEM' COMMENT '고친사람 · 이 행을 마지막으로 누가 고쳤는지',
  `UPDATED_AT` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '고친일시 · 이 행을 마지막으로 언제 고쳤는지',
  PRIMARY KEY (`TEMPLATE_CODE`),
  UNIQUE KEY `UX_NTPL_ACTIVE` (((case when (`USE_YN` = _utf8mb4'Y') then `EVENT_TYPE` end)),((case when (`USE_YN` = _utf8mb4'Y') then `CHANNEL` end))),
  CONSTRAINT `CK_NTPL_AD` CHECK (((`MESSAGE_KIND` <> _utf8mb4'광고성') or ((locate(_utf8mb4'수신거부',`BODY`) > 0) and (((`CHANNEL` = _utf8mb4'이메일') and (`TITLE` like _utf8mb4'(광고)%')) or ((`CHANNEL` <> _utf8mb4'이메일') and (`BODY` like _utf8mb4'(광고)%')))))),
  CONSTRAINT `CK_NTPL_CHANNEL` CHECK (((`CHANNEL` in (_utf8mb4'알림톡',_utf8mb4'SMS',_utf8mb4'이메일')) and (`MESSAGE_KIND` in (_utf8mb4'정보성',_utf8mb4'광고성')) and (`USE_YN` in (_utf8mb4'Y',_utf8mb4'N')))),
  CONSTRAINT `CK_NTPL_EVENT` CHECK ((`EVENT_TYPE` in (_utf8mb4'주문접수',_utf8mb4'입금안내',_utf8mb4'결제완료',_utf8mb4'발송',_utf8mb4'배송완료',_utf8mb4'배송지연',_utf8mb4'배송문제',_utf8mb4'주문취소',_utf8mb4'교환반품접수',_utf8mb4'환불완료',_utf8mb4'재입고',_utf8mb4'쿠폰발급',_utf8mb4'적립금소멸예정',_utf8mb4'휴면예정',_utf8mb4'새기기로그인',_utf8mb4'관리자낯선곳로그인',_utf8mb4'광고'))),
  CONSTRAINT `CK_NTPL_KAKAO` CHECK ((((`CHANNEL` = _utf8mb4'알림톡') and (`KAKAO_TEMPLATE_CODE` is not null) and (`MESSAGE_KIND` = _utf8mb4'정보성')) or ((`CHANNEL` <> _utf8mb4'알림톡') and (`KAKAO_TEMPLATE_CODE` is null)))),
  CONSTRAINT `CK_NTPL_KIND` CHECK (((`EVENT_TYPE` = _utf8mb4'쿠폰발급') or ((`EVENT_TYPE` = _utf8mb4'광고') and (`MESSAGE_KIND` = _utf8mb4'광고성')) or ((`EVENT_TYPE` not in (_utf8mb4'광고',_utf8mb4'쿠폰발급')) and (`MESSAGE_KIND` = _utf8mb4'정보성')))),
  CONSTRAINT `CK_NTPL_TITLE` CHECK (((`CHANNEL` <> _utf8mb4'이메일') or (`TITLE` is not null)))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_as_cs COMMENT='알림템플릿';
SET FOREIGN_KEY_CHECKS = 1;
