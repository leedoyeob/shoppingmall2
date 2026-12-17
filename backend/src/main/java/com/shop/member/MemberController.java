package com.shop.member;

import jakarta.servlet.http.HttpServletRequest;
import jakarta.validation.Valid;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.*;

import java.util.List;
import java.util.Map;

@RestController
@RequestMapping("/api")
@RequiredArgsConstructor
public class MemberController {

    private final MemberService service;

    @GetMapping("/terms/signup")
    public List<SignupTerms> signupTerms() {
        return service.signupTerms();
    }

    @GetMapping("/members/login-id-available")
    public Map<String, Boolean> loginIdAvailable(@RequestParam String loginId) {
        return Map.of("available", service.loginIdAvailable(loginId));
    }

    @PostMapping("/members")
    @ResponseStatus(HttpStatus.CREATED)
    public Map<String, Long> signup(@Valid @RequestBody SignupRequest req, HttpServletRequest http) {
        return Map.of("memberId", service.signup(req, http.getSession(), http.getRemoteAddr()));
    }
}
