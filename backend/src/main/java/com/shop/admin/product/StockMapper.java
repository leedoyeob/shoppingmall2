package com.shop.admin.product;

import lombok.Builder;
import lombok.Getter;
import lombok.Setter;
import org.apache.ibatis.annotations.Mapper;
import org.apache.ibatis.annotations.Param;

import java.time.LocalDateTime;
import java.util.List;

/** 관리자 재고: 옵션별 재고·이력, 입고, 비판매재고, 실사. 판매 재고는 상품이력 재고 행으로만 바뀜 (DB가 옵션 재고를 맞춤) */
@Mapper
public interface StockMapper {

    // ── 재고 현황·이력 ──

    record StockRow(long productId, int optionSeq, String productCode, String productName, String optionCode, String colorName,
                    String sizeName, String productStatus, String optionStatus, int stockQty, int safetyStock, int nonsaleQty,
                    int unshippedQty, int incomingQty) {
    }

    List<StockRow> findStock(@Param("q") String q, @Param("low") boolean low, @Param("offset") int offset, @Param("limit") int limit);

    int countStock(@Param("q") String q, @Param("low") boolean low);

    StockRow findStockOne(@Param("productId") long productId, @Param("optionSeq") int optionSeq);

    record Move(long productHistoryId, LocalDateTime occurredAt, String changeType, int changeQty, int stockAfter, String orderNo,
                Integer orderCode, Long claimId, String receiptNo, String stocktakeNo, String actor, String adminId, String reason) {
    }

    List<Move> findMoves(@Param("productId") long productId, @Param("optionSeq") int optionSeq, @Param("offset") int offset, @Param("limit") int limit);

    int countMoves(@Param("productId") long productId, @Param("optionSeq") int optionSeq);

    /** 지금 재고 (행을 잠금). 옵션이 없으면 null */
    Integer lockStock(@Param("productId") long productId, @Param("optionSeq") int optionSeq);

    /** 결제됐지만 아직 나가지 않은 수 (실사 때 선반에 있어야 할 몫) */
    int findUnshipped(@Param("productId") long productId, @Param("optionSeq") int optionSeq);

    @Getter
    @Setter
    @Builder
    class StockMove {
        private Long productHistoryId;
        private long productId;
        private int optionSeq;
        private String changeType;
        private int changeQty;
        private int stockAfter;
        private Long receiptId;
        private Integer receiptLineNo;
        private Long stocktakeId;
        private Integer stocktakeLineNo;
        private String reason;
        private String by;
    }

    void insertMove(StockMove m);

    // ── 입고 ──

    String findLastNo(@Param("table") String table, @Param("prefix") String prefix);

    @Getter
    @Setter
    @Builder
    class NewReceipt {
        private Long receiptId;
        private String receiptNo;
        private String supplierName;
        private LocalDateTime expectedAt;
        private String memo;
        private String by;
    }

    void insertReceipt(NewReceipt r);

    void insertReceiptLine(@Param("receiptId") long receiptId, @Param("lineNo") int lineNo, @Param("productId") long productId,
                           @Param("optionSeq") int optionSeq, @Param("qty") int expectedQty, @Param("by") String by);

    int nextReceiptLineNo(long receiptId);

    record ReceiptRow(long receiptId, String receiptNo, String supplierName, LocalDateTime expectedAt, String receiptStatus,
                      LocalDateTime completedAt, String adminId, String memo, int lineCount, int doneCount, int expectedQty,
                      int arrivedQty, int defectiveQty, LocalDateTime createdAt) {
    }

    List<ReceiptRow> findReceipts(@Param("status") String status, @Param("offset") int offset, @Param("limit") int limit);

    int countReceipts(@Param("status") String status);

    ReceiptRow findReceipt(long receiptId);

    record ReceiptLine(int receiptLineNo, long productId, int optionSeq, String productName, String optionCode, String colorName,
                       String sizeName, int expectedQty, Integer arrivedQty, int defectiveQty, String lineStatus, String inspectionMemo) {
    }

    List<ReceiptLine> findReceiptLines(long receiptId);

    String lockReceipt(long receiptId);

    ReceiptLine lockReceiptLine(@Param("receiptId") long receiptId, @Param("lineNo") int lineNo);

    int arriveLine(@Param("receiptId") long receiptId, @Param("lineNo") int lineNo, @Param("arrived") int arrived,
                   @Param("defective") int defective, @Param("memo") String memo, @Param("by") String by);

    int cancelLine(@Param("receiptId") long receiptId, @Param("lineNo") int lineNo, @Param("by") String by);

    record LineCounts(int open, int done, int canceled) {
    }

    LineCounts countLines(long receiptId);

    int setReceiptStatus(@Param("receiptId") long receiptId, @Param("status") String status, @Param("by") String by);

    // ── 비판매재고 ──

    @Getter
    @Setter
    @Builder
    class NewNonsale {
        private Long nonsaleStockId;
        private long productId;
        private int optionSeq;
        private String sourceType;
        private Long receiptId;
        private Integer receiptLineNo;
        private Long stocktakeId;
        private Integer stocktakeLineNo;
        private String reason;
        private String by;
    }

    void insertNonsale(NewNonsale n);

    void insertNonsaleHistory(@Param("id") long nonsaleStockId, @Param("type") String type, @Param("qty") int qty,
                              @Param("remainAfter") int remainAfter, @Param("productHistoryId") Long productHistoryId,
                              @Param("reason") String reason, @Param("by") String by);

    record NonsaleRow(long nonsaleStockId, long productId, int optionSeq, String productName, String optionCode, String colorName,
                      String sizeName, String sourceType, String sourceRef, int remainQty, String reason, LocalDateTime quarantinedAt, String adminId) {
    }

    List<NonsaleRow> findNonsale(@Param("open") boolean open, @Param("q") String q, @Param("offset") int offset, @Param("limit") int limit);

    int countNonsale(@Param("open") boolean open, @Param("q") String q);

    record NonsaleHistory(LocalDateTime occurredAt, String changeType, int changeQty, int remainAfter, String reason, String adminId) {
    }

    List<NonsaleHistory> findNonsaleHistory(long nonsaleStockId);

    record NonsaleLock(long productId, int optionSeq, int remainQty, String productCode) {
    }

    NonsaleLock lockNonsale(long nonsaleStockId);

    // ── 실사 ──

    @Getter
    @Setter
    @Builder
    class NewStocktake {
        private Long stocktakeId;
        private String stocktakeNo;
        private String memo;
        private String by;
    }

    void insertStocktake(NewStocktake s);

    record StocktakeRow(long stocktakeId, String stocktakeNo, LocalDateTime startedAt, LocalDateTime completedAt, String stocktakeStatus,
                        String adminId, String memo, int lineCount, int diffCount, int openCount) {
    }

    List<StocktakeRow> findStocktakes(@Param("offset") int offset, @Param("limit") int limit);

    int countStocktakes();

    StocktakeRow findStocktake(long stocktakeId);

    record StocktakeLine(int stocktakeLineNo, long productId, int optionSeq, String productName, String optionCode, String colorName,
                         String sizeName, LocalDateTime countedAt, int bookQty, int unshippedQty, int countedQty, int diff,
                         String lineStatus, String adjustReason, String adminId, LocalDateTime adjustedAt) {
    }

    List<StocktakeLine> findStocktakeLines(long stocktakeId);

    String lockStocktake(long stocktakeId);

    int nextStocktakeLineNo(long stocktakeId);

    boolean existsStocktakeLine(@Param("stocktakeId") long stocktakeId, @Param("productId") long productId, @Param("optionSeq") int optionSeq);

    void insertStocktakeLine(@Param("stocktakeId") long stocktakeId, @Param("lineNo") int lineNo, @Param("productId") long productId,
                             @Param("optionSeq") int optionSeq, @Param("book") int book, @Param("unshipped") int unshipped,
                             @Param("counted") int counted, @Param("status") String status, @Param("by") String by);

    StocktakeLine lockStocktakeLine(@Param("stocktakeId") long stocktakeId, @Param("lineNo") int lineNo);

    int adjustLine(@Param("stocktakeId") long stocktakeId, @Param("lineNo") int lineNo, @Param("reason") String reason, @Param("by") String by);

    int cancelStocktakeLine(@Param("stocktakeId") long stocktakeId, @Param("lineNo") int lineNo, @Param("by") String by);

    int setStocktakeStatus(@Param("stocktakeId") long stocktakeId, @Param("status") String status, @Param("by") String by);
}
