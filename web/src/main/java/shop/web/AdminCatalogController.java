package shop.web;

import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.function.Consumer;

import org.springframework.stereotype.Controller;
import org.springframework.ui.Model;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.servlet.mvc.support.RedirectAttributes;

import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpSession;
import shop.Db;
import shop.ShopException;
import shop.auth.Auth;

/**
 * 관리자: 상품·재고(상품 정보·가격·판매상태, 옵션 추가, 입고), 쿠폰(만들기·발급), 회원(검색·잠금 풀기).
 * 권한: 상품 처리 = 상품·재고, 회원 처리 = 쿠폰·회원 (관리자메뉴권한)
 * 재고는 직접 고치지 않고 입고 1건(입고 줄 입고완료) + 재고 이력으로 (-20407·-20408), 가격·판매상태는 상품이력에 남김 (점검 P4)
 */
@Controller
public class AdminCatalogController {
    private final Db db;
    private final shop.order.ClaimService claims;

    public AdminCatalogController(Db db, shop.order.ClaimService claims) {
        this.db = db;
        this.claims = claims;
    }

    // ── 상품 ─────────────────────────────────────

    @GetMapping("/admin/products")
    public String products(@RequestParam(defaultValue = "") String q, @RequestParam(defaultValue = "") String status,
                           @RequestParam(defaultValue = "false") boolean low, Model m) {
        String like = q.isBlank() ? null : "%" + q.trim() + "%";
        m.addAttribute("list", db.list("""
                SELECT p.PRODUCT_ID, p.PRODUCT_CODE, p.PRODUCT_NAME, p.PRODUCT_STATUS, p.ORIGINAL_PRICE, p.SALE_PRICE, c.CATEGORY_NAME,
                       (SELECT i.IMAGE_URL FROM PRODUCT_IMAGE i WHERE i.PRODUCT_ID = p.PRODUCT_ID AND i.IMAGE_TYPE = '대표' LIMIT 1) IMG,
                       (SELECT COUNT(*) FROM PRODUCT_OPTION o WHERE o.PRODUCT_ID = p.PRODUCT_ID AND o.OPTION_STATUS <> '숨김') OPTIONS,
                       (SELECT IFNULL(SUM(o.STOCK_QTY), 0) FROM PRODUCT_OPTION o WHERE o.PRODUCT_ID = p.PRODUCT_ID) STOCK,
                       (SELECT COUNT(*) FROM PRODUCT_OPTION o WHERE o.PRODUCT_ID = p.PRODUCT_ID AND o.OPTION_STATUS <> '숨김' AND o.STOCK_QTY <= o.SAFETY_STOCK) LOW,
                       (SELECT IFNULL(SUM(d.QUANTITY - d.CANCELED_QTY), 0) FROM ORDER_DETAIL d JOIN ORDERS x ON x.ORDER_NO = d.ORDER_NO
                         WHERE d.PRODUCT_ID = p.PRODUCT_ID AND x.ORDERED_AT >= NOW() - INTERVAL 30 DAY AND x.ORDER_STATUS <> '주문취소') SOLD30
                  FROM PRODUCT p JOIN CATEGORY c ON c.CATEGORY_ID = p.CATEGORY_ID
                 WHERE (? IS NULL OR p.PRODUCT_NAME LIKE ? OR p.PRODUCT_CODE LIKE ?) AND (? = '' OR p.PRODUCT_STATUS = ?)
                HAVING (? = 0 OR LOW > 0)
                 ORDER BY p.PRODUCT_ID DESC""", like, like, like, status, status, low ? 1 : 0));
        m.addAttribute("q", q);
        m.addAttribute("status", status);
        m.addAttribute("low", low);
        return "admin/products";
    }

    @GetMapping("/admin/products/new")
    public String newProduct(Model m) {
        m.addAttribute("cats", categories());
        return "admin/product_new";
    }

    @PostMapping("/admin/products")
    public String create(@RequestParam(defaultValue = "") String name, @RequestParam(defaultValue = "0") long categoryId,
                         @RequestParam(defaultValue = "0") long originalPrice, @RequestParam(defaultValue = "0") long salePrice,
                         @RequestParam(defaultValue = "") String summary, @RequestParam(defaultValue = "") String material,
                         @RequestParam(defaultValue = "대한민국") String madeIn, @RequestParam(defaultValue = "") String madeYm,
                         @RequestParam(defaultValue = "") String colors, @RequestParam(defaultValue = "") String sizes,
                         @RequestParam(defaultValue = "0") long cost, @RequestParam(defaultValue = "") String imageUrl,
                         HttpSession s, HttpServletRequest req, RedirectAttributes ra) {
        Auth.Admin a = Auth.admin(s);
        try {
            if (!a.can("상품")) throw new ShopException("상품 처리 권한이 없어요 (관리자메뉴권한)");
            String nm = need(name, "상품명을 적어 주세요");
            if (originalPrice <= 0 || salePrice <= 0 || salePrice > originalPrice) throw new ShopException("가격을 확인해 주세요 (판매가 ≤ 정가, 0원 넘게)");
            String mat = need(material, "소재(혼용률)를 적어 주세요 (상품정보제공고시)");
            String ym = madeYm.isBlank() ? java.time.YearMonth.now().toString() : madeYm.trim();
            if (!ym.matches("\\d{4}-(0[1-9]|1[0-2])")) throw new ShopException("제조연월은 2026-09처럼 적어 주세요");
            List<String> cs = split(colors), ss = split(sizes);
            if (cs.isEmpty() || ss.isEmpty()) throw new ShopException("색상과 사이즈를 쉼표로 적어 주세요 (예: 블랙,네이비 / M,L,XL)");
            if (cs.size() * ss.size() > 60) throw new ShopException("옵션은 60개까지예요");
            String img = imageUrl.isBlank() ? null : imageUrl.trim();
            if (img != null && !img.matches("^/img/[A-Za-z0-9/_.-]+$")) throw new ShopException("이미지 주소는 이 사이트의 /img/... 경로만 쓸 수 있어요");
            long id = db.tx(a.id(), req.getRemoteAddr(), () -> {
                long pid = db.next("SEQ_WEB_PRODUCT");
                db.update("""
                        INSERT INTO PRODUCT (PRODUCT_ID, PRODUCT_CODE, CATEGORY_ID, PRODUCT_NAME, SUMMARY, SALE_TYPE, GENDER, ORIGINAL_PRICE, SALE_PRICE, PRODUCT_STATUS, FREE_SHIPPING_YN,
                                             MATERIAL, MADE_IN, MANUFACTURER, MADE_YM, CARE_INSTRUCTION, QUALITY_GUARANTEE, AS_PHONE)
                        VALUES (?, ?, ?, ?, ?, '판매', '남성', ?, ?, '판매중지', 'N', ?, ?, '포트폴리오', ?, '찬물 단독 손세탁 · 건조기 사용 금지', '소비자분쟁해결기준에 따름', '1588-0000')""",
                        pid, "PF" + pid, categoryId, nm, summary.isBlank() ? null : summary.trim(), originalPrice, salePrice, mat, madeIn.trim(), ym);
                db.update("""
                        INSERT INTO PRODUCT_IMAGE (PRODUCT_ID, IMAGE_SEQ, IMAGE_TYPE, IMAGE_URL, ALT_TEXT, SORT_ORDER, DISPLAY_YN) VALUES (?, 1, '대표', ?, ?, 1, 'Y')""",
                        pid, img != null ? img : "/img/p/" + pid + ".svg", nm);
                int seq = 0;
                for (String c : cs) for (String z : ss) {
                    seq++;
                    db.update("""
                            INSERT INTO PRODUCT_OPTION (PRODUCT_ID, OPTION_SEQ, OPTION_CODE, COLOR_NAME, SIZE_NAME, ADD_PRICE, PURCHASE_COST, STOCK_QTY, SAFETY_STOCK, OPTION_STATUS, SORT_ORDER)
                            VALUES (?, ?, ?, ?, ?, 0, ?, 0, 5, '품절', ?)""", pid, seq, "PF" + pid + "-" + String.format("%02d", seq), c, z, cost, seq);
                }
                priceHistory(pid, originalPrice, salePrice, "신규 등록", a.id());
                return pid;
            });
            ra.addFlashAttribute("msg", "상품을 등록했어요. 아직 판매중지예요: 입고해서 재고를 넣고 판매중으로 바꿔 주세요");
            return "redirect:/admin/products/" + id;
        } catch (RuntimeException e) {
            ra.addFlashAttribute("err", Db.friendly(e));
            return "redirect:/admin/products/new";
        }
    }

    @GetMapping("/admin/products/{id}")
    public String product(@PathVariable long id, Model m) {
        Map<String, Object> p = db.one("""
                SELECT p.*, c.CATEGORY_NAME, (SELECT i.IMAGE_URL FROM PRODUCT_IMAGE i WHERE i.PRODUCT_ID = p.PRODUCT_ID AND i.IMAGE_TYPE = '대표' LIMIT 1) IMG
                  FROM PRODUCT p JOIN CATEGORY c ON c.CATEGORY_ID = p.CATEGORY_ID WHERE p.PRODUCT_ID = ?""", id);
        if (p == null) return "redirect:/admin/products";
        m.addAttribute("p", p);
        m.addAttribute("options", db.list("""
                SELECT o.*, (SELECT IFNULL(SUM(d.QUANTITY - d.CANCELED_QTY), 0) FROM ORDER_DETAIL d JOIN ORDERS x ON x.ORDER_NO = d.ORDER_NO
                              WHERE d.PRODUCT_ID = o.PRODUCT_ID AND d.OPTION_SEQ = o.OPTION_SEQ AND x.ORDER_STATUS = '주문접수') RESERVED
                  FROM PRODUCT_OPTION o WHERE o.PRODUCT_ID = ? ORDER BY o.SORT_ORDER, o.OPTION_SEQ""", id));
        m.addAttribute("history", db.list("""
                SELECT DATE_FORMAT(h.OCCURRED_AT, '%m-%d %H:%i') AT, h.HISTORY_TYPE, h.CHANGE_TYPE, h.CHANGE_QTY, h.STOCK_AFTER, h.ORIGINAL_PRICE, h.SALE_PRICE,
                       h.BEFORE_STATUS, h.AFTER_STATUS, h.ORDER_NO, h.CLAIM_ID, h.RECEIPT_ID, h.ACTOR, h.ADMIN_ID, h.REASON,
                       (SELECT CONCAT(o.COLOR_NAME, '/', o.SIZE_NAME) FROM PRODUCT_OPTION o WHERE o.PRODUCT_ID = h.PRODUCT_ID AND o.OPTION_SEQ = h.OPTION_SEQ) OPT
                  FROM PRODUCT_HISTORY h WHERE h.PRODUCT_ID = ? ORDER BY h.OCCURRED_AT DESC, h.PRODUCT_HISTORY_ID DESC LIMIT 40""", id));
        m.addAttribute("cats", categories());
        return "admin/product";
    }

    @PostMapping("/admin/products/{id}")
    public String update(@PathVariable long id, @RequestParam(defaultValue = "") String name, @RequestParam(defaultValue = "") String summary,
                         @RequestParam(defaultValue = "0") long originalPrice, @RequestParam(defaultValue = "0") long salePrice,
                         @RequestParam(defaultValue = "") String status, @RequestParam(defaultValue = "N") String freeShipping,
                         @RequestParam(defaultValue = "") String reason, HttpSession s, HttpServletRequest req, RedirectAttributes ra) {
        return act(s, req, ra, "상품", "/admin/products/" + id, "상품 정보를 저장했어요", a -> {
            Map<String, Object> p = db.one("SELECT PRODUCT_NAME, ORIGINAL_PRICE, SALE_PRICE, PRODUCT_STATUS FROM PRODUCT WHERE PRODUCT_ID = ? FOR UPDATE", id);
            if (p == null) throw new ShopException("없는 상품이에요");
            String nm = need(name, "상품명을 적어 주세요");
            if (originalPrice <= 0 || salePrice <= 0 || salePrice > originalPrice) throw new ShopException("가격을 확인해 주세요 (판매가 ≤ 정가, 0원 넘게)");
            if (!List.of("판매중", "품절", "판매중지").contains(status)) throw new ShopException("판매 상태를 골라 주세요");
            boolean priceChanged = ((Number) p.get("ORIGINAL_PRICE")).longValue() != originalPrice || ((Number) p.get("SALE_PRICE")).longValue() != salePrice;
            if (priceChanged && reason.isBlank()) throw new ShopException("가격을 바꾸면 사유를 적어 주세요 (가격 이력에 남아요)");
            if ("판매중".equals(status) && db.num("SELECT COUNT(*) FROM PRODUCT_OPTION WHERE PRODUCT_ID = ? AND OPTION_STATUS = '판매중' AND STOCK_QTY > 0", id) == 0)
                throw new ShopException("판매중인 옵션(재고 있음)이 하나도 없어요. 먼저 입고해 주세요");
            db.update("UPDATE PRODUCT SET PRODUCT_NAME = ?, SUMMARY = ?, ORIGINAL_PRICE = ?, SALE_PRICE = ?, PRODUCT_STATUS = ?, FREE_SHIPPING_YN = ?, UPDATED_BY = ?, UPDATED_AT = NOW() WHERE PRODUCT_ID = ?",
                    nm, summary.isBlank() ? null : summary.trim(), originalPrice, salePrice, status, "Y".equals(freeShipping) ? "Y" : "N", a.id(), id);
            if (priceChanged) priceHistory(id, originalPrice, salePrice, reason.trim(), a.id());
            if (!status.equals(p.get("PRODUCT_STATUS")))
                db.update("""
                        INSERT INTO PRODUCT_HISTORY (PRODUCT_HISTORY_ID, PRODUCT_ID, HISTORY_TYPE, BEFORE_STATUS, AFTER_STATUS, ACTOR, ADMIN_ID, REASON, OCCURRED_AT)
                        VALUES (?, ?, '판매상태', ?, ?, '관리자', ?, ?, NOW())""",
                        db.next("SEQ_WEB_PRODUCT_HISTORY"), id, p.get("PRODUCT_STATUS"), status, a.id(), reason.isBlank() ? "관리자 변경" : reason.trim());
        });
    }

    /** 입고: 입고 1건(줄마다 도착·불량 수량) → 줄 입고완료 → 재고 이력(입고, 도착 − 불량) → DB가 옵션 재고를 맞춤. 품절 옵션은 판매중으로 */
    @PostMapping("/admin/products/{id}/receipt")
    public String receipt(@PathVariable long id, @RequestParam(defaultValue = "") String supplier, HttpServletRequest req, HttpSession s, RedirectAttributes ra) {
        return act(s, req, ra, "상품", "/admin/products/" + id, null, a -> {
            List<int[]> lines = new ArrayList<>();
            for (var o : db.list("SELECT OPTION_SEQ FROM PRODUCT_OPTION WHERE PRODUCT_ID = ? ORDER BY OPTION_SEQ", id)) {
                int seq = ((Number) o.get("OPTION_SEQ")).intValue();
                int qty = num(req.getParameter("qty_" + seq)), bad = num(req.getParameter("bad_" + seq));
                if (qty < 0 || bad < 0 || bad > qty || qty > 10000) throw new ShopException(seq + "번 옵션 수량을 확인해 주세요 (불량 ≤ 도착 ≤ 10,000)");
                if (qty > 0) lines.add(new int[] { seq, qty, bad });
            }
            if (lines.isEmpty()) throw new ShopException("입고할 수량을 적어 주세요");
            long rid = db.next("SEQ_WEB_RECEIPT");
            db.update("INSERT INTO STOCK_RECEIPT (RECEIPT_ID, RECEIPT_NO, SUPPLIER_NAME, EXPECTED_AT, RECEIPT_STATUS, ADMIN_ID) VALUES (?, ?, ?, NOW(), '입고예정', ?)",
                    rid, "R-WEB-" + rid, supplier.isBlank() ? "포트폴리오 생산처" : supplier.trim(), a.id());
            int k = 0, total = 0;
            for (int[] l : lines) {
                k++;
                db.update("""
                        INSERT INTO STOCK_RECEIPT_LINE (RECEIPT_ID, RECEIPT_LINE_NO, PRODUCT_ID, OPTION_SEQ, EXPECTED_QTY, ARRIVED_QTY, DEFECTIVE_QTY, LINE_STATUS, INSPECTION_MEMO)
                        VALUES (?, ?, ?, ?, ?, ?, ?, '입고완료', ?)""", rid, k, id, l[0], l[1], l[1], l[2], l[2] > 0 ? "불량 " + l[2] + "개 반송" : null);
                if (l[2] > 0) claims.quarantine(id, l[0], "입고불량", rid, k, null, null, l[2], "입고 검수 불량 (반송 대기)", a.id());
                int good = l[1] - l[2];
                if (good <= 0) continue;
                long stock = db.num("SELECT STOCK_QTY FROM PRODUCT_OPTION WHERE PRODUCT_ID = ? AND OPTION_SEQ = ? FOR UPDATE", id, l[0]);
                db.update("""
                        INSERT INTO PRODUCT_HISTORY (PRODUCT_HISTORY_ID, PRODUCT_ID, OPTION_SEQ, HISTORY_TYPE, CHANGE_TYPE, CHANGE_QTY, STOCK_AFTER, RECEIPT_ID, RECEIPT_LINE_NO, ACTOR, ADMIN_ID, OCCURRED_AT)
                        VALUES (?, ?, ?, '재고', '입고', ?, ?, ?, ?, '관리자', ?, NOW())""",
                        db.next("SEQ_WEB_PRODUCT_HISTORY"), id, l[0], good, stock + good, rid, k, a.id());
                db.update("UPDATE PRODUCT_OPTION SET OPTION_STATUS = '판매중' WHERE PRODUCT_ID = ? AND OPTION_SEQ = ? AND OPTION_STATUS = '품절'", id, l[0]);
                total += good;
            }
            db.update("UPDATE STOCK_RECEIPT SET RECEIPT_STATUS = '입고완료', COMPLETED_AT = NOW() WHERE RECEIPT_ID = ?", rid);
            // 상품이 품절이었으면 다시 판매중으로
            if (total > 0 && "품절".equals(db.one("SELECT PRODUCT_STATUS FROM PRODUCT WHERE PRODUCT_ID = ?", id).get("PRODUCT_STATUS"))) {
                db.update("UPDATE PRODUCT SET PRODUCT_STATUS = '판매중' WHERE PRODUCT_ID = ?", id);
                db.update("""
                        INSERT INTO PRODUCT_HISTORY (PRODUCT_HISTORY_ID, PRODUCT_ID, HISTORY_TYPE, BEFORE_STATUS, AFTER_STATUS, ACTOR, ADMIN_ID, REASON, OCCURRED_AT)
                        VALUES (?, ?, '판매상태', '품절', '판매중', '관리자', ?, '재입고', NOW())""", db.next("SEQ_WEB_PRODUCT_HISTORY"), id, a.id());
            }
            ra.addFlashAttribute("msg", "입고 R-WEB-" + rid + ": " + total + "개를 재고에 넣었어요");
        });
    }

    @PostMapping("/admin/products/{id}/options/{seq}")
    public String option(@PathVariable long id, @PathVariable int seq, @RequestParam(defaultValue = "") String status,
                         @RequestParam(defaultValue = "5") int safety, HttpSession s, HttpServletRequest req, RedirectAttributes ra) {
        return act(s, req, ra, "상품", "/admin/products/" + id, "옵션을 저장했어요", a -> {
            if (!List.of("판매중", "품절", "숨김").contains(status)) throw new ShopException("옵션 상태를 골라 주세요");
            if (safety < 0 || safety > 10000) throw new ShopException("안전 재고를 확인해 주세요");
            Map<String, Object> o = db.one("SELECT STOCK_QTY FROM PRODUCT_OPTION WHERE PRODUCT_ID = ? AND OPTION_SEQ = ? FOR UPDATE", id, seq);
            if (o == null) throw new ShopException("없는 옵션이에요");
            if ("판매중".equals(status) && ((Number) o.get("STOCK_QTY")).intValue() == 0) throw new ShopException("재고가 0개라 판매중으로 바꿀 수 없어요. 먼저 입고해 주세요");
            db.update("UPDATE PRODUCT_OPTION SET OPTION_STATUS = ?, SAFETY_STOCK = ? WHERE PRODUCT_ID = ? AND OPTION_SEQ = ?", status, safety, id, seq);
        });
    }

    // ── 쿠폰 ─────────────────────────────────────

    @GetMapping("/admin/coupons")
    public String coupons(Model m) {
        m.addAttribute("list", db.list("""
                SELECT c.COUPON_ID, c.COUPON_NAME, c.COUPON_STATUS, c.AUTO_ISSUE_YN, c.AUTO_ISSUE_CONDITION, c.DISCOUNT_TYPE, c.DISCOUNT_VALUE,
                       c.MIN_ORDER_AMOUNT, c.MAX_DISCOUNT_AMOUNT, c.TARGET_TYPE, cat.CATEGORY_NAME, c.STACKABLE_YN, c.ISSUED_COUNT, c.TOTAL_ISSUE_LIMIT,
                       c.VALIDITY_TYPE, c.VALID_DAYS_AFTER_ISSUE, DATE_FORMAT(c.VALID_TO, '%Y-%m-%d') VALID_TO, DATE_FORMAT(c.ISSUE_END_AT, '%Y-%m-%d') ISSUE_END,
                       (SELECT COUNT(*) FROM MEMBER_COUPON mc WHERE mc.COUPON_ID = c.COUPON_ID AND mc.HOLD_STATUS = '사용완료') USED
                  FROM COUPON c LEFT JOIN CATEGORY cat ON cat.CATEGORY_ID = c.TARGET_CATEGORY_ID ORDER BY c.COUPON_ID DESC"""));
        m.addAttribute("cats", db.list("SELECT CATEGORY_ID, CATEGORY_NAME FROM CATEGORY WHERE DEPTH = 1 AND USE_YN = 'Y' ORDER BY SORT_ORDER"));
        return "admin/coupons";
    }

    @PostMapping("/admin/coupons")
    public String createCoupon(@RequestParam(defaultValue = "") String name, @RequestParam(defaultValue = "정액") String discountType,
                               @RequestParam(defaultValue = "0") long value, @RequestParam(defaultValue = "0") long minOrder,
                               @RequestParam(required = false) Long maxDiscount, @RequestParam(required = false) Long categoryId,
                               @RequestParam(defaultValue = "Y") String stackable, @RequestParam(defaultValue = "30") int days,
                               HttpSession s, HttpServletRequest req, RedirectAttributes ra) {
        return act(s, req, ra, "회원", "/admin/coupons", "쿠폰을 만들었어요. 아래에서 회원에게 발급하세요", a -> {
            String nm = need(name, "쿠폰 이름을 적어 주세요");
            boolean rate = "정률".equals(discountType);
            if (rate ? value < 1 || value > 90 : value < 100) throw new ShopException(rate ? "할인율은 1~90%로 적어 주세요" : "할인 금액은 100원 이상으로 적어 주세요");
            if (days < 1 || days > 365) throw new ShopException("유효 기간은 1~365일이에요");
            long id = db.num("SELECT IFNULL(MAX(COUPON_ID), 0) + 1 FROM COUPON");
            db.update("""
                    INSERT INTO COUPON (COUPON_ID, COUPON_NAME, COUPON_STATUS, AUTO_ISSUE_YN, MANUAL_ISSUE_YN, PER_MEMBER_LIMIT, ISSUE_START_AT, ISSUE_END_AT,
                                        TARGET_TYPE, TARGET_CATEGORY_ID, STACKABLE_YN, DISCOUNT_TYPE, DISCOUNT_VALUE, MIN_ORDER_AMOUNT, MAX_DISCOUNT_AMOUNT,
                                        VALIDITY_TYPE, VALID_DAYS_AFTER_ISSUE, CREATED_BY, UPDATED_BY)
                    VALUES (?, ?, '발급중', 'N', 'Y', 1, NOW() - INTERVAL 1 MINUTE, NOW() + INTERVAL 1 YEAR, ?, ?, ?, ?, ?, ?, ?, '발급후일수', ?, ?, ?)""",
                    id, nm, categoryId == null ? "전체" : "카테고리", categoryId, "N".equals(stackable) ? "N" : "Y", rate ? "정률" : "정액", value,
                    Math.max(0, minOrder), rate ? maxDiscount : null, days, a.id(), a.id());
        });
    }

    /** 발급: 아이디 여러 개(쉼표·줄바꿈) 또는 정상 회원 전체. 회원마다 1장 (이미 받은 회원은 건너뜀) */
    @PostMapping("/admin/coupons/{id}/issue")
    public String issue(@PathVariable long id, @RequestParam(defaultValue = "") String loginIds, @RequestParam(defaultValue = "false") boolean all,
                        HttpSession s, HttpServletRequest req, RedirectAttributes ra) {
        return act(s, req, ra, "회원", "/admin/coupons", null, a -> {
            Map<String, Object> c = db.one("SELECT COUPON_STATUS, MANUAL_ISSUE_YN, VALIDITY_TYPE, VALID_TO, VALID_DAYS_AFTER_ISSUE, PER_MEMBER_LIMIT FROM COUPON WHERE COUPON_ID = ? FOR UPDATE", id);
            if (c == null) throw new ShopException("없는 쿠폰이에요");
            if (!"Y".equals(c.get("MANUAL_ISSUE_YN"))) throw new ShopException("자동 발급 쿠폰은 관리자가 따로 발급할 수 없어요");
            List<Map<String, Object>> targets;
            if (all) targets = db.list("SELECT MEMBER_ID, LOGIN_ID FROM MEMBER WHERE MEMBER_STATUS = '정상' ORDER BY MEMBER_ID");
            else {
                List<String> ids = split(loginIds.replace('\n', ','));
                if (ids.isEmpty()) throw new ShopException("받을 회원 아이디를 적거나 전체 발급을 골라 주세요");
                targets = new ArrayList<>();
                for (String lid : ids) {
                    Map<String, Object> mm = db.one("SELECT MEMBER_ID, LOGIN_ID FROM MEMBER WHERE LOGIN_ID = ? AND MEMBER_STATUS = '정상'", lid.toLowerCase());
                    if (mm == null) throw new ShopException("'" + lid + "' 회원이 없거나 정상 회원이 아니에요");
                    targets.add(mm);
                }
            }
            int n = 0, skip = 0;
            for (var t : targets) {
                if (db.num("SELECT COUNT(*) FROM MEMBER_COUPON WHERE COUPON_ID = ? AND MEMBER_ID = ?", id, t.get("MEMBER_ID")) >= ((Number) c.get("PER_MEMBER_LIMIT")).longValue()) { skip++; continue; }
                db.update("""
                        INSERT INTO MEMBER_COUPON (MEMBER_COUPON_ID, MEMBER_ID, COUPON_ID, ISSUE_PATH, ISSUED_ADMIN_ID, HOLD_STATUS, ISSUED_AT, EXPIRES_AT, CREATED_BY, UPDATED_BY)
                        VALUES (?, ?, ?, '관리자수동', ?, '사용가능', NOW(), IF(? = '고정기간', ?, NOW() + INTERVAL ? DAY), ?, ?)""",
                        db.next("SEQ_WEB_MEMBER_COUPON"), t.get("MEMBER_ID"), id, a.id(), c.get("VALIDITY_TYPE"), c.get("VALID_TO"),
                        c.get("VALID_DAYS_AFTER_ISSUE") == null ? 0 : c.get("VALID_DAYS_AFTER_ISSUE"), a.id(), a.id());
                n++;
            }
            ra.addFlashAttribute("msg", n + "명에게 발급했어요" + (skip > 0 ? " (이미 받은 " + skip + "명은 건너뜀)" : ""));
        });
    }

    @PostMapping("/admin/coupons/{id}/stop")
    public String stopCoupon(@PathVariable long id, HttpSession s, HttpServletRequest req, RedirectAttributes ra) {
        return act(s, req, ra, "회원", "/admin/coupons", "발급을 멈췄어요 (이미 받은 쿠폰은 기간까지 쓸 수 있어요)", a -> {
            if (db.update("UPDATE COUPON SET COUPON_STATUS = '발급중지', UPDATED_BY = ?, UPDATED_AT = NOW() WHERE COUPON_ID = ? AND COUPON_STATUS = '발급중'", a.id(), id) == 0)
                throw new ShopException("발급중인 쿠폰이 아니에요");
        });
    }

    // ── 회원 ─────────────────────────────────────

    @GetMapping("/admin/members")
    public String members(@RequestParam(defaultValue = "") String q, Model m) {
        String like = q.isBlank() ? null : "%" + q.trim() + "%";
        m.addAttribute("list", db.list("""
                SELECT m.MEMBER_ID, m.LOGIN_ID, m.MEMBER_NAME, m.MEMBER_PHONE, m.MEMBER_EMAIL, m.MEMBER_STATUS, g.GRADE_NAME, m.TOTAL_POINT,
                       DATE_FORMAT(m.JOINED_AT, '%Y-%m-%d') JOINED, DATE_FORMAT(m.LAST_LOGIN_AT, '%m-%d %H:%i') LAST_LOGIN,
                       (m.LOCKED_AT IS NOT NULL AND m.LOCKED_AT > NOW() - INTERVAL 30 MINUTE) LOCKED, m.LOGIN_FAIL_COUNT,
                       (SELECT COUNT(*) FROM ORDERS o WHERE o.MEMBER_ID = m.MEMBER_ID) ORDERS,
                       (SELECT IFNULL(SUM(o.FINAL_AMOUNT), 0) FROM ORDERS o WHERE o.MEMBER_ID = m.MEMBER_ID AND o.ORDER_STATUS = '구매확정') CONFIRMED_AMOUNT,
                       (SELECT COUNT(*) FROM MEMBER_COUPON c WHERE c.MEMBER_ID = m.MEMBER_ID AND c.HOLD_STATUS = '사용가능') COUPONS
                  FROM MEMBER m JOIN MEMBER_GRADE g ON g.GRADE_ID = m.GRADE_ID
                 WHERE ? IS NULL OR m.LOGIN_ID LIKE ? OR m.MEMBER_NAME LIKE ? OR m.MEMBER_PHONE LIKE ? OR m.MEMBER_EMAIL LIKE ?
                 ORDER BY m.MEMBER_ID DESC LIMIT 300""", like, like, like, like, like));
        m.addAttribute("q", q);
        return "admin/members";
    }

    @PostMapping("/admin/members/{id}/unlock")
    public String unlock(@PathVariable long id, HttpSession s, HttpServletRequest req, RedirectAttributes ra) {
        return act(s, req, ra, "회원", "/admin/members", "로그인 잠금을 풀었어요", a -> {
            if (db.update("UPDATE MEMBER SET LOGIN_FAIL_COUNT = 0, LOCKED_AT = NULL WHERE MEMBER_ID = ? AND (LOCKED_AT IS NOT NULL OR LOGIN_FAIL_COUNT > 0)", id) == 0)
                throw new ShopException("잠기지 않은 회원이에요");
        });
    }

    // ── 도우미 ─────────────────────────────────────

    private List<Map<String, Object>> categories() {
        return db.list("""
                SELECT c.CATEGORY_ID, CONCAT(p.CATEGORY_NAME, ' > ', c.CATEGORY_NAME) NAME FROM CATEGORY c JOIN CATEGORY p ON p.CATEGORY_ID = c.PARENT_CATEGORY_ID
                 WHERE c.DEPTH = 2 AND c.USE_YN = 'Y' ORDER BY p.SORT_ORDER, c.SORT_ORDER""");
    }

    private void priceHistory(long productId, long original, long sale, String reason, String adminId) {
        db.update("""
                INSERT INTO PRODUCT_HISTORY (PRODUCT_HISTORY_ID, PRODUCT_ID, HISTORY_TYPE, ORIGINAL_PRICE, SALE_PRICE, ACTOR, ADMIN_ID, REASON, OCCURRED_AT)
                VALUES (?, ?, '가격', ?, ?, '관리자', ?, ?, NOW())""", db.next("SEQ_WEB_PRODUCT_HISTORY"), productId, original, sale, adminId, reason);
    }

    /** 권한 확인 → 관리자 트랜잭션 안에서 일 → 성공/실패 문장 */
    private String act(HttpSession s, HttpServletRequest req, RedirectAttributes ra, String menu, String back, String ok, Consumer<Auth.Admin> work) {
        Auth.Admin a = Auth.admin(s);
        try {
            if (!a.can(menu)) throw new ShopException(menu + " 처리 권한이 없어요 (관리자메뉴권한)");
            db.txRun(a.id(), req.getRemoteAddr(), () -> work.accept(a));
            if (ok != null) ra.addFlashAttribute("msg", ok);
        } catch (RuntimeException e) {
            ra.addFlashAttribute("err", Db.friendly(e));
        }
        return "redirect:" + back;
    }

    private static List<String> split(String s) {
        List<String> r = new ArrayList<>();
        for (String x : s.split(",")) if (!x.isBlank() && !r.contains(x.trim())) r.add(x.trim());
        return r;
    }

    private static int num(String s) {
        try { return s == null || s.isBlank() ? 0 : Integer.parseInt(s.trim()); } catch (NumberFormatException e) { throw new ShopException("수량은 숫자로 적어 주세요"); }
    }

    private static String need(String s, String msg) {
        if (s == null || s.isBlank()) throw new ShopException(msg);
        return s.trim();
    }
}
