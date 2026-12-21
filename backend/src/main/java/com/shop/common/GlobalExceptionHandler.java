package com.shop.common;

import lombok.extern.slf4j.Slf4j;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.dao.DataAccessException;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.http.converter.HttpMessageNotReadableException;
import org.springframework.web.bind.MethodArgumentNotValidException;
import org.springframework.web.bind.annotation.ExceptionHandler;
import org.springframework.web.bind.annotation.RestControllerAdvice;

import java.util.Map;
import java.util.stream.Collectors;

/**
 * 오류를 한 모양(ApiError)으로.
 *  - DB 규칙에 막힘 → 409 + 규칙 번호. 트리거(-20xxx)는 DB 문장, 제약은 아래 표의 문장 (없으면 일반 문장)
 *  - 앱 판단(AppException) → 그 상태·코드
 *  - 입력 검사(@Valid) → 400
 *  - 그 밖 → 500, 원문은 로그에만 (화면에 SQL·표 이름을 보이지 않음)
 *  - 어느 트리거·제약이 막았는지(rule)는 개발용 설정(shop.error.expose-rule, local만 켬)일 때만 응답에 넣음
 */
@Slf4j
@RestControllerAdvice
public class GlobalExceptionHandler {

    @Value("${shop.error.expose-rule:false}")
    private boolean exposeRule;

    /** 제약 이름 → 고객에게 보일 문장 (화면에서 자주 부딪히는 것만) */
    private static final Map<String, String> CONSTRAINT_MESSAGES = Map.of(
            "UQ_MEMBER_LOGIN", "이미 사용 중인 아이디입니다.",
            "UQ_MEMBER_NICK", "이미 사용 중인 닉네임입니다.");

    @ExceptionHandler(DataAccessException.class)
    public ResponseEntity<ApiError> db(DataAccessException e) {
        DbRuleError r = DbRuleError.from(e);
        if (r == null) {
            log.error("DB 오류", e);
            return ResponseEntity.status(HttpStatus.INTERNAL_SERVER_ERROR).body(new ApiError("SERVER", null, "잠시 후 다시 시도해 주세요."));
        }
        log.info("DB 규칙에 막힘 {} {} {}", r.code(), r.rule(), r.detail());
        String message = r.code().startsWith("-20") ? r.detail()
                : CONSTRAINT_MESSAGES.getOrDefault(r.code(), "입력한 내용을 확인해 주세요.");
        return ResponseEntity.status(HttpStatus.CONFLICT).body(new ApiError(r.code(), exposeRule ? r.rule() : null, message));
    }

    @ExceptionHandler(AppException.class)
    public ResponseEntity<ApiError> app(AppException e) {
        return ResponseEntity.status(e.status()).body(new ApiError(e.code(), null, e.getMessage()));
    }

    @ExceptionHandler(MethodArgumentNotValidException.class)
    public ResponseEntity<ApiError> invalid(MethodArgumentNotValidException e) {
        String msg = e.getBindingResult().getFieldErrors().stream()
                .map(f -> f.getDefaultMessage()).distinct().collect(Collectors.joining(" "));
        return ResponseEntity.badRequest().body(new ApiError("VALIDATION", null, msg));
    }

    @ExceptionHandler(HttpMessageNotReadableException.class)
    public ResponseEntity<ApiError> unreadable(HttpMessageNotReadableException e) {
        log.info("읽을 수 없는 요청 본문: {}", e.getMostSpecificCause().getMessage());
        return ResponseEntity.badRequest().body(new ApiError("BAD_REQUEST", null, "요청 형식이 잘못되었습니다."));
    }

    /** 올린 파일이 spring.servlet.multipart 한도(5MB)를 넘음 */
    @ExceptionHandler(org.springframework.web.multipart.MaxUploadSizeExceededException.class)
    public ResponseEntity<ApiError> tooLarge(org.springframework.web.multipart.MaxUploadSizeExceededException e) {
        return ResponseEntity.badRequest().body(new ApiError("REVIEW_PHOTO", null, "사진은 한 장에 5MB까지 올릴 수 있습니다."));
    }

    @ExceptionHandler(NotFoundException.class)
    public ResponseEntity<ApiError> notFound(NotFoundException e) {
        return ResponseEntity.status(HttpStatus.NOT_FOUND).body(new ApiError("NOT_FOUND", null, e.getMessage()));
    }
}
