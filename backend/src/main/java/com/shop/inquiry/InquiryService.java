package com.shop.inquiry;

import com.shop.common.AppException;
import com.shop.common.NotFoundException;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.util.List;
import java.util.Set;

/**
 * 고객 문의 (회원, 비회원은 인증한 주문 문의만). 1:1 문의 = 주문·배송·취소교환반품·상품문의, 상품 Q&A = 상품 상세에서 쓴 상품문의.
 * 고치기·지우기는 답변 전(대기)만. 상품문의가 아닌 문의는 늘 비밀글(상품 화면에 안 나옴).
 */
@Service
@RequiredArgsConstructor
public class InquiryService {

    public static final Set<String> TYPES = Set.of("주문", "배송", "취소교환반품", "상품문의");
    static final int MIN_LEN = 10;
    static final int MAX_LEN = 2000;
    static final int MAX_WAITING = 20;
    static final int QNA_PAGE = 10;

    private final InquiryMapper mapper;

    /** consultType 필수, orderNo·productId는 골랐을 때만, secret은 상품문의에서만 뜻이 있음 */
    public record Input(String consultType, String orderNo, Long productId, Boolean secret, String content) {
    }

    public List<InquiryMapper.Mine> mine(long memberId) {
        return mapper.findMine(memberId);
    }

    @Transactional
    public InquiryMapper.Mine write(long memberId, String loginId, Input in) {
        if (in == null || in.consultType() == null || !TYPES.contains(in.consultType())) {
            throw bad("문의 종류는 주문·배송·취소교환반품·상품문의 중 하나입니다.");
        }
        String content = content(in.content());
        String orderNo = in.orderNo() == null || in.orderNo().isBlank() ? null : in.orderNo().trim();
        Long productId = in.productId();
        boolean product = "상품문의".equals(in.consultType());
        if (product && productId == null) throw bad("어떤 상품에 대한 문의인지 골라 주세요.");
        if ("취소교환반품".equals(in.consultType()) && orderNo == null) throw bad("취소·교환·반품 문의는 주문을 골라 주세요.");
        if (orderNo != null && !mapper.isMyOrder(memberId, orderNo)) throw new NotFoundException("주문을 찾을 수 없습니다.");
        if (productId != null) {
            if (orderNo != null) {
                if (!mapper.orderHasProduct(orderNo, productId)) throw bad("그 주문에 담긴 상품이 아닙니다.");
            } else if (!mapper.productVisible(productId)) {
                throw new NotFoundException("상품을 찾을 수 없습니다.");
            }
        }
        if (mapper.countWaiting(memberId) >= MAX_WAITING) {
            throw new AppException(HttpStatus.CONFLICT, "INQUIRY_TOO_MANY", "답변을 기다리는 문의가 " + MAX_WAITING + "건이라 더 쓸 수 없습니다. 답변을 받은 뒤 써 주세요.");
        }
        String secret = !product || Boolean.TRUE.equals(in.secret()) ? "Y" : "N";
        mapper.insert(memberId, new InquiryMapper.NewRow(in.consultType(), orderNo, productId, secret, content), loginId);
        return mapper.findMineOne(memberId, mapper.lastId());
    }

    /** 글·비밀글만 고침 (종류·주문·상품은 그대로) */
    @Transactional
    public InquiryMapper.Mine update(long memberId, String loginId, long consultId, Input in) {
        InquiryMapper.Mine cur = mapper.findMineOne(memberId, consultId);
        if (cur == null) throw new NotFoundException("문의를 찾을 수 없습니다.");
        String content = content(in == null ? null : in.content());
        String secret = !"상품문의".equals(cur.consultType()) || Boolean.TRUE.equals(in.secret()) ? "Y" : "N";
        if (mapper.updateMine(memberId, consultId, content, secret, loginId) != 1) throw answered();
        return mapper.findMineOne(memberId, consultId);
    }

    @Transactional
    public void delete(long memberId, long consultId) {
        if (mapper.findMineOne(memberId, consultId) == null) throw new NotFoundException("문의를 찾을 수 없습니다.");
        if (mapper.deleteMine(memberId, consultId) != 1) throw answered();
    }

    // ── 비회원 (2026-12-12): 주문 조회 인증(GuestAccess)한 그 주문에 대해서만 쓰고 봄. 늘 비밀글, 고치기 없이 대기면 지우기만

    public List<InquiryMapper.Mine> guestList(long guestId, String orderNo) {
        return mapper.findGuest(guestId, orderNo);
    }

    @Transactional
    public InquiryMapper.Mine guestWrite(long guestId, String orderNo, Input in) {
        if (in == null || in.consultType() == null || !TYPES.contains(in.consultType())) {
            throw bad("문의 종류는 주문·배송·취소교환반품·상품문의 중 하나입니다.");
        }
        String content = content(in.content());
        if (!mapper.isGuestOrder(guestId, orderNo)) throw new NotFoundException("주문을 찾을 수 없습니다.");
        Long productId = in.productId();
        if ("상품문의".equals(in.consultType()) && productId == null) throw bad("어떤 상품에 대한 문의인지 골라 주세요.");
        if (productId != null && !mapper.orderHasProduct(orderNo, productId)) throw bad("그 주문에 담긴 상품이 아닙니다.");
        if (mapper.countGuestWaiting(guestId) >= MAX_WAITING) {
            throw new AppException(HttpStatus.CONFLICT, "INQUIRY_TOO_MANY", "답변을 기다리는 문의가 " + MAX_WAITING + "건이라 더 쓸 수 없습니다. 답변을 받은 뒤 써 주세요.");
        }
        mapper.insertGuest(guestId, new InquiryMapper.NewRow(in.consultType(), orderNo, productId, "Y", content));
        return mapper.findGuestOne(guestId, orderNo, mapper.lastId());
    }

    @Transactional
    public void guestDelete(long guestId, String orderNo, long consultId) {
        if (mapper.findGuestOne(guestId, orderNo, consultId) == null) throw new NotFoundException("문의를 찾을 수 없습니다.");
        if (mapper.deleteGuest(guestId, orderNo, consultId) != 1) throw answered();
    }

    public record ProductQna(List<InquiryMapper.Qna> rows, int total, int page, int size) {
    }

    public ProductQna forProduct(long productId, Long memberId, int page) {
        int p = Math.max(0, page);
        return new ProductQna(mapper.findForProduct(productId, memberId, p * QNA_PAGE, QNA_PAGE), mapper.countForProduct(productId), p, QNA_PAGE);
    }

    private static String content(String s) {
        String c = s == null ? "" : s.strip();
        if (c.length() < MIN_LEN) throw bad("문의 내용을 " + MIN_LEN + "자 이상 써 주세요.");
        if (c.length() > MAX_LEN) throw bad("문의 내용은 " + String.format("%,d", MAX_LEN) + "자까지입니다.");
        return c;
    }

    private static AppException answered() {
        return new AppException(HttpStatus.CONFLICT, "INQUIRY_ANSWERED", "답변이 시작된 문의는 고치거나 지울 수 없습니다. 새 문의를 써 주세요.");
    }

    private static AppException bad(String msg) {
        return new AppException(HttpStatus.BAD_REQUEST, "VALIDATION", msg);
    }
}
