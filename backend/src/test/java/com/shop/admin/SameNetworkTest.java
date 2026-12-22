package com.shop.admin;

import org.junit.jupiter.api.Test;

import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;

/** 낯선 곳 로그인 판단: 같은 망(IPv4 /24 · IPv6 /64)이면 낯설지 않음 */
class SameNetworkTest {

    @Test
    void ipv4SameBlock() {
        assertTrue(AdminAuthService.sameNetwork("203.0.113.7", "203.0.113.200"));
        assertFalse(AdminAuthService.sameNetwork("203.0.113.7", "203.0.114.7"));
    }

    @Test
    void ipv6FirstFourGroups() {
        assertTrue(AdminAuthService.sameNetwork("2001:db8:1:2:aaaa::1", "2001:db8:1:2:bbbb::9"));
        assertFalse(AdminAuthService.sameNetwork("2001:db8:1:2::1", "2001:db8:1:3::1"));
        assertTrue(AdminAuthService.sameNetwork("0:0:0:0:0:0:0:1", "0:0:0:0:0:0:0:1"));
    }

    @Test
    void mixedOrMissing() {
        assertFalse(AdminAuthService.sameNetwork("203.0.113.7", "2001:db8::1"));
        assertFalse(AdminAuthService.sameNetwork(null, "203.0.113.7"));
        assertFalse(AdminAuthService.sameNetwork("-", "203.0.113.7"));
    }
}
