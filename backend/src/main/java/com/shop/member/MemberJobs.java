package com.shop.member;

import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;
import org.springframework.transaction.support.TransactionTemplate;

/**
 * 매일 밤 (기본 03:30, 2026-12-12):
 * 1) 휴면 전환 — 정상 회원이 마지막 로그인(없으면 가입)에서 6개월 (DB 프로시저 PR_MEMBER_DORMANT, 한 트랜잭션).
 *    휴면 안내 메일(30일 전)은 알림 작업이 따로 만듦 (NotifyService '휴면예정').
 * 2) 적립금 소멸 — 만료일이 지난 적립·복원 건의 남은 금액 (회원마다 자기 트랜잭션, 소멸 1행 + 차감 상세).
 * 3) 개인정보 파기 — 탈퇴 회원(탈퇴 + shop.member.withdraw-keep-days, 회원마다 자기 트랜잭션) ·
 *    비회원(파기예정일) · 끝난 주문(5년, 주문마다) · 택배 기사 연락처(90일) · 주문 없는 알림(12개월).
 * 한 단계가 실패해도 다음 단계는 함.
 */
@Slf4j
@Component
@RequiredArgsConstructor
public class MemberJobs {

    private final MemberJobMapper mapper;
    private final TransactionTemplate tx;
    private final com.shop.admin.setting.GradeService grades;

    @Value("${shop.member.order-privacy-years:5}")
    private int orderPrivacyYears;
    @Value("${shop.member.courier-purge-days:90}")
    private int courierPurgeDays;
    @Value("${shop.member.notification-keep-months:12}")
    private int notificationKeepMonths;

    public record Run(int dormant, int members, int guests, int orders, int pointMembers, int grades) {
    }

    @Scheduled(cron = "${shop.member.job-cron:0 30 3 * * *}", zone = "Asia/Seoul")
    public void nightly() {
        Run r = runOnce();
        if (r.dormant() + r.members() + r.guests() + r.orders() + r.pointMembers() + r.grades() > 0) {
            log.info("회원 작업: 휴면 {}명, 적립금 소멸 {}명, 파기 회원 {}·비회원 {}·주문 {}, 등급 변경 {}명", r.dormant(), r.pointMembers(), r.members(), r.guests(), r.orders(), r.grades());
        }
    }

    public Run runOnce() {
        int dormant = step("휴면 전환", () -> tx.execute(s -> {
            int n = mapper.countDormantTargets();
            if (n > 0) mapper.callDormant();
            return n;
        }));
        int members = step("탈퇴 회원 파기", () -> {
            int n = 0;
            for (long id : mapper.memberPurgeTargets(500)) {
                Integer done = tx.execute(s -> {
                    if (mapper.purgeMember(id) != 1) return 0;
                    mapper.insertPurgeHistory(id);
                    return 1;
                });
                n += done == null ? 0 : done;
            }
            return n;
        });
        int points = step("적립금 소멸", () -> {
            int n = 0;
            for (long id : mapper.expiredPointMembers(500)) {
                Integer done = tx.execute(s -> expirePoints(id));
                n += done == null ? 0 : done;
            }
            return n;
        });
        int guests = step("비회원 파기", () -> tx.execute(s -> mapper.purgeGuests()));
        int orders = step("주문 파기", () -> {
            int n = 0;
            for (String no : mapper.orderPurgeTargets(orderPrivacyYears, 500)) {
                Integer done = tx.execute(s -> {
                    int c = mapper.purgeOrder(no);
                    if (c == 1) mapper.purgeOrderNotifications(no);
                    return c;
                });
                n += done == null ? 0 : done;
            }
            return n;
        });
        step("기사 연락처·알림 파기", () -> tx.execute(s -> {
            mapper.purgeCourier(courierPurgeDays);
            mapper.purgeNotifications(notificationKeepMonths);
            return 0;
        }));
        // 등급 갱신 (2026-12-17): 최근 N개월 구매확정 금액 기준 (V_MEMBER_GRADE_BASIS), 바뀐 회원은 회원기록에 등급변경
        int graded = step("등급 갱신", grades::applyChanges);
        return new Run(dormant, members, guests, orders, points, graded);
    }

    /** 회원 행을 잠그고(주문 적립금 사용과 한 줄로) 만료된 남은 금액을 소멸. 남은 게 없으면 0 */
    private int expirePoints(long memberId) {
        long total = mapper.lockTotalPoint(memberId);
        var sources = mapper.expiredSources(memberId);
        long amount = Math.min(total, sources.stream().mapToLong(MemberJobMapper.PointSource::remain).sum());
        if (amount <= 0) return 0;
        MemberJobMapper.ExpireRow row = new MemberJobMapper.ExpireRow();
        row.setMemberId(memberId);
        row.setAmount(amount);
        row.setBalanceAfter(total - amount);
        mapper.insertPointExpire(row);
        long left = amount;
        for (var src : sources) {
            if (left == 0) break;
            long take = Math.min(left, src.remain());
            mapper.insertPointUseDetail(row.getPointHistoryId(), src.pointHistoryId(), take);
            left -= take;
        }
        return 1;
    }

    private int step(String name, java.util.function.Supplier<Integer> work) {
        try {
            Integer n = work.get();
            return n == null ? 0 : n;
        } catch (RuntimeException e) {
            log.error("회원 작업 실패: {}", name, e);
            return 0;
        }
    }
}
