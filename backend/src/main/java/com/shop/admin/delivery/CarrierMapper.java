package com.shop.admin.delivery;

import lombok.Data;
import org.apache.ibatis.annotations.Mapper;
import org.apache.ibatis.annotations.Param;

import java.time.LocalDate;
import java.time.LocalDateTime;
import java.util.List;

/** 택배사 · 택배계약 관리 (메뉴 '배송'). SQL은 mapper/admin/CarrierMapper.xml */
@Mapper
public interface CarrierMapper {

    record Carrier(String carrierCode, String carrierName, String carrierType, String csPhone, String trackingUrlTemplate, String useYn,
                   long dispatchCount, long activeDispatchCount, LocalDateTime updatedAt, String updatedBy) {
    }

    record Contract(long contractId, String carrierCode, LocalDate startDate, LocalDate endDate, long boxFare, long pickupFare,
                    long jejuExtraFare, long islandExtraFare, String pickupCutoff, int pickupVisitDays, long lossLimit, String settleCycle,
                    String managerName, String managerPhone, String memo, LocalDateTime updatedAt, String updatedBy) {
    }

    @Data
    class CarrierForm {
        private String carrierCode;
        private String carrierName;
        private String carrierType;
        private String csPhone;
        private String trackingUrlTemplate;
        private String useYn;
    }

    @Data
    class ContractForm {
        private Long contractId;
        private String carrierCode;
        private LocalDate startDate;
        private LocalDate endDate;
        private Long boxFare;
        private Long pickupFare;
        private Long jejuExtraFare;
        private Long islandExtraFare;
        private String pickupCutoff;
        private Integer pickupVisitDays;
        private Long lossLimit;
        private String settleCycle;
        private String managerName;
        private String managerPhone;
        private String memo;
    }

    List<Carrier> carriers();

    Carrier lockCarrier(@Param("code") String code);

    int countCarrierName(@Param("name") String name, @Param("exceptCode") String exceptCode);

    int insertCarrier(@Param("c") CarrierForm c, @Param("by") String by);

    int updateCarrier(@Param("c") CarrierForm c, @Param("by") String by);

    List<Contract> contracts();

    /** 그 택배사의 계약을 모두 잠그고 시작일 순으로 (기간 겹침을 같이 판단하려고) */
    List<Contract> lockContracts(@Param("code") String code);

    int insertContract(@Param("k") ContractForm k, @Param("by") String by);

    int updateContract(@Param("k") ContractForm k, @Param("by") String by);

    int setEndDate(@Param("id") long id, @Param("end") LocalDate end, @Param("by") String by);

    int deleteContract(@Param("id") long id);

    /** 그 기간에 계약택배로 보낸 상자 중 가장 늦은 날 (계약끝일을 그 앞으로 당기면 그 상자가 계약 없이 보낸 것이 됨) */
    LocalDate lastContractDispatch(@Param("code") String code, @Param("from") LocalDate from, @Param("to") LocalDate to);
}
