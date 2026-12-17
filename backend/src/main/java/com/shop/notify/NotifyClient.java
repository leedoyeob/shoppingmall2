package com.shop.notify;

/**
 * 알림 업체 (알림톡·문자·메일). 업체가 정해지면 구현을 바꿈 (지금은 FakeNotifyClient).
 * send = 업체가 받았는지(접수)·바로 거절했는지, result = 접수한 건이 결국 갔는지 (업체 결과 조회·콜백 자리).
 */
public interface NotifyClient {

    /** accepted면 externalId, 아니면 failKind(일시·영구)·reason */
    record SendResult(boolean accepted, String externalId, String failKind, String reason) {
        static SendResult ok(String id) {
            return new SendResult(true, id, null, null);
        }

        static SendResult fail(String kind, String reason) {
            return new SendResult(false, null, kind, reason);
        }
    }

    SendResult send(String channel, String phone, String email, String title, String body);

    /** null = 아직 모름 (다음에 다시 물어봄), "성공" 또는 실패 SendResult */
    SendResult result(String externalId);
}
