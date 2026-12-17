# 쇼핑몰 백엔드 (Spring Boot). deploy/docker-compose.yml이 demo 프로필로 띄움
FROM maven:3.9-eclipse-temurin-21 AS build
WORKDIR /src
COPY pom.xml .
RUN --mount=type=cache,target=/root/.m2 mvn -q -B dependency:go-offline
COPY src ./src
RUN --mount=type=cache,target=/root/.m2 mvn -q -B package -DskipTests && cp target/*.jar /app.jar

FROM eclipse-temurin:21-jre
ENV TZ=Asia/Seoul
RUN useradd -r -u 1001 shop && mkdir -p /data/uploads && chown shop /data/uploads
USER shop
COPY --from=build /app.jar /app.jar
EXPOSE 8080
# 작은 서버(1GB)용: 힙 상한을 정해 둠
ENTRYPOINT ["java", "-XX:MaxRAMPercentage=45", "-jar", "/app.jar"]
