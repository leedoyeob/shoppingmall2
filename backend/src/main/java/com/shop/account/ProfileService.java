package com.shop.account;

import com.shop.auth.PhoneVerification;
import com.shop.common.AppException;
import com.shop.common.CommonPasswords;
import com.shop.common.Masks;
import com.shop.common.Phones;
import jakarta.servlet.http.HttpSession;
import lombok.RequiredArgsConstructor;
import org.springframework.dao.DuplicateKeyException;
import org.springframework.http.HttpStatus;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.util.List;
import java.util.Objects;

/**
 * 마이페이지 내 정보: 정보 고치기 · 휴대폰 바꾸기(새 번호 인증) · 비밀번호 바꾸기 · 탈퇴.
 * 바뀐 칸마다 회원이력(정보변경, 본인)을 남김 — 이름·휴대폰·이메일은 가려서, 생일·키·몸무게·신발은 값 없이.
 */
@Service
@RequiredArgsConstructor
public class ProfileService {

    private final AccountMapper accounts;
    private final PhoneVerification phones;
    private final PasswordEncoder passwordEncoder;
    private final com.shop.auth.social.SocialMapper social;

    /** 탈퇴 뒤 개인정보를 지우기까지 두는 날 (분쟁·부정 재가입 확인용, 설계에 숫자 없음) */
    @org.springframework.beans.factory.annotation.Value("${shop.member.withdraw-keep-days:30}")
    private int withdrawKeepDays;

    public AccountMapper.Profile profile(long memberId) {
        return accounts.findProfile(memberId);
    }

    @Transactional
    public AccountMapper.Profile update(long memberId, ProfileForm form, String ip) {
        ProfileForm f = form.clean();
        requireActive(memberId);
        AccountMapper.Profile old = accounts.findProfile(memberId);
        if (f.nickname() != null && !f.nickname().equals(old.nickname()) && accounts.existsNickname(f.nickname(), memberId)) {
            throw nicknameTaken();
        }
        try {
            accounts.updateProfile(memberId, f);
        } catch (DuplicateKeyException e) {
            throw nicknameTaken();
        }
        log(memberId, ip, "이름", old.memberName(), f.memberName(), Masks::name);
        log(memberId, ip, "이메일", old.memberEmail(), f.memberEmail(), Masks::email);
        log(memberId, ip, "닉네임", old.nickname(), f.nickname(), s -> s);
        log(memberId, ip, "성별", old.gender(), f.gender(), s -> s);
        hidden(memberId, ip, "생년월일", old.birthDate(), f.birthDate());
        hidden(memberId, ip, "키", old.height(), f.height());
        hidden(memberId, ip, "몸무게", old.weight(), f.weight());
        hidden(memberId, ip, "신발사이즈", old.shoeSize(), f.shoeSize());
        return accounts.findProfile(memberId);
    }

    public String sendPhone(HttpSession session, long memberId, String phone) {
        if (Phones.normalize(phone).equals(accounts.findProfile(memberId).memberPhone())) {
            throw new AppException(HttpStatus.BAD_REQUEST, "PHONE_SAME", "지금 쓰는 번호와 같습니다.");
        }
        return phones.send(session, PhoneVerification.CHANGE_PHONE, phone, String.valueOf(memberId));
    }

    @Transactional
    public AccountMapper.Profile changePhone(HttpSession session, long memberId, String phone, String code, String ip) {
        PhoneVerification.Attempt a = phones.verify(session, PhoneVerification.CHANGE_PHONE, phone, String.valueOf(memberId), code);
        requireActive(memberId);
        String before = accounts.findProfile(memberId).memberPhone();
        accounts.updatePhone(memberId, a.phone(), a.verifiedAt());
        log(memberId, ip, "휴대폰", before, a.phone(), Masks::phone);
        phones.clear(session, PhoneVerification.CHANGE_PHONE);
        return accounts.findProfile(memberId);
    }

    @Transactional
    public void changePassword(long memberId, String current, String next, String ip) {
        AccountMapper.Locked m = requireActive(memberId);
        checkPassword(m, current);
        if (passwordEncoder.matches(next, m.passwordHash())) {
            throw new AppException(HttpStatus.BAD_REQUEST, "PASSWORD_SAME", "지금 비밀번호와 다른 비밀번호를 넣어 주세요.");
        }
        CommonPasswords.check(next, accounts.findProfile(memberId).loginId());
        accounts.updatePassword(memberId, passwordEncoder.encode(next));
        accounts.insertHistory(memberId, "비밀번호", null, null, ip);
    }

    /** 탈퇴 전에 보여 줄 것: 사라지는 적립금·쿠폰, 막는 주문·신청 */
    public record WithdrawInfo(long totalPoint, int coupons, List<String> openOrders, List<String> openClaims) {
    }

    public WithdrawInfo withdrawInfo(long memberId) {
        return new WithdrawInfo(accounts.findTotalPoint(memberId),
                accounts.countUsableCoupons(memberId), accounts.findOpenOrders(memberId), accounts.findOpenClaims(memberId));
    }

    /**
     * 탈퇴: 끝나지 않은 주문·처리 중인 신청이 있으면 막음 (환불·배송 연락을 받아야 해서).
     * 적립금은 소멸(먼저 끝나는 적립 건부터 차감 상세), 쓸 수 있는 쿠폰은 회수, 인증 계좌는 삭제,
     * 배송지·장바구니·찜·최근 본 상품은 지우고, 재입고 알림은 취소. 아이디는 다시 못 쓰게 남김.
     * 주문·결제·후기는 남음 (전자상거래 기록 보관).
     */
    @Transactional
    public void withdraw(long memberId, String password, String reason, boolean socialRecent) {
        AccountMapper.Locked m = requireActive(memberId);
        if (m.passwordHash() == null) {
            // 소셜 가입 회원 (비밀번호 없음): 10분 안에 소셜 로그인했으면 그것으로 본인 확인
            if (!socialRecent) throw new AppException(HttpStatus.BAD_REQUEST, "SOCIAL_REAUTH", "본인 확인을 위해 소셜 로그인을 다시 한 뒤 탈퇴해 주세요.");
        } else {
            if (password == null || password.isBlank()) throw new AppException(HttpStatus.BAD_REQUEST, "VALIDATION", "비밀번호를 입력해 주세요.");
            checkPassword(m, password);
        }
        List<String> orders = accounts.findOpenOrders(memberId);
        List<String> claims = accounts.findOpenClaims(memberId);
        if (!orders.isEmpty() || !claims.isEmpty()) {
            throw new AppException(HttpStatus.CONFLICT, "WITHDRAW_BLOCKED",
                    "끝나지 않은 주문이나 취소·반품 신청이 있어 탈퇴할 수 없습니다. 구매확정되거나 처리가 끝난 뒤 다시 해 주세요.");
        }
        if (m.totalPoint() > 0) {
            AccountMapper.ExpireRow row = AccountMapper.ExpireRow.builder().memberId(memberId).amount(m.totalPoint()).build();
            accounts.insertPointExpire(row);
            long left = m.totalPoint();
            for (AccountMapper.PointSource src : accounts.findPointSources(memberId)) {
                if (left == 0) break;
                long take = Math.min(left, src.remain());
                accounts.insertPointUseDetail(row.getPointHistoryId(), src.pointHistoryId(), take);
                left -= take;
            }
            if (left != 0) throw new IllegalStateException("적립금 잔액과 적립 건이 맞지 않음: member " + memberId);
        }
        accounts.revokeCoupons(memberId);
        accounts.deleteBankAccounts(memberId);
        accounts.deleteAddresses(memberId);
        accounts.deleteCart(memberId);
        accounts.cancelRestockAlerts(memberId);
        accounts.deleteInterests(memberId);
        social.unlinkAll(memberId);   // 소셜 연결 해제 (같은 소셜 계정으로 다시 가입할 수 있게)
        String r = reason == null || reason.isBlank() ? null : reason.trim();
        if (accounts.withdraw(memberId, r, withdrawKeepDays) != 1) throw new IllegalStateException("탈퇴 처리 실패: member " + memberId);
    }

    private AccountMapper.Locked requireActive(long memberId) {
        AccountMapper.Locked m = accounts.lockMember(memberId);
        if (m == null || !"정상".equals(m.memberStatus())) {
            throw new AppException(HttpStatus.FORBIDDEN, "MEMBER_STATUS", "지금 회원 상태로는 바꿀 수 없습니다. 고객센터로 문의해 주세요.");
        }
        return m;
    }

    private void checkPassword(AccountMapper.Locked m, String password) {
        if (m.passwordHash() == null || password == null || !passwordEncoder.matches(password, m.passwordHash())) {
            throw new AppException(HttpStatus.BAD_REQUEST, "PASSWORD_WRONG", "비밀번호가 맞지 않습니다.");
        }
    }

    private static AppException nicknameTaken() {
        return new AppException(HttpStatus.CONFLICT, "NICKNAME_TAKEN", "이미 쓰는 닉네임입니다.");
    }

    private void log(long memberId, String ip, String item, String before, String after, java.util.function.UnaryOperator<String> mask) {
        if (Objects.equals(before, after)) return;
        accounts.insertHistory(memberId, item, before == null ? null : mask.apply(before), after == null ? null : mask.apply(after), ip);
    }

    private void hidden(long memberId, String ip, String item, Object before, Object after) {
        if (!Objects.equals(before, after)) accounts.insertHistory(memberId, item, null, null, ip);
    }
}
