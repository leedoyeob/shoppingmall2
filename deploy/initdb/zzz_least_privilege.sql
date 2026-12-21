-- 앱 DB 계정 최소 권한 (보안 기준서 10.1). docker 기본값은 MYSQL_USER에게 shop.* 모든 권한(DROP·ALTER 포함)을 줌.
-- 앱은 표 구조를 바꾸지 않음 → 읽기·쓰기·지우기 + 프로시저·함수 실행만.
-- 트리거·프로시저·뷰는 만든 계정(root) 권한으로 돌므로(SQL SECURITY DEFINER) 이것으로 충분 (tests/api/run_all.sh를 이 권한 계정으로 돌려 확인함)
-- 이력·기록 표의 고치기·지우기는 트리거가 막음 (TRG_AL_GUARD_* 등). 스키마 바꾸기·백업은 root로만.
-- 파일 이름이 zzz_로 시작: docker-entrypoint-initdb.d는 이름 순서로 돌림 → 데이터 다 넣은 뒤 마지막에
REVOKE ALL PRIVILEGES ON `shop`.* FROM 'shop'@'%';
GRANT SELECT, INSERT, UPDATE, DELETE, EXECUTE ON `shop`.* TO 'shop'@'%';
FLUSH PRIVILEGES;
