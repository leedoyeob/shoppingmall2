package com.shop.admin.promo;

import com.shop.admin.AdminActor;
import com.shop.admin.AdminMapper;
import com.shop.admin.LoginAdmin;
import com.shop.common.AppException;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;

import java.time.LocalDateTime;
import java.util.List;
import java.util.Set;

/**
 * 관리자 메뉴 '상품' → 프로모션.
 *   특가: 기간 동안 상품 판매가를 특가로 (목록·상세·장바구니·주문 모두). 특가 < 지금 판매가 (DB -20403)
 *   1+1: 기간 동안 그 상품을 사면 같은 옵션을 같은 수량 0원으로 더 줌 (재고는 두 배 필요)
 *   사은품: 상품금액(특가 반영, 쿠폰 전)이 기준 이상이면 비매품 상품 1개 (DB -20402: 비매품만). 사은품이 다 나가면 조용히 빠짐
 * 한 상품에 기간이 겹치는 특가·1+1은 하나만. 종류·대상 상품·사은품은 만든 뒤 못 바꿈 (새로 만들기). 지우지 않고 '멈춤'.
 * 이미 판 주문은 주문할 때 값 그대로 (행사를 고쳐도 바뀌지 않음).
 */
@Service
@RequiredArgsConstructor
public class PromoService {

    static final Set<String> TYPES = Set.of("특가", "1+1", "사은품");
    static final Set<String> STATES = Set.of("예정", "진행중", "멈춤", "끝남");

    private final PromoMapper promos;
    private final AdminMapper admins;
    private final AdminActor actor;

    public record ListView(List<PromoMapper.Row> rows, List<PromoMapper.GiftOption> giftOptions) {
    }

    public ListView list(LoginAdmin a, String state) {
        a.requireView("상품");
        if (state != null && !state.isEmpty() && !STATES.contains(state)) throw bad("상태를 확인해 주세요.");
        return new ListView(promos.findList(state), promos.findGiftOptions());
    }

    public record Input(String type, String name, Long targetProductId, Long specialPrice, Long giftProductId, Integer giftOptionSeq,
                        Long minOrderAmount, LocalDateTime startAt, LocalDateTime endAt, Boolean use) {
    }

    public long create(LoginAdmin a, Input in, String ip) {
        a.requireDo("상품");
        if (in.type() == null || !TYPES.contains(in.type())) throw bad("행사 종류를 골라 주세요 (특가 · 1+1 · 사은품).");
        PromoMapper.NewPromo p = new PromoMapper.NewPromo();
        p.type = in.type();
        p.name = name(in.name());
        period(in.startAt(), in.endAt(), true);
        p.startAt = in.startAt().withNano(0);
        p.endAt = in.endAt().withNano(0);
        p.by = a.adminId();
        if ("사은품".equals(in.type())) {
            if (in.giftProductId() == null || in.giftOptionSeq() == null) throw bad("줄 사은품(비매품 상품의 옵션)을 골라 주세요.");
            boolean known = promos.findGiftOptions().stream()
                    .anyMatch(o -> o.productId() == in.giftProductId() && o.optionSeq() == in.giftOptionSeq());
            if (!known) throw bad("사은품은 판매구분이 '비매품'인 상품의 옵션만 고를 수 있어요. 상품 관리에서 비매품 상품을 먼저 만들어 주세요.");
            p.giftProductId = in.giftProductId();
            p.giftOptionSeq = in.giftOptionSeq();
            p.minOrderAmount = minAmount(in.minOrderAmount());
        } else {
            PromoMapper.ProductPick t = target(in.targetProductId());
            if ("특가".equals(in.type())) p.specialPrice = special(in.specialPrice(), t);
            p.targetProductId = t.productId();
        }
        return actor.run(a.adminId(), ip, () -> {
            if (p.targetProductId != null) noOverlap(p.targetProductId, p.startAt, p.endAt, null);
            promos.insert(p);
            admins.insertLog(a.adminId(), "등록", "상품", "행사", String.valueOf(p.promotionId), null, ip);
            return p.promotionId;
        });
    }

    /** 이름·기간·특가·사은품 기준·멈춤/다시 시작만 바꿈 */
    public void update(LoginAdmin a, long id, Input in, String ip) {
        a.requireDo("상품");
        actor.run(a.adminId(), ip, () -> {
            PromoMapper.Row r = promos.findOne(id);
            if (r == null) throw new AppException(HttpStatus.NOT_FOUND, "NOT_FOUND", "행사를 찾을 수 없습니다.");
            if ("끝남".equals(r.state())) throw conflict("PROMO_ENDED", "끝난 행사는 고치지 않습니다. 새로 만들어 주세요.");
            if (in.type() != null && !in.type().equals(r.type())) throw conflict("PROMO_FIXED", "행사 종류는 바꿀 수 없습니다. 새로 만들어 주세요.");
            if (in.targetProductId() != null && !in.targetProductId().equals(r.targetProductId())) {
                throw conflict("PROMO_FIXED", "대상 상품은 바꿀 수 없습니다. 새로 만들어 주세요.");
            }
            if (in.giftProductId() != null && (!in.giftProductId().equals(r.giftProductId()) || !in.giftOptionSeq().equals(r.giftOptionSeq()))) {
                throw conflict("PROMO_FIXED", "사은품은 바꿀 수 없습니다. 새로 만들어 주세요.");
            }
            boolean started = !r.startAt().isAfter(LocalDateTime.now());
            LocalDateTime start = in.startAt() == null ? r.startAt() : in.startAt().withNano(0);
            LocalDateTime end = in.endAt() == null ? r.endAt() : in.endAt().withNano(0);
            if (started && !start.equals(r.startAt())) throw conflict("PROMO_STARTED", "이미 시작한 행사는 시작 시각을 바꿀 수 없습니다.");
            period(start, end, !started);
            boolean use = in.use() == null ? r.use() : in.use();
            Long special = r.specialPrice(), min = r.minOrderAmount();
            if ("특가".equals(r.type()) && in.specialPrice() != null) special = special(in.specialPrice(), target(r.targetProductId()));
            if ("사은품".equals(r.type()) && in.minOrderAmount() != null) min = minAmount(in.minOrderAmount());
            if (use && r.targetProductId() != null) noOverlap(r.targetProductId(), start, end, id);
            promos.update(id, in.name() == null ? r.name() : name(in.name()), special, min, start, end, use ? "Y" : "N", a.adminId());
            admins.insertLog(a.adminId(), "수정", "상품", "행사", String.valueOf(id), null, ip);
        });
    }

    private PromoMapper.ProductPick target(Long productId) {
        if (productId == null) throw bad("행사할 상품을 골라 주세요.");
        PromoMapper.ProductPick t = promos.findProduct(productId);
        if (t == null) throw bad("없는 상품입니다 (" + productId + ").");
        if (!"판매".equals(t.saleType())) throw bad("판매 상품만 특가·1+1을 할 수 있어요 (" + t.productName() + "은 " + t.saleType() + ").");
        return t;
    }

    private static long special(Long price, PromoMapper.ProductPick t) {
        if (price == null || price < 0) throw bad("특가를 넣어 주세요.");
        if (price >= t.salePrice()) {
            throw bad("특가는 지금 판매가(" + String.format("%,d", t.salePrice()) + "원)보다 낮아야 해요.");
        }
        return price;
    }

    private static long minAmount(Long v) {
        if (v == null || v < 0) throw bad("사은품을 줄 상품금액 기준을 넣어 주세요 (0원이면 모든 주문).");
        return v;
    }

    private void noOverlap(long productId, LocalDateTime start, LocalDateTime end, Long exceptId) {
        List<String> o = promos.findOverlaps(productId, start, end, exceptId);
        if (!o.isEmpty()) throw conflict("PROMO_OVERLAP", "같은 상품에 기간이 겹치는 행사가 있습니다: " + String.join(", ", o) + ". 한 상품에는 특가·1+1 중 하나만 할 수 있어요.");
    }

    private static String name(String s) {
        String t = s == null ? "" : s.trim();
        if (t.isEmpty()) throw bad("행사 이름을 넣어 주세요 (고객 화면에 보여요).");
        if (t.length() > 100) throw bad("행사 이름은 100자까지예요.");
        return t;
    }

    private static void period(LocalDateTime start, LocalDateTime end, boolean checkStart) {
        if (start == null || end == null) throw bad("시작·끝 시각을 넣어 주세요.");
        if (!end.isAfter(start)) throw bad("끝 시각은 시작보다 뒤여야 해요.");
        if (!end.isAfter(LocalDateTime.now())) throw bad("끝 시각이 이미 지났습니다.");
        if (checkStart && start.isBefore(LocalDateTime.now().minusMinutes(5))) throw bad("시작 시각이 이미 지났습니다. 지금부터 하려면 지금 시각을 넣어 주세요.");
    }

    private static AppException bad(String m) {
        return new AppException(HttpStatus.BAD_REQUEST, "VALIDATION", m);
    }

    private static AppException conflict(String code, String m) {
        return new AppException(HttpStatus.CONFLICT, code, m);
    }
}
