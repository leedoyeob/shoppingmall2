package com.shop.cart;

import org.apache.ibatis.annotations.Mapper;
import org.apache.ibatis.annotations.Param;

import java.util.List;

@Mapper
public interface CartMapper {

    /** 담을 수 있는지 판단할 값 (상품·옵션 상태, 재고, 지금 1개 가격) */
    OptionState findOptionState(@Param("productId") long productId, @Param("optionSeq") int optionSeq);

    record OptionState(String productStatus, String saleType, String optionStatus, Integer stockQty, Long unitPrice) {
        boolean buyable() {
            return "판매".equals(saleType) && "판매중".equals(productStatus) && "판매중".equals(optionStatus) && stockQty > 0;
        }
    }

    Integer findQuantity(@Param("o") CartOwner owner, @Param("productId") long productId, @Param("optionSeq") int optionSeq);

    /** 같은 옵션이 있으면 수량만 늘림 (UNIQUE UQ_CART_LINE). 다시 담으면 담을때가격은 지금 가격, 주문 선택은 Y */
    void upsert(@Param("o") CartOwner owner, @Param("productId") long productId, @Param("optionSeq") int optionSeq,
                @Param("quantity") int quantity, @Param("unitPrice") long unitPrice);

    /** 담기 기록 (고치거나 지우지 않음, 통계용) */
    void insertAddHistory(@Param("o") CartOwner owner, @Param("productId") long productId, @Param("optionSeq") int optionSeq,
                          @Param("quantity") int quantity, @Param("channel") String channel);

    List<CartItem> findItems(@Param("o") CartOwner owner);

    int countItems(@Param("o") CartOwner owner);

    /** 주인 조건을 같이 걸어 남의 줄은 못 고침. 고친 행 수를 돌려줌 */
    int updateQuantity(@Param("o") CartOwner owner, @Param("cartId") long cartId, @Param("quantity") int quantity);

    int updateSelected(@Param("o") CartOwner owner, @Param("cartId") Long cartId, @Param("selected") String selected);

    int delete(@Param("o") CartOwner owner, @Param("cartIds") List<Long> cartIds);

    /** 비회원 줄을 회원 줄로 합침 (같은 옵션은 수량 더함, 최대 99) */
    void mergeGuestIntoMember(@Param("guestKey") String guestKey, @Param("memberId") long memberId);

    void deleteGuest(@Param("guestKey") String guestKey);

    /** 회원 등급이 무료배송인지 */
    boolean gradeFreeShipping(@Param("memberId") long memberId);
}
