package shop.web;

import java.util.Map;

import org.springframework.stereotype.Component;

/** 색상 이름 → 화면 색 (상품 일러스트·색상 칩) */
@Component("palette")
public class Palette {
    private static final Map<String, String> HEX = Map.ofEntries(
            Map.entry("블랙", "#232323"), Map.entry("화이트", "#f4f3ef"), Map.entry("아이보리", "#ece4d2"), Map.entry("크림", "#efe3c4"),
            Map.entry("그레이", "#9a9b9d"), Map.entry("차콜", "#45474b"), Map.entry("네이비", "#23304a"), Map.entry("블루", "#4f72a3"),
            Map.entry("라이트블루", "#a9c3df"), Map.entry("베이지", "#cdb99a"), Map.entry("카키", "#6c6a4a"), Map.entry("브라운", "#6e4e3a"),
            Map.entry("버건디", "#6b2433"), Map.entry("내추럴", "#e6dcc6"));

    public String hex(String color) {
        return HEX.getOrDefault(color, "#8a8f98");
    }

    /** 밝은 색이면 true (일러스트 테두리·글자색 조절) */
    public boolean light(String color) {
        String h = hex(color);
        int r = Integer.parseInt(h.substring(1, 3), 16), g = Integer.parseInt(h.substring(3, 5), 16), b = Integer.parseInt(h.substring(5, 7), 16);
        return r * 0.299 + g * 0.587 + b * 0.114 > 170;
    }
}
