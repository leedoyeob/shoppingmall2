-- 002 (2026-12-23) 관리자 복구 코드
--   이미 데이터가 있는 DB에: bash deploy/migrate.sh (새로 만드는 DB는 sql/mysql/ 원본에 이미 들어 있음)
ALTER TABLE ADMIN ADD COLUMN RECOVERY_CODE_HASH VARCHAR(64) COMMENT '복구코드해시 · 복구 코드를 되돌릴 수 없게 바꾼 값 (SHA-256, 코드는 만들 때 본인에게 한 번만 보여 줌)' AFTER OTP_LAST_STEP,
                  ADD COLUMN RECOVERY_CODE_AT DATETIME COMMENT '복구코드만든일시 · 복구 코드를 만든 때 (오래됐으면 새로 만들라고 안내하려고)' AFTER RECOVERY_CODE_HASH;
ALTER TABLE ADMIN ADD CONSTRAINT CK_ADM_RECOVERY CHECK ((RECOVERY_CODE_HASH IS NULL) = (RECOVERY_CODE_AT IS NULL) AND (RECOVERY_CODE_HASH IS NULL OR ACCOUNT_TYPE = '사람'));
