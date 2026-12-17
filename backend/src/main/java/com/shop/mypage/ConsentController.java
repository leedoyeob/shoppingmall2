package com.shop.mypage;

import com.shop.auth.LoginMember;
import com.shop.common.AppException;
import com.shop.common.ClientInfo;
import jakarta.servlet.http.HttpServletRequest;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.*;

import java.time.LocalDateTime;
import java.util.List;

/**
 * 마이페이지 쇼핑정보 수신 동의 (2026-12-12): 채널마다 켜고 끔. 바꾼 채널만 새 기록 (켜면 '동의', 끄면 '철회').
 * 쿠폰 발급 같은 광고성 알림은 이 기록의 가장 최근 값이 '동의'인 채널로만 감 (DB 규칙 TRG_NOTI_RULES -20526).
 */
@RestController
@RequestMapping("/api/mypage/marketing")
@RequiredArgsConstructor
public class ConsentController {

    static final List<String> CHANNELS = List.of("SMS", "이메일");

    private final ConsentMapper mapper;

    public record Channel(String channel, boolean agreed, LocalDateTime at) {
    }

    public record State(boolean available, List<Channel> channels) {
    }

    public record Change(Boolean sms, Boolean email) {
    }

    @GetMapping
    public State get(@AuthenticationPrincipal LoginMember m) {
        var latest = mapper.latest(m.memberId());
        List<Channel> list = CHANNELS.stream().map(ch -> latest.stream().filter(s -> ch.equals(s.channel())).findFirst()
                .map(s -> new Channel(ch, "동의".equals(s.agreeStatus()), s.at()))
                .orElse(new Channel(ch, false, null))).toList();
        return new State(mapper.currentTermsId() != null, list);
    }

    @PutMapping
    @Transactional
    public State put(@AuthenticationPrincipal LoginMember m, @RequestBody Change req, HttpServletRequest http) {
        Long termsId = mapper.currentTermsId();
        if (termsId == null) {
            throw new AppException(HttpStatus.CONFLICT, "TERMS_NOT_READY", "지금은 쇼핑정보 수신 약관이 시행 중이 아닙니다.");
        }
        State now = get(m);
        for (Channel c : now.channels()) {
            Boolean want = "SMS".equals(c.channel()) ? req.sms() : req.email();
            if (want == null || want == c.agreed()) continue;
            // 끄는 것: 동의했던 채널이면 '철회', 한 번도 동의 안 한 채널은 기록할 것이 없음
            mapper.insert(m.memberId(), termsId, c.channel(), want ? "동의" : "철회", ClientInfo.ip(http));
        }
        return get(m);
    }
}
