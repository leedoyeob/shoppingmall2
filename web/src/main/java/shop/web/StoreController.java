package shop.web;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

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
import shop.auth.Auth;
import shop.auth.Security;
import shop.member.CommunityService;
import shop.order.OrderService.Line;

/** 고객 사이트: 상품 목록·상세, 장바구니(세션), 로그인 */
@Controller
public class StoreController {
    private final Db db;
    private final Auth auth;
    private final CommunityService community;
    private final shop.auth.Social social;

    public StoreController(Db db, Auth auth, CommunityService community, shop.auth.Social social) {
        this.db = db;
        this.auth = auth;
        this.community = community;
        this.social = social;
    }

    /** 찜 목록 (찜한 순서, 판매중지·비매품은 빠짐) */
    public List<Map<String, Object>> wishCards(long memberId) {
        return cards(" AND p.SALE_TYPE = '판매' AND EXISTS (SELECT 1 FROM INTEREST w WHERE w.PRODUCT_ID = p.PRODUCT_ID AND w.MEMBER_ID = ? AND w.INTEREST_TYPE = '찜')",
                "(SELECT MAX(w.INTEREST_ID) FROM INTEREST w WHERE w.PRODUCT_ID = p.PRODUCT_ID AND w.MEMBER_ID = " + memberId + " AND w.INTEREST_TYPE = '찜') DESC", 200, memberId);
    }

    /** 메뉴 키 → (영문 제목, 한글 설명, 카테고리 번호). 카테고리는 자기 또는 하위 분류까지 */
    static final Map<String, String[]> MENU = new LinkedHashMap<>();
    static {
        MENU.put("OUTER", new String[]{"OUTER", "코트 · 점퍼 · 자켓", "4"});
        MENU.put("SHIRT", new String[]{"SHIRT", "옥스퍼드 · 스트라이프 · 린넨", "12"});
        MENU.put("KNIT", new String[]{"KNIT", "니트 · 가디건", "5"});
        MENU.put("TOP", new String[]{"TOP", "반팔 · 맨투맨 · 후드", "11"});
        MENU.put("BOTTOM", new String[]{"BOTTOM", "슬랙스 · 데님 · 카고", "2"});
        MENU.put("SHOES", new String[]{"SHOES", "스니커즈 · 구두", "6"});
        MENU.put("ACC", new String[]{"ACC", "모자 · 가방 · 양말", "3"});
    }

    /** 상품 카드에 필요한 칸 (판매량 = 결제완료 주문 수량, 할인율, 색상 목록, 재고) */
    private static final String CARD = """
            SELECT p.PRODUCT_ID, p.PRODUCT_NAME, p.SUMMARY, p.ORIGINAL_PRICE, p.SALE_PRICE, p.PRODUCT_STATUS, p.CREATED_AT,
                   (SELECT i.IMAGE_URL FROM PRODUCT_IMAGE i WHERE i.PRODUCT_ID = p.PRODUCT_ID AND i.DISPLAY_YN = 'Y' ORDER BY i.IMAGE_TYPE <> '대표', i.SORT_ORDER LIMIT 1) IMG1,
                   (SELECT i.IMAGE_URL FROM PRODUCT_IMAGE i WHERE i.PRODUCT_ID = p.PRODUCT_ID AND i.DISPLAY_YN = 'Y' AND i.IMAGE_TYPE = '추가' ORDER BY i.SORT_ORDER LIMIT 1) IMG2,
                   ROUND((p.ORIGINAL_PRICE - p.SALE_PRICE) * 100 / NULLIF(p.ORIGINAL_PRICE, 0)) DISCOUNT,
                   (SELECT GROUP_CONCAT(DISTINCT o.COLOR_NAME ORDER BY o.SORT_ORDER SEPARATOR ',') FROM PRODUCT_OPTION o WHERE o.PRODUCT_ID = p.PRODUCT_ID AND o.OPTION_STATUS <> '숨김') COLORS,
                   (SELECT IFNULL(SUM(o.STOCK_QTY), 0) FROM PRODUCT_OPTION o WHERE o.PRODUCT_ID = p.PRODUCT_ID AND o.OPTION_STATUS = '판매중') STOCK,
                   (SELECT IFNULL(SUM(d.QUANTITY - d.CANCELED_QTY), 0) FROM ORDER_DETAIL d JOIN PAYMENT y ON y.ORDER_NO = d.ORDER_NO
                     WHERE d.PRODUCT_ID = p.PRODUCT_ID AND y.PAID_AT IS NOT NULL) SOLD
              FROM PRODUCT p JOIN CATEGORY k ON k.CATEGORY_ID = p.CATEGORY_ID
             WHERE p.PRODUCT_STATUS IN ('판매중', '품절') AND p.SALE_PRICE > 0""";

    private List<Map<String, Object>> cards(String where, String order, int limit, Object... args) {
        List<Map<String, Object>> r = db.list(CARD + where + " ORDER BY " + order + " LIMIT " + limit, args);
        for (Map<String, Object> x : r) {
            x.put("COLOR_LIST", x.get("COLORS") == null ? List.of() : List.of(((String) x.get("COLORS")).split(",")));
            splitTag(x);
        }
        return r;
    }

    /** "[자체제작] 울 코트" → TAG "자체제작", NAME "울 코트" (카드·상세에서 태그를 따로 그림) */
    static void splitTag(Map<String, Object> x) {
        String n = (String) x.get("PRODUCT_NAME");
        java.util.regex.Matcher mt = java.util.regex.Pattern.compile("^\\[([^\\]]+)\\]\\s*(.*)$").matcher(n);
        x.put("TAG", mt.matches() ? mt.group(1) : null);
        x.put("NAME", mt.matches() ? mt.group(2) : n);
    }

    private static final String BEST = "SOLD DESC, DISCOUNT DESC, p.PRODUCT_ID", NEW = "p.CREATED_AT DESC, p.PRODUCT_ID DESC";

    @GetMapping("/")
    public String home(Model m) {
        m.addAttribute("best", cards("", BEST, 10));
        m.addAttribute("fresh", cards("", NEW, 8));
        Map<String, List<Map<String, Object>>> blocks = new LinkedHashMap<>();
        for (String key : List.of("OUTER", "KNIT", "SHIRT", "BOTTOM")) {
            String cat = MENU.get(key)[2];
            blocks.put(key, cards(" AND (k.CATEGORY_ID = ? OR k.PARENT_CATEGORY_ID = ?)", BEST, 4, cat, cat));
        }
        m.addAttribute("blocks", blocks);
        m.addAttribute("menu", MENU);
        m.addAttribute("grades", db.list("SELECT GRADE_NAME, POINT_RATE, DISCOUNT_RATE, FREE_SHIPPING_YN, UPGRADE_AMOUNT FROM MEMBER_GRADE WHERE GRADE_STATUS = '사용' ORDER BY GRADE_LEVEL"));
        return "store/home";
    }

    /** 목록: /shop?cat=OUTER|…|BEST|NEW|SALE &sort=new|best|low|high &q=검색어 */
    @GetMapping("/shop")
    public String shop(@RequestParam(defaultValue = "") String cat, @RequestParam(defaultValue = "") String sort,
                       @RequestParam(defaultValue = "") String q, Model m) {
        StringBuilder where = new StringBuilder();
        List<Object> args = new ArrayList<>();
        String title = "ALL", sub = "전체 상품";
        if (MENU.containsKey(cat)) {
            String[] x = MENU.get(cat);
            title = x[0]; sub = x[1];
            where.append(" AND (k.CATEGORY_ID = ? OR k.PARENT_CATEGORY_ID = ?)");
            args.add(x[2]); args.add(x[2]);
        } else if (cat.equals("BEST")) { title = "BEST"; sub = "가장 많이 선택한 아이템"; if (sort.isEmpty()) sort = "best"; }
        else if (cat.equals("NEW")) { title = "NEW ARRIVALS"; sub = "새롭게 업데이트된 아이템"; if (sort.isEmpty()) sort = "new"; }
        else if (cat.equals("SALE")) { title = "SALE"; sub = "20% 이상 할인"; where.append(" AND p.SALE_PRICE <= p.ORIGINAL_PRICE * 0.8"); }
        if (!q.isBlank()) {
            title = "SEARCH"; sub = "‘" + q.trim() + "’ 검색 결과";
            where.append(" AND (p.PRODUCT_NAME LIKE ? OR p.SUMMARY LIKE ? OR k.CATEGORY_NAME LIKE ?)");
            String like = "%" + q.trim() + "%";
            args.add(like); args.add(like); args.add(like);
        }
        String order = switch (sort) {
            case "best" -> BEST;
            case "low" -> "p.SALE_PRICE, p.PRODUCT_ID";
            case "high" -> "p.SALE_PRICE DESC, p.PRODUCT_ID";
            default -> NEW;
        };
        m.addAttribute("items", cards(where.toString(), order, 200, args.toArray()));
        m.addAttribute("title", title);
        m.addAttribute("sub", sub);
        m.addAttribute("cat", cat);
        m.addAttribute("sort", sort.isEmpty() ? "new" : sort);
        m.addAttribute("q", q);
        return "store/shop";
    }

    @GetMapping("/products/{id}")
    public String product(@PathVariable long id, @RequestParam(defaultValue = "new") String rsort, @RequestParam(defaultValue = "false") boolean rphoto,
                          @RequestParam(defaultValue = "0") int rpage, @RequestParam(defaultValue = "0") int qpage, HttpSession s, Model m) {
        Map<String, Object> p = db.one("""
                SELECT p.*, k.CATEGORY_NAME, k.CATEGORY_CODE, ROUND((p.ORIGINAL_PRICE - p.SALE_PRICE) * 100 / NULLIF(p.ORIGINAL_PRICE, 0)) DISCOUNT
                  FROM PRODUCT p JOIN CATEGORY k ON k.CATEGORY_ID = p.CATEGORY_ID
                 WHERE p.PRODUCT_ID = ? AND p.PRODUCT_STATUS IN ('판매중', '품절') AND p.SALE_PRICE > 0""", id);
        if (p == null) return "redirect:/";
        splitTag(p);
        m.addAttribute("p", p);
        List<Map<String, Object>> options = db.list("""
                SELECT OPTION_SEQ, COLOR_NAME, SIZE_NAME, ADD_PRICE, STOCK_QTY, OPTION_STATUS
                  FROM PRODUCT_OPTION WHERE PRODUCT_ID = ? AND OPTION_STATUS <> '숨김' ORDER BY SORT_ORDER""", id);
        m.addAttribute("options", options);
        m.addAttribute("images", db.list("SELECT IMAGE_URL, ALT_TEXT FROM PRODUCT_IMAGE WHERE PRODUCT_ID = ? AND DISPLAY_YN = 'Y' ORDER BY IMAGE_TYPE <> '대표', SORT_ORDER", id));
        m.addAttribute("colors", options.stream().map(o -> (String) o.get("COLOR_NAME")).distinct().toList());
        m.addAttribute("point", db.one("SELECT MIN(POINT_RATE) R FROM MEMBER_GRADE WHERE GRADE_STATUS = '사용'").get("R"));
        m.addAttribute("related", cards(" AND k.CATEGORY_ID = ? AND p.PRODUCT_ID <> ?", BEST, 4, p.get("CATEGORY_ID"), id));
        // 후기·Q&A·찜 (2026-12-17)
        Auth.Member me = Auth.member(s);
        List<Map<String, Object>> rv = community.reviews(id, rsort, rphoto, rpage), qa = community.qna(id, me == null ? null : me.id(), qpage);
        m.addAttribute("rsum", community.reviewSummary(id));
        m.addAttribute("reviews", rv.size() > 10 ? rv.subList(0, 10) : rv);
        m.addAttribute("rmore", rv.size() > 10);
        m.addAttribute("rsort", rsort); m.addAttribute("rphoto", rphoto); m.addAttribute("rpage", rpage);
        m.addAttribute("qna", qa.size() > 10 ? qa.subList(0, 10) : qa);
        m.addAttribute("qmore", qa.size() > 10); m.addAttribute("qpage", qpage);
        m.addAttribute("qcount", community.qnaCount(id));
        m.addAttribute("wished", me != null && community.wished(me.id(), id));
        m.addAttribute("waitOpts", me == null ? java.util.List.of() : db.list("""
                SELECT OPTION_SEQ FROM INTEREST WHERE MEMBER_ID = ? AND PRODUCT_ID = ? AND INTEREST_TYPE = '재입고알림' AND ALERT_STATUS = '대기'""",
                me.id(), id).stream().map(r -> ((Number) r.get("OPTION_SEQ")).intValue()).toList());
        return "store/product";
    }

    // ── 장바구니 (세션). 같은 옵션은 수량을 더함 ───────────────

    @SuppressWarnings("unchecked")
    static List<Line> cart(HttpSession s) {
        List<Line> c = (List<Line>) s.getAttribute("cart");
        if (c == null) { c = new ArrayList<>(); s.setAttribute("cart", c); }
        return c;
    }

    @PostMapping("/cart/add")
    public String add(@RequestParam long productId, @RequestParam int optionSeq, @RequestParam(defaultValue = "1") int qty,
                      @RequestParam(defaultValue = "cart") String action, HttpSession s, RedirectAttributes ra) {
        qty = Math.max(1, Math.min(qty, 99));
        if ("buy".equals(action)) {               // 바로 구매: 장바구니와 따로
            s.setAttribute("buyNow", List.of(new Line(productId, optionSeq, qty)));
            return "redirect:/order/form?direct=1";
        }
        List<Line> c = cart(s);
        for (int i = 0; i < c.size(); i++)
            if (c.get(i).productId() == productId && c.get(i).optionSeq() == optionSeq) {
                c.set(i, new Line(productId, optionSeq, Math.min(c.get(i).qty() + qty, 99)));
                ra.addFlashAttribute("msg", "장바구니에 담았어요");
                return "redirect:/cart";
            }
        c.add(new Line(productId, optionSeq, qty));
        ra.addFlashAttribute("msg", "장바구니에 담았어요");
        return "redirect:/cart";
    }

    @GetMapping("/cart")
    public String cartPage(HttpSession s, Model m) {
        List<Map<String, Object>> rows = new ArrayList<>();
        long total = 0;
        List<Line> c = cart(s);
        for (int i = 0; i < c.size(); i++) {
            Line l = c.get(i);
            Map<String, Object> r = db.one("""
                    SELECT p.PRODUCT_NAME, o.COLOR_NAME, o.SIZE_NAME, p.SALE_PRICE + o.ADD_PRICE UNIT,
                           (SELECT i.IMAGE_URL FROM PRODUCT_IMAGE i WHERE i.PRODUCT_ID = p.PRODUCT_ID AND i.IMAGE_TYPE = '대표' LIMIT 1) IMG, o.STOCK_QTY, o.OPTION_STATUS, p.PRODUCT_STATUS
                      FROM PRODUCT p JOIN PRODUCT_OPTION o ON o.PRODUCT_ID = p.PRODUCT_ID WHERE p.PRODUCT_ID = ? AND o.OPTION_SEQ = ?""",
                    l.productId(), l.optionSeq());
            if (r == null) continue;
            r.put("IDX", i);
            r.put("PRODUCT_ID", l.productId());
            r.put("QTY", l.qty());
            long amount = ((Number) r.get("UNIT")).longValue() * l.qty();
            r.put("AMOUNT", amount);
            total += amount;
            rows.add(r);
        }
        m.addAttribute("rows", rows);
        m.addAttribute("total", total);
        return "store/cart";
    }

    @PostMapping("/cart/update")
    public String update(@RequestParam int idx, @RequestParam int qty, HttpSession s) {
        List<Line> c = cart(s);
        if (idx >= 0 && idx < c.size()) {
            if (qty <= 0) c.remove(idx);
            else c.set(idx, new Line(c.get(idx).productId(), c.get(idx).optionSeq(), Math.min(qty, 99)));
        }
        return "redirect:/cart";
    }

    // ── 로그인 ─────────────────────────────────────────

    @GetMapping("/login")
    public String loginForm(@RequestParam(defaultValue = "/") String next, Model m) {
        m.addAttribute("next", Security.safeNext(next));
        m.addAttribute("socials", social.enabled());
        m.addAttribute("socialFake", social.fake());
        return "store/login";
    }

    @PostMapping("/login")
    public String login(@RequestParam String loginId, @RequestParam String password, @RequestParam(defaultValue = "/") String next,
                        HttpServletRequest req, RedirectAttributes ra) {
        Auth.Login r = auth.loginMember(loginId.trim(), password, req.getRemoteAddr(), req.getHeader("User-Agent"));
        if (r.dormantId() != null) {                       // 비밀번호까지 맞은 휴면: 이 세션에서만 휴대폰 본인 확인으로 풀 수 있게
            DormantController.markPending(req.getSession(), r.dormantId(), loginId.trim(), Security.safeNext(next));
            ra.addFlashAttribute("msg", r.error());
            return "redirect:/dormant";
        }
        if (r.member() == null) {
            ra.addFlashAttribute("err", r.error());
            ra.addAttribute("next", Security.safeNext(next));
            return "redirect:/login";
        }
        Security.renew(req);                               // 로그인하면 세션 번호를 새로 (장바구니는 그대로)
        req.getSession().setAttribute(Auth.MEMBER, r.member());
        return "redirect:" + Security.safeNext(next);
    }

    @PostMapping("/logout")
    public String logout(HttpServletRequest req) {
        req.getSession().removeAttribute(Auth.MEMBER);
        Security.renew(req);
        return "redirect:/";
    }
}
