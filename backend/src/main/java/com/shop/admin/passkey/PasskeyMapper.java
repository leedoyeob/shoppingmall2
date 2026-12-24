package com.shop.admin.passkey;

import org.apache.ibatis.annotations.Mapper;
import org.apache.ibatis.annotations.Param;

import java.time.LocalDateTime;
import java.util.List;

/** 관리자 패스키 (ADMIN_PASSKEY). SQL은 mapper/admin/PasskeyMapper.xml */
@Mapper
public interface PasskeyMapper {

    record Row(long passkeyId, String adminId, String credentialId, String publicKeyEnc, long signCount) {
    }

    record Item(long passkeyId, String name, LocalDateTime createdAt, LocalDateTime lastUsedAt) {
    }

    List<Item> list(@Param("adminId") String adminId);

    List<String> credentialIds(@Param("adminId") String adminId);

    int count(@Param("adminId") String adminId);

    /** 그 관리자의 것만 (남의 패스키로는 못 들어오게) */
    Row lock(@Param("adminId") String adminId, @Param("credentialId") String credentialId);

    int insert(@Param("adminId") String adminId, @Param("credentialId") String credentialId, @Param("publicKeyEnc") String publicKeyEnc,
               @Param("signCount") long signCount, @Param("name") String name);

    int used(@Param("id") long passkeyId, @Param("signCount") long signCount);

    String nameOf(@Param("adminId") String adminId, @Param("id") long passkeyId);

    int delete(@Param("adminId") String adminId, @Param("id") long passkeyId);

    int deleteAll(@Param("adminId") String adminId);
}
