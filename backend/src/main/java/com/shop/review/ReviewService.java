package com.shop.review;

import com.shop.common.AppException;
import com.shop.common.NotFoundException;
import jakarta.servlet.http.HttpSession;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.transaction.support.TransactionSynchronization;
import org.springframework.transaction.support.TransactionSynchronizationManager;

import java.util.ArrayList;
import java.util.List;
import java.util.Set;

/**
 * 상품후기 (회원). 구매확정한 상품 줄 하나에 후기 하나 — 비회원 주문은 후기 없음 (DB: 후기는 회원ID 필수, 그 주문의 회원 본인만).
 * 고쳐도 관리자 숨김·답변은 그대로. 지우면 행과 사진 파일을 지움 (후기를 가리키는 표가 없음).
 */
@Service
@RequiredArgsConstructor
public class ReviewService {

    public static final int MIN_CONTENT = 10;
    public static final int MAX_CONTENT = 2000;
    private static final Set<String> SIZES = Set.of("작아요", "정사이즈", "커요");
    private static final int PAGE = 10;

    private final ReviewMapper reviews;
    private final ReviewPhotos photos;

    public record Input(String orderNo, Integer orderCode, Integer rating, String content, String sizeFeedback,
                        Integer height, Integer weight, List<String> photos) {
    }

    public record Mine(List<ReviewMapper.WritableLine> writable, List<ReviewMapper.MyReview> written) {
    }

    public Mine mine(long memberId) {
        return new Mine(reviews.findWritable(memberId), reviews.findMine(memberId, null));
    }

    @Transactional
    public ReviewMapper.MyReview write(long memberId, Input in, HttpSession session) {
        if (in.orderNo() == null || in.orderCode() == null) bad("후기를 쓸 상품을 골라 주세요.");
        ReviewMapper.LineState line = reviews.findLine(in.orderNo(), in.orderCode());
        if (line == null || line.memberId() == null || line.memberId() != memberId) throw new NotFoundException("주문 상품을 찾을 수 없습니다.");
        if (!line.confirmed()) throw new AppException(HttpStatus.CONFLICT, "REVIEW_NOT_CONFIRMED", "구매확정한 상품에만 후기를 쓸 수 있습니다.");
        if (line.reviewId() != null) throw new AppException(HttpStatus.CONFLICT, "REVIEW_EXISTS", "이 상품에는 이미 후기를 썼습니다. 내 후기에서 고쳐 주세요.");
        List<String> ph = photos.check(session, in.photos(), List.of());
        ReviewMapper.ReviewRow row = row(memberId, null, line.orderNo(), line.orderCode(), line.productId(), in, ph);
        reviews.insert(row);
        return reviews.findMine(memberId, row.getReviewId()).getFirst();
    }

    @Transactional
    public ReviewMapper.MyReview update(long memberId, long reviewId, Input in, HttpSession session) {
        ReviewMapper.MyReview old = own(memberId, reviewId);
        List<String> before = photoList(old);
        List<String> ph = photos.check(session, in.photos(), before);
        if (reviews.update(row(memberId, reviewId, old.orderNo(), old.orderCode(), old.productId(), in, ph)) != 1) {
            throw new NotFoundException("후기를 찾을 수 없습니다.");
        }
        List<String> dropped = new ArrayList<>(before);
        dropped.removeAll(ph);
        afterCommit(() -> photos.remove(dropped));
        return reviews.findMine(memberId, reviewId).getFirst();
    }

    @Transactional
    public void delete(long memberId, long reviewId) {
        ReviewMapper.MyReview old = own(memberId, reviewId);
        if (reviews.delete(reviewId, memberId) != 1) throw new NotFoundException("후기를 찾을 수 없습니다.");
        List<String> files = photoList(old);
        afterCommit(() -> photos.remove(files));
    }

    // ── 상품 상세

    public record ProductReviews(ReviewMapper.Summary summary, List<ReviewMapper.PublicReview> items, int page, boolean hasMore) {
    }

    public ProductReviews forProduct(long productId, String sort, boolean photoOnly, int page) {
        String s = "high".equals(sort) || "low".equals(sort) ? sort : "new";
        int p = Math.max(0, page);
        List<ReviewMapper.PublicReview> rows = reviews.findPublic(productId, s, photoOnly, p * PAGE, PAGE + 1);
        boolean more = rows.size() > PAGE;
        return new ProductReviews(reviews.findSummary(productId), more ? rows.subList(0, PAGE) : rows, p, more);
    }

    // ── 안쪽

    private ReviewMapper.MyReview own(long memberId, long reviewId) {
        List<ReviewMapper.MyReview> r = reviews.findMine(memberId, reviewId);
        if (r.isEmpty()) throw new NotFoundException("후기를 찾을 수 없습니다.");
        return r.getFirst();
    }

    private static List<String> photoList(ReviewMapper.MyReview r) {
        List<String> l = new ArrayList<>();
        for (String u : new String[]{r.photo1(), r.photo2(), r.photo3()}) if (u != null) l.add(u);
        return l;
    }

    private static ReviewMapper.ReviewRow row(long memberId, Long reviewId, String orderNo, int orderCode, long productId, Input in, List<String> ph) {
        int rating = in.rating() == null ? 0 : in.rating();
        if (rating < 1 || rating > 5) bad("별점을 1~5점 중에서 골라 주세요.");
        String content = in.content() == null ? "" : in.content().strip();
        if (content.length() < MIN_CONTENT) bad("후기는 " + MIN_CONTENT + "자 이상 써 주세요.");
        if (content.length() > MAX_CONTENT) bad("후기는 " + String.format("%,d", MAX_CONTENT) + "자까지 쓸 수 있습니다.");
        String size = in.sizeFeedback() == null || in.sizeFeedback().isBlank() ? null : in.sizeFeedback();
        if (size != null && !SIZES.contains(size)) bad("사이즈 느낌을 다시 골라 주세요.");
        if (in.height() != null && (in.height() < 100 || in.height() > 230)) bad("키는 100~230cm로 적어 주세요.");
        if (in.weight() != null && (in.weight() < 20 || in.weight() > 200)) bad("몸무게는 20~200kg로 적어 주세요.");
        return ReviewMapper.ReviewRow.builder()
                .reviewId(reviewId).orderNo(orderNo).orderCode(orderCode).productId(productId).memberId(memberId)
                .rating(rating).content(content).sizeFeedback(size).height(in.height()).weight(in.weight())
                .photo1(ph.size() > 0 ? ph.get(0) : null).photo2(ph.size() > 1 ? ph.get(1) : null).photo3(ph.size() > 2 ? ph.get(2) : null)
                .by("member:" + memberId).build();
    }

    private static void afterCommit(Runnable r) {
        if (!TransactionSynchronizationManager.isSynchronizationActive()) {
            r.run();
            return;
        }
        TransactionSynchronizationManager.registerSynchronization(new TransactionSynchronization() {
            @Override
            public void afterCommit() {
                r.run();
            }
        });
    }

    private static void bad(String msg) {
        throw new AppException(HttpStatus.BAD_REQUEST, "VALIDATION", msg);
    }
}
