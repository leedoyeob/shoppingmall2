# 쇼핑몰 DB (2026-12-23): MySQL 8.4 공식 이미지에서 안 쓰는 것을 빼고, 처음부터 일반 사용자로
#   뺀 것: gosu(root에서 내려올 때만 씀)·MySQL Shell(파이썬 묶음). 둘 다 심각 취약점이 있었고 이 서버에서 쓸 일이 없음 (tests/security/images.sh)
#   이미지 해시 고정은 Dependabot이 올림. MySQL 자체는 고정한 판 그대로 두고 운영체제 패키지만 최신으로
FROM mysql:8.4@sha256:40cbe63f35f4ebcf8261d4bf3eceabce8a7d0043fef38b36315206a0c91a60ea
RUN rpm -e mysql-shell && rm -f /usr/local/bin/gosu \
 && microdnf upgrade -y --disablerepo='mysql*' && microdnf clean all
USER mysql
