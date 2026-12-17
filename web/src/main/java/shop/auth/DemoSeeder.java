package shop.auth;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.ApplicationArguments;
import org.springframework.boot.ApplicationRunner;
import org.springframework.stereotype.Component;

import shop.Db;

/**
 * 데모 비밀번호 넣기 (shop.demo-seed=true일 때, 켤 때 한 번).
 * 샘플 데이터의 비밀번호 칸은 가짜 값('$2b$10$hashA' 등)이라 로그인할 수 없음 → 아직 bcrypt가 아닌 계정만 바꿈.
 *   회원: 모두 user1234. 관리자 비밀번호는 관리자 화면(React) 백엔드가 맡음 (local: admin1234!, DevAdminPasswords)
 */
@Component
public class DemoSeeder implements ApplicationRunner {
    private static final Logger log = LoggerFactory.getLogger(DemoSeeder.class);
    private final Db db;
    private final boolean on;

    public DemoSeeder(Db db, @Value("${shop.demo-seed:false}") boolean on) {
        this.db = db;
        this.on = on;
    }

    @Override
    public void run(ApplicationArguments args) {
        if (!on) return;
        db.txRun("SYSTEM", "127.0.0.1", () -> {
            int m = 0;
            for (var r : db.list("SELECT MEMBER_ID FROM MEMBER WHERE LOGIN_ID IS NOT NULL AND PASSWORD_HASH NOT LIKE '$2a$%' AND PASSWORD_HASH NOT LIKE '{bcrypt}%'"))
                m += db.update("UPDATE MEMBER SET PASSWORD_HASH = ? WHERE MEMBER_ID = ?", Auth.hash("user1234"), r.get("MEMBER_ID"));
            if (m > 0) log.info("데모 비밀번호 넣음: 회원 {}명 (user1234)", m);
        });
    }
}
