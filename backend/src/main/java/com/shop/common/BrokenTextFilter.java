package com.shop.common;

import jakarta.servlet.FilterChain;
import jakarta.servlet.ReadListener;
import jakarta.servlet.ServletException;
import jakarta.servlet.ServletInputStream;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletRequestWrapper;
import jakarta.servlet.http.HttpServletResponse;
import org.springframework.core.Ordered;
import org.springframework.core.annotation.Order;
import org.springframework.stereotype.Component;
import org.springframework.web.filter.OncePerRequestFilter;

import java.io.BufferedReader;
import java.io.ByteArrayInputStream;
import java.io.IOException;
import java.io.InputStreamReader;
import java.nio.ByteBuffer;
import java.nio.charset.CharacterCodingException;
import java.nio.charset.CodingErrorAction;
import java.nio.charset.StandardCharsets;
import java.util.Map;

/**
 * 깨진 글자(U+FFFD '�', 또는 UTF-8이 아닌 바이트)가 섞인 입력을 /api 입구에서 막음 → 400 BROKEN_TEXT.
 * 다른 인코딩(EUC-KR 등)으로 보낸 글자나 복사·붙여넣기 중 깨진 글자가 그대로 DB에 저장되는 것을 막기 위함.
 * 검사 대상: 주소의 검색값·폼 칸(multipart의 글자 칸 포함), JSON 본문.
 * 파일(사진·CSV)은 검사하지 않음 (CSV는 업로드 기능이 MS949도 읽음).
 */
@Component
@Order(Ordered.HIGHEST_PRECEDENCE + 20)
public class BrokenTextFilter extends OncePerRequestFilter {

    static final char BROKEN = '\uFFFD';
    private static final int MAX_BODY = 2 * 1024 * 1024;   // JSON 본문은 이보다 작음. 넘으면 검사 없이 통과

    @Override
    protected boolean shouldNotFilter(HttpServletRequest req) {
        return !req.getRequestURI().startsWith("/api/");
    }

    @Override
    protected void doFilterInternal(HttpServletRequest req, HttpServletResponse res, FilterChain chain)
            throws ServletException, IOException {
        HttpServletRequest next = req;
        String type = req.getContentType();
        if (type != null && type.toLowerCase().startsWith("application/json")
                && req.getContentLengthLong() >= 0 && req.getContentLengthLong() <= MAX_BODY) {
            byte[] body = req.getInputStream().readAllBytes();
            if (broken(body)) {
                reject(res);
                return;
            }
            next = new CachedBody(req, body);
        }
        Map<String, String[]> params;
        try {
            params = next.getParameterMap();
        } catch (RuntimeException e) {
            // multipart 크기 초과 등: 여기서 처리하지 않고 넘김 → Spring이 같은 오류를 원래대로 처리 (예: 사진 5MB 초과 400)
            chain.doFilter(next, res);
            return;
        }
        for (Map.Entry<String, String[]> e : params.entrySet()) {
            if (broken(e.getKey())) {
                reject(res);
                return;
            }
            for (String v : e.getValue()) {
                if (broken(v)) {
                    reject(res);
                    return;
                }
            }
        }
        chain.doFilter(next, res);
    }

    /** UTF-8로 읽을 수 없거나 '�'가 들어 있으면 true */
    static boolean broken(byte[] utf8) {
        try {
            String s = StandardCharsets.UTF_8.newDecoder()
                    .onMalformedInput(CodingErrorAction.REPORT)
                    .onUnmappableCharacter(CodingErrorAction.REPORT)
                    .decode(ByteBuffer.wrap(utf8)).toString();
            // JSON 안에 \ufffd 로 적어 보낸 경우도 막음
            return broken(s) || s.toLowerCase().contains("\\ufffd");
        } catch (CharacterCodingException e) {
            return true;
        }
    }

    static boolean broken(String s) {
        return s != null && s.indexOf(BROKEN) >= 0;
    }

    private static void reject(HttpServletResponse res) throws IOException {
        res.setStatus(HttpServletResponse.SC_BAD_REQUEST);
        res.setContentType("application/json;charset=UTF-8");
        res.getWriter().write("{\"code\":\"BROKEN_TEXT\",\"rule\":null,\"message\":\"깨진 글자(�)가 들어 있습니다. 내용을 다시 입력해 주세요.\"}");
    }

    /** 이미 읽은 본문을 다음 단계가 다시 읽을 수 있게 */
    private static final class CachedBody extends HttpServletRequestWrapper {
        private final byte[] body;

        CachedBody(HttpServletRequest req, byte[] body) {
            super(req);
            this.body = body;
        }

        @Override
        public ServletInputStream getInputStream() {
            ByteArrayInputStream in = new ByteArrayInputStream(body);
            return new ServletInputStream() {
                @Override public int read() { return in.read(); }
                @Override public int read(byte[] b, int off, int len) { return in.read(b, off, len); }
                @Override public boolean isFinished() { return in.available() == 0; }
                @Override public boolean isReady() { return true; }
                @Override public void setReadListener(ReadListener l) { throw new UnsupportedOperationException(); }
            };
        }

        @Override
        public BufferedReader getReader() {
            return new BufferedReader(new InputStreamReader(getInputStream(), StandardCharsets.UTF_8));
        }

        @Override
        public int getContentLength() { return body.length; }

        @Override
        public long getContentLengthLong() { return body.length; }
    }
}
