package com.shop.admin.product;

import com.shop.admin.AdminMapper;
import com.shop.admin.LoginAdmin;
import com.shop.common.AppException;
import com.shop.common.ClientInfo;
import jakarta.servlet.http.HttpServletRequest;
import lombok.RequiredArgsConstructor;
import org.springframework.http.ContentDisposition;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.multipart.MultipartFile;

import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.util.List;

/** 관리자 카테고리 관리 · 상품 일괄 등록 (메뉴 '상품', 2026-12-12) */
@RestController
@RequiredArgsConstructor
public class AdminCatalogController {

    private static final String MENU = "상품";
    private static final long MAX_CSV = 5L * 1024 * 1024;

    private final CategoryService categories;
    private final ProductImportService imports;
    private final AdminMapper admins;

    @GetMapping("/api/admin/categories/tree")
    public List<CategoryMapper.Row> tree(@AuthenticationPrincipal LoginAdmin a) {
        a.requireView(MENU);
        return categories.all();
    }

    @PostMapping("/api/admin/categories")
    @ResponseStatus(HttpStatus.CREATED)
    public void create(@AuthenticationPrincipal LoginAdmin a, @RequestBody CategoryService.CreateInput in, HttpServletRequest http) {
        a.requireDo(MENU);
        categories.create(in, a.adminId(), ClientInfo.ip(http));
    }

    @PutMapping("/api/admin/categories/{id}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void update(@AuthenticationPrincipal LoginAdmin a, @PathVariable long id, @RequestBody CategoryService.UpdateInput in, HttpServletRequest http) {
        a.requireDo(MENU);
        categories.update(id, in, a.adminId(), ClientInfo.ip(http));
    }

    /** 일괄 등록 양식 (엑셀에서 열리게 UTF-8 BOM + 예시 두 줄) */
    @GetMapping("/api/admin/products/import/template")
    public ResponseEntity<byte[]> template(@AuthenticationPrincipal LoginAdmin a) {
        a.requireView(MENU);
        String csv = "﻿" + String.join(",", ProductImportService.HEADERS) + "\r\n"
                + "TS901,TOP-TS,판매,베이직 반팔 티셔츠,가볍게 입는 반팔,공용,26SS,,29000,25000,N,면 100%,대한민국,아워브랜드,2026-03,찬물 손세탁,소비자분쟁해결기준에 따라 보상,1588-0000,TS901-BK-M,블랙,M,0,9000,5\r\n"
                + "TS901,,,,,,,,,,,,,,,,,,TS901-BK-L,블랙,L,0,9000,5\r\n";
        return ResponseEntity.ok()
                .contentType(new MediaType("text", "csv", StandardCharsets.UTF_8))
                .header(HttpHeaders.CONTENT_DISPOSITION, ContentDisposition.attachment().filename("상품_일괄등록_양식.csv", StandardCharsets.UTF_8).build().toString())
                .body(csv.getBytes(StandardCharsets.UTF_8));
    }

    /** CSV 올리기. dryRun=true면 확인만 (기본), false면 문제가 없을 때 모두 등록 */
    @PostMapping(path = "/api/admin/products/import", consumes = MediaType.MULTIPART_FORM_DATA_VALUE)
    public ProductImportService.Result importCsv(@AuthenticationPrincipal LoginAdmin a, @RequestParam("file") MultipartFile file,
                                                 @RequestParam(defaultValue = "true") boolean dryRun, HttpServletRequest http) throws IOException {
        a.requireDo(MENU);
        if (file.isEmpty()) throw new AppException(HttpStatus.BAD_REQUEST, "IMPORT_FILE", "파일을 골라 주세요.");
        if (file.getSize() > MAX_CSV) throw new AppException(HttpStatus.BAD_REQUEST, "IMPORT_FILE", "파일은 5MB까지입니다.");
        ProductImportService.Result r = imports.run(file.getBytes(), dryRun, a.adminId(), ClientInfo.ip(http));
        if (!r.dryRun()) admins.insertLog(a.adminId(), "등록", MENU, "상품일괄등록", file.getOriginalFilename(), r.products(), ClientInfo.ip(http));
        return r;
    }
}
