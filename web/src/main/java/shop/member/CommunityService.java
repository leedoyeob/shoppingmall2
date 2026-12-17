package shop.member;

import java.util.ArrayList;
import java.util.List;
import java.util.Map;

import org.springframework.stereotype.Service;
import org.springframework.web.multipart.MultipartFile;

import shop.Db;
import shop.ShopException;

/**
 * 후기·찜·문의 (2026-12-17, 관리자 화면(React) 백엔드의 ReviewService·WishController·InquiryService와 같은 규칙).
 * DB가 다시 확인: 후기는 그 주문의 회원 본인 -20508, 구매확정한 줄만 -20509, 줄 하나에 후기 하나 (UQ_REVIEW_LINE), 찜 중복 UX_INTEREST_WISH.
 */
@Service
public class CommunityService {
    public static final int REVIEW_MIN = 10, REVIEW_MAX = 2000, WISH_MAX = 200, INQ_MIN = 10, INQ_MAX = 2000, INQ_WAITING_MAX = 20;
    public static final List<String> SIZES = List.of("작아요", "정사이즈", "커요");
    public static final List<String> INQ_TYPES = List.of("상품문의", "주문", "배송", "취소교환반품");
    private final Db db;
    private final ReviewPhotos photos;

    public CommunityService(Db db, ReviewPhotos photos) {
        this.db = db;
        this.photos = photos;
    }

    // ── 후기 ─────────────────────────────────────

    public record ReviewIn(int rating, String content, String size, Integer height, Integer weight) {}

    /** 후기를 쓸 수 있는 줄: 구매확정, 0원 증정 줄 아님, 아직 후기 없음 */
    public List<Map<String, Object>> writable(long memberId) {
        return db.list("""
                SELECT d.ORDER_NO, d.ORDER_CODE, d.PRODUCT_ID, d.PRODUCT_NAME, d.OPTION_NAME, d.IMAGE_URL, DATE_FORMAT(d.ITEM_CONFIRMED_AT, '%Y-%m-%d') CONFIRMED
                  FROM ORDERS o JOIN ORDER_DETAIL d ON d.ORDER_NO = o.ORDER_NO
                 WHERE o.MEMBER_ID = ? AND d.ITEM_CONFIRMED_AT IS NOT NULL AND IFNULL(d.BONUS_YN, 'N') = 'N'
                   AND NOT EXISTS (SELECT 1 FROM REVIEW r WHERE r.ORDER_NO = d.ORDER_NO AND r.ORDER_CODE = d.ORDER_CODE)
                 ORDER BY d.ITEM_CONFIRMED_AT DESC, d.ORDER_NO DESC, d.ORDER_CODE""", memberId);
    }

    private static final String MINE = """
            SELECT r.REVIEW_ID, r.ORDER_NO, r.ORDER_CODE, r.PRODUCT_ID, d.PRODUCT_NAME, d.OPTION_NAME, d.IMAGE_URL, r.RATING, r.CONTENT,
                   r.SIZE_FEEDBACK, r.HEIGHT, r.WEIGHT, r.PHOTO_URL_1, r.PHOTO_URL_2, r.PHOTO_URL_3, r.DISPLAY_STATUS, r.ADMIN_REPLY,
                   DATE_FORMAT(r.CREATED_AT, '%Y-%m-%d') CREATED
              FROM REVIEW r JOIN ORDER_DETAIL d ON d.ORDER_NO = r.ORDER_NO AND d.ORDER_CODE = r.ORDER_CODE
             WHERE r.MEMBER_ID = ?""";

    public List<Map<String, Object>> myReviews(long memberId) {
        return db.list(MINE + " ORDER BY r.CREATED_AT DESC, r.REVIEW_ID DESC", memberId).stream().map(CommunityService::withPhotos).toList();
    }

    public Map<String, Object> myReview(long memberId, long reviewId) {
        Map<String, Object> r = db.one(MINE + " AND r.REVIEW_ID = ?", memberId, reviewId);
        if (r == null) throw new ShopException("후기를 찾을 수 없어요");
        return withPhotos(r);
    }

    /** 후기를 쓸 줄 (내 주문, 구매확정, 후기 없음) */
    public Map<String, Object> line(long memberId, String orderNo, int orderCode) {
        Map<String, Object> l = db.one("""
                SELECT d.ORDER_NO, d.ORDER_CODE, d.PRODUCT_ID, d.PRODUCT_NAME, d.OPTION_NAME, d.IMAGE_URL, o.MEMBER_ID,
                       d.ITEM_CONFIRMED_AT IS NOT NULL AND IFNULL(d.BONUS_YN, 'N') = 'N' CONFIRMED,
                       (SELECT r.REVIEW_ID FROM REVIEW r WHERE r.ORDER_NO = d.ORDER_NO AND r.ORDER_CODE = d.ORDER_CODE) REVIEW_ID
                  FROM ORDERS o JOIN ORDER_DETAIL d ON d.ORDER_NO = o.ORDER_NO WHERE d.ORDER_NO = ? AND d.ORDER_CODE = ?""", orderNo, orderCode);
        if (l == null || l.get("MEMBER_ID") == null || ((Number) l.get("MEMBER_ID")).longValue() != memberId) throw new ShopException("주문 상품을 찾을 수 없어요");
        if (((Number) l.get("CONFIRMED")).intValue() != 1) throw new ShopException("구매확정한 상품에만 후기를 쓸 수 있어요");
        if (l.get("REVIEW_ID") != null) throw new ShopException("이 상품에는 이미 후기를 썼어요. 내 후기에서 고쳐 주세요");
        return l;
    }

    public long writeReview(long memberId, String ip, String orderNo, int orderCode, ReviewIn in, List<MultipartFile> files) {
        ReviewIn v = check(in);
        Map<String, Object> l = line(memberId, orderNo, orderCode);
        List<String> ph = photos.saveAll(files, 3);
        try {
            return db.tx(null, ip, () -> {
                db.update("""
                        INSERT INTO REVIEW (ORDER_NO, ORDER_CODE, PRODUCT_ID, MEMBER_ID, RATING, CONTENT, SIZE_FEEDBACK, HEIGHT, WEIGHT, DISPLAY_STATUS,
                                            PHOTO_URL_1, PHOTO_URL_2, PHOTO_URL_3, CREATED_BY, UPDATED_BY)
                        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, '노출', ?, ?, ?, ?, ?)""",
                        orderNo, orderCode, l.get("PRODUCT_ID"), memberId, v.rating(), v.content(), v.size(), v.height(), v.weight(),
                        at(ph, 0), at(ph, 1), at(ph, 2), "member:" + memberId, "member:" + memberId);
                return db.num("SELECT LAST_INSERT_ID()");
            });
        } catch (RuntimeException e) {
            photos.removeAll(ph);
            throw e;
        }
    }

    /** 고쳐도 관리자 숨김·답변은 그대로. keep = 남길 기존 사진 주소, 새 사진을 더해 3장까지 */
    public void updateReview(long memberId, String ip, long reviewId, ReviewIn in, List<String> keep, List<MultipartFile> files) {
        ReviewIn v = check(in);
        Map<String, Object> old = myReview(memberId, reviewId);
        @SuppressWarnings("unchecked") List<String> before = (List<String>) old.get("PHOTOS");
        List<String> kept = before.stream().filter(u -> keep != null && keep.contains(u)).toList();
        List<String> added = photos.saveAll(files, 3 - kept.size());
        List<String> ph = new ArrayList<>(kept);
        ph.addAll(added);
        try {
            db.txRun(null, ip, () -> {
                if (db.update("""
                        UPDATE REVIEW SET RATING = ?, CONTENT = ?, SIZE_FEEDBACK = ?, HEIGHT = ?, WEIGHT = ?, PHOTO_URL_1 = ?, PHOTO_URL_2 = ?, PHOTO_URL_3 = ?,
                                          UPDATED_BY = ?, UPDATED_AT = NOW()
                         WHERE REVIEW_ID = ? AND MEMBER_ID = ?""",
                        v.rating(), v.content(), v.size(), v.height(), v.weight(), at(ph, 0), at(ph, 1), at(ph, 2), "member:" + memberId, reviewId, memberId) != 1)
                    throw new ShopException("후기를 찾을 수 없어요");
            });
        } catch (RuntimeException e) {
            photos.removeAll(added);
            throw e;
        }
        photos.removeAll(before.stream().filter(u -> !kept.contains(u)).toList());
    }

    public void deleteReview(long memberId, String ip, long reviewId) {
        Map<String, Object> old = myReview(memberId, reviewId);
        db.txRun(null, ip, () -> {
            if (db.update("DELETE FROM REVIEW WHERE REVIEW_ID = ? AND MEMBER_ID = ?", reviewId, memberId) != 1) throw new ShopException("후기를 찾을 수 없어요");
        });
        @SuppressWarnings("unchecked") List<String> ph = (List<String>) old.get("PHOTOS");
        photos.removeAll(ph);
    }

    private static ReviewIn check(ReviewIn in) {
        if (in.rating() < 1 || in.rating() > 5) throw new ShopException("별점을 1~5점 중에서 골라 주세요");
        String c = in.content() == null ? "" : in.content().strip();
        if (c.length() < REVIEW_MIN) throw new ShopException("후기는 " + REVIEW_MIN + "자 이상 써 주세요");
        if (c.length() > REVIEW_MAX) throw new ShopException("후기는 " + String.format("%,d", REVIEW_MAX) + "자까지 쓸 수 있어요");
        String size = in.size() == null || in.size().isBlank() ? null : in.size();
        if (size != null && !SIZES.contains(size)) throw new ShopException("사이즈 느낌을 다시 골라 주세요");
        if (in.height() != null && (in.height() < 100 || in.height() > 230)) throw new ShopException("키는 100~230cm로 적어 주세요");
        if (in.weight() != null && (in.weight() < 20 || in.weight() > 200)) throw new ShopException("몸무게는 20~200kg로 적어 주세요");
        return new ReviewIn(in.rating(), c, size, in.height(), in.weight());
    }

    // ── 상품 상세: 후기 요약·목록, 상품 Q&A ─────────────

    public Map<String, Object> reviewSummary(long productId) {
        Map<String, Object> s = db.one("""
                SELECT COUNT(*) CNT, ROUND(AVG(RATING), 1) AVG,
                       IFNULL(SUM(RATING = 5), 0) S5, IFNULL(SUM(RATING = 4), 0) S4, IFNULL(SUM(RATING = 3), 0) S3, IFNULL(SUM(RATING = 2), 0) S2, IFNULL(SUM(RATING = 1), 0) S1,
                       IFNULL(SUM(SIZE_FEEDBACK = '작아요'), 0) SMALL, IFNULL(SUM(SIZE_FEEDBACK = '정사이즈'), 0) FIT, IFNULL(SUM(SIZE_FEEDBACK = '커요'), 0) LARGE,
                       IFNULL(SUM(PHOTO_URL_1 IS NOT NULL), 0) WITH_PHOTO
                  FROM REVIEW WHERE PRODUCT_ID = ? AND DISPLAY_STATUS = '노출'""", productId);
        s.put("STARS", s.get("AVG") == null ? 0 : (int) Math.round(((Number) s.get("AVG")).doubleValue()));   // 화면의 별 개수 (평균 반올림)
        return s;
    }

    /** sort: new·high·low, 한 쪽 10개 + 다음 쪽이 있는지 보려고 하나 더 */
    public List<Map<String, Object>> reviews(long productId, String sort, boolean photoOnly, int page) {
        String order = switch (sort) { case "high" -> "r.RATING DESC, "; case "low" -> "r.RATING ASC, "; default -> ""; };
        return db.list("""
                SELECT r.REVIEW_ID, r.RATING, r.CONTENT, r.SIZE_FEEDBACK, r.HEIGHT, r.WEIGHT, r.PHOTO_URL_1, r.PHOTO_URL_2, r.PHOTO_URL_3, d.OPTION_NAME,
                       IFNULL(m.NICKNAME, CONCAT(LEFT(IFNULL(m.LOGIN_ID, m.MEMBER_NAME), 2), '***')) WRITER, DATE_FORMAT(r.CREATED_AT, '%Y-%m-%d') CREATED, r.ADMIN_REPLY
                  FROM REVIEW r JOIN MEMBER m ON m.MEMBER_ID = r.MEMBER_ID JOIN ORDER_DETAIL d ON d.ORDER_NO = r.ORDER_NO AND d.ORDER_CODE = r.ORDER_CODE
                 WHERE r.PRODUCT_ID = ? AND r.DISPLAY_STATUS = '노출'""" + (photoOnly ? " AND r.PHOTO_URL_1 IS NOT NULL" : "")
                + " ORDER BY " + order + "r.CREATED_AT DESC, r.REVIEW_ID DESC LIMIT 11 OFFSET ?", productId, Math.max(0, page) * 10)
                .stream().map(CommunityService::withPhotos).toList();
    }

    /** 상품 Q&A: 비밀글은 쓴 사람만 내용이 보임 */
    public List<Map<String, Object>> qna(long productId, Long memberId, int page) {
        return db.list("""
                SELECT c.CONSULT_ID, c.CONSULT_STATUS, c.SECRET_YN, c.MEMBER_ID <=> ? MINE,
                       CASE WHEN c.MEMBER_ID IS NULL THEN '비회원' ELSE IFNULL(m.NICKNAME, CONCAT(LEFT(IFNULL(m.LOGIN_ID, m.MEMBER_NAME), 2), '***')) END WRITER,
                       CASE WHEN c.SECRET_YN = 'N' OR c.MEMBER_ID <=> ? THEN c.INQUIRY_CONTENT END CONTENT,
                       CASE WHEN c.SECRET_YN = 'N' OR c.MEMBER_ID <=> ? THEN c.ANSWER_CONTENT END ANSWER,
                       DATE_FORMAT(c.STARTED_AT, '%Y-%m-%d') CREATED
                  FROM CONSULTATION c LEFT JOIN MEMBER m ON m.MEMBER_ID = c.MEMBER_ID
                 WHERE c.PRODUCT_ID = ? AND c.CONSULT_TYPE = '상품문의'
                 ORDER BY c.STARTED_AT DESC, c.CONSULT_ID DESC LIMIT 11 OFFSET ?""", memberId, memberId, memberId, productId, Math.max(0, page) * 10);
    }

    public long qnaCount(long productId) {
        return db.num("SELECT COUNT(*) FROM CONSULTATION WHERE PRODUCT_ID = ? AND CONSULT_TYPE = '상품문의'", productId);
    }

    // ── 찜 ─────────────────────────────────────

    public boolean wished(long memberId, long productId) {
        return db.num("SELECT COUNT(*) FROM INTEREST WHERE MEMBER_ID = ? AND PRODUCT_ID = ? AND INTEREST_TYPE = '찜'", memberId, productId) > 0;
    }

    /** 찜했으면 빼고, 안 했으면 넣음. 돌려주는 값 = 지금 찜한 상태 */
    public boolean toggleWish(long memberId, String ip, long productId) {
        return db.tx(null, ip, () -> {
            if (db.update("DELETE FROM INTEREST WHERE MEMBER_ID = ? AND PRODUCT_ID = ? AND INTEREST_TYPE = '찜'", memberId, productId) > 0) return false;
            if (db.num("SELECT COUNT(*) FROM INTEREST WHERE MEMBER_ID = ? AND INTEREST_TYPE = '찜'", memberId) >= WISH_MAX)
                throw new ShopException("찜은 " + WISH_MAX + "개까지예요. 안 쓰는 찜을 지워 주세요");
            if (db.update("""
                    INSERT INTO INTEREST (MEMBER_ID, PRODUCT_ID, INTEREST_TYPE, CREATED_BY, UPDATED_BY)
                    SELECT ?, p.PRODUCT_ID, '찜', ?, ? FROM PRODUCT p WHERE p.PRODUCT_ID = ? AND p.SALE_TYPE = '판매' AND p.PRODUCT_STATUS IN ('판매중', '품절')""",
                    memberId, "member:" + memberId, "member:" + memberId, productId) == 0) throw new ShopException("판매하지 않는 상품이에요");
            return true;
        });
    }

    public void removeWish(long memberId, long productId) {
        db.update("DELETE FROM INTEREST WHERE MEMBER_ID = ? AND PRODUCT_ID = ? AND INTEREST_TYPE = '찜'", memberId, productId);
    }

    // ── 문의 (1:1 문의 + 상품 Q&A) ─────────────────

    public List<Map<String, Object>> myInquiries(long memberId) {
        return db.list("""
                SELECT c.CONSULT_ID, c.CONSULT_TYPE, c.CONSULT_STATUS, c.ORDER_NO, c.PRODUCT_ID, p.PRODUCT_NAME, c.SECRET_YN, c.INQUIRY_CONTENT, c.ANSWER_CONTENT,
                       DATE_FORMAT(c.STARTED_AT, '%Y-%m-%d %H:%i') STARTED, DATE_FORMAT(c.ENDED_AT, '%Y-%m-%d %H:%i') ENDED
                  FROM CONSULTATION c LEFT JOIN PRODUCT p ON p.PRODUCT_ID = c.PRODUCT_ID
                 WHERE c.MEMBER_ID = ? ORDER BY c.STARTED_AT DESC, c.CONSULT_ID DESC""", memberId);
    }

    /** 문의 쓰기에서 고를 주문 (최근 6개월) */
    public List<Map<String, Object>> recentOrders(long memberId) {
        return db.list("""
                SELECT o.ORDER_NO, CONCAT(MIN(d.PRODUCT_NAME), IF(COUNT(*) > 1, CONCAT(' 외 ', COUNT(*) - 1, '건'), '')) ITEMS
                  FROM ORDERS o JOIN ORDER_DETAIL d ON d.ORDER_NO = o.ORDER_NO
                 WHERE o.MEMBER_ID = ? AND o.ORDERED_AT >= NOW() - INTERVAL 6 MONTH
                 GROUP BY o.ORDER_NO ORDER BY o.ORDER_NO DESC LIMIT 30""", memberId);
    }

    /** 상품문의만 공개/비밀을 고름, 나머지는 늘 비밀글 */
    public long writeInquiry(long memberId, String loginId, String ip, String type, String orderNo, Long productId, boolean secret, String content) {
        if (!INQ_TYPES.contains(type)) throw new ShopException("문의 종류를 골라 주세요");
        String c = inqContent(content);
        String no = orderNo == null || orderNo.isBlank() ? null : orderNo.trim();
        boolean product = "상품문의".equals(type);
        if (product && productId == null) throw new ShopException("어떤 상품에 대한 문의인지 골라 주세요");
        if ("취소교환반품".equals(type) && no == null) throw new ShopException("취소·교환·반품 문의는 주문을 골라 주세요");
        if (no != null && db.num("SELECT COUNT(*) FROM ORDERS WHERE ORDER_NO = ? AND MEMBER_ID = ?", no, memberId) == 0) throw new ShopException("주문을 찾을 수 없어요");
        if (productId != null) {
            if (no != null) {
                if (db.num("SELECT COUNT(*) FROM ORDER_DETAIL WHERE ORDER_NO = ? AND PRODUCT_ID = ?", no, productId) == 0) throw new ShopException("그 주문에 담긴 상품이 아니에요");
            } else if (db.num("SELECT COUNT(*) FROM PRODUCT WHERE PRODUCT_ID = ? AND PRODUCT_STATUS IN ('판매중', '품절')", productId) == 0) {
                throw new ShopException("상품을 찾을 수 없어요");
            }
        }
        return db.tx(null, ip, () -> {
            if (db.num("SELECT COUNT(*) FROM CONSULTATION WHERE MEMBER_ID = ? AND CONSULT_STATUS = '대기'", memberId) >= INQ_WAITING_MAX)
                throw new ShopException("답변을 기다리는 문의가 " + INQ_WAITING_MAX + "건이라 더 쓸 수 없어요. 답변을 받은 뒤 써 주세요");
            db.update("""
                    INSERT INTO CONSULTATION (MEMBER_ID, ORDER_NO, PRODUCT_ID, CONSULT_STATUS, STARTED_AT, CONSULT_CHANNEL, CONSULT_TYPE, SECRET_YN, INQUIRY_CONTENT, CREATED_BY, UPDATED_BY)
                    VALUES (?, ?, ?, '대기', NOW(), '게시판', ?, ?, ?, ?, ?)""",
                    memberId, no, productId, type, !product || secret ? "Y" : "N", c, loginId, loginId);
            return db.num("SELECT LAST_INSERT_ID()");
        });
    }

    /** 글·비밀글만 고침, 답변 전(대기)만 */
    public void updateInquiry(long memberId, String loginId, String ip, long consultId, boolean secret, String content) {
        String c = inqContent(content);
        Map<String, Object> cur = db.one("SELECT CONSULT_TYPE FROM CONSULTATION WHERE CONSULT_ID = ? AND MEMBER_ID = ?", consultId, memberId);
        if (cur == null) throw new ShopException("문의를 찾을 수 없어요");
        String s = !"상품문의".equals(cur.get("CONSULT_TYPE")) || secret ? "Y" : "N";
        db.txRun(null, ip, () -> {
            if (db.update("UPDATE CONSULTATION SET INQUIRY_CONTENT = ?, SECRET_YN = ?, UPDATED_BY = ? WHERE CONSULT_ID = ? AND MEMBER_ID = ? AND CONSULT_STATUS = '대기'",
                    c, s, loginId, consultId, memberId) != 1) throw answered();
        });
    }

    public void deleteInquiry(long memberId, String ip, long consultId) {
        if (db.num("SELECT COUNT(*) FROM CONSULTATION WHERE CONSULT_ID = ? AND MEMBER_ID = ?", consultId, memberId) == 0) throw new ShopException("문의를 찾을 수 없어요");
        db.txRun(null, ip, () -> {
            if (db.update("DELETE FROM CONSULTATION WHERE CONSULT_ID = ? AND MEMBER_ID = ? AND CONSULT_STATUS = '대기'", consultId, memberId) != 1) throw answered();
        });
    }

    private static String inqContent(String s) {
        String c = s == null ? "" : s.strip();
        if (c.length() < INQ_MIN) throw new ShopException("문의 내용을 " + INQ_MIN + "자 이상 써 주세요");
        if (c.length() > INQ_MAX) throw new ShopException("문의 내용은 " + String.format("%,d", INQ_MAX) + "자까지예요");
        return c;
    }

    private static ShopException answered() {
        return new ShopException("답변이 시작된 문의는 고치거나 지울 수 없어요. 새 문의를 써 주세요");
    }

    // ── 도우미 ─────────────────────────────────────

    private static Map<String, Object> withPhotos(Map<String, Object> r) {
        List<String> l = new ArrayList<>();
        for (String k : List.of("PHOTO_URL_1", "PHOTO_URL_2", "PHOTO_URL_3")) if (r.get(k) != null) l.add((String) r.get(k));
        r.put("PHOTOS", l);
        return r;
    }

    private static String at(List<String> l, int i) {
        return l.size() > i ? l.get(i) : null;
    }
}
