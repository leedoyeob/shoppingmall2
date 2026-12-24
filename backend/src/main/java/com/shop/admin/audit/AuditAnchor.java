package com.shop.admin.audit;

import com.shop.config.ShopProperties;
import org.springframework.stereotype.Component;

import java.io.IOException;
import java.io.UncheckedIOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.StandardCopyOption;
import java.nio.file.StandardOpenOption;

/**
 * 마지막 봉인을 DB 밖 파일에 적어 둠 (서버에서는 앱만 쓰는 볼륨, DB 컨테이너에는 안 보임).
 * 봉인 체인만으로는 "끝에서 몇 줄을 봉인까지 같이 지운 것"을 알 수 없어서 필요함. 경로를 비우면 안 씀.
 */
@Component
public class AuditAnchor {

    public record Point(long sealNo, String seal) {
    }

    private final Path file;

    public AuditAnchor(ShopProperties props) {
        String f = props.audit() == null ? null : props.audit().anchorFile();
        this.file = f == null || f.isBlank() ? null : Path.of(f).toAbsolutePath();
    }

    boolean enabled() {
        return file != null;
    }

    /** 아직 없으면 null. 내용이 망가졌으면 '없는 것'으로 넘기지 않고 어긋난 값으로 돌려줌 (파일을 지저분하게 만들어 피하지 못하게) */
    Point read() {
        if (file == null || !Files.exists(file)) return null;
        try {
            String[] p = Files.readString(file).strip().split("\\|");
            return p.length == 2 && p[0].matches("\\d{1,18}") ? new Point(Long.parseLong(p[0]), p[1]) : new Point(0, "망가진 파일");
        } catch (IOException e) {
            throw new UncheckedIOException(e);
        }
    }

    /** 옆에 다 쓴 뒤 한 번에 바꿔치기 (쓰다가 꺼져도 반만 적힌 파일이 안 남게) */
    void write(Point p) {
        if (file == null) return;
        try {
            Files.createDirectories(file.getParent());
            Path tmp = file.resolveSibling(file.getFileName() + ".tmp");
            Files.writeString(tmp, p.sealNo() + "|" + p.seal() + "\n", StandardOpenOption.CREATE, StandardOpenOption.TRUNCATE_EXISTING, StandardOpenOption.WRITE, StandardOpenOption.SYNC);
            Files.move(tmp, file, StandardCopyOption.REPLACE_EXISTING);
        } catch (IOException e) {
            throw new UncheckedIOException(e);
        }
    }
}
