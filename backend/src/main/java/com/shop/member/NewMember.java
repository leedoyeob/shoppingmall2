package com.shop.member;

import lombok.Builder;
import lombok.Getter;
import lombok.Setter;

import java.time.LocalDate;
import java.time.LocalDateTime;

/** 가입으로 넣을 회원 행. memberId는 DB가 줌 (AUTO_INCREMENT) */
@Getter
@Setter
@Builder
public class NewMember {
    private Long memberId;
    private String memberName;
    private String memberPhone;
    private String memberEmail;
    private LocalDate birthDate;
    private String gender;
    private LocalDateTime phoneVerifiedAt;
    private Long gradeId;
    private String loginId;
    private String passwordHash;
    /** 비우면 자체가입. 소셜 가입은 카카오·네이버·구글 */
    private String joinPath;
}
