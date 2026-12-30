package com.shop.review;

import lombok.Builder;
import lombok.Getter;
import lombok.Setter;
import org.apache.ibatis.annotations.Mapper;
import org.apache.ibatis.annotations.Param;

import java.time.LocalDateTime;
import java.util.List;

/** 상품후기. SQL: mapper/review/ReviewMapper.xml */
@Mapper
public interface ReviewMapper {

    // ── 고객

    /** 후기를 쓸 수 있는 줄: 내 주문 중 구매확정한 줄이고 아직 후기가 없음 */
    List<WritableLine> findWritable(@Param("memberId") long memberId);

    record WritableLine(String orderNo, int orderCode, long productId, String productName, String optionName, String imageUrl,
                        LocalDateTime confirmedAt) {
    }

    /** 후기를 쓰려는 줄 (내 주문인지·구매확정했는지·이미 썼는지) */
    LineState findLine(@Param("orderNo") String orderNo, @Param("orderCode") int orderCode);

    record LineState(String orderNo, int orderCode, long productId, Long memberId, boolean confirmed, Long reviewId) {
    }

    void insert(ReviewRow r);

    int update(ReviewRow r);

    @Getter
    @Builder
    class ReviewRow {
        @Setter
        private Long reviewId;
        private String orderNo;
        private int orderCode;
        private long productId;
        private long memberId;
        private int rating;
        private String content;
        private String sizeFeedback;
        private Integer height;
        private Integer weight;
        private String photo1;
        private String photo2;
        private String photo3;
        private String by;
    }

    int delete(@Param("reviewId") long reviewId, @Param("memberId") long memberId);

    List<MyReview> findMine(@Param("memberId") long memberId, @Param("reviewId") Long reviewId);

    record MyReview(long reviewId, String orderNo, int orderCode, long productId, String productName, String optionName, String imageUrl,
                    int rating, String content, String sizeFeedback, Integer height, Integer weight,
                    String photo1, String photo2, String photo3, String displayStatus, String adminReply,
                    LocalDateTime createdAt, LocalDateTime updatedAt) {
    }

    // ── 상품 상세 (보임 상태만)

    Summary findSummary(@Param("productId") long productId);

    /** 별점 1~5 건수, 사이즈 느낌 건수 */
    record Summary(int count, Double average, int star1, int star2, int star3, int star4, int star5,
                   int small, int fit, int large, int withPhoto) {
    }

    List<PublicReview> findPublic(@Param("productId") long productId, @Param("sort") String sort, @Param("photoOnly") boolean photoOnly,
                                  @Param("offset") int offset, @Param("limit") int limit);

    /** writer: 아이디 앞 두 글자만 (개인정보) */
    record PublicReview(long reviewId, int rating, String content, String sizeFeedback, Integer height, Integer weight,
                        String photo1, String photo2, String photo3, String optionName, String writer,
                        LocalDateTime createdAt, String adminReply) {
    }

    /** 첫 화면: 최근 후기 (상품마다 3개까지, 별점으로 거르지 않음) */
    List<HomeReview> findForHome(@Param("limit") int limit);

    record HomeReview(long reviewId, long productId, String productName, String imageUrl, int rating, String content,
                      String optionName, String writer, LocalDateTime createdAt) {
    }

    // ── 관리자

    List<AdminReview> findForAdmin(@Param("f") AdminFilter f, @Param("offset") int offset, @Param("limit") int limit);

    int countForAdmin(@Param("f") AdminFilter f);

    record AdminFilter(String status, String reply, Integer rating, String q) {
    }

    record AdminReview(long reviewId, String orderNo, int orderCode, long productId, String productName, String optionName,
                       String loginId, int rating, String content, String sizeFeedback, Integer height, Integer weight,
                       String photo1, String photo2, String photo3, String displayStatus, String adminReply, String replyAdminId,
                       LocalDateTime createdAt, LocalDateTime updatedAt) {
    }

    int setStatus(@Param("reviewId") long reviewId, @Param("status") String status, @Param("by") String by);

    /** reply가 null이면 답변 지우기 */
    int setReply(@Param("reviewId") long reviewId, @Param("reply") String reply, @Param("adminId") String adminId);
}
