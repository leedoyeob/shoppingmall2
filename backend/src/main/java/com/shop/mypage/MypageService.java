package com.shop.mypage;

import com.shop.common.AppException;
import com.shop.common.NotFoundException;
import com.shop.common.Phones;
import com.shop.config.ShopProperties;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.util.List;

/**
 * 마이페이지: 배송지 (shop.address.max곳까지, 기본 하나) · 적립금 (남은 금액·적립 예정·소멸 예정·내역).
 * 배송지를 바꾸는 일은 회원 행을 먼저 잠가 같은 회원의 동시 요청을 한 줄로 세움 (개수 제한·기본 하나).
 */
@Service
@RequiredArgsConstructor
public class MypageService {

    /** 소멸 예정으로 보여 줄 기간 */
    private static final int SOON_DAYS = 30;
    private static final int HISTORY_LIMIT = 200;

    private final MypageMapper mapper;
    private final ShopProperties props;

    public record AddressInput(String alias, String receiverName, String receiverPhone, String receiverTel, String zipcode,
                               String baseAddress, String detailAddress, Boolean makeDefault) {
    }

    public List<MypageMapper.Address> addresses(long memberId) {
        return mapper.findAddresses(memberId);
    }

    @Transactional
    public List<MypageMapper.Address> addAddress(long memberId, AddressInput in) {
        mapper.lockMember(memberId);
        int max = props.address().max();
        if (mapper.countAddresses(memberId) >= max) {
            throw new AppException(HttpStatus.CONFLICT, "ADDRESS_FULL", "배송지는 " + max + "곳까지 저장할 수 있습니다. 쓰지 않는 배송지를 지워 주세요.");
        }
        String by = by(memberId);
        MypageMapper.AddressRow row = row(memberId, null, in, by);
        mapper.insertAddress(row);
        if (Boolean.TRUE.equals(in.makeDefault())) makeDefault(memberId, row.getAddressId(), by);
        mapper.defaultNewest(memberId, by);   // 첫 배송지면 기본으로
        return mapper.findAddresses(memberId);
    }

    @Transactional
    public List<MypageMapper.Address> updateAddress(long memberId, long addressId, AddressInput in) {
        mapper.lockMember(memberId);
        String by = by(memberId);
        if (mapper.updateAddress(row(memberId, addressId, in, by)) != 1) throw new NotFoundException("배송지를 찾을 수 없습니다.");
        if (Boolean.TRUE.equals(in.makeDefault())) makeDefault(memberId, addressId, by);
        return mapper.findAddresses(memberId);
    }

    @Transactional
    public List<MypageMapper.Address> deleteAddress(long memberId, long addressId) {
        mapper.lockMember(memberId);
        if (mapper.deleteAddress(memberId, addressId) != 1) throw new NotFoundException("배송지를 찾을 수 없습니다.");
        mapper.defaultNewest(memberId, by(memberId));   // 기본을 지웠으면 가장 최근 배송지가 기본
        return mapper.findAddresses(memberId);
    }

    @Transactional
    public List<MypageMapper.Address> setDefault(long memberId, long addressId) {
        mapper.lockMember(memberId);
        makeDefault(memberId, addressId, by(memberId));
        return mapper.findAddresses(memberId);
    }

    private void makeDefault(long memberId, long addressId, String by) {
        mapper.clearDefault(memberId, by);
        if (mapper.setDefault(memberId, addressId, by) != 1) throw new NotFoundException("배송지를 찾을 수 없습니다.");
    }

    // ── 적립금

    public record Points(MypageMapper.PointSummary summary, int soonDays, List<MypageMapper.PointRow> history) {
    }

    public Points points(long memberId) {
        MypageMapper.PointSummary s = mapper.findPointSummary(memberId, SOON_DAYS);
        if (s == null) throw new NotFoundException("회원을 찾을 수 없습니다.");
        return new Points(s, SOON_DAYS, mapper.findPointHistory(memberId, HISTORY_LIMIT));
    }

    // ── 안쪽

    private static String by(long memberId) {
        return "member:" + memberId;
    }

    private static MypageMapper.AddressRow row(long memberId, Long addressId, AddressInput in, String by) {
        String name = trim(in.receiverName());
        String base = trim(in.baseAddress());
        String zip = trim(in.zipcode());
        if (name == null || name.length() > 50) bad("받는 분 이름을 확인해 주세요.");
        if (zip == null || !zip.matches("\\d{5}")) bad("우편번호 5자리를 확인해 주세요.");
        if (base == null || base.length() > 200) bad("주소를 확인해 주세요.");
        String detail = trim(in.detailAddress());
        if (detail != null && detail.length() > 200) bad("상세 주소가 너무 깁니다.");
        String alias = trim(in.alias());
        if (alias != null && alias.length() > 30) bad("배송지 이름이 너무 깁니다.");
        String tel = trim(in.receiverTel());
        if (tel != null && (tel.length() > 20 || !tel.matches("[0-9-]+"))) bad("전화번호는 숫자와 -만 쓸 수 있습니다.");
        return MypageMapper.AddressRow.builder()
                .addressId(addressId).memberId(memberId).alias(alias).receiverName(name)
                .receiverPhone(Phones.normalize(in.receiverPhone())).receiverTel(tel)
                .zipcode(zip).baseAddress(base).detailAddress(detail).by(by).build();
    }

    private static String trim(String s) {
        if (s == null) return null;
        String t = s.trim();
        return t.isEmpty() ? null : t;
    }

    private static void bad(String msg) {
        throw new AppException(HttpStatus.BAD_REQUEST, "VALIDATION", msg);
    }
}
