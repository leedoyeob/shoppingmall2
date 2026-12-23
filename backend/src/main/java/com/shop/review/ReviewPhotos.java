package com.shop.review;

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
 * 후기 사진 파일 (shop.upload.dir/reviews, 저장은 ImageStore). 주소는 /api/files/reviews/{이름}.
 * 후기에 붙일 수 있는 사진: 이 세션에서 올린 것 또는 그 후기에 이미 있던 것 (남이 올린 사진 주소를 가져다 쓰지 못하게).
 */
@Component
public class ReviewPhotos {

    public static final String URL_PREFIX = "/api/files/reviews/";
    private static final String SESSION_KEY = "reviewUploads";

    private final ImageStore store;

    public ReviewPhotos(ShopProperties props, VirusScanner scanner) throws IOException {
        this.store = new ImageStore(Path.of(props.upload().dir(), "reviews"), props.upload().maxBytes(), URL_PREFIX, "REVIEW_PHOTO", scanner);
    }

    /** 저장하고 주소를 돌려줌 */
    public String save(HttpSession session, MultipartFile file) {
        String name = store.save(file);
        Set<String> mine = uploaded(session);
        mine.add(name);
        session.setAttribute(SESSION_KEY, mine);
        return URL_PREFIX + name;
    }

    /** 후기에 붙일 사진 주소 확인: 3장까지, 겹치지 않게, 이 세션이 올렸거나 이미 그 후기에 있던 것 */
    public List<String> check(HttpSession session, List<String> urls, List<String> already) {
        List<String> list = urls == null ? List.of() : urls.stream().filter(Objects::nonNull).map(String::trim).filter(s -> !s.isEmpty()).toList();
        if (list.size() > 3) throw bad("사진은 3장까지 붙일 수 있습니다.");
        if (new HashSet<>(list).size() != list.size()) throw bad("같은 사진을 두 번 붙였습니다.");
        Set<String> mine = uploaded(session);
        for (String u : list) {
            String name = store.nameOf(u);
            if (name == null || !(mine.contains(name) || already.contains(u))) throw bad("사진을 다시 올려 주세요.");
        }
        return list;
    }

    /** 파일 경로 (보여 주기용). 이름 모양이 아니면 null */
    public Path file(String name) {
        return store.file(name);
    }

    /** 후기를 지우거나 사진을 뺐을 때 (실패해도 넘어감) */
    public void remove(List<String> urls) {
        urls.forEach(store::remove);
    }

    @SuppressWarnings("unchecked")
    private static Set<String> uploaded(HttpSession session) {
        Object o = session.getAttribute(SESSION_KEY);
        return o instanceof Set<?> s ? new HashSet<>((Set<String>) s) : new HashSet<>();
    }

    private static AppException bad(String msg) {
        return new AppException(HttpStatus.BAD_REQUEST, "REVIEW_PHOTO", msg);
    }
}
