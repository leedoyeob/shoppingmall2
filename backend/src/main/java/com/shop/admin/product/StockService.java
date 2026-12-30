package com.shop.admin.product;

import com.shop.admin.AdminActor;
import com.shop.admin.AdminMapper;
import com.shop.common.NotFoundException;
import lombok.RequiredArgsConstructor;
import org.springframework.dao.DuplicateKeyException;
import org.springframework.dao.PessimisticLockingFailureException;
import org.springframework.stereotype.Service;

import java.time.LocalDate;
import java.time.LocalDateTime;
import java.time.format.DateTimeFormatter;
import java.util.HashSet;
import java.util.List;
import java.util.Set;
import java.util.function.Function;

import static com.shop.common.AppException.bad;
import static com.shop.common.AppException.conflict;
import static com.shop.common.Texts.trimToNull;

/**
 * 관리자 재고 (메뉴 '상품'). 판매 재고는 상품이력 재고 행으로만 바뀌고 DB가 옵션 재고를 맞춤.
 * - 입고: 예정 줄 → 도착(도착수량·불량수량) → 판매 재고 +(도착 − 불량), 불량은 비판매재고(입고불량) 격리. 줄이 다 끝나면 입고완료.
 * - 비판매재고: 보관 중 파손 격리(판매 재고 −) · 정상전환(판매 재고 +) · 폐기.
 * - 실사: 옵션마다 센 수량을 적으면 그때 재고 + 아직 안 나간 수와 비교, 차이는 이유를 적고 수동조정.
 *   손으로 재고를 고치는 길은 실사뿐 (이유·센 기록이 남게).
 */
@Service
@RequiredArgsConstructor
public class StockService {

    private static final String MENU = AdminProductService.MENU;
    private static final DateTimeFormatter DAY = DateTimeFormatter.ofPattern("yyyyMMdd");

    private final StockMapper stock;
    private final AdminMapper admins;
    private final AdminActor actor;

    // ── 입고 ──

    public record ReceiptLineReq(Long productId, Integer optionSeq, Integer expectedQty) {
    }

    public record ReceiptReq(String supplierName, LocalDateTime expectedAt, String memo, List<ReceiptLineReq> lines) {
    }

    public record Receipt(StockMapper.ReceiptRow receipt, List<StockMapper.ReceiptLine> lines) {
    }

    public Receipt receipt(long id) {
        StockMapper.ReceiptRow r = stock.findReceipt(id);
        if (r == null) throw new NotFoundException("입고를 찾을 수 없습니다.");
        return new Receipt(r, stock.findReceiptLines(id));
    }

    public long createReceipt(ReceiptReq req, String adminId, String ip) {
        String supplier = req == null ? null : trimToNull(req.supplierName());
        if (supplier == null || supplier.length() > 100) throw bad("VALIDATION", "공급처를 100자까지 입력해 주세요.");
        String memo = trimToNull(req.memo());
        if (memo != null && memo.length() > 500) throw bad("VALIDATION", "메모는 500자까지입니다.");
        List<ReceiptLineReq> lines = req.lines() == null ? List.of() : req.lines();
        if (lines.isEmpty()) throw bad("VALIDATION", "들어올 옵션을 하나 이상 넣어 주세요.");
        Set<String> seen = new HashSet<>();
        for (ReceiptLineReq l : lines) {
            checkLine(l);
            if (!seen.add(l.productId() + ":" + l.optionSeq())) throw bad("VALIDATION", "같은 옵션이 두 번 있습니다.");
        }
        return withNewNo("receipt", "R-", no -> actor.run(adminId, ip, () -> {
            StockMapper.NewReceipt r = StockMapper.NewReceipt.builder().receiptNo(no).supplierName(supplier)
                    .expectedAt(req.expectedAt()).memo(memo).by(adminId).build();
            stock.insertReceipt(r);
            int n = 1;
            for (ReceiptLineReq l : lines) {
                requireOption(l.productId(), l.optionSeq());
                stock.insertReceiptLine(r.getReceiptId(), n++, l.productId(), l.optionSeq(), l.expectedQty(), adminId);
            }
            admins.insertLog(adminId, "등록", MENU, "입고", no, lines.size(), ip);
            return r.getReceiptId();
        }));
    }

    public void addReceiptLine(long id, ReceiptLineReq l, String adminId, String ip) {
        checkLine(l);
        actor.run(adminId, ip, () -> {
            String st = openReceipt(id);
            requireOption(l.productId(), l.optionSeq());
            boolean dup = stock.findReceiptLines(id).stream().anyMatch(x -> x.productId() == l.productId() && x.optionSeq() == l.optionSeq()
                    && !"취소".equals(x.lineStatus()));
            if (dup) throw conflict("RECEIPT_LINE_DUPLICATE", "이 입고에 이미 있는 옵션입니다.");
            stock.insertReceiptLine(id, stock.nextReceiptLineNo(id), l.productId(), l.optionSeq(), l.expectedQty(), adminId);
            admins.insertLog(adminId, "수정", MENU, "입고", id + ":줄추가:" + st, 1, ip);
        });
    }

    public record ArriveReq(Integer arrivedQty, Integer defectiveQty, String memo, String defectReason) {
    }

    /** 도착 처리: 줄 입고완료 → 판매 재고 +(도착 − 불량) → 불량은 비판매재고 격리 → 입고 상태 맞춤 */
    public void arrive(long id, int lineNo, ArriveReq req, String adminId, String ip) {
        if (req == null || req.arrivedQty() == null || req.arrivedQty() < 0 || req.arrivedQty() > 100_000) throw bad("VALIDATION", "도착 수량을 확인해 주세요.");
        int arrived = req.arrivedQty();
        int defective = req.defectiveQty() == null ? 0 : req.defectiveQty();
        if (defective < 0 || defective > arrived) throw bad("VALIDATION", "불량 수량은 0부터 도착 수량까지입니다.");
        String memo = trimToNull(req.memo());
        String defectReason = trimToNull(req.defectReason());
        if (defective > 0 && defectReason == null) throw bad("DEFECT_REASON", "불량 내용을 적어 주세요 (비판매재고에 남음).");
        if ((memo != null && memo.length() > 500) || (defectReason != null && defectReason.length() > 500)) throw bad("VALIDATION", "메모·불량 내용은 500자까지입니다.");
        actor.run(adminId, ip, () -> {
            openReceipt(id);
            StockMapper.ReceiptLine line = stock.lockReceiptLine(id, lineNo);
            if (line == null) throw new NotFoundException("입고 줄을 찾을 수 없습니다.");
            if (stock.arriveLine(id, lineNo, arrived, defective, memo, adminId) != 1) {
                throw conflict("RECEIPT_LINE_DONE", "이미 끝난 줄입니다 (" + line.lineStatus() + ").");
            }
            int good = arrived - defective;
            if (good > 0) {
                int now = stock.lockStock(line.productId(), line.optionSeq());
                stock.insertMove(StockMapper.StockMove.builder().productId(line.productId()).optionSeq(line.optionSeq()).changeType("입고")
                        .changeQty(good).stockAfter(now + good).receiptId(id).receiptLineNo(lineNo).by(adminId).build());
            }
            if (defective > 0) {
                StockMapper.NewNonsale ns = StockMapper.NewNonsale.builder().productId(line.productId()).optionSeq(line.optionSeq())
                        .sourceType("입고불량").receiptId(id).receiptLineNo(lineNo).reason(defectReason).by(adminId).build();
                stock.insertNonsale(ns);
                stock.insertNonsaleHistory(ns.getNonsaleStockId(), "격리", defective, defective, null, defectReason, adminId);
            }
            refreshReceipt(id, adminId);
            admins.insertLog(adminId, "수정", MENU, "입고", id + ":" + lineNo + ":도착" + arrived + "/불량" + defective, 1, ip);
        });
    }

    public void cancelReceiptLine(long id, int lineNo, String adminId, String ip) {
        actor.run(adminId, ip, () -> {
            openReceipt(id);
            if (stock.cancelLine(id, lineNo, adminId) != 1) throw conflict("RECEIPT_LINE_DONE", "기다리는 줄만 취소할 수 있습니다.");
            refreshReceipt(id, adminId);
            admins.insertLog(adminId, "취소", MENU, "입고", id + ":" + lineNo, 1, ip);
        });
    }

    /** 입고 전체 취소: 이미 들어온 줄이 있으면 못 함 (DB -20411도 막음) */
    public void cancelReceipt(long id, String adminId, String ip) {
        actor.run(adminId, ip, () -> {
            openReceipt(id);
            if (stock.countLines(id).done() > 0) throw conflict("RECEIPT_HAS_ARRIVED", "이미 들어온 줄이 있어 입고 전체를 취소할 수 없습니다. 남은 줄만 취소해 주세요.");
            for (StockMapper.ReceiptLine l : stock.findReceiptLines(id)) stock.cancelLine(id, l.receiptLineNo(), adminId);
            stock.setReceiptStatus(id, "취소", adminId);
            admins.insertLog(adminId, "취소", MENU, "입고", String.valueOf(id), 1, ip);
        });
    }

    private void refreshReceipt(long id, String adminId) {
        StockMapper.LineCounts c = stock.countLines(id);
        String next = c.open() > 0 ? (c.done() > 0 ? "부분입고" : "입고예정") : (c.done() > 0 ? "입고완료" : "취소");
        stock.setReceiptStatus(id, next, adminId);
    }

    private String openReceipt(long id) {
        String st = stock.lockReceipt(id);
        if (st == null) throw new NotFoundException("입고를 찾을 수 없습니다.");
        if (!"입고예정".equals(st) && !"부분입고".equals(st)) throw conflict("RECEIPT_CLOSED", "이미 " + st + "된 입고입니다.");
        return st;
    }

    private static void checkLine(ReceiptLineReq l) {
        if (l == null || l.productId() == null || l.optionSeq() == null) throw bad("VALIDATION", "옵션을 골라 주세요.");
        if (l.expectedQty() == null || l.expectedQty() < 1 || l.expectedQty() > 100_000) throw bad("VALIDATION", "예정 수량은 1개 이상입니다.");
    }

    // ── 비판매재고 ──

    public record QuarantineReq(Long productId, Integer optionSeq, Integer qty, String reason) {
    }

    /** 보관 중 파손: 판매 재고에서 빼서 따로 둠 */
    public void quarantine(QuarantineReq req, String adminId, String ip) {
        if (req == null || req.productId() == null || req.optionSeq() == null) throw bad("VALIDATION", "옵션을 골라 주세요.");
        if (req.qty() == null || req.qty() < 1) throw bad("VALIDATION", "수량은 1개 이상입니다.");
        String reason = reason(req.reason());
        actor.run(adminId, ip, () -> {
            int now = requireOption(req.productId(), req.optionSeq());
            if (req.qty() > now) throw conflict("STOCK_SHORT", "판매 재고(" + now + "개)보다 많이 뺄 수 없습니다.");
            StockMapper.StockMove m = StockMapper.StockMove.builder().productId(req.productId()).optionSeq(req.optionSeq())
                    .changeType("비판매격리").changeQty(-req.qty()).stockAfter(now - req.qty()).reason(reason).by(adminId).build();
            stock.insertMove(m);
            StockMapper.NewNonsale ns = StockMapper.NewNonsale.builder().productId(req.productId()).optionSeq(req.optionSeq())
                    .sourceType("보관중파손").reason(reason).by(adminId).build();
            stock.insertNonsale(ns);
            stock.insertNonsaleHistory(ns.getNonsaleStockId(), "격리", req.qty(), req.qty(), m.getProductHistoryId(), reason, adminId);
            admins.insertLog(adminId, "등록", MENU, "비판매재고", req.productId() + ":" + req.optionSeq() + ":" + req.qty(), 1, ip);
        });
    }

    public record ResolveReq(String type, Integer qty, String reason) {
    }

    /** 정상전환(판매 재고로 되돌림) 또는 폐기 */
    public void resolve(long id, ResolveReq req, String adminId, String ip) {
        if (req == null || !("정상전환".equals(req.type()) || "폐기".equals(req.type()))) throw bad("VALIDATION", "처리는 정상전환·폐기 중 하나입니다.");
        if (req.qty() == null || req.qty() < 1) throw bad("VALIDATION", "수량은 1개 이상입니다.");
        String reason = reason(req.reason());
        actor.run(adminId, ip, () -> {
            StockMapper.NonsaleLock n = stock.lockNonsale(id);
            if (n == null) throw new NotFoundException("비판매재고를 찾을 수 없습니다.");
            if (req.qty() > n.remainQty()) throw conflict("NONSALE_SHORT", "남은 수량(" + n.remainQty() + "개)보다 많습니다.");
            Long phId = null;
            if ("정상전환".equals(req.type())) {
                int now = stock.lockStock(n.productId(), n.optionSeq());
                StockMapper.StockMove m = StockMapper.StockMove.builder().productId(n.productId()).optionSeq(n.optionSeq())
                        .changeType("비판매정상전환").changeQty(req.qty()).stockAfter(now + req.qty()).reason(reason).by(adminId).build();
                stock.insertMove(m);
                phId = m.getProductHistoryId();
            }
            stock.insertNonsaleHistory(id, req.type(), -req.qty(), n.remainQty() - req.qty(), phId, reason, adminId);
            admins.insertLog(adminId, "수정", MENU, "비판매재고", id + ":" + req.type() + ":" + req.qty(), 1, ip);
        });
    }

    // ── 실사 ──

    public record Stocktake(StockMapper.StocktakeRow stocktake, List<StockMapper.StocktakeLine> lines) {
    }

    public Stocktake stocktake(long id) {
        StockMapper.StocktakeRow s = stock.findStocktake(id);
        if (s == null) throw new NotFoundException("실사를 찾을 수 없습니다.");
        return new Stocktake(s, stock.findStocktakeLines(id));
    }

    public long createStocktake(String memo, String adminId, String ip) {
        String m = trimToNull(memo);
        if (m != null && m.length() > 500) throw bad("VALIDATION", "메모는 500자까지입니다.");
        return withNewNo("stocktake", "S-", no -> actor.run(adminId, ip, () -> {
            StockMapper.NewStocktake s = StockMapper.NewStocktake.builder().stocktakeNo(no).memo(m).by(adminId).build();
            stock.insertStocktake(s);
            admins.insertLog(adminId, "등록", MENU, "실사", no, 1, ip);
            return s.getStocktakeId();
        }));
    }

    public record CountReq(Long productId, Integer optionSeq, Integer countedQty) {
    }

    /** 센 수량 적기: 그때 재고·안 나간 수를 같이 적고, 같으면 조정불필요 */
    public void count(long id, CountReq req, String adminId, String ip) {
        if (req == null || req.productId() == null || req.optionSeq() == null) throw bad("VALIDATION", "옵션을 골라 주세요.");
        if (req.countedQty() == null || req.countedQty() < 0 || req.countedQty() > 1_000_000) throw bad("VALIDATION", "센 수량을 확인해 주세요.");
        actor.run(adminId, ip, () -> {
            openStocktake(id);
            int book = requireOption(req.productId(), req.optionSeq());
            if (stock.existsStocktakeLine(id, req.productId(), req.optionSeq())) {
                throw conflict("STOCKTAKE_LINE_EXISTS", "이 실사에서 이미 센 옵션입니다 (다시 세려면 새 실사로).");
            }
            int unshipped = stock.findUnshipped(req.productId(), req.optionSeq());
            String status = req.countedQty() == book + unshipped ? "조정불필요" : "센완료";
            stock.insertStocktakeLine(id, stock.nextStocktakeLineNo(id), req.productId(), req.optionSeq(), book, unshipped,
                    req.countedQty(), status, adminId);
            admins.insertLog(adminId, "등록", MENU, "실사", id + ":" + req.productId() + ":" + req.optionSeq() + ":" + req.countedQty(), 1, ip);
        });
    }

    /** 차이 반영: 판매 재고 += 센 수량 − (그때 재고 + 그때 안 나간 수) (DB가 수량을 확인, -20409) */
    public void adjust(long id, int lineNo, String reason, String adminId, String ip) {
        String r = reason(reason);
        actor.run(adminId, ip, () -> {
            openStocktake(id);
            StockMapper.StocktakeLine l = stock.lockStocktakeLine(id, lineNo);
            if (l == null) throw new NotFoundException("실사 줄을 찾을 수 없습니다.");
            if (!"센완료".equals(l.lineStatus())) throw conflict("STOCKTAKE_LINE_DONE", "이미 처리한 줄입니다 (" + l.lineStatus() + ").");
            int now = stock.lockStock(l.productId(), l.optionSeq());
            if (now + l.diff() < 0) {
                throw conflict("STOCK_SHORT", "센 뒤에 재고가 줄어 지금 재고(" + now + "개)로는 " + (-l.diff()) + "개를 뺄 수 없습니다. 다시 세 주세요.");
            }
            stock.insertMove(StockMapper.StockMove.builder().productId(l.productId()).optionSeq(l.optionSeq()).changeType("수동조정")
                    .changeQty(l.diff()).stockAfter(now + l.diff()).stocktakeId(id).stocktakeLineNo(lineNo).reason(r).by(adminId).build());
            stock.adjustLine(id, lineNo, r, adminId);
            admins.insertLog(adminId, "수정", MENU, "실사", id + ":" + lineNo + ":조정" + l.diff(), 1, ip);
        });
    }

    public void cancelStocktakeLine(long id, int lineNo, String adminId, String ip) {
        actor.run(adminId, ip, () -> {
            openStocktake(id);
            if (stock.cancelStocktakeLine(id, lineNo, adminId) != 1) throw conflict("STOCKTAKE_LINE_DONE", "차이를 처리하지 않은 줄만 취소할 수 있습니다.");
            admins.insertLog(adminId, "취소", MENU, "실사", id + ":" + lineNo, 1, ip);
        });
    }

    /** 끝내기: 차이를 처리하지 않은 줄이 있으면 DB가 막음 (-20412) */
    public void completeStocktake(long id, String adminId, String ip) {
        actor.run(adminId, ip, () -> {
            openStocktake(id);
            if (stock.findStocktake(id).openCount() > 0) throw conflict("STOCKTAKE_OPEN_LINES", "차이를 반영하거나 취소하지 않은 줄이 있습니다.");
            stock.setStocktakeStatus(id, "완료", adminId);
            admins.insertLog(adminId, "수정", MENU, "실사", id + ":완료", 1, ip);
        });
    }

    /** 실사 취소: 이미 재고에 반영한 줄이 있으면 못 함 */
    public void cancelStocktake(long id, String adminId, String ip) {
        actor.run(adminId, ip, () -> {
            openStocktake(id);
            List<StockMapper.StocktakeLine> lines = stock.findStocktakeLines(id);
            if (lines.stream().anyMatch(l -> "조정완료".equals(l.lineStatus()))) {
                throw conflict("STOCKTAKE_ADJUSTED", "이미 재고에 반영한 줄이 있어 취소할 수 없습니다. 끝내기로 마무리해 주세요.");
            }
            for (StockMapper.StocktakeLine l : lines) stock.cancelStocktakeLine(id, l.stocktakeLineNo(), adminId);
            stock.setStocktakeStatus(id, "취소", adminId);
            admins.insertLog(adminId, "취소", MENU, "실사", String.valueOf(id), 1, ip);
        });
    }

    private void openStocktake(long id) {
        String st = stock.lockStocktake(id);
        if (st == null) throw new NotFoundException("실사를 찾을 수 없습니다.");
        if (!"진행중".equals(st)) throw conflict("STOCKTAKE_CLOSED", "이미 " + st + "된 실사입니다.");
    }

    // ── 공통 ──

    /** 옵션 재고를 잠그고 돌려줌 (없으면 404) */
    private int requireOption(Long productId, Integer optionSeq) {
        Integer now = stock.lockStock(productId, optionSeq);
        if (now == null) throw new NotFoundException("옵션을 찾을 수 없습니다: " + productId + "-" + optionSeq);
        return now;
    }

    private static String reason(String s) {
        String r = trimToNull(s);
        if (r == null) throw bad("REASON", "이유를 적어 주세요.");
        if (r.length() > 500) throw bad("VALIDATION", "이유는 500자까지입니다.");
        return r;
    }

    /** 번호 = 접두어 + 날짜 + 일련 (R-20261208-001). 동시에 같은 번호가 나오거나 부딪히면 다시 (4번까지) */
    private <T> T withNewNo(String table, String prefix, Function<String, T> work) {
        String p = prefix + LocalDate.now().format(DAY) + "-";
        for (int attempt = 0; ; attempt++) {
            String last = stock.findLastNo(table, p);
            int n = last == null ? 1 : Integer.parseInt(last.substring(p.length())) + 1;
            try {
                return work.apply(p + String.format("%03d", n));
            } catch (DuplicateKeyException | PessimisticLockingFailureException e) {   // 교착도 롤백됐으니 다시
                if (attempt >= 4) throw e;
            }
        }
    }
}
