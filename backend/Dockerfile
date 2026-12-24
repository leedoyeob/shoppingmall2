# 쇼핑몰 백엔드 (Spring Boot). deploy/docker-compose.yml이 demo 프로필로 띄움
# 기본 이미지는 해시로 고정 (이름이 같아도 내용이 바뀔 수 있음). Dependabot이 매주 올림
FROM maven:3.9-eclipse-temurin-21@sha256:99e61abcff91a9b1333463bd8451fb18495d6eba9250ac66a338b518f8278320 AS build
WORKDIR /src
COPY pom.xml .
RUN --mount=type=cache,target=/root/.m2 mvn -q -B dependency:go-offline
COPY src ./src
RUN --mount=type=cache,target=/root/.m2 mvn -q -B package -DskipTests && cp target/*.jar /app.jar

FROM eclipse-temurin:21-jre@sha256:29a28010cbba870b62ada5c495c258393aef8476c9ba886059de4901024bbd6b
ENV TZ=Asia/Seoul
# 고정한 이미지 뒤에 나온 보안 수정까지 받고, 안 쓰는 pebble(서비스 관리 도구)은 뺌
RUN apt-get update -q && DEBIAN_FRONTEND=noninteractive apt-get upgrade -yq && rm -rf /var/lib/apt/lists/* /usr/bin/pebble
RUN useradd -r -u 1001 shop && mkdir -p /data/uploads /data/audit && chown shop /data/uploads /data/audit
USER shop
COPY --from=build /app.jar /app.jar
EXPOSE 8080
# 작은 서버(1GB)용: 힙 상한을 정해 둠
ENTRYPOINT ["java", "-XX:MaxRAMPercentage=45", "-jar", "/app.jar"]
