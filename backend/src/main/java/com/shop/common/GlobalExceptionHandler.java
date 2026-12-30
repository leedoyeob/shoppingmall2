package com.shop.common;

import jakarta.servlet.http.HttpServletRequest;
import lombok.extern.slf4j.Slf4j;
import org.springframework.beans.TypeMismatchException;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.dao.DataAccessException;
import org.springframework.dao.PessimisticLockingFailureException;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.http.converter.HttpMessageNotReadableException;
import org.springframework.web.bind.MethodArgumentNotValidException;
import org.springframework.web.bind.annotation.ExceptionHandler;
import org.springframework.web.bind.annotation.RestControllerAdvice;
import org.springframework.web.multipart.MultipartException;

import java.io.UncheckedIOException;
import java.time.DateTimeException;
import java.util.Map;
import java.util.NoSuchElementException;
import java.util.stream.Collectors;

/**
 * 오류를 한 모양(ApiError)으로.
 *  - DB 규칙에 막힘 → 409 + 규칙 번호. 트리거(-20xxx)는 DB 문장, 제약은 아래 표의 문장 (없으면 일반 문장)
 *  - 앱 판단(AppException) → 그 상태·코드
 *  - 입력 검사(@Valid) → 400
 *  - 동시에 고치다 부딪힘(교착·잠금 대기 초과) → 409, 다시 하면 됨
 *  - DB 칸에 안 맞는 값(없는 날짜, 범위 넘는 수) → 400
 *  - 그 밖(코드 실수 포함) → 500, 원문은 로그에만 (화면에 SQL·표 이름을 보이지 않음)
 *  - 어느 트리거·제약이 막았는지(rule)는 개발용 설정(shop.error.expose-rule, local만 켬)일 때만 응답에 넣음
 */
@Slf4j
@RestControllerAdvice
public class GlobalExceptionHandler {

    @Value("${shop.error.expose-rule:false}")
    private boolean exposeRule;

    /** 제약 이름 → 고객에게 보일 코드·문장 (화면에서 자주 부딪히는 것만) */
    private static final Map<String, ApiError> CUSTOMER_ERRORS = Map.of(
            "UQ_MEMBER_LOGIN", new ApiError("LOGIN_ID_TAKEN", null, "이미 사용 중인 아이디입니다."),
            "UQ_MEMBER_NICK", new ApiError("NICKNAME_TAKEN", null, "이미 사용 중인 닉네임입니다."));
    /** 그 밖의 DB 규칙: 규칙 번호·제약 이름·규칙 문장은 관리자와 서버 기록에만 */
    private static final ApiError CUSTOMER_DEFAULT = new ApiError("NOT_ALLOWED", null, "지금은 처리할 수 없는 요청입니다. 화면을 새로 고친 뒤 다시 시도해 주세요.");

    @ExceptionHandler(DataAccessException.class)
    public ResponseEntity<ApiError> db(DataAccessException e, HttpServletRequest req) {
        if (e instanceof PessimisticLockingFailureException) {
            log.warn("DB 잠금 부딪힘 {} {}", req.getMethod(), req.getRequestURI(), e);
            return ResponseEntity.status(HttpStatus.CONFLICT).body(new ApiError("BUSY", null, "다른 처리와 겹쳤습니다. 잠시 후 다시 시도해 주세요."));
        }
        if (DbRuleError.isBadValue(e)) {
            log.warn("DB 칸에 맞지 않는 값 {} {}", req.getMethod(), req.getRequestURI(), e);
            return ResponseEntity.badRequest().body(new ApiError("VALIDATION", null, "입력한 값의 범위나 형식을 확인해 주세요."));
        }
        DbRuleError r = DbRuleError.from(e);
        if (r == null) {
            log.error("DB 오류", e);
            return ResponseEntity.status(HttpStatus.INTERNAL_SERVER_ERROR).body(new ApiError("SERVER", null, "잠시 후 다시 시도해 주세요."));
        }
        log.info("DB 규칙에 막힘 {} {} {}", r.code(), r.rule(), r.detail());
        if (!req.getRequestURI().startsWith("/api/admin/")) {
            ApiError c = CUSTOMER_ERRORS.getOrDefault(r.code(), CUSTOMER_DEFAULT);
            String rule = exposeRule ? r.code() + (r.rule() == null ? "" : " " + r.rule()) : null;   // 개발용: 무엇이 막았는지
            return ResponseEntity.status(HttpStatus.CONFLICT).body(new ApiError(c.code(), rule, c.message()));
        }
        String message = r.code().startsWith("-20") ? r.detail() : "입력한 내용을 확인해 주세요.";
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

    /** 주소·쿼리 값의 형식이 다름 (날짜 자리에 글자 등). 따로 받지 않으면 아래 unexpected가 원인 예외(IllegalArgumentException)를 보고 500으로 답함 */
    @ExceptionHandler(TypeMismatchException.class)
    public ResponseEntity<ApiError> wrongType(TypeMismatchException e) {
        return ResponseEntity.badRequest().body(new ApiError("BAD_REQUEST", null, "요청 형식이 잘못되었습니다."));
    }

    /** 올린 파일이 spring.servlet.multipart 한도(5MB)를 넘음 */
    @ExceptionHandler(org.springframework.web.multipart.MaxUploadSizeExceededException.class)
    public ResponseEntity<ApiError> tooLarge(org.springframework.web.multipart.MaxUploadSizeExceededException e) {
        return ResponseEntity.badRequest().body(new ApiError("REVIEW_PHOTO", null, "사진은 한 장에 5MB까지 올릴 수 있습니다."));
    }

    /** 파일을 받는 주소에 파일 형식이 아닌 요청이 옴 */
    @ExceptionHandler(MultipartException.class)
    public ResponseEntity<ApiError> notMultipart(MultipartException e) {
        log.info("읽을 수 없는 파일 요청: {}", e.getMessage());
        return ResponseEntity.badRequest().body(new ApiError("BAD_REQUEST", null, "파일을 다시 골라 올려 주세요."));
    }

    /**
     * 코드 실수로 난 오류. 없으면 Spring 기본 응답(timestamp·path)이 나가 화면이 안내 문장을 못 보여 줌.
     * Spring이 스스로 400·404·405로 답하는 오류까지 500으로 바꾸지 않게, 모든 예외가 아니라 종류를 적음
     */
    @ExceptionHandler({NullPointerException.class, IllegalArgumentException.class, IllegalStateException.class, IndexOutOfBoundsException.class,
            ClassCastException.class, ArithmeticException.class, NoSuchElementException.class, DateTimeException.class, UncheckedIOException.class})
    public ResponseEntity<ApiError> unexpected(RuntimeException e, HttpServletRequest req) {
        log.error("처리하지 못한 오류 {} {}", req.getMethod(), req.getRequestURI(), e);
        return ResponseEntity.internalServerError().body(new ApiError("SERVER", null, "잠시 후 다시 시도해 주세요."));
    }
}
