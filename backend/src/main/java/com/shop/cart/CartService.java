package com.shop.cart;

import com.shop.common.StockNotice;
import com.shop.common.AppException;
import com.shop.config.ShopProperties;
import com.shop.order.ShippingFee;
import com.shop.product.ProductDetail;
import com.shop.product.ProductMapper;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.util.List;

/**
 * 장바구니. 담을 때 확인: 살 수 있는 옵션인지(판매중·재고), 담긴 수량 합이 재고와 최대 개수를 넘지 않는지.
 * 재고는 결제 완료 때 DB가 최종으로 확인·차감 (2026-12-02 확정) → 장바구니는 안내용 확인.
 */
@Service
@RequiredArgsConstructor
public class CartService {

    private final CartMapper carts;
    private final ProductMapper products;
    private final ShopProperties props;

    public record AddLine(long productId, int optionSeq, int quantity) {
    }

    public record Summary(int itemCount, int selectedCount, long productAmount, long originalAmount, long deliveryFee,
                          String freeShippingReason, long freeThreshold, long remainForFree, boolean hasProblem) {
    }

    public record View(List<CartItem> items, Summary summary) {
    }

    @Transactional
    public void add(CartOwner owner, List<AddLine> lines, String channel) {
        int max = props.cart().maxQuantity();
        for (AddLine l : lines) {
            if (l.quantity() < 1 || l.quantity() > max) {
                throw new AppException(HttpStatus.BAD_REQUEST, "CART_QTY", "수량은 1~" + max + "개입니다.");
            }
            CartMapper.OptionState s = carts.findOptionState(l.productId(), l.optionSeq());
            if (s == null || !s.buyable()) {
                throw new AppException(HttpStatus.CONFLICT, "CART_NOT_BUYABLE", "품절되었거나 판매하지 않는 옵션입니다.");
            }
            Integer have = carts.findQuantity(owner, l.productId(), l.optionSeq());
            int total = (have == null ? 0 : have) + l.quantity();
            if (total > s.stockQty()) {
                throw new AppException(HttpStatus.CONFLICT, "CART_STOCK",
                        StockNotice.shortMessage(s.stockQty()) + (have != null ? " (장바구니에 " + have + "개 있음)" : ""));
            }
            if (total > max) {
                throw new AppException(HttpStatus.CONFLICT, "CART_QTY", "한 옵션은 " + max + "개까지 담을 수 있습니다.");
            }
            carts.upsert(owner, l.productId(), l.optionSeq(), l.quantity(), s.unitPrice());
            carts.insertAddHistory(owner, l.productId(), l.optionSeq(), l.quantity(), channel);
        }
    }

    public View view(CartOwner owner) {
        if (owner == null) return new View(List.of(), summary(null, List.of()));
        List<CartItem> items = carts.findItems(owner);
        return new View(items, summary(owner, items));
    }

    /** 선택한 줄 중 주문할 수 있는 것만 금액에 넣음. 문제 있는 줄(품절·재고 부족)을 선택했으면 hasProblem */
    private Summary summary(CartOwner owner, List<CartItem> items) {
        ProductDetail.Shipping policy = products.findShipping();
        List<CartItem> sel = items.stream().filter(CartItem::selected).toList();
        List<CartItem> ok = sel.stream().filter(CartItem::orderable).toList();
        long amount = ok.stream().mapToLong(i -> i.unitPrice() * i.quantity()).sum();
        long original = ok.stream().mapToLong(i -> i.originalUnitPrice() * i.quantity()).sum();
        boolean gradeFree = owner != null && owner.isMember() && carts.gradeFreeShipping(owner.memberId());
        boolean anyFree = ok.stream().anyMatch(i -> "Y".equals(i.freeShippingYn()));
        ShippingFee.Result fee = ShippingFee.of(gradeFree, anyFree, amount, false, policy.baseFee(), policy.freeThreshold());
        long remain = fee.fee() > 0 ? Math.max(0, policy.freeThreshold() - amount) : 0;
        return new Summary(items.size(), sel.size(), amount, original, fee.fee(), fee.freeReason(), policy.freeThreshold(),
                remain, sel.size() != ok.size());
    }

    public int count(CartOwner owner) {
        return owner == null ? 0 : carts.countItems(owner);
    }

    @Transactional
    public void changeQuantity(CartOwner owner, long cartId, int quantity) {
        int max = props.cart().maxQuantity();
        if (quantity < 1 || quantity > max) {
            throw new AppException(HttpStatus.BAD_REQUEST, "CART_QTY", "수량은 1~" + max + "개입니다.");
        }
        CartItem item = carts.findItems(owner).stream().filter(i -> i.cartId() == cartId).findFirst()
                .orElseThrow(() -> new AppException(HttpStatus.NOT_FOUND, "CART_NOT_FOUND", "장바구니에 없는 상품입니다."));
        if (quantity > item.quantity() && quantity > item.stockQty()) {   // 줄이는 것은 언제나 됨
            throw new AppException(HttpStatus.CONFLICT, "CART_STOCK", StockNotice.shortMessage(item.stockQty()));
        }
        carts.updateQuantity(owner, cartId, quantity);
    }

    @Transactional
    public void select(CartOwner owner, Long cartId, boolean selected) {
        carts.updateSelected(owner, cartId, selected ? "Y" : "N");
    }

    @Transactional
    public void remove(CartOwner owner, List<Long> cartIds) {
        if (!cartIds.isEmpty()) carts.delete(owner, cartIds);
    }

    /** 로그인할 때: 비회원 장바구니를 회원 것으로 합침 */
    @Transactional
    public void mergeGuest(String guestKey, long memberId) {
        carts.mergeGuestIntoMember(guestKey, memberId);
        carts.deleteGuest(guestKey);
    }
}
