package com.shop.admin.member;

import com.shop.admin.AdminActor;
import com.shop.common.AppException;
import com.shop.common.NotFoundException;
import com.shop.config.ShopProperties;
import lombok.RequiredArgsConstructor;
import org.springframework.dao.DuplicateKeyException;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;

import java.time.LocalDate;
import java.time.LocalDateTime;
import java.util.ArrayList;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Set;

/**
 * 관리자 회원·쿠폰 처리. 모두 AdminActor 안에서 (DB 연결에 처리자를 붙여 회원이력·쿠폰이력·고친사람이 관리자로 남음).
 * 관리자기록은 처리마다 1행 (이유가 있으면 이유 칸에).
 */
@Service
@RequiredArgsConstructor
public class AdminMemberService {

    static final int MAX_ISSUE = 1000;
    static final long MAX_POINT_GRANT = 1_000_000;

    private final AdminMemberMapper mapper;
    private final AdminActor actor;
    private final ShopProperties props;

    // ── 회원 ──

    public void unlock(String adminId, String ip, long memberId) {
        actor.run(adminId, ip, () -> {
            requireMember(memberId);
            if (mapper.unlock(memberId, adminId) != 1) throw conflict("MEMBER_NOT_LOCKED", "잠기지 않은 회원입니다.");
            mapper.insertLogWithReason(adminId, "수정", "회원", String.valueOf(memberId), 1, "잠김", "잠금해제", null, ip);
        });
    }

    /** 정지: 정상 회원만, 이유 필수, 끝나는 날은 비우면 무기한 (자동으로 풀지는 않음 — 관리자가 해제) */
    public void suspend(String adminId, String ip, long memberId, String reason, LocalDate until) {
        String r = reason(reason);
        if (until != null && !until.isAfter(LocalDate.now())) throw bad("정지 끝나는 날은 내일 이후로 골라 주세요.");
        actor.run(adminId, ip, () -> {
            String st = requireMember(memberId);
            if (!"정상".equals(st)) throw conflict("MEMBER_STATUS", "정상 회원만 정지할 수 있습니다 (지금: " + st + ").");
            mapper.suspend(memberId, until == null ? null : until.atTime(23, 59, 59), r, adminId);
            mapper.insertLogWithReason(adminId, "수정", "회원", String.valueOf(memberId), 1, "정상", "정지" + (until == null ? "" : "~" + until), r, ip);
        });
    }

    public void resume(String adminId, String ip, long memberId, String reason) {
        String r = reason(reason);
        actor.run(adminId, ip, () -> {
            String st = requireMember(memberId);
            if (!"정지".equals(st)) throw conflict("MEMBER_STATUS", "정지된 회원이 아닙니다 (지금: " + st + ").");
            mapper.resume(memberId, adminId);
            mapper.insertLogWithReason(adminId, "수정", "회원", String.valueOf(memberId), 1, "정지", "정상", r, ip);
        });
    }

    /** 적립금 지급: 적립 1행 (만료 = 오늘 + 적립금 유효일수). 빼기는 하지 않음 (쓴 내역과 짝이 맞아야 해서) */
    public long grantPoint(String adminId, String ip, long memberId, long amount, String reason) {
        String r = reason(reason);
        if (amount < 1 || amount > MAX_POINT_GRANT) throw bad("지급 금액은 1원 ~ 1,000,000원입니다.");
        if (r.length() > 100) throw bad("이유는 100자까지입니다.");
        return actor.run(adminId, ip, () -> {
            String st = requireMember(memberId);
            if (!"정상".equals(st)) throw conflict("MEMBER_STATUS", "정상 회원에게만 적립금을 줄 수 있습니다 (지금: " + st + ").");
            long balance = mapper.lockPointBalance(memberId);
            mapper.insertPointGrant(memberId, amount, balance + amount, "관리자 지급: " + r, LocalDate.now().plusDays(props.point().validDays()), adminId);
            mapper.insertLogWithReason(adminId, "등록", "적립금", String.valueOf(memberId), 1, String.valueOf(balance), String.valueOf(balance + amount), r, ip);
            return balance + amount;
        });
    }

    private String requireMember(long memberId) {
        String st = mapper.lockStatus(memberId);
        if (st == null) throw new NotFoundException("회원을 찾을 수 없습니다.");
        return st;
    }

    // ── 쿠폰 ──

    public record CouponForm(String couponName, String discountType, Long discountValue, Long minOrderAmount, Long maxDiscountAmount,
                             String targetType, Long targetCategoryId, Long targetProductId, Boolean stackable, String validityType,
                             Integer validDays, LocalDate validFrom, LocalDate validTo, LocalDate issueEnd, Integer perMemberLimit,
                             Integer totalIssueLimit) {
    }

    public AdminMemberMapper.CouponRow createCoupon(String adminId, String ip, CouponForm f) {
        if (f == null) throw bad("쿠폰 내용을 보내 주세요.");
        String name = f.couponName() == null ? "" : f.couponName().strip();
        if (name.isEmpty() || name.length() > 100) throw bad("쿠폰 이름은 1~100자입니다.");
        boolean rate = "정률".equals(f.discountType());
        if (!rate && !"정액".equals(f.discountType())) throw bad("할인 방식은 정액·정률 중 하나입니다.");
        long value = f.discountValue() == null ? 0 : f.discountValue();
        if (rate ? value < 1 || value > 90 : value < 100 || value > 1_000_000) {
            throw bad(rate ? "할인율은 1~90%입니다." : "할인 금액은 100원 ~ 1,000,000원입니다.");
        }
        long min = f.minOrderAmount() == null ? 0 : f.minOrderAmount();
        if (min < 0) throw bad("최소 주문 금액은 0원 이상입니다.");
        if (!rate && min > 0 && value >= min) throw bad("할인 금액이 최소 주문 금액보다 작아야 합니다.");
        Long max = rate ? f.maxDiscountAmount() : null;
        if (max != null && max < 100) throw bad("최대 할인 금액은 100원 이상입니다 (없으면 비워 두세요).");
        String target = f.targetType() == null ? "전체" : f.targetType();
        Long cat = null, prod = null;
        switch (target) {
            case "전체" -> { }
            case "카테고리" -> {
                cat = f.targetCategoryId();
                if (cat == null || !mapper.categoryExists(cat)) throw bad("카테고리를 골라 주세요.");
            }
            case "상품" -> {
                prod = f.targetProductId();
                if (prod == null || !mapper.productExists(prod)) throw bad("상품을 찾을 수 없습니다.");
            }
            default -> throw bad("적용 대상은 전체·카테고리·상품 중 하나입니다.");
        }
        LocalDate today = LocalDate.now();
        LocalDate issueEnd = f.issueEnd() == null ? today.plusMonths(1) : f.issueEnd();
        if (!issueEnd.isAfter(today) || issueEnd.isAfter(today.plusYears(1))) throw bad("발급 끝나는 날은 내일부터 1년 안입니다.");
        String vt = f.validityType() == null ? "발급후일수" : f.validityType();
        LocalDateTime vFrom = null, vTo = null;
        Integer days = null;
        if ("발급후일수".equals(vt)) {
            days = f.validDays() == null ? 30 : f.validDays();
            if (days < 1 || days > 365) throw bad("받은 뒤 쓸 수 있는 날은 1~365일입니다.");
        } else if ("고정기간".equals(vt)) {
            if (f.validFrom() == null || f.validTo() == null || !f.validTo().isAfter(f.validFrom())) throw bad("사용 기간(시작·끝)을 골라 주세요.");
            if (f.validTo().isBefore(issueEnd)) throw bad("사용 끝나는 날은 발급 끝나는 날 이후여야 합니다 (받자마자 못 쓰게 됨).");
            vFrom = f.validFrom().atStartOfDay();
            vTo = f.validTo().atTime(23, 59, 59);
        } else {
            throw bad("유효기간 방식은 발급후일수·고정기간 중 하나입니다.");
        }
        int per = f.perMemberLimit() == null ? 1 : f.perMemberLimit();
        if (per < 1 || per > 10) throw bad("회원당 받을 수 있는 장수는 1~10장입니다.");
        Integer total = f.totalIssueLimit();
        if (total != null && (total < 1 || total > 1_000_000)) throw bad("전체 발급 한도는 1장 이상입니다 (없으면 비워 두세요).");
        var row = new AdminMemberMapper.NewCoupon(name, target, cat, prod, Boolean.FALSE.equals(f.stackable()) ? "N" : "Y",
                rate ? "정률" : "정액", value, min, max, vt, vFrom, vTo, days, issueEnd.atTime(23, 59, 59), per, total);
        long id = actor.run(adminId, ip, () -> {
            mapper.insertCoupon(row, adminId);
            long newId = mapper.lastId();
            mapper.insertLogWithReason(adminId, "등록", "쿠폰", String.valueOf(newId), 1, null, name, null, ip);
            return newId;
        });
        return mapper.findCoupon(id);
    }

    /** 발급중 ↔ 발급중지, 끝내기(종료)는 되돌릴 수 없음. 이미 받은 쿠폰은 만료일까지 그대로 씀 */
    public AdminMemberMapper.CouponRow setCouponStatus(String adminId, String ip, long couponId, String to) {
        AdminMemberMapper.CouponRow c = mapper.findCoupon(couponId);
        if (c == null) throw new NotFoundException("쿠폰을 찾을 수 없습니다.");
        String from = c.couponStatus();
        boolean ok = switch (to == null ? "" : to) {
            case "발급중지" -> "발급중".equals(from);
            case "발급중" -> "발급중지".equals(from) && c.issueEndAt().isAfter(LocalDateTime.now());
            case "종료" -> !"종료".equals(from);
            default -> false;
        };
        if (!ok) throw conflict("COUPON_STATUS", "'" + from + "' 쿠폰을 '" + to + "'(으)로 바꿀 수 없습니다.");
        actor.run(adminId, ip, () -> {
            if (mapper.setCouponStatus(couponId, from, to, adminId) != 1) throw conflict("COUPON_STATUS", "그사이 쿠폰 상태가 바뀌었습니다. 새로 고쳐 주세요.");
            mapper.insertLogWithReason(adminId, "수정", "쿠폰", String.valueOf(couponId), 1, from, to, null, ip);
        });
        return mapper.findCoupon(couponId);
    }

    public record IssueBody(String loginIds, Long gradeId, String requestKey) {
    }

    public record IssueResult(int issued, List<String> skipped, List<String> notFound, AdminMemberMapper.CouponRow coupon) {
    }

    /**
     * 발급: 아이디 여러 개(쉼표·줄바꿈) 또는 등급 전체 — 정상 회원만, 한 번에 1,000명까지.
     * 회원당 한도를 이미 채운 회원은 건너뜀. 전체 한도를 넘으면 하나도 안 줌. requestKey가 같으면 두 번 눌러도 한 번만 (회원별 중복발급방지키)
     */
    public IssueResult issue(String adminId, String ip, long couponId, IssueBody b) {
        if (b == null || b.requestKey() == null || b.requestKey().isBlank() || b.requestKey().length() > 60) throw bad("요청 키가 필요합니다.");
        AdminMemberMapper.CouponRow c = mapper.findCoupon(couponId);
        if (c == null) throw new NotFoundException("쿠폰을 찾을 수 없습니다.");
        if (!"Y".equals(c.manualIssueYn())) throw conflict("COUPON_AUTO_ONLY", "자동 발급 쿠폰은 관리자가 따로 줄 수 없습니다.");
        if (!"발급중".equals(c.couponStatus())) throw conflict("COUPON_STATUS", "발급중인 쿠폰만 줄 수 있습니다 (지금: " + c.couponStatus() + ").");
        if (!c.issueEndAt().isAfter(LocalDateTime.now())) throw conflict("COUPON_STATUS", "발급 기간이 끝난 쿠폰입니다.");
        List<AdminMemberMapper.Target> targets;
        List<String> notFound = new ArrayList<>();
        if (b.gradeId() != null) {
            targets = mapper.targetsByGrade(b.gradeId(), MAX_ISSUE + 1);
        } else {
            Set<String> ids = new LinkedHashSet<>();
            for (String s : (b.loginIds() == null ? "" : b.loginIds()).split("[,\\s]+")) if (!s.isBlank()) ids.add(s.trim().toLowerCase());
            if (ids.isEmpty()) throw bad("받을 회원 아이디를 쓰거나 등급을 골라 주세요.");
            if (ids.size() > MAX_ISSUE) throw bad("한 번에 " + MAX_ISSUE + "명까지 줄 수 있습니다.");
            targets = mapper.targetsByLoginIds(new ArrayList<>(ids));
            Set<String> found = new java.util.HashSet<>();
            for (var t : targets) found.add(t.loginId());
            for (String s : ids) if (!found.contains(s)) notFound.add(s);
        }
        if (targets.size() > MAX_ISSUE) throw bad("대상이 " + MAX_ISSUE + "명이 넘습니다. 아이디로 나눠서 주세요.");
        if (targets.isEmpty()) throw bad("줄 수 있는 정상 회원이 없습니다." + (notFound.isEmpty() ? "" : " (없거나 정상이 아닌 아이디: " + String.join(", ", notFound) + ")"));
        String key = b.requestKey().trim();
        IssueResult r = actor.run(adminId, ip, () -> {
            List<AdminMemberMapper.Target> todo = new ArrayList<>();
            List<String> skipped = new ArrayList<>();
            for (var t : targets) {
                if (mapper.heldCount(couponId, t.memberId()) >= c.perMemberLimit()) skipped.add(t.loginId());
                else todo.add(t);
            }
            AdminMemberMapper.CouponRow now = mapper.findCoupon(couponId);
            if (now.totalIssueLimit() != null && now.issuedCount() + todo.size() > now.totalIssueLimit()) {
                throw conflict("COUPON_LIMIT", "전체 발급 한도를 넘습니다 (남은 " + (now.totalIssueLimit() - now.issuedCount()) + "장, 줄 회원 " + todo.size() + "명).");
            }
            int n = 0;
            for (var t : todo) {
                try {
                    n += mapper.issue(couponId, t.memberId(), adminId, "admin:" + key + ":" + t.memberId(), mapper.expiresAtNow(couponId));
                } catch (DuplicateKeyException e) {
                    skipped.add(t.loginId());   // 같은 요청을 두 번 보냄
                }
            }
            mapper.insertLogWithReason(adminId, "등록", "쿠폰발급", String.valueOf(couponId), n, null,
                    b.gradeId() != null ? "등급 " + b.gradeId() : n + "명", null, ip);
            return new IssueResult(n, skipped, notFound, null);
        });
        return new IssueResult(r.issued(), r.skipped(), r.notFound(), mapper.findCoupon(couponId));
    }

    private static String reason(String s) {
        String r = s == null ? "" : s.strip();
        if (r.length() < 2) throw bad("이유를 써 주세요.");
        if (r.length() > 500) throw bad("이유는 500자까지입니다.");
        return r;
    }

    private static AppException bad(String msg) {
        return new AppException(HttpStatus.BAD_REQUEST, "VALIDATION", msg);
    }

    private static AppException conflict(String code, String msg) {
        return new AppException(HttpStatus.CONFLICT, code, msg);
    }
}
