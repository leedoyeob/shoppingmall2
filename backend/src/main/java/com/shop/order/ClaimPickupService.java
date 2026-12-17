package com.shop.order;

import com.shop.common.AppException;
import com.shop.common.NotFoundException;
import com.shop.common.Phones;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.util.List;

/**
 * 회수지 바꾸기 (회수 상자.회수지*; 비어 있으면 배송 받은 곳에서 가져감).
 * 회수 기사가 가져가기 전(신청 승인, 마지막 회수 상자가 배송준비중·배송실패·배송취소)에만.
 * 배송실패·취소 상자에 적어 두면 관리자가 새 회수 상자를 만들 때 이어 씀 (AdminReturnService.createPickup) — 회수 실패 뒤 다시 회수.
 * 고객 사정 반품인데 제주·도서산간으로 바꾸면 회수 추가비가 달라져서 막음 (고객센터로).
 */
@Service
@RequiredArgsConstructor
public class ClaimPickupService {

    private final ClaimExtraMapper extras;
    private final ClaimMapper claims;
    private final OrderMapper orders;

    public record PickupInput(String name, String phone, String zipcode, String roadAddress, String addressDetail, String memo) {
    }

    @Transactional
    public void change(Owner owner, String orderNo, long claimId, PickupInput in, String ip) {
        ClaimExtraMapper.ClaimOwner c = extras.lockClaimOwner(claimId);
        if (c == null || !c.orderNo().equals(orderNo) || !owner.owns(c.memberId(), c.guestId())) throw new NotFoundException("신청을 찾을 수 없습니다.");
        if (!List.of("반품", "교환").contains(c.claimType())) throw conflict("PICKUP_TYPE", "반품·교환 신청만 회수지를 바꿀 수 있습니다.");
        if (!"승인".equals(c.claimStatus())) {
            throw conflict("PICKUP_STATE", "접수".equals(c.claimStatus()) ? "판매자가 신청을 승인하면 회수지를 바꿀 수 있습니다."
                    : "회수 기사가 이미 가져갔거나 끝난 신청입니다.");
        }
        ClaimExtraMapper.PickupBox box = extras.lockLastPickupBox(claimId);
        if (box == null) throw conflict("PICKUP_NO_BOX", "판매자가 회수를 접수하면 바꿀 수 있습니다. 잠시 뒤 다시 시도해 주세요.");
        if (!List.of("배송준비중", "배송실패", "배송취소").contains(box.shipmentStatus())) {
            throw conflict("PICKUP_STATE", "회수 기사에게 이미 넘어갔습니다. 고객센터로 문의해 주세요.");
        }
        String phone = Phones.normalize(in.phone());
        if (blank(in.name()) || in.name().trim().length() > 50) throw bad("이름을 확인해 주세요.");
        if (phone == null) throw bad("연락처를 확인해 주세요.");
        if (in.zipcode() == null || !in.zipcode().matches("\\d{5}")) throw bad("우편번호는 숫자 5자리입니다.");
        if (blank(in.roadAddress()) || in.roadAddress().trim().length() > 200) throw bad("주소를 확인해 주세요.");
        if (in.addressDetail() != null && in.addressDetail().length() > 200) throw bad("상세주소가 너무 깁니다.");
        if (in.memo() != null && in.memo().length() > 300) throw bad("요청사항은 300자까지입니다.");
        boolean seller = c.faultParty() != null && c.faultParty().startsWith("판매자");
        if (!seller && c.remoteReturnFee() == 0 && orders.remoteFee(in.zipcode()) > 0) {
            throw conflict("PICKUP_REMOTE", "제주·도서산간 지역은 회수 추가비가 있어 고객센터에서 바꿔 드립니다.");
        }
        extras.setPickup(box.dispatchId(), in.name().trim(), phone, in.zipcode(), in.roadAddress().trim(),
                blank(in.addressDetail()) ? null : in.addressDetail().trim(), blank(in.memo()) ? null : in.memo().trim(), owner.by());
        claims.insertHistory(orderNo, c.orderCode(), claimId, "회수지", null, "(" + in.zipcode() + ") " + in.roadAddress().trim(),
                "고객이 회수지 바꿈 (상자 " + box.dispatchId() + ")", ip);
    }

    private static boolean blank(String s) {
        return s == null || s.isBlank();
    }

    private static AppException bad(String msg) {
        return new AppException(HttpStatus.BAD_REQUEST, "VALIDATION", msg);
    }

    private static AppException conflict(String code, String msg) {
        return new AppException(HttpStatus.CONFLICT, code, msg);
    }
}
