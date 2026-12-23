use utf8; use strict; binmode STDOUT, ':utf8'; binmode STDERR, ':utf8';
# 잘못된 입력 시험 만들기: 사례 파일(tests/mysql/negative_cases.sql) → 실행 SQL (tests/mysql/negative.sql)
# 사례 파일 형식 (2026-12-04부터 원본):
#   -- 사례 아이디 | 설명 | 기대
#   문장;            (여러 문장이면 차례로, 마지막 문장까지)
#   기대: OK = 오류 없어야 / 오류 1451 = MySQL 오류 번호 / -20xxx·제약 이름·칸 이름 = 오류 메시지에 그 글자 / PK_표 = 기본키 중복 / A|B = 둘 중 하나 (정규식)
#   빈 줄과 "-- 사례"가 아닌 -- 줄은 무시. 같은 아이디가 다시 나오면 뒤의 것이 앞 자리를 대신함
# 실행: 시험마다 트랜잭션 → 문장 차례로 → 첫 오류를 기대와 대조 → ROLLBACK. 결과 줄 RES|아이디|설명|기대|실제|Y·N
# 사용법: perl tools/neg_build.pl tests/mysql/negative_cases.sql > tests/mysql/negative.sql   (시험 시작 관리자: NEG_ADMIN='admin02|10.0.0.2')
my ($adm, $ip) = split /\|/, ($ENV{NEG_ADMIN} // 'admin02|10.0.0.2');
open my $f, '<:encoding(UTF-8)', $ARGV[0] or die "$ARGV[0]: $!"; my (@cases, %at, $cur, $body);
my $flush = sub { return unless $cur; $cur->[3] = [grep { /\S/ } map { s/^\s+|\s+$//gr } split_top($body)];
  if (exists $at{$cur->[0]}) { $cases[$at{$cur->[0]}] = $cur } else { $at{$cur->[0]} = @cases; push @cases, $cur } };
while (my $l = <$f>) { $l =~ s/\r//;
  if ($l =~ /^-- 사례 (\S+) \| (.*) \| (.*?)\s*$/) { $flush->(); $cur = [$1, $2, $3]; $body = ''; next }
  next if !$cur || $l =~ /^\s*--/; $body .= $l }
$flush->();
sub split_top { my $s = shift; my (@o, $c, $q); $c = ''; $q = 0;
  for my $ch (split //, $s) { if ($ch eq "'") { $q = !$q } if (!$q && $ch eq ';') { push @o, $c; $c = ''; next } $c .= $ch } push @o, $c; @o }
sub q_ { my $x = shift; $x =~ s/\\/\\\\/g; $x =~ s/'/''/g; $x }
print "-- 자동 생성: perl tools/neg_build.pl tests/mysql/negative_cases.sql (고치지 말고 사례 파일을 고칠 것)\n";
print "SET SESSION sql_mode = CONCAT(\@\@SESSION.sql_mode, ',PIPES_AS_CONCAT');\n";
print "DROP TABLE IF EXISTS NEG_CASE;\nCREATE TABLE NEG_CASE (CASE_NO INT, CASE_ID VARCHAR(20), DESCR VARCHAR(300), EXPECT VARCHAR(100), SEQ INT, STMT MEDIUMTEXT, PRIMARY KEY (CASE_NO, SEQ));\n";
my $n = 0;
for my $c (@cases) { $n++; my $seq = 0;
  die "문장 없는 사례 $c->[0]\n" unless @{$c->[3]};
  printf "INSERT INTO NEG_CASE VALUES (%d, '%s', '%s', '%s', %d, '%s');\n", $n, q_($c->[0]), q_($c->[1]), q_($c->[2]), ++$seq, q_($_) for @{$c->[3]} }
print((<<'SQL') =~ s{\$adm}{$adm}r =~ s{\$ip}{$ip}r);
DELIMITER //
-- 확인용 시험("해 보고 결과 확인"): 조건이 거짓이면 오류
DROP PROCEDURE IF EXISTS NEG_ASSERT//
CREATE PROCEDURE NEG_ASSERT(p_ok INT, p_msg VARCHAR(500))
BEGIN
    IF NOT IFNULL(p_ok, 0) THEN SET @neg_msg = CONCAT('-20999 확인 실패: ', IFNULL(p_msg, '(null)')); SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @neg_msg; END IF;
END//
DROP PROCEDURE IF EXISTS RUN_NEG//
CREATE PROCEDURE RUN_NEG()
BEGIN
    DECLARE v_case INT DEFAULT 0; DECLARE v_max INT; DECLARE v_id VARCHAR(20); DECLARE v_desc VARCHAR(300); DECLARE v_exp VARCHAR(100);
    DECLARE v_seq INT; DECLARE v_cnt INT; DECLARE v_res VARCHAR(1000); DECLARE v_no INT; DECLARE v_ok CHAR(1);
    SELECT MAX(CASE_NO) INTO v_max FROM NEG_CASE;
    WHILE v_case < v_max DO
        SET v_case = v_case + 1; SET v_res = 'OK'; SET v_no = 0;
        SELECT MAX(CASE_ID), MAX(DESCR), MAX(EXPECT), COUNT(STMT) INTO v_id, v_desc, v_exp, v_cnt FROM NEG_CASE WHERE CASE_NO = v_case;
        SET @load_mode = 0, @delivery_load = 0, @key_rotation = 0, @admin_id = '$adm', @access_ip = '$ip', @stats_now = NULL;
        START TRANSACTION;
        SET v_seq = 0;
        stmts: WHILE v_seq < v_cnt DO
            SET v_seq = v_seq + 1;
            SELECT STMT INTO @neg_stmt FROM NEG_CASE WHERE CASE_NO = v_case AND SEQ = v_seq;
            BEGIN
                DECLARE EXIT HANDLER FOR SQLEXCEPTION
                BEGIN GET DIAGNOSTICS CONDITION 1 v_no = MYSQL_ERRNO, v_res = MESSAGE_TEXT; END;
                PREPARE neg_s FROM @neg_stmt; EXECUTE neg_s; DEALLOCATE PREPARE neg_s;
            END;
            IF v_no <> 0 THEN LEAVE stmts; END IF;
        END WHILE;
        ROLLBACK;
        -- 기대: OK면 오류 없어야 / "오류 번호"면 그 MySQL 오류 / 나머지는 메시지에 그 글자(제약 이름·-20xxx·칸 이름)
        SET v_ok = CASE
            WHEN v_exp = 'OK' THEN IF(v_no = 0, 'Y', 'N')
            WHEN v_no = 0 THEN 'N'
            WHEN v_exp LIKE '오류 %' THEN IF(v_no = CAST(SUBSTRING(v_exp, 4) AS UNSIGNED), 'Y', 'N')
            WHEN INSTR(v_exp, '|') > 0 THEN IF(REGEXP_LIKE(v_res, v_exp), 'Y', 'N')   -- 이름 여럿 중 하나
            WHEN v_exp LIKE 'PK\_%' THEN IF(v_no = 1062 AND INSTR(v_res, '.PRIMARY') > 0, 'Y', 'N')
            WHEN INSTR(v_res, v_exp) > 0 THEN 'Y' ELSE 'N' END;
        SELECT CONCAT('RES|', v_id, '|', v_desc, '|', v_exp, '|', IFNULL(REPLACE(v_res, '\n', ' '), '?'), '|', v_ok);
    END WHILE;
    SET @load_mode = 0, @delivery_load = 0;
END//
DELIMITER ;
CALL RUN_NEG();
SQL
print STDERR "SUMMARY|시험=" . scalar(@cases) . "\n";
