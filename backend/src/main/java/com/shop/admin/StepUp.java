package com.shop.admin;

import java.lang.annotation.ElementType;
import java.lang.annotation.Retention;
import java.lang.annotation.RetentionPolicy;
import java.lang.annotation.Target;

/**
 * 위험 작업 표시 (2026-12-22, 보안 기준서 3.5 step-up): 돈이 나가거나(환불·적립금) 권한·계정을 바꾸는 관리자 API.
 * 이 표시가 붙은 API는 최근 N분(shop.admin.step-up-minutes, 기본 10) 안에 인증 앱 6자리를 다시 넣었어야 함 → 아니면 403 STEP_UP_REQUIRED.
 * 세션을 빼앗겨도 인증 앱 없이는 돈·권한을 못 움직이게. 확인은 StepUpGuard.
 */
@Target(ElementType.METHOD)
@Retention(RetentionPolicy.RUNTIME)
public @interface StepUp {
}
