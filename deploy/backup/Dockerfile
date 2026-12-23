# 백업·복구 도구 상자 (2026-12-22, 보안 기준서 10.4): MySQL 8.4 도구(mysqldump·mysql) + age(파일 암호화)
#   docker compose --profile ops run --rm backup backup        ← 백업 한 번 (deploy/backup.sh가 cron에서 부름)
#   docker compose --profile ops run --rm backup restore ...   ← 복구 (deploy/README.md '백업·복구')
# age: 공식 소스를 정적(CGO 없이) 빌드 — mysql 이미지(glibc)에서도 돌게. 모듈 해시는 Go 체크섬 DB(sum.golang.org)로 확인됨
FROM golang:1.23-alpine AS tools
RUN CGO_ENABLED=0 GOBIN=/out go install filippo.io/age/cmd/age@v1.2.1 && CGO_ENABLED=0 GOBIN=/out go install filippo.io/age/cmd/age-keygen@v1.2.1

FROM mysql:8.4
COPY --from=tools /out/age /out/age-keygen /usr/local/bin/
COPY backup.sh /usr/local/bin/backup
COPY restore.sh /usr/local/bin/restore
COPY verify.sh /usr/local/bin/verify
RUN chmod 755 /usr/local/bin/backup /usr/local/bin/restore /usr/local/bin/verify
# root로 도는 이유: 서버의 backups 폴더(호스트 소유)와 후기 사진 볼륨(앱 사용자 소유)을 읽고 되살릴 때 써야 함. 포트를 안 여는, 명령 한 번 돌고 사라지는 도구
# nosemgrep: dockerfile.security.missing-user-entrypoint.missing-user-entrypoint
ENTRYPOINT []
# nosemgrep: dockerfile.security.missing-user.missing-user
CMD ["backup"]
