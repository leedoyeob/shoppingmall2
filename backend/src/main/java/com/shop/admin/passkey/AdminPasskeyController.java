package com.shop.admin.passkey;

import com.shop.admin.AdminActor;
import com.shop.admin.AdminMapper;
import com.shop.admin.LoginAdmin;
import com.shop.admin.StepUp;
import com.shop.common.AppException;
import com.shop.common.ClientInfo;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.validation.Valid;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;
import lombok.RequiredArgsConstructor;
import org.springframework.dao.DuplicateKeyException;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;

import java.util.List;
import java.util.Map;

/**
 * 내 패스키 관리 (2026-12-24). 등록·삭제는 다시 인증(@StepUp) 뒤에만.
 * 하나라도 등록하면 그때부터 인증 앱 6자리로는 로그인할 수 없음 (AdminAuthService) → 기기를 잃어버렸을 때를 위해 복구 코드를 먼저 만들게 함.
 */
@RestController
@RequestMapping("/api/admin/auth/passkeys")
@RequiredArgsConstructor
public class AdminPasskeyController {

    private final PasskeyService passkeys;
    private final PasskeyMapper mapper;
    private final AdminMapper admins;
    private final AdminActor actor;

    public record RegisterRequest(@NotBlank(message = "기기 이름을 적어 주세요.") @Size(max = 50, message = "기기 이름은 50자까지입니다.") String name,
                                  @NotBlank(message = "패스키 응답이 없습니다.") @Size(max = 20000, message = "패스키 응답이 너무 깁니다.") String credential) {
    }

    @GetMapping
    public List<PasskeyMapper.Item> list(@AuthenticationPrincipal LoginAdmin a) {
        return mapper.list(a.adminId());
    }

    @StepUp
    @PostMapping("/options")
    public Map<String, Object> options(@AuthenticationPrincipal LoginAdmin a, HttpServletRequest http) {
        ready(a.adminId());
        return passkeys.creationOptions(http.getSession(), a.adminId(), a.adminName());
    }

    @StepUp
    @PostMapping
    @ResponseStatus(HttpStatus.CREATED)
    public void register(@AuthenticationPrincipal LoginAdmin a, @Valid @RequestBody RegisterRequest req, HttpServletRequest http) {
        String ip = ClientInfo.ip(http), name = req.name().trim();
        actor.run(a.adminId(), ip, () -> {
            admins.lockForLogin(a.adminId());   // 동시에 여러 개를 등록해 개수 제한을 넘지 못하게
            ready(a.adminId());
            try {
                if (!passkeys.register(http.getSession(), a.adminId(), name, req.credential())) {
                    throw new AppException(HttpStatus.BAD_REQUEST, "PASSKEY_INVALID", "패스키를 확인하지 못했습니다. 다시 해 주세요.");
                }
            } catch (DuplicateKeyException e) {
                throw new AppException(HttpStatus.CONFLICT, "PASSKEY_EXISTS", "이미 등록된 패스키입니다.");
            }
            admins.insertTargetLog(a.adminId(), "수정", "관리자", a.adminId(), "패스키", a.adminId(), null, "등록: " + name, null, ip);
        });
    }

    @StepUp
    @DeleteMapping("/{id}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void delete(@AuthenticationPrincipal LoginAdmin a, @PathVariable long id, HttpServletRequest http) {
        String ip = ClientInfo.ip(http);
        actor.run(a.adminId(), ip, () -> {
            String name = mapper.nameOf(a.adminId(), id);
            if (name == null || mapper.delete(a.adminId(), id) != 1) throw new AppException(HttpStatus.NOT_FOUND, "PASSKEY_NONE", "없는 패스키입니다.");
            admins.insertTargetLog(a.adminId(), "수정", "관리자", a.adminId(), "패스키", a.adminId(), name, "삭제", null, ip);
        });
    }

    private void ready(String adminId) {
        if (admins.recoveryCodeAt(adminId) == null) {
            throw new AppException(HttpStatus.CONFLICT, "RECOVERY_FIRST", "먼저 복구 코드를 만들어 주세요. 패스키를 등록하면 인증 앱 번호로는 로그인할 수 없어서, 기기를 잃어버렸을 때 필요합니다.");
        }
        if (mapper.count(adminId) >= PasskeyService.MAX_PER_ADMIN) {
            throw new AppException(HttpStatus.CONFLICT, "PASSKEY_LIMIT", "패스키는 " + PasskeyService.MAX_PER_ADMIN + "개까지입니다. 안 쓰는 것을 지워 주세요.");
        }
    }
}
