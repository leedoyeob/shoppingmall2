package com.shop.order;

import com.shop.common.AppException;
import com.shop.common.ImageStore;
import com.shop.common.VirusScanner;
import com.shop.config.ShopProperties;
import jakarta.servlet.http.HttpSession;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Component;
import org.springframework.web.multipart.MultipartFile;

import java.io.IOException;
import java.nio.file.Path;
import java.util.HashSet;
import java.util.List;
import java.util.Objects;
import java.util.Set;

/**
 * 반품·교환 첨부 사진 (shop.upload.dir/claims, 저장은 ImageStore). 주소는 /api/files/claims/{이름}.
 * 후기 사진과 달리 공개하지 않음: 올린 세션·그 주문 주인·관리자만 봄 (ClaimExtraController).
 * 신청에 붙일 수 있는 사진은 이 세션에서 올린 것만, 3장까지.
 */
@Component
public class ClaimPhotos {

    public static final String URL_PREFIX = "/api/files/claims/";
    private static final String SESSION_KEY = "claimUploads";

    private final ImageStore store;

    public ClaimPhotos(ShopProperties props, VirusScanner scanner) throws IOException {
        this.store = new ImageStore(Path.of(props.upload().dir(), "claims"), props.upload().maxBytes(), URL_PREFIX, "CLAIM_PHOTO", scanner);
    }

    public String save(HttpSession session, MultipartFile file) {
        String name = store.save(file);
        Set<String> mine = uploaded(session);
        mine.add(name);
        session.setAttribute(SESSION_KEY, mine);
        return URL_PREFIX + name;
    }

    public List<String> check(HttpSession session, List<String> urls) {
        List<String> list = urls == null ? List.of() : urls.stream().filter(Objects::nonNull).map(String::trim).filter(s -> !s.isEmpty()).toList();
        if (list.size() > 3) throw bad("사진은 3장까지 붙일 수 있습니다.");
        if (new HashSet<>(list).size() != list.size()) throw bad("같은 사진을 두 번 붙였습니다.");
        Set<String> mine = uploaded(session);
        for (String u : list) {
            String name = store.nameOf(u);
            if (name == null || !mine.contains(name)) throw bad("사진을 다시 올려 주세요.");
        }
        return list;
    }

    /** 이 세션이 올린 사진인지 */
    public boolean uploadedHere(HttpSession session, String name) {
        return session != null && uploaded(session).contains(name);
    }

    public Path file(String name) {
        return store.file(name);
    }

    @SuppressWarnings("unchecked")
    private static Set<String> uploaded(HttpSession session) {
        Object o = session.getAttribute(SESSION_KEY);
        return o instanceof Set<?> s ? new HashSet<>((Set<String>) s) : new HashSet<>();
    }

    private static AppException bad(String msg) {
        return new AppException(HttpStatus.BAD_REQUEST, "CLAIM_PHOTO", msg);
    }
}
