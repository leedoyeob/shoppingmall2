package com.shop.review;

import com.shop.auth.LoginMember;
import com.shop.common.NotFoundException;
import jakarta.servlet.http.HttpServletRequest;
import lombok.RequiredArgsConstructor;
import org.springframework.core.io.FileSystemResource;
import org.springframework.http.CacheControl;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.multipart.MultipartFile;

import java.nio.file.Path;
import java.time.Duration;
import java.util.Map;

/**
 * 후기. 쓰기·고치기·지우기·사진 올리기는 회원만 (/api/reviews/**, /api/mypage/reviews),
 * 상품별 목록·사진 파일은 누구나 (SecurityConfig: GET /api/products/**, GET /api/files/**).
 */
@RestController
@RequestMapping("/api")
@RequiredArgsConstructor
public class ReviewController {

    private final ReviewService service;
    private final ReviewPhotos photos;

    @GetMapping("/mypage/reviews")
    public ReviewService.Mine mine(@AuthenticationPrincipal LoginMember m) {
        return service.mine(m.memberId());
    }

    @PostMapping("/reviews")
    @ResponseStatus(HttpStatus.CREATED)
    public ReviewMapper.MyReview write(@AuthenticationPrincipal LoginMember m, @RequestBody ReviewService.Input in, HttpServletRequest req) {
        return service.write(m.memberId(), in, req.getSession());
    }

    @PutMapping("/reviews/{reviewId}")
    public ReviewMapper.MyReview update(@AuthenticationPrincipal LoginMember m, @PathVariable long reviewId,
                                       @RequestBody ReviewService.Input in, HttpServletRequest req) {
        return service.update(m.memberId(), reviewId, in, req.getSession());
    }

    @DeleteMapping("/reviews/{reviewId}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void delete(@AuthenticationPrincipal LoginMember m, @PathVariable long reviewId) {
        service.delete(m.memberId(), reviewId);
    }

    @PostMapping(path = "/reviews/photos", consumes = MediaType.MULTIPART_FORM_DATA_VALUE)
    @ResponseStatus(HttpStatus.CREATED)
    public Map<String, String> upload(@AuthenticationPrincipal LoginMember m, @RequestParam("file") MultipartFile file, HttpServletRequest req) {
        return Map.of("url", photos.save(req.getSession(), file));
    }

    @GetMapping("/products/{productId}/reviews")
    public ReviewService.ProductReviews forProduct(@PathVariable long productId, @RequestParam(defaultValue = "new") String sort,
                                                   @RequestParam(defaultValue = "false") boolean photo, @RequestParam(defaultValue = "0") int page) {
        return service.forProduct(productId, sort, photo, page);
    }

    @GetMapping("/files/reviews/{name}")
    public ResponseEntity<FileSystemResource> file(@PathVariable String name) {
        Path p = photos.file(name);
        if (p == null) throw new NotFoundException("사진이 없습니다.");
        MediaType type = name.endsWith(".png") ? MediaType.IMAGE_PNG : name.endsWith(".webp") ? MediaType.parseMediaType("image/webp") : MediaType.IMAGE_JPEG;
        return ResponseEntity.ok().contentType(type).cacheControl(CacheControl.maxAge(Duration.ofDays(30)))
                .header("X-Content-Type-Options", "nosniff").body(new FileSystemResource(p));
    }
}
