package com.shop.notify;

import com.shop.auth.LoginMember;
import com.shop.common.AppException;
import com.shop.common.NotFoundException;
import lombok.RequiredArgsConstructor;
import org.springframework.dao.DuplicateKeyException;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;

import java.util.List;

/**
 * 고객: 재입고 알림 신청·취소·목록 + 받은 알림함 (회원만).
 * 신청은 지금 살 수 없는 옵션만 (숨김 옵션·판매중지 상품 제외). 다시 살 수 있게 되면 알림 처리가 한 번 보내고 '보냄'으로 바꿈.
 */
@RestController
@RequiredArgsConstructor
public class RestockController {

    static final int MAX_WAITING = 50;

    private final NotifyMapper mapper;

    public record RestockBody(Long productId, Integer optionSeq) {
    }

    public record RestockState(long interestId, long productId, int optionSeq) {
    }

    @PostMapping("/api/restock")
    public RestockState add(@AuthenticationPrincipal LoginMember m, @RequestBody RestockBody b) {
        if (b == null || b.productId() == null || b.optionSeq() == null) throw bad("상품과 옵션을 골라 주세요.");
        long pid = b.productId();
        int seq = b.optionSeq();
        NotifyMapper.OptionState s = mapper.optionState(pid, seq);
        if (s == null || "숨김".equals(s.optionStatus()) || "판매중지".equals(s.productStatus())) throw new NotFoundException("판매하지 않는 옵션입니다.");
        Long have = mapper.findWaiting(m.memberId(), pid, seq);
        if (have != null) return new RestockState(have, pid, seq);
        if ("판매중".equals(s.productStatus()) && "판매중".equals(s.optionStatus()) && s.stockQty() > 0) {
            throw new AppException(HttpStatus.CONFLICT, "IN_STOCK", "지금 살 수 있는 옵션입니다. 장바구니에 담아 주세요.");
        }
        if (mapper.countWaiting(m.memberId()) >= MAX_WAITING) {
            throw new AppException(HttpStatus.CONFLICT, "RESTOCK_FULL", "재입고 알림은 " + MAX_WAITING + "개까지 신청할 수 있습니다.");
        }
        try {
            mapper.insertRestock(m.memberId(), pid, seq);
        } catch (DuplicateKeyException e) {
            // 두 번 눌러 동시에 들어옴
        }
        return new RestockState(mapper.findWaiting(m.memberId(), pid, seq), pid, seq);
    }

    @DeleteMapping("/api/restock/{interestId}")
    public void cancel(@AuthenticationPrincipal LoginMember m, @PathVariable long interestId) {
        if (mapper.cancelRestock(m.memberId(), interestId) != 1) throw new NotFoundException("기다리는 재입고 알림이 아닙니다.");
    }

    /** 상품 상세: 이 상품에서 내가 기다리는 옵션 (취소하려면 신청 번호가 필요해서 같이) */
    @GetMapping("/api/restock/options")
    public List<RestockState> waitingOptions(@AuthenticationPrincipal LoginMember m, @RequestParam long productId) {
        return mapper.waitingOptions(m.memberId(), productId);
    }

    @GetMapping("/api/mypage/restock")
    public List<NotifyMapper.RestockRow> mine(@AuthenticationPrincipal LoginMember m) {
        return mapper.myRestocks(m.memberId());
    }

    @GetMapping("/api/mypage/notifications")
    public List<NotifyMapper.MyNotification> notifications(@AuthenticationPrincipal LoginMember m) {
        return mapper.mine(m.memberId(), 50);
    }

    private static AppException bad(String msg) {
        return new AppException(HttpStatus.BAD_REQUEST, "VALIDATION", msg);
    }
}
