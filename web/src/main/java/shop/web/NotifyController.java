package shop.web;

import java.util.List;
import java.util.Map;

import org.springframework.dao.DuplicateKeyException;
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

/** 알림함 (나에게 보낸 문자·메일) + 재입고 알림 신청·취소 (관리자 화면 백엔드 RestockController와 같은 규칙: 기다리는 것 최대 20개) */
@Controller
public class NotifyController {
    static final int MAX_WAITING = 20;
    private final Db db;

    public NotifyController(Db db) {
        this.db = db;
    }

    @GetMapping("/my/notifications")
    public String list(HttpSession s, Model m) {
        long id = Auth.member(s).id();
        m.addAttribute("notis", db.list("""
                SELECT N.NOTIFICATION_ID, T.EVENT_TYPE, T.CHANNEL, N.SEND_STATUS, N.SENT_BODY, N.ORDER_NO,
                       DATE_FORMAT(N.REQUESTED_AT, '%Y-%m-%d %H:%i') REQUESTED
                  FROM NOTIFICATION N JOIN NOTIFICATION_TEMPLATE T ON T.TEMPLATE_CODE = N.TEMPLATE_CODE
                 WHERE N.MEMBER_ID = ? AND NOT EXISTS (SELECT 1 FROM NOTIFICATION R WHERE R.RETRY_OF_ID = N.NOTIFICATION_ID)
                   AND N.SENT_BODY <> '(파기)'
                 ORDER BY N.REQUESTED_AT DESC, N.NOTIFICATION_ID DESC LIMIT 50""", id));
        m.addAttribute("restocks", db.list("""
                SELECT I.INTEREST_ID, I.PRODUCT_ID, P.PRODUCT_NAME, O.COLOR_NAME, O.SIZE_NAME, I.ALERT_STATUS,
                       (SELECT IM.IMAGE_URL FROM PRODUCT_IMAGE IM WHERE IM.PRODUCT_ID = P.PRODUCT_ID AND IM.IMAGE_TYPE = '대표' AND IM.DISPLAY_YN = 'Y' ORDER BY IM.SORT_ORDER LIMIT 1) IMG,
                       P.PRODUCT_STATUS = '판매중' AND O.OPTION_STATUS = '판매중' AND O.STOCK_QTY > 0 BUYABLE, DATE_FORMAT(I.CREATED_AT, '%Y-%m-%d') CREATED
                  FROM INTEREST I JOIN PRODUCT P ON P.PRODUCT_ID = I.PRODUCT_ID
                  JOIN PRODUCT_OPTION O ON O.PRODUCT_ID = I.PRODUCT_ID AND O.OPTION_SEQ = I.OPTION_SEQ
                 WHERE I.MEMBER_ID = ? AND I.INTEREST_TYPE = '재입고알림' AND I.ALERT_STATUS IN ('대기', '발송완료')
                 ORDER BY I.ALERT_STATUS = '대기' DESC, I.INTEREST_ID DESC LIMIT 100""", id));
        m.addAttribute("tab", "notifications");
        return "store/my_notifications";
    }

    /** 이 상품에서 내가 기다리는 옵션 번호 (상품 화면) */
    List<Integer> waitingOptions(Long memberId, long productId) {
        if (memberId == null) return List.of();
        return db.list("""
                SELECT OPTION_SEQ FROM INTEREST WHERE MEMBER_ID = ? AND PRODUCT_ID = ? AND INTEREST_TYPE = '재입고알림' AND ALERT_STATUS = '대기'""",
                memberId, productId).stream().map(r -> ((Number) r.get("OPTION_SEQ")).intValue()).toList();
    }

    @PostMapping("/restock/{productId}")
    public String add(@PathVariable long productId, @RequestParam int optionSeq, HttpSession s, HttpServletRequest req, RedirectAttributes ra) {
        Auth.Member me = Auth.member(s);
        String back = "redirect:/products/" + productId;
        if (me == null) return "redirect:/login?next=%2Fproducts%2F" + productId;
        Map<String, Object> o = db.one("""
                SELECT P.PRODUCT_STATUS, O.OPTION_STATUS, O.STOCK_QTY, O.COLOR_NAME, O.SIZE_NAME FROM PRODUCT P JOIN PRODUCT_OPTION O ON O.PRODUCT_ID = P.PRODUCT_ID
                 WHERE P.PRODUCT_ID = ? AND O.OPTION_SEQ = ?""", productId, optionSeq);
        if (o == null || "숨김".equals(o.get("OPTION_STATUS")) || "판매중지".equals(o.get("PRODUCT_STATUS"))) {
            ra.addFlashAttribute("err", "판매하지 않는 옵션이에요");
            return back;
        }
        String label = o.get("COLOR_NAME") + " / " + o.get("SIZE_NAME");
        if (db.one("""
                SELECT INTEREST_ID FROM INTEREST WHERE MEMBER_ID = ? AND PRODUCT_ID = ? AND OPTION_SEQ = ? AND INTEREST_TYPE = '재입고알림' AND ALERT_STATUS = '대기'""",
                me.id(), productId, optionSeq) != null) {
            ra.addFlashAttribute("msg", label + " 재입고 알림을 이미 신청했어요");
            return back;
        }
        if ("판매중".equals(o.get("PRODUCT_STATUS")) && "판매중".equals(o.get("OPTION_STATUS")) && ((Number) o.get("STOCK_QTY")).intValue() > 0) {
            ra.addFlashAttribute("err", "지금 살 수 있는 옵션이에요. 장바구니에 담아 주세요");
            return back;
        }
        if (db.num("SELECT COUNT(*) FROM INTEREST WHERE MEMBER_ID = ? AND INTEREST_TYPE = '재입고알림' AND ALERT_STATUS = '대기'", me.id()) >= MAX_WAITING) {
            ra.addFlashAttribute("err", "재입고 알림은 " + MAX_WAITING + "개까지 신청할 수 있어요. 알림함에서 정리해 주세요");
            return back;
        }
        try {
            db.txRun(null, req.getRemoteAddr(), () -> db.update("""
                    INSERT INTO INTEREST (MEMBER_ID, PRODUCT_ID, OPTION_SEQ, INTEREST_TYPE, ALERT_STATUS, CREATED_BY, UPDATED_BY)
                    VALUES (?, ?, ?, '재입고알림', '대기', CONCAT('member:', ?), CONCAT('member:', ?))""", me.id(), productId, optionSeq, me.id(), me.id()));
        } catch (DuplicateKeyException e) {
            // 두 번 눌러 동시에 들어옴
        } catch (RuntimeException e) {
            ra.addFlashAttribute("err", Db.friendly(e));
            return back;
        }
        ra.addFlashAttribute("msg", label + " 다시 들어오면 문자로 알려 드릴게요");
        return back;
    }

    @PostMapping("/my/restock/{interestId}/cancel")
    public String cancel(@PathVariable long interestId, HttpSession s, HttpServletRequest req, RedirectAttributes ra) {
        long id = Auth.member(s).id();
        int n = db.tx(null, req.getRemoteAddr(), () -> db.update("""
                UPDATE INTEREST SET ALERT_STATUS = '취소', UPDATED_BY = CONCAT('member:', ?)
                 WHERE INTEREST_ID = ? AND MEMBER_ID = ? AND INTEREST_TYPE = '재입고알림' AND ALERT_STATUS = '대기'""", id, interestId, id));
        ra.addFlashAttribute(n == 1 ? "msg" : "err", n == 1 ? "재입고 알림을 취소했어요" : "기다리는 재입고 알림이 아니에요");
        return "redirect:/my/notifications";
    }
}
