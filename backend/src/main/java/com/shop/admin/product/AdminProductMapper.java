package com.shop.admin.product;

import lombok.Builder;
import lombok.Getter;
import lombok.Setter;
import org.apache.ibatis.annotations.Mapper;
import org.apache.ibatis.annotations.Param;

import java.time.LocalDateTime;
import java.util.List;

/** 관리자 상품: 상품·옵션·사진·가격/판매상태 이력 */
@Mapper
public interface AdminProductMapper {

    record Filter(String q, Long categoryId, String status, String saleType, boolean lowStock, boolean hideOff) {
    }

    /** lowStock: 안전재고 이하인 옵션 수 (숨김 빼고) */
    record ProductRow(long productId, String productCode, String productName, String categoryName, String productStatus,
                      String saleType, long originalPrice, long salePrice, int optionCount, int totalStock, int lowStock,
                      String mainImage, LocalDateTime updatedAt) {
    }

    List<ProductRow> findProducts(@Param("f") Filter f, @Param("offset") int offset, @Param("limit") int limit);

    int countProducts(@Param("f") Filter f);

    record Category(long categoryId, String categoryName, String parentName) {
    }

    /** 상품을 넣을 수 있는 소분류 (사용 중) */
    List<Category> findLeafCategories();

    record Product(long productId, String productCode, long categoryId, String productStatus, String saleType, boolean freeShipping,
                   String productName, String summary, String gender, String seasonCode, String productDesc, long originalPrice,
                   long salePrice, String material, String madeIn, String manufacturer, String madeYm, String careInstruction,
                   String qualityGuarantee, String asPhone, Integer modelHeight, Integer modelWeight, String modelTopSize,
                   String modelBottomSize, Integer modelShoeSize, String modelWearSize, LocalDateTime createdAt, LocalDateTime updatedAt) {
    }

    Product findProduct(long productId);

    /** nonsale: 따로 둔(팔 수 없는) 수, unshipped: 결제됐지만 아직 안 나간 수, incoming: 입고 예정 수 */
    record Option(int optionSeq, String optionCode, String colorName, String sizeName, String optionStatus, int sortOrder,
                  long addPrice, long purchaseCost, int stockQty, int safetyStock, LocalDateTime expectedShipDate, String delayNotice,
                  int nonsaleQty, int unshippedQty, int incomingQty) {
    }

    List<Option> findOptions(long productId);

    record Image(int imageSeq, String imageType, String colorName, String imageUrl, String altText, int sortOrder, String displayYn) {
    }

    List<Image> findImages(long productId);

    record History(long productHistoryId, LocalDateTime occurredAt, String historyType, Integer optionSeq, String optionName,
                   Long originalPrice, Long salePrice, String beforeStatus, String afterStatus, String reason, String adminId) {
    }

    /** 가격·판매상태 이력 (재고는 옵션별 재고 이력에서) */
    List<History> findProductHistory(@Param("productId") long productId, @Param("limit") int limit);

    boolean existsProductCode(String code);

    boolean existsOptionCode(String code);

    @Getter
    @Setter
    class NewProduct {
        private Long productId;
        private ProductForm f;
        private String by;

        public NewProduct(ProductForm f, String by) {
            this.f = f;
            this.by = by;
        }
    }

    /** 판매중지로 등록 (대표 사진을 넣은 뒤 판매중으로) */
    void insertProduct(NewProduct p);

    void updateProduct(@Param("id") long productId, @Param("f") ProductForm f, @Param("by") String by);

    record Locked(String productStatus, long originalPrice, long salePrice, String productCode) {
    }

    Locked lockProduct(long productId);

    int setProductStatus(@Param("id") long productId, @Param("status") String status, @Param("by") String by);

    void insertPriceHistory(@Param("id") long productId, @Param("original") long original, @Param("sale") long sale,
                            @Param("reason") String reason, @Param("by") String by);

    void insertStatusHistory(@Param("id") long productId, @Param("optionSeq") Integer optionSeq, @Param("before") String before,
                             @Param("after") String after, @Param("reason") String reason, @Param("by") String by);

    // ── 옵션 ──

    int nextOptionSeq(long productId);

    void insertOption(@Param("id") long productId, @Param("seq") int seq, @Param("o") ProductForm.OptionForm o,
                      @Param("sort") int sort, @Param("by") String by);

    record OptionState(String optionStatus, String colorName) {
    }

    OptionState lockOption(@Param("id") long productId, @Param("seq") int seq);

    @Getter
    @Builder
    class OptionEdit {
        private String optionStatus;
        private int sortOrder;
        private long addPrice;
        private long purchaseCost;
        private int safetyStock;
        private LocalDateTime expectedShipDate;
        private String delayNotice;
    }

    int updateOption(@Param("id") long productId, @Param("seq") int seq, @Param("o") OptionEdit o, @Param("by") String by);

    // ── 사진 ──

    int nextImageSeq(long productId);

    void insertImage(@Param("id") long productId, @Param("seq") int seq, @Param("type") String type, @Param("color") String color,
                     @Param("url") String url, @Param("alt") String alt, @Param("by") String by);

    Image findImage(@Param("id") long productId, @Param("seq") int seq);

    Image findMainImage(long productId);

    int updateImageUrl(@Param("id") long productId, @Param("seq") int seq, @Param("url") String url, @Param("by") String by);

    int updateImage(@Param("id") long productId, @Param("seq") int seq, @Param("color") String color, @Param("alt") String alt,
                    @Param("sort") int sort, @Param("display") String display, @Param("by") String by);

    int deleteImage(@Param("id") long productId, @Param("seq") int seq);
}
