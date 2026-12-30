package com.shop.order;

import java.time.LocalDateTime;
import java.util.List;
import java.util.Optional;

/**
 * 결제대행사(PG)와 주고받는 부분. FakePgClient(기본, 가짜) · TossPgClient(토스페이먼츠 시험 키). shop.pg.provider로 고름.
 * 다른 결제사로 바꿀 때 이 인터페이스를 새로 구현함 (주문·결제완료 처리는 그대로). 순서와 확인할 것: docs/결제사_연결_준비.md
 *
 * 돈이 두 번 오가지 않게 구현이 꼭 지킬 것 (PgClientContract 시험이 확인):
 *  - 같은 key로 다시 부르면 새로 승인·취소하지 않고 처음 결과를 돌려줌 (결제사의 멱등키·상점 거래번호로 넘김)
 *  - 결과를 모르면(응답 시간 초과·연결 끊김) Declined·NotSent·CancelRejected가 아닌 다른 예외를 던짐
 *  - 응답 제한 시간은 1분 이하 (shop.pg.recover-after-seconds보다 짧게)
 */
public interface PgClient {

    String provider();

    /** 가짜(시험) 결제인지. true일 때만 '시험 입금'이 됨 → 진짜 결제사에서 돈 없이 결제완료가 되지 않게 */
    default boolean test() {
        return false;
    }

    /** 카드·간편결제 승인. 거절이면 Declined, 보내지도 못했으면 NotSent, 결과를 모르면 그 밖의 예외 */
    Approval approve(ApproveRequest r);

    /** 이 key로 승인된 거래 (승인 뒤 취소된 것은 빼고). 없으면 빈 값, 물어볼 수 없으면 예외 (없음과 섞지 말 것) */
    Optional<Approval> findApproval(String key);

    /** 승인 취소 (전액 또는 일부). 돌려준 취소 거래번호. 거절이면 CancelRejected, 결과를 모르면 그 밖의 예외 */
    String cancel(CancelRequest r);

    /** 이 승인(pgTid)에서 이 key로 끝난 취소의 거래번호. 없으면 빈 값, 물어볼 수 없으면 예외 */
    Optional<String> findCancel(String key, String pgTid);

    /** 결제사 결제창을 여는 공개 키 (화면에 내려감). 결제창이 없으면 null */
    default String windowClientKey() {
        return null;
    }

    /** 가상계좌를 쓸 수 있는지 */
    default boolean virtualAccounts() {
        return true;
    }

    /** 가상계좌를 닫음 (결제수단을 바꾸거나 주문을 취소). 닫는 기능이 없는 결제사면 그대로 둠 */
    default void closeVirtualAccount(String pgTid) {
    }

    /**
     * @param key         결제상세의 중복결제방지키. 다시 불러도 같은 값
     * @param windowToken 결제창이 돌려준 값 (예: 토스 paymentKey). 가짜 PG는 안 씀. 기록·로그에 남기지 않음
     */
    record ApproveRequest(String key, String orderNo, long amount, String cardCompanyCode, int installmentMonths,
                          boolean simulateDecline, String windowToken) {
        @Override
        public String toString() {
            return "ApproveRequest[" + orderNo + ", " + amount + "]";
        }
    }

    /** @param key 결제취소의 중복환불방지키. 다시 불러도 같은 값 */
    record CancelRequest(String key, String pgTid, long amount, String reason) {
    }

    /** 가상계좌 발급 (이 주문 전용 입금 계좌). 입금되면 PG가 웹훅(VBANK_DEPOSIT)으로 알려 줌 */
    VirtualAccount issueVirtualAccount(String key, String orderNo, long amount, String bankCode);

    /**
     * 대사(정산 대조)용: 결제 회사 쪽에 남은 거래 목록 (실제 PG는 정산 파일·거래 조회 API).
     * at이 from 이상 to 미만인 승인·취소. 카드·간편결제 승인과 모든 승인취소 (가상계좌 입금은 웹훅으로 따로 맞춤)
     */
    List<PgTx> transactions(LocalDateTime from, LocalDateTime to);

    /** 이 시각보다 앞선 우리 거래는 목록에 없을 수 있음 (가짜 PG는 켜진 뒤만 기억). 실제 PG는 null (이틀 치 목록에 다 있음) */
    default LocalDateTime ledgerSince() {
        return null;
    }

    /** 결제 회사 쪽 거래 한 줄. type 승인·취소, 취소면 originalTid = 취소한 승인 거래번호. key = 우리가 보낸 번호 (모르면 null) */
    record PgTx(String type, String tid, String originalTid, String approvalNo, String orderNo, long amount, LocalDateTime at, String key) {
    }

    record VirtualAccount(String pgTid, String accountNo) {
    }

    /** amount: 결제사가 실제로 승인한 금액 (우리 금액과 다르면 바로 돌려줌) */
    record Approval(String pgTid, String approvalNo, String maskedCardNo, String cardType, String receiptUrl, String resultCode, long amount) {
    }

    /** 연결 자체가 안 돼 요청이 가지 않음 (돈이 안 나간 것이 확실할 때만) */
    class NotSent extends RuntimeException {
        public NotSent(String message, Throwable cause) {
            super(message, cause);
        }
    }

    /** 결제사가 취소를 거절함 (돈이 안 돌아간 것이 확실할 때만) */
    class CancelRejected extends RuntimeException {
        public CancelRejected(String message) {
            super(message);
        }
    }

    class Declined extends RuntimeException {
        private final String failType;
        private final String resultCode;
        private final String pgTid;

        public Declined(String failType, String message, String resultCode, String pgTid) {
            super(message);
            this.failType = failType;
            this.resultCode = resultCode;
            this.pgTid = pgTid;
        }

        public String failType() {
            return failType;
        }

        public String resultCode() {
            return resultCode;
        }

        public String pgTid() {
            return pgTid;
        }
    }
}
