package com.shop.admin.setting;

import lombok.Data;
import org.apache.ibatis.annotations.Mapper;
import org.apache.ibatis.annotations.Param;

import java.math.BigDecimal;
import java.time.LocalDateTime;
import java.util.List;

/** 운영 설정: 회원 등급 · 약관 · 배송비 정책. SQL은 mapper/admin/SettingMapper.xml */
@Mapper
public interface SettingMapper {

    // ── 회원 등급

    record Grade(long gradeId, String gradeName, String gradeStatus, int gradeLevel, int evalMonths, long upgradeAmount,
                 BigDecimal pointRate, BigDecimal discountRate, String freeShippingYn, LocalDateTime updatedAt, String updatedBy, int memberCount) {
    }

    @Data
    class GradeForm {
        private Long gradeId;
        private String gradeName;
        private String gradeStatus;
        private int gradeLevel;
        private int evalMonths;
        private long upgradeAmount;
        private BigDecimal pointRate;
        private BigDecimal discountRate;
        private String freeShippingYn;
    }

    List<Grade> grades(@Param("usedOnly") boolean usedOnly);

    List<Grade> lockGrades();

    int insertGrade(@Param("g") GradeForm g, @Param("by") String by);

    int updateGrade(@Param("g") GradeForm g, @Param("by") String by);

    int gradeChangeCount();

    record GradeChange(long memberId, long fromGradeId, String fromName, long toGradeId, String toName) {
    }

    List<GradeChange> gradeChanges(@Param("limit") int limit);

    int moveGrade(@Param("memberId") long memberId, @Param("from") long from, @Param("to") long to);

    int insertGradeHistory(@Param("memberId") long memberId, @Param("before") String before, @Param("after") String after);

    // ── 약관

    record Terms(long termsId, String termsType, int termsVersion, String requiredYn, String termsStatus, LocalDateTime effectiveDate,
                 int contentLength, LocalDateTime updatedAt, String updatedBy, int agreementCount) {
    }

    record TermsFull(long termsId, String termsType, int termsVersion, String requiredYn, String termsStatus, LocalDateTime effectiveDate,
                     String termsContent, int agreementCount) {
    }

    @Data
    class TermsForm {
        private Long termsId;
        private String termsType;
        private int termsVersion;
        private String requiredYn;
        private String termsContent;
        private LocalDateTime effectiveDate;
    }

    List<Terms> terms();

    TermsFull lockTerms(@Param("id") long id);

    List<TermsFull> termsOf(@Param("type") String type, @Param("statuses") List<String> statuses);

    int lockTermsType(@Param("type") String type);

    int insertTerms(@Param("t") TermsForm t, @Param("by") String by);

    int updateTermsDraft(@Param("id") long id, @Param("content") String content, @Param("effectiveDate") LocalDateTime effectiveDate, @Param("by") String by);

    int setTermsStatus(@Param("id") long id, @Param("from") String from, @Param("status") String status,
                       @Param("effectiveDate") LocalDateTime effectiveDate, @Param("by") String by);

    int endCurrentTerms(@Param("type") String type, @Param("exceptId") long exceptId, @Param("by") String by);

    int deleteTermsDraft(@Param("id") long id);

    List<TermsFull> dueTerms();

    // ── 배송비 정책

    record Policy(long shippingPolicyId, String policyType, LocalDateTime appliedAt, Long baseFee, Long freeThreshold, Long returnFee,
                  Long exchangeFee, String returnZipcode, String returnAddress, String returnReceiver, String returnPhone,
                  String shippingGuide, String returnGuide, String zipcodeFrom, String zipcodeTo, String areaName, Long extraFee,
                  Long extraReturnFee, LocalDateTime createdAt, String createdBy, boolean scheduled) {
    }

    @Data
    class PolicyForm {
        private Long shippingPolicyId;
        private String policyType;
        private LocalDateTime appliedAt;
        private Long baseFee;
        private Long freeThreshold;
        private Long returnFee;
        private Long exchangeFee;
        private String returnZipcode;
        private String returnAddress;
        private String returnReceiver;
        private String returnPhone;
        private String shippingGuide;
        private String returnGuide;
        private String zipcodeFrom;
        private String zipcodeTo;
        private String areaName;
        private Long extraFee;
        private Long extraReturnFee;
    }

    Policy currentBase();

    List<Policy> currentAreas(@Param("activeOnly") boolean activeOnly);

    List<Policy> scheduled();

    List<Policy> policyHistory(@Param("limit") int limit);

    Policy lockPolicy(@Param("id") long id);

    int lockAllPolicies();

    LocalDateTime immediateStart(@Param("type") String type, @Param("zip") String zip);

    int insertPolicy(@Param("p") PolicyForm p, @Param("by") String by);

    int deleteScheduled(@Param("id") long id);

    record RemoteFee(String zipcode, long extraFee, long extraReturnFee, String areaName) {
    }

    RemoteFee remoteFee(@Param("zipcode") String zipcode);
}
