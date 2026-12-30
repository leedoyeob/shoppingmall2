package com.shop.admin.product;

import com.shop.admin.AdminMapper;
import com.shop.admin.LoginAdmin;
import com.shop.common.ClientInfo;
import com.shop.common.ImageStore;
import com.shop.common.NotFoundException;
import com.shop.common.Page;
import com.shop.common.Paging;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.validation.Valid;
import lombok.RequiredArgsConstructor;
import org.springframework.core.io.FileSystemResource;
import org.springframework.http.CacheControl;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.multipart.MultipartFile;

import java.nio.file.Path;
import java.time.Duration;
import java.util.List;
import java.util.Map;

import static com.shop.common.Texts.trimToNull;

/** 관리자 상품·재고 (메뉴 '상품': 목록·상세는 조회, 바꾸는 일은 처리 권한) */
@RestController
@RequiredArgsConstructor
public class AdminProductController {

    private static final int PAGE = 20;
    private static final String MENU = AdminProductService.MENU;

    private final AdminProductMapper products;
    private final AdminProductService productService;
    private final StockMapper stock;
    private final StockService stockService;
    private final AdminMapper admins;
    private final ProductPhotos photos;

    private static int off(int page) {
        return Paging.offset(page, PAGE);
    }

    // ── 상품 ──

    @GetMapping("/api/admin/products")
    public Page<AdminProductMapper.ProductRow> list(@AuthenticationPrincipal LoginAdmin a, @RequestParam(defaultValue = "") String q,
                                                    @RequestParam(required = false) Long categoryId, @RequestParam(defaultValue = "") String status,
                                                    @RequestParam(defaultValue = "") String saleType, @RequestParam(defaultValue = "false") boolean low,
                                                    @RequestParam(defaultValue = "false") boolean hideOff,
                                                    @RequestParam(defaultValue = "1") int page, HttpServletRequest http) {
        a.requireView(MENU);
        var f = new AdminProductMapper.Filter(trimToNull(q), categoryId, trimToNull(status), trimToNull(saleType), low, hideOff);
        var rows = products.findProducts(f, off(page), PAGE);
        admins.insertLog(a.adminId(), "조회", MENU, "상품목록", status.isBlank() ? "전체" : status, rows.size(), ClientInfo.ip(http));
        return new Page<>(rows, products.countProducts(f), Paging.no(page), PAGE);
    }

    @GetMapping("/api/admin/categories")
    public List<AdminProductMapper.Category> categories(@AuthenticationPrincipal LoginAdmin a) {
        a.requireView(MENU);
        return products.findLeafCategories();
    }

    @GetMapping("/api/admin/products/{id}")
    public AdminProductService.Detail detail(@AuthenticationPrincipal LoginAdmin a, @PathVariable long id) {
        a.requireView(MENU);
        return productService.detail(id);
    }

    @PostMapping("/api/admin/products")
    @ResponseStatus(HttpStatus.CREATED)
    public Map<String, Long> create(@AuthenticationPrincipal LoginAdmin a, @Valid @RequestBody ProductForm f, HttpServletRequest http) {
        a.requireDo(MENU);
        return Map.of("productId", productService.create(f, a.adminId(), ClientInfo.ip(http)));
    }

    @PutMapping("/api/admin/products/{id}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void update(@AuthenticationPrincipal LoginAdmin a, @PathVariable long id, @Valid @RequestBody ProductForm f, HttpServletRequest http) {
        a.requireDo(MENU);
        productService.update(id, f, a.adminId(), ClientInfo.ip(http));
    }

    public record StatusBody(String status, String reason) {
    }

    @PostMapping("/api/admin/products/{id}/status")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void status(@AuthenticationPrincipal LoginAdmin a, @PathVariable long id, @RequestBody StatusBody b, HttpServletRequest http) {
        a.requireDo(MENU);
        productService.setStatus(id, b == null ? null : b.status(), b == null ? null : b.reason(), a.adminId(), ClientInfo.ip(http));
    }

    @PostMapping("/api/admin/products/{id}/options")
    @ResponseStatus(HttpStatus.CREATED)
    public void addOption(@AuthenticationPrincipal LoginAdmin a, @PathVariable long id, @Valid @RequestBody ProductForm.OptionForm o, HttpServletRequest http) {
        a.requireDo(MENU);
        productService.addOption(id, o, a.adminId(), ClientInfo.ip(http));
    }

    @PutMapping("/api/admin/products/{id}/options/{seq}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void updateOption(@AuthenticationPrincipal LoginAdmin a, @PathVariable long id, @PathVariable int seq,
                             @RequestBody AdminProductService.OptionUpdate u, HttpServletRequest http) {
        a.requireDo(MENU);
        productService.updateOption(id, seq, u, a.adminId(), ClientInfo.ip(http));
    }

    @PostMapping("/api/admin/products/{id}/images")
    @ResponseStatus(HttpStatus.CREATED)
    public void uploadImage(@AuthenticationPrincipal LoginAdmin a, @PathVariable long id, @RequestParam("file") MultipartFile file,
                            @RequestParam String type, @RequestParam(required = false) String color,
                            @RequestParam(required = false) String alt, HttpServletRequest http) {
        a.requireDo(MENU);
        productService.uploadImage(id, type, color, alt, file, a.adminId(), ClientInfo.ip(http));
    }

    @PutMapping("/api/admin/products/{id}/images/{seq}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void updateImage(@AuthenticationPrincipal LoginAdmin a, @PathVariable long id, @PathVariable int seq,
                            @RequestBody AdminProductService.ImageUpdate u, HttpServletRequest http) {
        a.requireDo(MENU);
        productService.updateImage(id, seq, u, a.adminId(), ClientInfo.ip(http));
    }

    @DeleteMapping("/api/admin/products/{id}/images/{seq}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void deleteImage(@AuthenticationPrincipal LoginAdmin a, @PathVariable long id, @PathVariable int seq, HttpServletRequest http) {
        a.requireDo(MENU);
        productService.deleteImage(id, seq, a.adminId(), ClientInfo.ip(http));
    }

    /** 상품 사진 파일 (누구나: 상품 화면에 보임) */
    @GetMapping("/api/files/products/{name}")
    public ResponseEntity<FileSystemResource> file(@PathVariable String name) {
        Path p = photos.store().file(name);
        if (p == null) throw new NotFoundException("사진이 없습니다.");
        return ResponseEntity.ok().contentType(ImageStore.mediaType(name)).cacheControl(CacheControl.maxAge(Duration.ofDays(30)))
                .header("X-Content-Type-Options", "nosniff").body(new FileSystemResource(p));
    }

    // ── 재고 ──

    @GetMapping("/api/admin/stock")
    public Page<StockMapper.StockRow> stockList(@AuthenticationPrincipal LoginAdmin a, @RequestParam(defaultValue = "") String q,
                                                @RequestParam(defaultValue = "false") boolean low, @RequestParam(defaultValue = "1") int page) {
        a.requireView(MENU);
        return new Page<>(stock.findStock(trimToNull(q), low, off(page), PAGE), stock.countStock(trimToNull(q), low), Paging.no(page), PAGE);
    }

    public record Moves(StockMapper.StockRow option, Page<StockMapper.Move> moves) {
    }

    @GetMapping("/api/admin/stock/{id}/{seq}")
    public Moves moves(@AuthenticationPrincipal LoginAdmin a, @PathVariable long id, @PathVariable int seq, @RequestParam(defaultValue = "1") int page) {
        a.requireView(MENU);
        StockMapper.StockRow o = stock.findStockOne(id, seq);
        if (o == null) throw new NotFoundException("옵션을 찾을 수 없습니다.");
        return new Moves(o, new Page<>(stock.findMoves(id, seq, off(page), PAGE), stock.countMoves(id, seq), Paging.no(page), PAGE));
    }

    // ── 입고 ──

    @GetMapping("/api/admin/receipts")
    public Page<StockMapper.ReceiptRow> receipts(@AuthenticationPrincipal LoginAdmin a, @RequestParam(defaultValue = "") String status,
                                                 @RequestParam(defaultValue = "1") int page) {
        a.requireView(MENU);
        return new Page<>(stock.findReceipts(trimToNull(status), off(page), PAGE), stock.countReceipts(trimToNull(status)), Paging.no(page), PAGE);
    }

    @GetMapping("/api/admin/receipts/{id}")
    public StockService.Receipt receipt(@AuthenticationPrincipal LoginAdmin a, @PathVariable long id) {
        a.requireView(MENU);
        return stockService.receipt(id);
    }

    @PostMapping("/api/admin/receipts")
    @ResponseStatus(HttpStatus.CREATED)
    public Map<String, Long> createReceipt(@AuthenticationPrincipal LoginAdmin a, @RequestBody StockService.ReceiptReq req, HttpServletRequest http) {
        a.requireDo(MENU);
        return Map.of("receiptId", stockService.createReceipt(req, a.adminId(), ClientInfo.ip(http)));
    }

    @PostMapping("/api/admin/receipts/{id}/lines")
    @ResponseStatus(HttpStatus.CREATED)
    public void addReceiptLine(@AuthenticationPrincipal LoginAdmin a, @PathVariable long id, @RequestBody StockService.ReceiptLineReq l, HttpServletRequest http) {
        a.requireDo(MENU);
        stockService.addReceiptLine(id, l, a.adminId(), ClientInfo.ip(http));
    }

    @PostMapping("/api/admin/receipts/{id}/lines/{no}/arrive")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void arrive(@AuthenticationPrincipal LoginAdmin a, @PathVariable long id, @PathVariable int no,
                       @RequestBody StockService.ArriveReq req, HttpServletRequest http) {
        a.requireDo(MENU);
        stockService.arrive(id, no, req, a.adminId(), ClientInfo.ip(http));
    }

    @PostMapping("/api/admin/receipts/{id}/lines/{no}/cancel")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void cancelReceiptLine(@AuthenticationPrincipal LoginAdmin a, @PathVariable long id, @PathVariable int no, HttpServletRequest http) {
        a.requireDo(MENU);
        stockService.cancelReceiptLine(id, no, a.adminId(), ClientInfo.ip(http));
    }

    @PostMapping("/api/admin/receipts/{id}/cancel")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void cancelReceipt(@AuthenticationPrincipal LoginAdmin a, @PathVariable long id, HttpServletRequest http) {
        a.requireDo(MENU);
        stockService.cancelReceipt(id, a.adminId(), ClientInfo.ip(http));
    }

    // ── 비판매재고 ──

    @GetMapping("/api/admin/nonsale")
    public Page<StockMapper.NonsaleRow> nonsale(@AuthenticationPrincipal LoginAdmin a, @RequestParam(defaultValue = "true") boolean open,
                                                @RequestParam(defaultValue = "") String q, @RequestParam(defaultValue = "1") int page) {
        a.requireView(MENU);
        return new Page<>(stock.findNonsale(open, trimToNull(q), off(page), PAGE), stock.countNonsale(open, trimToNull(q)), Paging.no(page), PAGE);
    }

    @GetMapping("/api/admin/nonsale/{id}/history")
    public List<StockMapper.NonsaleHistory> nonsaleHistory(@AuthenticationPrincipal LoginAdmin a, @PathVariable long id) {
        a.requireView(MENU);
        return stock.findNonsaleHistory(id);
    }

    @PostMapping("/api/admin/nonsale")
    @ResponseStatus(HttpStatus.CREATED)
    public void quarantine(@AuthenticationPrincipal LoginAdmin a, @RequestBody StockService.QuarantineReq req, HttpServletRequest http) {
        a.requireDo(MENU);
        stockService.quarantine(req, a.adminId(), ClientInfo.ip(http));
    }

    @PostMapping("/api/admin/nonsale/{id}/resolve")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void resolve(@AuthenticationPrincipal LoginAdmin a, @PathVariable long id, @RequestBody StockService.ResolveReq req, HttpServletRequest http) {
        a.requireDo(MENU);
        stockService.resolve(id, req, a.adminId(), ClientInfo.ip(http));
    }

    // ── 실사 ──

    @GetMapping("/api/admin/stocktakes")
    public Page<StockMapper.StocktakeRow> stocktakes(@AuthenticationPrincipal LoginAdmin a, @RequestParam(defaultValue = "1") int page) {
        a.requireView(MENU);
        return new Page<>(stock.findStocktakes(off(page), PAGE), stock.countStocktakes(), Paging.no(page), PAGE);
    }

    @GetMapping("/api/admin/stocktakes/{id}")
    public StockService.Stocktake stocktake(@AuthenticationPrincipal LoginAdmin a, @PathVariable long id) {
        a.requireView(MENU);
        return stockService.stocktake(id);
    }

    public record MemoBody(String memo) {
    }

    @PostMapping("/api/admin/stocktakes")
    @ResponseStatus(HttpStatus.CREATED)
    public Map<String, Long> createStocktake(@AuthenticationPrincipal LoginAdmin a, @RequestBody(required = false) MemoBody b, HttpServletRequest http) {
        a.requireDo(MENU);
        return Map.of("stocktakeId", stockService.createStocktake(b == null ? null : b.memo(), a.adminId(), ClientInfo.ip(http)));
    }

    @PostMapping("/api/admin/stocktakes/{id}/lines")
    @ResponseStatus(HttpStatus.CREATED)
    public void count(@AuthenticationPrincipal LoginAdmin a, @PathVariable long id, @RequestBody StockService.CountReq req, HttpServletRequest http) {
        a.requireDo(MENU);
        stockService.count(id, req, a.adminId(), ClientInfo.ip(http));
    }

    public record ReasonBody(String reason) {
    }

    @PostMapping("/api/admin/stocktakes/{id}/lines/{no}/adjust")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void adjust(@AuthenticationPrincipal LoginAdmin a, @PathVariable long id, @PathVariable int no, @RequestBody ReasonBody b, HttpServletRequest http) {
        a.requireDo(MENU);
        stockService.adjust(id, no, b == null ? null : b.reason(), a.adminId(), ClientInfo.ip(http));
    }

    @PostMapping("/api/admin/stocktakes/{id}/lines/{no}/cancel")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void cancelCount(@AuthenticationPrincipal LoginAdmin a, @PathVariable long id, @PathVariable int no, HttpServletRequest http) {
        a.requireDo(MENU);
        stockService.cancelStocktakeLine(id, no, a.adminId(), ClientInfo.ip(http));
    }

    @PostMapping("/api/admin/stocktakes/{id}/complete")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void complete(@AuthenticationPrincipal LoginAdmin a, @PathVariable long id, HttpServletRequest http) {
        a.requireDo(MENU);
        stockService.completeStocktake(id, a.adminId(), ClientInfo.ip(http));
    }

    @PostMapping("/api/admin/stocktakes/{id}/cancel")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void cancelStocktake(@AuthenticationPrincipal LoginAdmin a, @PathVariable long id, HttpServletRequest http) {
        a.requireDo(MENU);
        stockService.cancelStocktake(id, a.adminId(), ClientInfo.ip(http));
    }
}
