package com.shop.admin.product;

import com.shop.common.ImageStore;
import com.shop.common.VirusScanner;
import com.shop.config.ShopProperties;
import org.springframework.stereotype.Component;

import java.io.IOException;
import java.nio.file.Path;

/** 관리자가 올린 상품 사진 (shop.upload.dir/products). 주소는 /api/files/products/{이름}. 샘플 사진(/img/...)은 프론트 정적 파일 */
@Component
public class ProductPhotos {

    public static final String URL_PREFIX = "/api/files/products/";

    private final ImageStore store;

    public ProductPhotos(ShopProperties props, VirusScanner scanner) throws IOException {
        this.store = new ImageStore(Path.of(props.upload().dir(), "products"), props.upload().maxBytes(), URL_PREFIX, "PRODUCT_PHOTO", scanner);
    }

    public ImageStore store() {
        return store;
    }
}
