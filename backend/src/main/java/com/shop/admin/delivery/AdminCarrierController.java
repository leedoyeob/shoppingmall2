package com.shop.admin.delivery;

import com.shop.admin.LoginAdmin;
import com.shop.common.ClientInfo;
import jakarta.servlet.http.HttpServletRequest;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;

import java.util.Map;

/** 택배사 · 택배계약 관리 (메뉴 배송) */
@RestController
@RequestMapping("/api/admin/carriers")
@RequiredArgsConstructor
public class AdminCarrierController {

    private final CarrierService carriers;

    @GetMapping
    public CarrierService.View list(@AuthenticationPrincipal LoginAdmin a) {
        return carriers.view(a);
    }

    @PostMapping
    @ResponseStatus(HttpStatus.CREATED)
    public Map<String, String> add(@AuthenticationPrincipal LoginAdmin a, @RequestBody CarrierMapper.CarrierForm f, HttpServletRequest http) {
        return Map.of("carrierCode", carriers.addCarrier(a, f, ClientInfo.ip(http)));
    }

    @PutMapping("/{code}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void save(@AuthenticationPrincipal LoginAdmin a, @PathVariable String code, @RequestBody CarrierMapper.CarrierForm f, HttpServletRequest http) {
        carriers.saveCarrier(a, code, f, ClientInfo.ip(http));
    }

    @PostMapping("/{code}/contracts")
    @ResponseStatus(HttpStatus.CREATED)
    public Map<String, Long> addContract(@AuthenticationPrincipal LoginAdmin a, @PathVariable String code, @RequestBody CarrierMapper.ContractForm f,
                                         HttpServletRequest http) {
        return Map.of("contractId", carriers.addContract(a, code, f, ClientInfo.ip(http)));
    }

    @PutMapping("/contracts/{id}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void saveContract(@AuthenticationPrincipal LoginAdmin a, @PathVariable long id, @RequestBody CarrierMapper.ContractForm f, HttpServletRequest http) {
        carriers.saveContract(a, id, f, ClientInfo.ip(http));
    }

    @DeleteMapping("/contracts/{id}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void deleteContract(@AuthenticationPrincipal LoginAdmin a, @PathVariable long id, HttpServletRequest http) {
        carriers.deleteContract(a, id, ClientInfo.ip(http));
    }
}
