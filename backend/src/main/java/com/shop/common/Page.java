package com.shop.common;

import java.util.List;

/** 관리자 목록 응답 한 쪽 (page는 1부터) */
public record Page<T>(List<T> rows, int total, int page, int size) {
}
