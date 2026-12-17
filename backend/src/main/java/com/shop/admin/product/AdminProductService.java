package com.shop.admin.product;

import com.shop.admin.AdminActor;
import com.shop.admin.AdminMapper;
import com.shop.common.AppException;
import com.shop.common.ImageStore;
import com.shop.common.NotFoundException;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.support.TransactionSynchronization;
import org.springframework.transaction.support.TransactionSynchronizationManager;
import org.springframework.web.multipart.MultipartFile;

import java.time.LocalDateTime;
import java.util.HashSet;
import java.util.List;
import java.util.Set;

/**
 * 관리자 상품 (메뉴 '상품'): 등록·고치기·판매상태·옵션·사진.
 * - 등록은 판매중지로 (대표 사진이 없으면 판매중이 안 됨, DB -20420) → 대표 사진 → 판매중.
 * - 가격이 바뀌면 상품이력(가격, 이유 필수), 판매상태가 바뀌면 상품이력(판매상태) — 상품·옵션 모두.
 * - 재고는 여기서 고치지 않음 (입고·실사·비판매재고에서 상품이력으로만, StockService).
 * - 판매중인 상품의 대표 사진은 지우지 못하고 파일만 바꿈 (DB -20421).
 * 처리마다 관리자기록 1행 (등록·수정, 메뉴 상품).
 */
@Service
@RequiredArgsConstructor
public class AdminProductService {

    static final String MENU = "상품";
    private static final Set<String> PRODUCT_STATUS = Set.of("판매중", "품절", "판매중지");
    private static final Set<String> OPTION_STATUS = Set.of("판매중", "품절", "숨김");
    private static final Set<String> IMAGE_TYPES = Set.of("대표", "추가", "컬러", "상세");

    private final AdminProductMapper products;
    private final AdminMapper admins;
    private final AdminActor actor;
    private final ProductPhotos photos;

    public record Detail(AdminProductMapper.Product product, List<AdminProductMapper.Option> options,
                         List<AdminProductMapper.Image> images, List<AdminProductMapper.History> history) {
    }

    public Detail detail(long id) {
        AdminProductMapper.Product p = products.findProduct(id);
        if (p == null) throw new NotFoundException("상품을 찾을 수 없습니다.");
        return new Detail(p, products.findOptions(id), products.findImages(id), products.findProductHistory(id, 30));
    }

    /** 일괄 등록 확인용: 한 건 등록의 확인을 돌려 문제 문장 (없으면 null) */
    public String check(ProductForm form) {
        try {
            validateNew(form.clean());
            return null;
        } catch (AppException e) {
            return e.getMessage();
        }
    }

    private void validateNew(ProductForm f) {
        if (f.productCode() == null) throw bad("PRODUCT_CODE", "상품코드를 입력해 주세요.");
        checkPrice(f);
        if (f.options().isEmpty()) throw bad("OPTION_REQUIRED", "옵션(색상·사이즈)을 하나 이상 넣어 주세요.");
        Set<String> pairs = new HashSet<>();
        Set<String> codes = new HashSet<>();
        for (ProductForm.OptionForm o : f.options()) {
            if (!pairs.add(o.colorName() + "/" + o.sizeName())) throw bad("OPTION_DUPLICATE", "같은 색상·사이즈 옵션이 두 번 있습니다: " + o.colorName() + " / " + o.sizeName());
            if (!codes.add(o.optionCode())) throw bad("OPTION_CODE", "옵션코드가 겹칩니다: " + o.optionCode());
        }
        if ("비매품".equals(f.saleType()) && f.salePrice() != 0) throw bad("GIFT_PRICE", "비매품은 판매가가 0원입니다.");
        if (products.existsProductCode(f.productCode())) throw conflict("PRODUCT_CODE_TAKEN", "이미 있는 상품코드입니다: " + f.productCode());
        for (String c : codes) if (products.existsOptionCode(c)) throw conflict("OPTION_CODE_TAKEN", "이미 있는 옵션코드입니다: " + c);
    }

    public long create(ProductForm form, String adminId, String ip) {
        ProductForm f = form.clean();
        validateNew(f);
        return actor.run(adminId, ip, () -> {
            AdminProductMapper.NewProduct np = new AdminProductMapper.NewProduct(f, adminId);
            products.insertProduct(np);
            long id = np.getProductId();
            int seq = 1;
            for (ProductForm.OptionForm o : f.options()) {
                products.insertOption(id, seq, o, seq, adminId);
                seq++;
            }
            products.insertPriceHistory(id, f.originalPrice(), f.salePrice(), "상품 등록", adminId);
            products.insertStatusHistory(id, null, null, "판매중지", "상품 등록", adminId);
            admins.insertLog(adminId, "등록", MENU, "상품", f.productCode(), 1, ip);
            return id;
        });
    }

    public void update(long id, ProductForm form, String adminId, String ip) {
        ProductForm f = form.clean();
        checkPrice(f);
        actor.run(adminId, ip, () -> {
            AdminProductMapper.Locked old = lock(id);
            boolean priceChanged = old.originalPrice() != f.originalPrice() || old.salePrice() != f.salePrice();
            if (priceChanged && f.priceReason() == null) throw bad("PRICE_REASON", "가격을 바꾼 이유를 적어 주세요.");
            if ("비매품".equals(f.saleType()) && f.salePrice() != 0) throw bad("GIFT_PRICE", "비매품은 판매가가 0원입니다.");
            products.updateProduct(id, f, adminId);
            if (priceChanged) products.insertPriceHistory(id, f.originalPrice(), f.salePrice(), f.priceReason(), adminId);
            admins.insertLog(adminId, "수정", MENU, "상품", old.productCode() + (priceChanged ? ":가격" : ""), 1, ip);
        });
    }

    public void setStatus(long id, String status, String reason, String adminId, String ip) {
        if (!PRODUCT_STATUS.contains(status)) throw bad("VALIDATION", "판매상태는 판매중·품절·판매중지 중 하나입니다.");
        actor.run(adminId, ip, () -> {
            AdminProductMapper.Locked old = lock(id);
            if (old.productStatus().equals(status)) return;
            products.setProductStatus(id, status, adminId);
            products.insertStatusHistory(id, null, old.productStatus(), status, blank(reason), adminId);
            admins.insertLog(adminId, "수정", MENU, "상품", old.productCode() + ":" + status, 1, ip);
        });
    }

    public void addOption(long id, ProductForm.OptionForm o, String adminId, String ip) {
        ProductForm.OptionForm c = new ProductForm.OptionForm(o.optionCode().trim(), o.colorName().trim(), o.sizeName().trim(),
                o.addPrice(), o.purchaseCost(), o.safetyStock());
        if (products.existsOptionCode(c.optionCode())) throw conflict("OPTION_CODE_TAKEN", "이미 있는 옵션코드입니다: " + c.optionCode());
        actor.run(adminId, ip, () -> {
            AdminProductMapper.Locked p = lock(id);
            boolean dup = products.findOptions(id).stream().anyMatch(x -> x.colorName().equals(c.colorName()) && x.sizeName().equals(c.sizeName()));
            if (dup) throw conflict("OPTION_DUPLICATE", "이미 있는 색상·사이즈입니다: " + c.colorName() + " / " + c.sizeName());
            int seq = products.nextOptionSeq(id);
            products.insertOption(id, seq, c, seq, adminId);
            admins.insertLog(adminId, "등록", MENU, "상품옵션", p.productCode() + ":" + c.optionCode(), 1, ip);
        });
    }

    /** 옵션 고치기 (색상·사이즈·코드·재고는 그대로). 판매상태가 바뀌면 상품이력 */
    public record OptionUpdate(String optionStatus, Integer sortOrder, Long addPrice, Long purchaseCost, Integer safetyStock,
                               LocalDateTime expectedShipDate, String delayNotice, String reason) {
    }

    public void updateOption(long id, int seq, OptionUpdate u, String adminId, String ip) {
        if (u == null || !OPTION_STATUS.contains(u.optionStatus())) throw bad("VALIDATION", "옵션 판매상태는 판매중·품절·숨김 중 하나입니다.");
        if (u.sortOrder() == null || u.addPrice() == null || u.purchaseCost() == null || u.safetyStock() == null
                || u.sortOrder() < 0 || u.addPrice() < 0 || u.purchaseCost() < 0 || u.safetyStock() < 0) {
            throw bad("VALIDATION", "표시순서·추가금·원가·안전재고는 0 이상으로 넣어 주세요.");
        }
        String notice = blank(u.delayNotice());
        if (notice != null && notice.length() > 300) throw bad("VALIDATION", "지연 안내는 300자까지입니다.");
        actor.run(adminId, ip, () -> {
            AdminProductMapper.Locked p = lock(id);
            AdminProductMapper.OptionState old = products.lockOption(id, seq);
            if (old == null) throw new NotFoundException("옵션을 찾을 수 없습니다.");
            products.updateOption(id, seq, AdminProductMapper.OptionEdit.builder().optionStatus(u.optionStatus()).sortOrder(u.sortOrder())
                    .addPrice(u.addPrice()).purchaseCost(u.purchaseCost()).safetyStock(u.safetyStock())
                    .expectedShipDate(u.expectedShipDate()).delayNotice(notice).build(), adminId);
            if (!old.optionStatus().equals(u.optionStatus())) {
                products.insertStatusHistory(id, seq, old.optionStatus(), u.optionStatus(), blank(u.reason()), adminId);
            }
            admins.insertLog(adminId, "수정", MENU, "상품옵션", p.productCode() + ":" + seq, 1, ip);
        });
    }

    /** 사진 올리기: 대표면 있던 대표의 파일을 바꿈(없으면 새로), 나머지는 새 행 */
    public void uploadImage(long id, String type, String color, String alt, MultipartFile file, String adminId, String ip) {
        if (!IMAGE_TYPES.contains(type)) throw bad("VALIDATION", "사진 종류는 대표·추가·컬러·상세 중 하나입니다.");
        String c = blank(color);
        if ("컬러".equals(type) && c == null) throw bad("VALIDATION", "컬러 사진은 색상을 골라 주세요.");
        String a = blank(alt);
        if (a != null && a.length() > 200) throw bad("VALIDATION", "사진 설명은 200자까지입니다.");
        ImageStore store = photos.store();
        String url = ProductPhotos.URL_PREFIX + store.save(file);
        try {
            actor.run(adminId, ip, () -> {
                AdminProductMapper.Locked p = lock(id);
                AdminProductMapper.Image main = "대표".equals(type) ? products.findMainImage(id) : null;
                if (main != null) {
                    products.updateImageUrl(id, main.imageSeq(), url, adminId);
                    afterCommit(() -> store.remove(main.imageUrl()));
                } else {
                    products.insertImage(id, products.nextImageSeq(id), type, c, url, a, adminId);
                }
                admins.insertLog(adminId, main != null ? "수정" : "등록", MENU, "상품사진", p.productCode() + ":" + type, 1, ip);
            });
        } catch (RuntimeException e) {
            store.remove(url);
            throw e;
        }
    }

    public record ImageUpdate(String colorName, String altText, Integer sortOrder, Boolean display) {
    }

    public void updateImage(long id, int seq, ImageUpdate u, String adminId, String ip) {
        if (u == null || u.sortOrder() == null || u.sortOrder() < 0 || u.display() == null) throw bad("VALIDATION", "표시순서·보임을 확인해 주세요.");
        actor.run(adminId, ip, () -> {
            AdminProductMapper.Locked p = lock(id);
            AdminProductMapper.Image img = products.findImage(id, seq);
            if (img == null) throw new NotFoundException("사진을 찾을 수 없습니다.");
            String color = blank(u.colorName());
            if ("컬러".equals(img.imageType()) && color == null) throw bad("VALIDATION", "컬러 사진은 색상을 골라 주세요.");
            if ("대표".equals(img.imageType()) && !u.display()) throw bad("VALIDATION", "대표 사진은 숨길 수 없습니다.");
            products.updateImage(id, seq, color, blank(u.altText()), u.sortOrder(), u.display() ? "Y" : "N", adminId);
            admins.insertLog(adminId, "수정", MENU, "상품사진", p.productCode() + ":" + seq, 1, ip);
        });
    }

    public void deleteImage(long id, int seq, String adminId, String ip) {
        ImageStore store = photos.store();
        actor.run(adminId, ip, () -> {
            AdminProductMapper.Locked p = lock(id);
            AdminProductMapper.Image img = products.findImage(id, seq);
            if (img == null) throw new NotFoundException("사진을 찾을 수 없습니다.");
            products.deleteImage(id, seq);   // 판매중 상품의 대표면 DB가 막음 (-20421)
            afterCommit(() -> store.remove(img.imageUrl()));
            admins.insertLog(adminId, "수정", MENU, "상품사진", p.productCode() + ":" + seq + ":삭제", 1, ip);
        });
    }

    private AdminProductMapper.Locked lock(long id) {
        AdminProductMapper.Locked p = products.lockProduct(id);
        if (p == null) throw new NotFoundException("상품을 찾을 수 없습니다.");
        return p;
    }

    private static void checkPrice(ProductForm f) {
        if (f.salePrice() > f.originalPrice()) throw bad("PRICE", "판매가는 정가보다 클 수 없습니다.");
    }

    private static void afterCommit(Runnable r) {
        TransactionSynchronizationManager.registerSynchronization(new TransactionSynchronization() {
            @Override
            public void afterCommit() {
                r.run();
            }
        });
    }

    static String blank(String s) {
        return s == null || s.isBlank() ? null : s.trim();
    }

    static AppException bad(String code, String msg) {
        return new AppException(HttpStatus.BAD_REQUEST, code, msg);
    }

    static AppException conflict(String code, String msg) {
        return new AppException(HttpStatus.CONFLICT, code, msg);
    }

}
