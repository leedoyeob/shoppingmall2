package com.shop.admin.product;

import org.apache.ibatis.annotations.Mapper;
import org.apache.ibatis.annotations.Param;

import java.util.List;

/** 카테고리 관리 (대분류 1 → 소분류 2). 지우지 않고 사용여부로 숨김 (DB -20419), 코드는 주소라 못 바꿈 (DB -20418) */
@Mapper
public interface CategoryMapper {

    /** products: 이 카테고리(대분류면 아래 소분류 포함) 상품 수, selling: 그중 판매중 */
    record Row(long categoryId, Long parentCategoryId, int depth, String categoryCode, String categoryName, int sortOrder, String useYn,
               int products, int selling) {
    }

    List<Row> findAll();

    Row lock(@Param("id") long id);

    boolean existsCode(@Param("code") String code);

    /** 같은 단계 맨 뒤 순서 */
    int nextSort(@Param("parentId") Long parentId);

    int countUsedChildren(@Param("id") long id);

    int insert(@Param("parentId") Long parentId, @Param("depth") int depth, @Param("code") String code, @Param("name") String name,
               @Param("sortOrder") int sortOrder, @Param("by") String by);

    int update(@Param("id") long id, @Param("name") String name, @Param("sortOrder") int sortOrder, @Param("useYn") String useYn,
               @Param("by") String by);

    /** 코드로 사용 중인 소분류 찾기 (일괄 등록) */
    Long findLeafIdByCode(@Param("code") String code);
}
