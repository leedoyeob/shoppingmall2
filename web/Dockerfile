# 서버용 이미지: 빌드(maven) → 실행(JRE)만 남김. deploy/docker-compose.yml이 씀
FROM maven:3.9-eclipse-temurin-21 AS build
WORKDIR /app
COPY pom.xml .
RUN mvn -q -B dependency:go-offline
COPY src src
RUN mvn -q -B package -DskipTests

FROM eclipse-temurin:21-jre
ENV TZ=Asia/Seoul
WORKDIR /app
COPY --from=build /app/target/shop-web.jar shop-web.jar
EXPOSE 8080
# 1GB 서버에서도 돌도록 힙을 줄임
ENTRYPOINT ["java", "-Xms128m", "-Xmx384m", "-XX:+UseSerialGC", "-jar", "shop-web.jar"]
