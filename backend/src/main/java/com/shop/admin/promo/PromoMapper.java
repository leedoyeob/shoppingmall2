package com.shop.admin.promo;

import org.apache.ibatis.annotations.Mapper;
import org.apache.ibatis.annotations.Param;

import java.time.LocalDateTime;
import java.util.List;

/** 관리자 프로모션 (특가 · 1+1 · 사은품). 규칙(사은품은 비매품, 특가 < 판매가)은 DB 트리거도 다시 확인 */
@Mapper
public interface PromoMapper {

    /** state: 예정 · 진행중 · 멈춤 · 끝남. usedLines = 이 행사로 판(준) 주문 줄 수 */
    record Row(long promotionId, String name, String type, boolean use, Long targetProductId, String targetName, Long targetSalePrice,
               Long specialPrice, Long giftProductId, Integer giftOptionSeq, String giftName, Integer giftStock, Long minOrderAmount,
               LocalDateTime startAt, LocalDateTime endAt, String state, int usedLines) {
    }

    List<Row> findList(@Param("state") String state);

    Row findOne(@Param("id") long id);

    /** 같은 상품에 기간이 겹치는 특가·1+1 (멈춘 것은 빼고) */
    List<String> findOverlaps(@Param("productId") long productId, @Param("startAt") LocalDateTime startAt,
                              @Param("endAt") LocalDateTime endAt, @Param("exceptId") Long exceptId);

    record ProductPick(long productId, String productName, String saleType, String productStatus, long salePrice) {
    }

    ProductPick findProduct(@Param("productId") long productId);

    record GiftOption(long productId, int optionSeq, String productName, String optionName, int stockQty, String optionStatus) {
    }

    List<GiftOption> findGiftOptions();

    class NewPromo {
        public Long promotionId;
        public String name;
        public String type;
        public Long targetProductId;
        public Long specialPrice;
        public Long giftProductId;
        public Integer giftOptionSeq;
        public Long minOrderAmount;
        public LocalDateTime startAt;
        public LocalDateTime endAt;
        public String by;
    }

    void insert(NewPromo p);

    int update(@Param("id") long id, @Param("name") String name, @Param("specialPrice") Long specialPrice,
               @Param("minOrderAmount") Long minOrderAmount, @Param("startAt") LocalDateTime startAt, @Param("endAt") LocalDateTime endAt,
               @Param("use") String use, @Param("by") String by);
}
