package com.shop.admin;

import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.ApplicationArguments;
import org.springframework.boot.ApplicationRunner;
import org.springframework.context.annotation.Profile;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Component;

/**
 * 개발(local)·공개 데모(demo)에서만: 샘플 관리자 비밀번호 해시가 자리표시라 로그인할 수 없으니, 시작할 때 개발용 비밀번호로 바꿔 둠.
 * 이미 진짜 해시({bcrypt}…)인 계정은 건드리지 않음. tests/mysql/run.sh로 DB를 다시 만들면 백엔드를 다시 시작해야 함.
 */
@Slf4j
@Component
@Profile({"local", "demo"})
@RequiredArgsConstructor
public class DevAdminPasswords implements ApplicationRunner {

    private final AdminMapper admins;
    private final PasswordEncoder passwordEncoder;

    @Value("${shop.admin.dev-password:}")
    private String devPassword;

    @Override
    public void run(ApplicationArguments args) {
        if (devPassword == null || devPassword.isBlank()) return;
        for (String id : admins.findHumanAdminsWithoutHash()) {
            admins.setPasswordHash(id, passwordEncoder.encode(devPassword));
            log.info("개발용 관리자 비밀번호 설정: {}", id);
        }
    }
}
