package com.shop.common;

import com.shop.config.ShopProperties;
import lombok.extern.slf4j.Slf4j;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Component;

import java.io.DataOutputStream;
import java.io.IOException;
import java.net.InetSocketAddress;
import java.net.Socket;
import java.nio.charset.StandardCharsets;

/**
 * 올린 파일 악성코드 검사 (2026-12-23, 보안 기준서 8.1): ClamAV(clamd)에 INSTREAM으로 보내 봄. 디스크에 쓰기 전, 받은 원본 그대로.
 * shop.upload.scan-host가 비어 있으면 안 함 (개발·메모리 작은 서버: clamd는 1.5GB쯤 씀). deploy는 .env의 COMPOSE_PROFILES=av · SCAN_HOST=clamav.
 * 켜 두었는데 검사기가 답을 못 하면 올리기를 막음 (검사 못 한 파일을 통과시키지 않음).
 */
@Slf4j
@Component
public class VirusScanner {

    private static final int CHUNK = 64 * 1024;

    private final String host;
    private final int port;
    private final int timeoutMs;

    @Autowired
    public VirusScanner(ShopProperties props) {
        this(props.upload().scanHost(), props.upload().scanPort(), 15_000);
    }

    VirusScanner(String host, int port, int timeoutMs) {
        this.host = host;
        this.port = port;
        this.timeoutMs = timeoutMs;
    }

    /** 문제가 있으면 AppException (걸림 400 · 검사 못 함 503) */
    public void check(byte[] bytes) {
        if (host == null || host.isBlank()) return;
        String answer;
        try {
            answer = ask(bytes);
        } catch (IOException e) {
            log.error("악성코드 검사기에 연결하지 못함 {}:{} {}", host, port, e.toString());
            throw unavailable();
        }
        if (answer.endsWith("OK")) return;                 // "stream: OK"
        if (answer.endsWith("FOUND")) {                    // "stream: 이름 FOUND"
            log.warn("악성코드로 걸린 파일을 막음: {}", answer);
            throw new AppException(HttpStatus.BAD_REQUEST, "UPLOAD_INFECTED", "안전하지 않은 파일이라 올릴 수 없습니다. 다른 사진을 올려 주세요.");
        }
        log.error("악성코드 검사기가 모르는 답을 함: {}", answer);
        throw unavailable();
    }

    private String ask(byte[] bytes) throws IOException {
        // clamd는 TLS가 없음. 도커 내부망의 clamav 컨테이너하고만 말하고 밖으로 안 나감 (compose에서 포트를 열지 않음)
        // nosemgrep: java.lang.security.audit.crypto.unencrypted-socket.unencrypted-socket
        try (Socket s = new Socket()) {
            s.connect(new InetSocketAddress(host, port), 3_000);
            s.setSoTimeout(timeoutMs);
            DataOutputStream out = new DataOutputStream(s.getOutputStream());
            out.write("zINSTREAM\0".getBytes(StandardCharsets.US_ASCII));
            for (int i = 0; i < bytes.length; i += CHUNK) {
                int n = Math.min(CHUNK, bytes.length - i);
                out.writeInt(n);
                out.write(bytes, i, n);
            }
            out.writeInt(0);
            out.flush();
            return new String(s.getInputStream().readNBytes(1024), StandardCharsets.UTF_8).replace("\0", "").trim();
        }
    }

    private static AppException unavailable() {
        return new AppException(HttpStatus.SERVICE_UNAVAILABLE, "UPLOAD_SCAN_UNAVAILABLE", "지금은 사진을 올릴 수 없습니다. 잠시 뒤 다시 해 주세요.");
    }
}
