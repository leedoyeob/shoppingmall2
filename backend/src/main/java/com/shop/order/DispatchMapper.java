package com.shop.order;

import org.apache.ibatis.annotations.Mapper;
import org.apache.ibatis.annotations.Param;

import java.time.LocalDateTime;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/** 주문의 발송 상자(운송장)와 상자에 든 상품 — 고객 주문 상세·관리자 주문 상세가 같이 씀. SQL은 mapper/order/DispatchMapper.xml */
@Mapper
public interface DispatchMapper {

    List<BoxRow> findBoxes(@Param("orderNo") String orderNo);

    record BoxRow(long dispatchId, String shipmentType, String deliveryMethod, String carrierCode, String carrierName,
                  String carrierPhone, String trackingNo, String trackingUrlTemplate, String shipmentStatus, String holdReason,
                  LocalDateTime shippedAt, LocalDateTime deliveredAt, LocalDateTime createdAt, String adminId) {
    }

    List<BoxItem> findBoxItems(@Param("orderNo") String orderNo);

    record BoxItem(long dispatchId, long dispatchItemId, int orderCode, String productName, String optionName, int quantity, Long claimId) {
    }

    /** 화면에 보낼 상자 (배송 조회 주소를 운송장번호로 채움) */
    record Box(long dispatchId, String shipmentType, String deliveryMethod, String carrierCode, String carrierName, String carrierPhone,
               String trackingNo, String trackingUrl, String shipmentStatus, String holdReason, LocalDateTime shippedAt,
               LocalDateTime deliveredAt, LocalDateTime createdAt, String adminId, List<BoxItem> items) {
    }

    /** 고객에게 보낼 상자: 담당 관리자 아이디·보류 이유(관리자 메모)는 뺌. 칸을 더할 때 고객이 봐도 되는지 먼저 확인 */
    record CustomerBox(long dispatchId, String shipmentType, String deliveryMethod, String carrierCode, String carrierName, String carrierPhone,
                       String trackingNo, String trackingUrl, String shipmentStatus, LocalDateTime shippedAt, LocalDateTime deliveredAt,
                       List<BoxItem> items) {
    }

    default List<CustomerBox> customerBoxes(String orderNo) {
        return boxes(orderNo).stream().map(b -> new CustomerBox(b.dispatchId(), b.shipmentType(), b.deliveryMethod(), b.carrierCode(), b.carrierName(),
                b.carrierPhone(), b.trackingNo(), b.trackingUrl(), b.shipmentStatus(), b.shippedAt(), b.deliveredAt(), b.items())).toList();
    }

    /** 관리자 주문 상세용 (고객에게는 customerBoxes) */
    default List<Box> boxes(String orderNo) {
        Map<Long, List<BoxItem>> items = new LinkedHashMap<>();
        for (BoxItem i : findBoxItems(orderNo)) items.computeIfAbsent(i.dispatchId(), k -> new ArrayList<>()).add(i);
        List<Box> out = new ArrayList<>();
        for (BoxRow b : findBoxes(orderNo)) {
            String url = b.trackingUrlTemplate() == null || b.trackingNo() == null ? null
                    : b.trackingUrlTemplate().replace("{운송장번호}", b.trackingNo());
            out.add(new Box(b.dispatchId(), b.shipmentType(), b.deliveryMethod(), b.carrierCode(), b.carrierName(), b.carrierPhone(),
                    b.trackingNo(), url, b.shipmentStatus(), b.holdReason(), b.shippedAt(), b.deliveredAt(), b.createdAt(), b.adminId(),
                    items.getOrDefault(b.dispatchId(), List.of())));
        }
        return out;
    }
}
