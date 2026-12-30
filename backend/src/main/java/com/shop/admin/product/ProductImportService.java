package com.shop.admin.product;

import com.shop.common.AppException;
import jakarta.validation.ConstraintViolation;
import jakarta.validation.Validator;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.support.TransactionTemplate;

import java.nio.ByteBuffer;
import java.nio.charset.CharacterCodingException;
import java.nio.charset.Charset;
import java.nio.charset.CodingErrorAction;
import java.nio.charset.StandardCharsets;
import java.util.*;

/**
 * 상품 일괄 등록 (CSV, 2026-12-12). 엑셀은 "CSV UTF-8"(또는 CSV)로 저장해서 올림 — 한 줄 = 옵션 하나, 같은 상품코드 줄을 한 상품으로 묶음.
 * 먼저 전부 확인하고(dryRun이면 여기서 끝), 문제가 하나라도 있으면 아무것도 등록하지 않음. 등록은 한 트랜잭션 (중간에 DB가 막으면 모두 취소).
 * 등록 규칙은 한 건 등록과 같음 (AdminProductService.create: 판매중지로 시작, 재고 0 → 사진을 올리고 판매중으로).
 */
@Service
@RequiredArgsConstructor
public class ProductImportService {

    public static final int MAX_ROWS = 2000;

    /** 머리글 (이 이름으로 칸을 찾음, 순서는 상관없음). *는 필수 */
    public static final List<String> HEADERS = List.of("상품코드*", "카테고리코드*", "판매구분*", "상품명*", "한줄설명", "성별*", "시즌", "상세설명",
            "정가*", "판매가*", "무료배송", "소재*", "제조국*", "제조사*", "제조연월*", "세탁방법*", "품질보증기준*", "AS연락처*",
            "옵션코드*", "색상*", "사이즈*", "옵션추가금", "원가", "안전재고");

    private final AdminProductService products;
    private final CategoryMapper categories;
    private final Validator validator;
    private final TransactionTemplate tx;

    public record Problem(int line, String message) {
    }

    public record Result(boolean dryRun, int products, int options, List<Problem> problems, List<Long> productIds) {
    }

    public Result run(byte[] file, boolean dryRun, String adminId, String ip) {
        List<List<String>> rows = Csv.parse(decode(file));
        if (rows.isEmpty()) throw bad("CSV 파일이 비어 있습니다.");
        Map<String, Integer> col = new HashMap<>();
        List<String> head = rows.get(0);
        for (int i = 0; i < head.size(); i++) col.put(head.get(i).trim().replace("*", ""), i);
        List<String> missing = HEADERS.stream().filter(h -> h.endsWith("*")).map(h -> h.replace("*", "")).filter(h -> !col.containsKey(h)).toList();
        if (!missing.isEmpty()) throw bad("머리글에 없는 칸이 있습니다: " + String.join(", ", missing) + " (양식을 내려받아 쓰세요)");
        if (rows.size() - 1 > MAX_ROWS) throw bad("한 번에 " + MAX_ROWS + "줄까지 올릴 수 있습니다.");

        List<Problem> problems = new ArrayList<>();
        Map<String, Group> groups = new LinkedHashMap<>();
        for (int r = 1; r < rows.size(); r++) {
            List<String> row = rows.get(r);
            if (row.stream().allMatch(String::isBlank)) continue;
            int line = r + 1;
            Cells c = new Cells(row, col);
            String code = c.get("상품코드");
            if (code == null) {
                problems.add(new Problem(line, "상품코드가 없습니다."));
                continue;
            }
            Group g = groups.computeIfAbsent(code, k -> new Group(line, c));
            if (!g.sameProduct(c)) problems.add(new Problem(line, code + ": 같은 상품코드인데 상품 칸(상품명·가격 등)이 첫 줄(" + g.line + "줄)과 다릅니다."));
            try {
                g.options.add(new ProductForm.OptionForm(nz(c.get("옵션코드")), nz(c.get("색상")), nz(c.get("사이즈")),
                        c.num("옵션추가금", 0), c.num("원가", 0), c.count("안전재고")));
            } catch (IllegalArgumentException e) {
                problems.add(new Problem(line, e.getMessage()));
            }
        }
        if (groups.isEmpty() && problems.isEmpty()) throw bad("등록할 줄이 없습니다.");

        List<ProductForm> forms = new ArrayList<>();
        Set<String> optionCodes = new HashSet<>();
        for (Map.Entry<String, Group> e : groups.entrySet()) {
            Group g = e.getValue();
            Cells c = g.first;
            Long categoryId = c.get("카테고리코드") == null ? null : categories.findLeafIdByCode(c.get("카테고리코드").toUpperCase());
            if (categoryId == null) {
                problems.add(new Problem(g.line, e.getKey() + ": 카테고리코드(" + c.get("카테고리코드") + ")가 쓰는 소분류가 아닙니다."));
                continue;
            }
            ProductForm f;
            try {
                f = new ProductForm(e.getKey(), categoryId, c.get("판매구분"), c.get("상품명"), c.get("한줄설명"), c.get("성별"),
                        c.get("시즌") == null ? "" : c.get("시즌"), c.get("상세설명"), c.num("정가", null), c.num("판매가", null), null,
                        "Y".equalsIgnoreCase(c.get("무료배송")), c.get("소재"), c.get("제조국"), c.get("제조사"), c.get("제조연월"),
                        c.get("세탁방법"), c.get("품질보증기준"), c.get("AS연락처"), null, null, null, null, null, null, g.options);
            } catch (IllegalArgumentException ex) {
                problems.add(new Problem(g.line, e.getKey() + ": " + ex.getMessage()));
                continue;
            }
            Set<ConstraintViolation<ProductForm>> v = validator.validate(f);
            if (!v.isEmpty()) {
                v.stream().map(ConstraintViolation::getMessage).sorted().distinct()
                        .forEach(m -> problems.add(new Problem(g.line, e.getKey() + ": " + m)));
                continue;
            }
            for (ProductForm.OptionForm o : g.options) {
                if (!optionCodes.add(o.optionCode())) problems.add(new Problem(g.line, e.getKey() + ": 옵션코드가 파일 안에서 겹칩니다 (" + o.optionCode() + ")."));
            }
            String err = products.check(f);
            if (err != null) {
                problems.add(new Problem(g.line, e.getKey() + ": " + err));
                continue;
            }
            forms.add(f);
        }
        int optionCount = groups.values().stream().mapToInt(g -> g.options.size()).sum();
        if (dryRun || !problems.isEmpty()) {
            problems.sort(Comparator.comparingInt(Problem::line));
            return new Result(true, groups.size(), optionCount, problems, List.of());
        }
        List<Long> ids = tx.execute(st -> {
            List<Long> out = new ArrayList<>();
            for (ProductForm f : forms) out.add(products.create(f, adminId, ip));
            return out;
        });
        return new Result(false, ids.size(), optionCount, List.of(), ids);
    }

    /** UTF-8(BOM 있어도 됨)로 읽고, 깨지면 엑셀 기본 CSV(MS949)로 */
    static String decode(byte[] b) {
        int start = b.length >= 3 && (b[0] & 0xff) == 0xEF && (b[1] & 0xff) == 0xBB && (b[2] & 0xff) == 0xBF ? 3 : 0;
        try {
            return StandardCharsets.UTF_8.newDecoder().onMalformedInput(CodingErrorAction.REPORT).onUnmappableCharacter(CodingErrorAction.REPORT)
                    .decode(ByteBuffer.wrap(b, start, b.length - start)).toString();
        } catch (CharacterCodingException e) {
            return new String(b, Charset.forName("MS949"));
        }
    }

    private static String nz(String s) {
        return s == null ? "" : s;
    }

    private static AppException bad(String msg) {
        return new AppException(HttpStatus.BAD_REQUEST, "IMPORT_FILE", msg);
    }

    /** 같은 상품코드 줄 묶음: 첫 줄의 상품 칸 + 옵션들 */
    private static final class Group {
        final int line;
        final Cells first;
        final List<ProductForm.OptionForm> options = new ArrayList<>();

        Group(int line, Cells first) {
            this.line = line;
            this.first = first;
        }

        private static final List<String> PRODUCT_COLS = List.of("카테고리코드", "판매구분", "상품명", "한줄설명", "성별", "시즌", "상세설명",
                "정가", "판매가", "무료배송", "소재", "제조국", "제조사", "제조연월", "세탁방법", "품질보증기준", "AS연락처");

        /** 둘째 줄부터는 상품 칸을 비워 둬도 됨. 적었으면 첫 줄과 같아야 */
        boolean sameProduct(Cells c) {
            if (c == first) return true;
            for (String k : PRODUCT_COLS) {
                String v = c.get(k);
                if (v != null && !v.equals(first.get(k))) return false;
            }
            return true;
        }
    }

    private record Cells(List<String> row, Map<String, Integer> col) {
        String get(String name) {
            Integer i = col.get(name);
            if (i == null || i >= row.size()) return null;
            String v = row.get(i).trim();
            return v.isEmpty() ? null : v;
        }

        Long num(String name, Long dflt) {
            String v = get(name);
            if (v == null) return dflt;
            try {
                return Long.parseLong(v.replace(",", ""));
            } catch (NumberFormatException e) {
                throw new IllegalArgumentException(name + " 칸은 숫자로 적어 주세요 (" + v + ").");
            }
        }

        long num(String name, long dflt) {
            Long v = num(name, (Long) dflt);
            return v == null ? dflt : v;
        }

        /** 0~10억 개. (int)로 바로 바꾸면 큰 수가 엉뚱한 값(음수 등)으로 바뀌어 들어감 */
        int count(String name) {
            long v = num(name, 0);
            if (v < 0 || v > 1_000_000_000) throw new IllegalArgumentException(name + " 칸의 수가 너무 크거나 작습니다 (" + v + ").");
            return (int) v;
        }
    }

    /** 작은 CSV 읽기 (RFC 4180: 큰따옴표 안의 쉼표·줄바꿈·"" 허용) */
    static final class Csv {
        static List<List<String>> parse(String s) {
            List<List<String>> rows = new ArrayList<>();
            List<String> row = new ArrayList<>();
            StringBuilder cell = new StringBuilder();
            boolean quoted = false;
            for (int i = 0; i < s.length(); i++) {
                char ch = s.charAt(i);
                if (quoted) {
                    if (ch == '"') {
                        if (i + 1 < s.length() && s.charAt(i + 1) == '"') {
                            cell.append('"');
                            i++;
                        } else quoted = false;
                    } else cell.append(ch);
                } else if (ch == '"') quoted = true;
                else if (ch == ',') {
                    row.add(cell.toString());
                    cell.setLength(0);
                } else if (ch == '\n' || ch == '\r') {
                    if (ch == '\r' && i + 1 < s.length() && s.charAt(i + 1) == '\n') i++;
                    row.add(cell.toString());
                    cell.setLength(0);
                    rows.add(row);
                    row = new ArrayList<>();
                } else cell.append(ch);
            }
            if (cell.length() > 0 || !row.isEmpty()) {
                row.add(cell.toString());
                rows.add(row);
            }
            return rows;
        }
    }
}
