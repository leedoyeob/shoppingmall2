package shop;

/** 화면에 그대로 보여 줄 업무 오류 (재고 부족, 이미 처리된 주문 등) */
public class ShopException extends RuntimeException {
    public ShopException(String message) {
        super(message);
    }
}
