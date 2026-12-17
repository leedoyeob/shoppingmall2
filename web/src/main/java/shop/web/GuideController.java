package shop.web;

import java.util.List;
import java.util.Map;

import org.springframework.stereotype.Controller;
import org.springframework.ui.Model;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestParam;

import shop.Db;

/** 고객 안내 (로그인 없이): 배송·반품, 제주·도서산간 추가 배송비, 회원 등급 혜택, 약관 버전 (관리자 화면 백엔드 PublicGuideController와 같은 값) */
@Controller
public class GuideController {
    static final List<String> TERMS_TYPES = List.of("이용약관", "개인정보", "쇼핑정보 수신", "주문고지");
    private final Db db;

    public GuideController(Db db) {
        this.db = db;
    }

    /** 지금 시행 중인 기본 배송 정책 (DB FN_BASE_FEE와 같은 기준) */
    Map<String, Object> basePolicy() {
        return db.one("""
                SELECT BASE_FEE, FREE_THRESHOLD, RETURN_FEE, EXCHANGE_FEE, CONCAT(RETURN_ADDRESS, ' ', IFNULL(RETURN_RECEIVER, '')) RETURN_ADDRESS, RETURN_PHONE,
                       SHIPPING_GUIDE, RETURN_GUIDE
                  FROM SHIPPING_POLICY WHERE POLICY_TYPE = '기본' AND APPLIED_AT <= NOW() ORDER BY APPLIED_AT DESC LIMIT 1""");
    }

    @GetMapping("/guide/shipping")
    public String shipping(@RequestParam(defaultValue = "") String zip, Model m) {
        m.addAttribute("ship", basePolicy());
        m.addAttribute("areas", db.list("""
                SELECT P.POLICY_TYPE, P.AREA_NAME, P.ZIPCODE_FROM, P.ZIPCODE_TO, P.EXTRA_FEE, P.EXTRA_RETURN_FEE FROM SHIPPING_POLICY P
                 WHERE P.POLICY_TYPE IN ('제주', '도서산간') AND P.APPLIED_AT <= NOW()
                   AND P.SHIPPING_POLICY_ID = (SELECT Q.SHIPPING_POLICY_ID FROM SHIPPING_POLICY Q
                                                WHERE Q.POLICY_TYPE = P.POLICY_TYPE AND Q.ZIPCODE_FROM = P.ZIPCODE_FROM AND Q.APPLIED_AT <= NOW()
                                                ORDER BY Q.APPLIED_AT DESC, Q.SHIPPING_POLICY_ID DESC LIMIT 1)
                   AND (P.EXTRA_FEE > 0 OR P.EXTRA_RETURN_FEE > 0)
                 ORDER BY P.ZIPCODE_FROM"""));
        String z = zip.trim();
        m.addAttribute("zip", z);
        if (z.matches("\\d{5}")) {
            m.addAttribute("fee", db.one("""
                    SELECT CAST(FN_REMOTE_FEE(?) AS SIGNED) EXTRA_FEE,
                           (SELECT IFNULL(MAX(X.EXTRA_RETURN_FEE), 0) FROM SHIPPING_POLICY X
                             WHERE X.POLICY_TYPE IN ('제주', '도서산간') AND ? BETWEEN X.ZIPCODE_FROM AND X.ZIPCODE_TO AND X.APPLIED_AT <= NOW()
                               AND X.APPLIED_AT = (SELECT MAX(Q.APPLIED_AT) FROM SHIPPING_POLICY Q WHERE Q.POLICY_TYPE = X.POLICY_TYPE
                                                      AND Q.ZIPCODE_FROM = X.ZIPCODE_FROM AND Q.APPLIED_AT <= NOW())) EXTRA_RETURN_FEE,
                           (SELECT X.AREA_NAME FROM SHIPPING_POLICY X
                             WHERE X.POLICY_TYPE IN ('제주', '도서산간') AND ? BETWEEN X.ZIPCODE_FROM AND X.ZIPCODE_TO AND X.APPLIED_AT <= NOW()
                               AND X.APPLIED_AT = (SELECT MAX(Q.APPLIED_AT) FROM SHIPPING_POLICY Q WHERE Q.POLICY_TYPE = X.POLICY_TYPE
                                                      AND Q.ZIPCODE_FROM = X.ZIPCODE_FROM AND Q.APPLIED_AT <= NOW())
                               AND (X.EXTRA_FEE > 0 OR X.EXTRA_RETURN_FEE > 0)
                             ORDER BY X.EXTRA_FEE DESC LIMIT 1) AREA_NAME""", z, z, z));
        } else if (!z.isEmpty()) {
            m.addAttribute("err", "우편번호 5자리를 넣어 주세요");
        }
        return "store/guide_shipping";
    }

    @GetMapping("/guide/grades")
    public String grades(Model m) {
        m.addAttribute("grades", db.list("""
                SELECT GRADE_NAME, GRADE_LEVEL, EVAL_MONTHS, UPGRADE_AMOUNT, POINT_RATE, DISCOUNT_RATE, FREE_SHIPPING_YN
                  FROM MEMBER_GRADE WHERE GRADE_STATUS = '사용' ORDER BY GRADE_LEVEL"""));
        m.addAttribute("ship", basePolicy());
        return "store/guide_grades";
    }

    /** 약관 종류별: 시행 중(또는 고른 지난 버전) + 시행 예정 안내 + 버전 목록 */
    @GetMapping("/terms")
    public String terms(@RequestParam(defaultValue = "이용약관") String type, @RequestParam(required = false) Integer version, Model m) {
        if (!TERMS_TYPES.contains(type)) type = "이용약관";
        List<Map<String, Object>> all = db.list("""
                SELECT TERMS_ID, TERMS_TYPE, TERMS_VERSION, REQUIRED_YN, TERMS_STATUS, TERMS_CONTENT, DATE_FORMAT(EFFECTIVE_DATE, '%Y-%m-%d') EFFECTIVE
                  FROM TERMS WHERE TERMS_TYPE = ? AND TERMS_STATUS IN ('시행중', '시행예정', '종료') ORDER BY TERMS_VERSION DESC""", type);
        Map<String, Object> cur = null, upcoming = null;
        for (Map<String, Object> t : all) {
            if (cur == null && "시행중".equals(t.get("TERMS_STATUS"))) cur = t;
            if (upcoming == null && "시행예정".equals(t.get("TERMS_STATUS"))) upcoming = t;
            if (version != null && version.equals(((Number) t.get("TERMS_VERSION")).intValue()) && !"시행예정".equals(t.get("TERMS_STATUS"))) cur = t;
        }
        m.addAttribute("type", type);
        m.addAttribute("types", TERMS_TYPES);
        m.addAttribute("cur", cur);
        m.addAttribute("upcoming", version == null ? upcoming : null);
        m.addAttribute("versions", all.stream().filter(t -> !"시행예정".equals(t.get("TERMS_STATUS"))).map(t -> t.get("TERMS_VERSION")).toList());
        return "store/terms";
    }
}
