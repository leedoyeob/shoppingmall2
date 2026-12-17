package com.shop.inquiry;

import org.apache.ibatis.annotations.Mapper;
import org.apache.ibatis.annotations.Param;

import java.time.LocalDateTime;
import java.util.List;

/**
 * 문의 (DB 상담 CONSULTATION): 1:1 문의(주문·배송·취소교환반품·상품문의)와 상품 Q&A가 같은 표.
 * 상품 Q&A = 문의종류 '상품문의' + 상품ID, 비밀글이 아니면 상품 상세에 보임. 화면에서 쓰는 들어온곳은 '게시판'.
 * 칸 순서 = 레코드 순서 (MyBatis 생성자 자동 연결).
 */
@Mapper
public interface InquiryMapper {

    record Mine(long consultId, String consultType, String consultStatus, String orderNo, Long productId, String productName,
                String secretYn, String inquiryContent, String answerContent, LocalDateTime startedAt, LocalDateTime endedAt,
                LocalDateTime updatedAt) {
    }

    List<Mine> findMine(@Param("memberId") long memberId);

    Mine findMineOne(@Param("memberId") long memberId, @Param("consultId") long consultId);

    /** 상품 Q&A 한 줄. 비밀글이면 본인 것만 글·답변을 채움 */
    record Qna(long consultId, String writer, String consultStatus, String secretYn, boolean mine, String inquiryContent,
               String answerContent, LocalDateTime startedAt, LocalDateTime endedAt) {
    }

    List<Qna> findForProduct(@Param("productId") long productId, @Param("memberId") Long memberId,
                             @Param("offset") int offset, @Param("limit") int limit);

    int countForProduct(@Param("productId") long productId);

    /** 회원 본인 주문인지 (주문 문의를 쓸 때) */
    boolean isMyOrder(@Param("memberId") long memberId, @Param("orderNo") String orderNo);

    /** 그 주문에 담긴 상품인지 */
    boolean orderHasProduct(@Param("orderNo") String orderNo, @Param("productId") long productId);

    /** 손님에게 보이는 상품인지 (판매중·품절) */
    boolean productVisible(@Param("productId") long productId);

    int countWaiting(@Param("memberId") long memberId);

    record NewRow(String consultType, String orderNo, Long productId, String secretYn, String content) {
    }

    int insert(@Param("memberId") long memberId, @Param("r") NewRow r, @Param("by") String by);

    long lastId();

    /** 답변 전(대기)일 때만 고침·지움 → 1이 아니면 없거나 이미 답변이 시작됨 */
    int updateMine(@Param("memberId") long memberId, @Param("consultId") long consultId, @Param("content") String content,
                   @Param("secretYn") String secretYn, @Param("by") String by);

    int deleteMine(@Param("memberId") long memberId, @Param("consultId") long consultId);

    // ── 비회원 (주문 조회 인증한 그 주문의 문의만, 2026-12-12)

    List<Mine> findGuest(@Param("guestId") long guestId, @Param("orderNo") String orderNo);

    Mine findGuestOne(@Param("guestId") long guestId, @Param("orderNo") String orderNo, @Param("consultId") long consultId);

    boolean isGuestOrder(@Param("guestId") long guestId, @Param("orderNo") String orderNo);

    int countGuestWaiting(@Param("guestId") long guestId);

    int insertGuest(@Param("guestId") long guestId, @Param("r") NewRow r);

    int deleteGuest(@Param("guestId") long guestId, @Param("orderNo") String orderNo, @Param("consultId") long consultId);

    // ── 관리자 ──

    /** types = 볼 수 있는 문의종류 (메뉴 권한에 따라), status = 대기·진행중·완료·답변전(대기+진행중) */
    record AdminFilter(List<String> types, String status, String type, String q) {
    }

    record AdminRow(long consultId, String consultType, String consultStatus, String consultChannel, String writer,
                    String loginId, String orderNo, Long productId, String productName, String secretYn, String inquiryContent,
                    String answerContent, String adminId, String adminName, LocalDateTime startedAt, LocalDateTime endedAt,
                    long waitHours) {
    }

    List<AdminRow> findForAdmin(@Param("f") AdminFilter f, @Param("offset") int offset, @Param("limit") int limit);

    int countForAdmin(@Param("f") AdminFilter f);

    AdminRow findAdminOne(@Param("consultId") long consultId);

    record Counts(long waiting, long inProgress, long overdue) {
    }

    /** 대기·진행중·24시간 넘게 답 없는 것 (볼 수 있는 종류만) */
    Counts counts(@Param("types") List<String> types);

    /** 담당하기: 대기 → 진행중 */
    int take(@Param("consultId") long consultId, @Param("adminId") String adminId);

    /** 답변 등록·고치기 → 완료 (완료일시는 처음 완료 때만) */
    int answer(@Param("consultId") long consultId, @Param("adminId") String adminId, @Param("answer") String answer);
}
