package com.shop.admin.product;

import com.shop.admin.AdminActor;
import com.shop.admin.AdminMapper;
import com.shop.common.AppException;
import com.shop.common.NotFoundException;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;

import java.util.List;

/**
 * 카테고리 관리 (2026-12-12). 대분류(단계 1) 아래 소분류(단계 2), 상품은 소분류에만 (DB TRG_PRODUCT 단계 확인).
 * 지우기 없음 → 숨김(사용여부 N, DB -20419). 코드는 주소(URL)라 만든 뒤 못 바꿈 (DB -20418).
 * 숨기기 막음: 판매중 상품이 있음 / 대분류인데 쓰는 소분류가 있음 (소분류부터 숨김).
 */
@Service
@RequiredArgsConstructor
public class CategoryService {

    private static final String MENU = "상품";

    private final CategoryMapper categories;
    private final AdminActor actor;
    private final AdminMapper admins;

    public List<CategoryMapper.Row> all() {
        return categories.findAll();
    }

    public record CreateInput(Long parentId, String code, String name) {
    }

    public void create(CreateInput in, String adminId, String ip) {
        String code = in.code() == null ? "" : in.code().trim().toUpperCase();
        String name = in.name() == null ? "" : in.name().trim();
        if (!code.matches("[A-Z0-9]+(-[A-Z0-9]+)*") || code.length() > 50) throw bad("CATEGORY_CODE", "코드는 영문 대문자·숫자·-로 적어 주세요 (예 TOP-KNIT).");
        if (name.isEmpty() || name.length() > 50) throw bad("CATEGORY_NAME", "이름을 50자 안으로 적어 주세요.");
        actor.run(adminId, ip, () -> {
            int depth = 1;
            if (in.parentId() != null) {
                CategoryMapper.Row p = categories.lock(in.parentId());
                if (p == null) throw new NotFoundException("상위 카테고리가 없습니다.");
                if (p.depth() != 1) throw bad("CATEGORY_DEPTH", "소분류 아래에는 만들 수 없습니다 (2단계까지).");
                depth = 2;
            }
            if (categories.existsCode(code)) throw new AppException(HttpStatus.CONFLICT, "CATEGORY_CODE_TAKEN", "이미 있는 코드입니다: " + code);
            categories.insert(in.parentId(), depth, code, name, categories.nextSort(in.parentId()), adminId);
            admins.insertLog(adminId, "등록", MENU, "카테고리", code, 1, ip);
        });
    }

    public record UpdateInput(String name, Integer sortOrder, Boolean use) {
    }

    public void update(long id, UpdateInput in, String adminId, String ip) {
        actor.run(adminId, ip, () -> {
            CategoryMapper.Row c = categories.lock(id);
            if (c == null) throw new NotFoundException("카테고리가 없습니다.");
            String name = in.name() == null ? c.categoryName() : in.name().trim();
            if (name.isEmpty() || name.length() > 50) throw bad("CATEGORY_NAME", "이름을 50자 안으로 적어 주세요.");
            int sort = in.sortOrder() == null ? c.sortOrder() : in.sortOrder();
            if (sort < 0 || sort > 9999) throw bad("CATEGORY_SORT", "순서를 확인해 주세요.");
            String use = in.use() == null ? c.useYn() : (in.use() ? "Y" : "N");
            if ("N".equals(use) && "Y".equals(c.useYn())) {
                if (c.selling() > 0) throw conflict("CATEGORY_SELLING", "판매중인 상품이 " + c.selling() + "개 있어 숨길 수 없습니다. 상품을 다른 카테고리로 옮기거나 판매중지해 주세요.");
                if (c.depth() == 1 && categories.countUsedChildren(id) > 0) throw conflict("CATEGORY_CHILDREN", "쓰는 소분류가 있습니다. 소분류부터 숨겨 주세요.");
            }
            if ("Y".equals(use) && "N".equals(c.useYn()) && c.parentCategoryId() != null) {
                CategoryMapper.Row p = categories.lock(c.parentCategoryId());
                if (p != null && "N".equals(p.useYn())) throw conflict("CATEGORY_PARENT_HIDDEN", "대분류(" + p.categoryName() + ")가 숨김입니다. 대분류부터 보이게 해 주세요.");
            }
            categories.update(id, name, sort, use, adminId);
            admins.insertLog(adminId, "수정", MENU, "카테고리", c.categoryCode(), 1, ip);
        });
    }

    private static AppException bad(String code, String msg) {
        return new AppException(HttpStatus.BAD_REQUEST, code, msg);
    }

    private static AppException conflict(String code, String msg) {
        return new AppException(HttpStatus.CONFLICT, code, msg);
    }
}
