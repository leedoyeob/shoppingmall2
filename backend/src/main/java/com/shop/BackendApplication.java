package com.shop;

import com.shop.ops.KeyRotation;
import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;
import org.springframework.boot.security.autoconfigure.UserDetailsServiceAutoConfiguration;
import org.springframework.boot.context.properties.ConfigurationPropertiesScan;
import org.springframework.scheduling.annotation.EnableScheduling;

/**
 * UserDetailsServiceAutoConfiguration 끔 (2026-12-22): 쓰지 않는 기본 계정 'user'를 만들고 그 비밀번호를 시작 로그에 찍던 것.
 * 로그인은 회원·관리자 컨트롤러가 직접 함 (httpBasic·formLogin 꺼 둠).
 */
@SpringBootApplication(exclude = UserDetailsServiceAutoConfiguration.class)
@ConfigurationPropertiesScan
@EnableScheduling
public class BackendApplication {

	public static void main(String[] args) {
		if (KeyRotation.handles(args)) System.exit(KeyRotation.main(args, KeyRotation.environment(), System.out));   // 암호화 키 교체 (서버를 안 띄움)
		SpringApplication.run(BackendApplication.class, args);
	}

}
