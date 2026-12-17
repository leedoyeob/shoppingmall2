package shop.web;

import java.util.Map;

import org.springframework.http.CacheControl;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

import shop.Db;

/**
 * 상품 이미지 (사진 대신 SVG 일러스트). /img/p/{상품번호}.svg?c=색상&v=1~3
 *   종류는 카테고리·상품명으로 고름 (티셔츠·셔츠·니트·코트·점퍼·조끼·자켓·바지·신발·모자·가방·양말)
 *   v=1 정면, v=2 뒷면(로고 없음·살짝 다른 배경), v=3 원단 확대(상세)
 */
@RestController
public class ImageController {
    private final Db db;
    private final Palette palette;

    public ImageController(Db db, Palette palette) {
        this.db = db;
        this.palette = palette;
    }

    @GetMapping(value = "/img/p/{id}.svg")
    public ResponseEntity<String> product(@PathVariable long id, @RequestParam(required = false) String c, @RequestParam(defaultValue = "1") int v) {
        Map<String, Object> p = db.one("""
                SELECT p.PRODUCT_NAME, k.CATEGORY_CODE,
                       (SELECT COLOR_NAME FROM PRODUCT_OPTION o WHERE o.PRODUCT_ID = p.PRODUCT_ID ORDER BY SORT_ORDER LIMIT 1) COLOR
                  FROM PRODUCT p JOIN CATEGORY k ON k.CATEGORY_ID = p.CATEGORY_ID WHERE p.PRODUCT_ID = ?""", id);
        String svg = p == null ? draw("tee", "그레이", 1, "")
                : draw(kind((String) p.get("CATEGORY_CODE"), (String) p.get("PRODUCT_NAME")), c != null ? c : (String) p.get("COLOR"), v, (String) p.get("PRODUCT_NAME"));
        return ResponseEntity.ok().contentType(MediaType.valueOf("image/svg+xml")).cacheControl(CacheControl.noCache()).body(svg);
    }

    static String kind(String cat, String name) {
        if (name.contains("코트")) return "coat";
        if (name.contains("MA-1") || name.contains("점퍼")) return "bomber";
        if (name.contains("베스트")) return "vest";
        if (name.contains("자켓")) return "jacket";
        if (name.contains("후드")) return "hoodie";
        if (name.contains("맨투맨")) return "sweat";
        if (cat.startsWith("KNIT")) return name.contains("집업") ? "zipknit" : name.contains("케이블") ? "cable" : "knit";
        if (cat.equals("TOP-SH")) return name.contains("스트라이프") ? "stripe" : name.contains("밴드카라") ? "band" : "shirt";
        if (cat.startsWith("BOTTOM")) return name.contains("와이드") ? "wide" : name.contains("카고") ? "cargo" : "pants";
        if (cat.startsWith("SHOES")) return name.contains("더비") ? "derby" : "sneaker";
        if (name.contains("비니")) return "beanie";
        if (name.contains("캡")) return "cap";
        if (name.contains("양말") || name.contains("삭스")) return "socks";
        if (cat.equals("ACC-BG") || name.contains("백")) return "bag";
        return "tee";
    }

    private String draw(String kind, String color, int view, String name) {
        String fill = palette.hex(color);
        boolean light = palette.light(color);
        String line = light ? "rgba(0,0,0,.16)" : "rgba(255,255,255,.14)";
        String bg = view == 2 ? "#e9e6df" : view == 3 ? "#ece9e3" : "#f2f0eb";
        StringBuilder s = new StringBuilder();
        s.append("<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 600 800' role='img' aria-label='").append(esc(name)).append(' ').append(esc(color)).append("'>");
        s.append("<defs><linearGradient id='sh' x1='0' y1='0' x2='1' y2='1'><stop offset='0' stop-color='#fff' stop-opacity='.16'/>")
         .append("<stop offset='.55' stop-color='#fff' stop-opacity='0'/><stop offset='1' stop-color='#000' stop-opacity='.18'/></linearGradient>")
         .append("<pattern id='rib' width='10' height='10' patternUnits='userSpaceOnUse'><rect width='10' height='10' fill='").append(fill).append("'/>")
         .append("<rect width='3' height='10' fill='").append(line).append("'/></pattern>")
         .append("<pattern id='str' width='26' height='26' patternUnits='userSpaceOnUse'><rect width='26' height='26' fill='").append(fill).append("'/>")
         .append("<rect width='5' height='26' fill='").append(light ? "#4f72a3" : "#f4f3ef").append("' opacity='.55'/></pattern>")
         .append("<filter id='ds' x='-20%' y='-20%' width='140%' height='140%'><feDropShadow dx='0' dy='18' stdDeviation='16' flood-opacity='.16'/></filter></defs>");
        s.append("<rect width='600' height='800' fill='").append(bg).append("'/>");
        if (view == 3) {                                 // 원단 확대: 조직 무늬 + 라벨
            String pat = kind.equals("stripe") ? "url(#str)" : kind.contains("knit") || kind.equals("cable") || kind.equals("beanie") ? "url(#rib)" : fill;
            s.append("<rect x='40' y='40' width='520' height='720' rx='6' fill='").append(pat).append("'/>")
             .append("<rect x='40' y='40' width='520' height='720' rx='6' fill='url(#sh)'/>");
            for (int y = 90; y < 760; y += 34) s.append("<path d='M40 ").append(y).append(" Q300 ").append(y + 10).append(" 560 ").append(y).append("' stroke='").append(line).append("' fill='none' stroke-width='1.2'/>");
            s.append("<rect x='230' y='330' width='140' height='70' rx='3' fill='#f7f5f0' stroke='rgba(0,0,0,.15)'/>")
             .append("<text x='300' y='362' text-anchor='middle' font-family='Arial,Helvetica,sans-serif' font-size='17' font-weight='700' letter-spacing='4' fill='#222'>PORTFOLIO</text>")
             .append("<text x='300' y='386' text-anchor='middle' font-family='Arial,Helvetica,sans-serif' font-size='11' letter-spacing='2' fill='#777'>SEOUL · 26FW</text></svg>");
            return s.toString();
        }
        s.append("<ellipse cx='300' cy='705' rx='190' ry='16' fill='#000' opacity='.06'/>");
        s.append("<g filter='url(#ds)' stroke='").append(line).append("' stroke-width='2' stroke-linejoin='round'>");
        String body = kind.equals("stripe") ? "url(#str)" : kind.contains("knit") || kind.equals("cable") ? "url(#rib)" : fill;
        switch (kind) {
            case "tee" -> s.append(p("M170 240 L245 205 Q300 240 355 205 L430 240 L492 330 L432 362 L410 330 L410 640 L190 640 L190 330 L168 362 L108 330 Z", body))
                    .append(p("M245 205 Q300 262 355 205 Q300 228 245 205 Z", shade(fill, light)));
            case "sweat", "hoodie", "knit", "cable", "zipknit", "shirt", "stripe", "band" -> {
                if (kind.equals("hoodie")) s.append(p("M232 220 Q300 120 368 220 Q300 250 232 220 Z", fill));
                s.append(p("M190 232 L248 202 Q300 232 352 202 L410 232 L468 560 L424 574 L404 340 L406 650 L194 650 L196 340 L176 574 L132 560 Z", body));
                if (kind.equals("sweat") || kind.equals("hoodie") || kind.startsWith("knit") || kind.equals("cable") || kind.equals("zipknit"))
                    s.append(p("M196 622 L404 622 L406 650 L194 650 Z", "url(#rib)")).append(p("M132 560 L176 574 L172 596 L127 582 Z", "url(#rib)"))
                     .append(p("M468 560 L424 574 L428 596 L473 582 Z", "url(#rib)"));
                if (kind.equals("cable")) for (int x : new int[]{250, 300, 350})
                    s.append("<path d='M").append(x).append(" 250 q14 22 0 44 q-14 22 0 44 q14 22 0 44 q-14 22 0 44 q14 22 0 44 q-14 22 0 44 q14 22 0 44 q-14 22 0 44' fill='none' stroke='").append(line).append("' stroke-width='9'/>");
                if (kind.equals("zipknit")) s.append(p("M268 205 L300 196 L332 205 L332 238 Q300 250 268 238 Z", "url(#rib)"))
                        .append("<line x1='300' y1='205' x2='300' y2='330' stroke='#c9c9c9' stroke-width='5'/><rect x='292' y='320' width='16' height='22' rx='3' fill='#d8d8d8'/>");
                if (kind.equals("shirt") || kind.equals("stripe")) s.append(p("M248 202 L300 262 L282 286 L232 220 Z", shade(fill, light))).append(p("M352 202 L300 262 L318 286 L368 220 Z", shade(fill, light)));
                if (kind.equals("band")) s.append(p("M248 202 Q300 222 352 202 L352 216 Q300 238 248 216 Z", shade(fill, light)));
                if (kind.equals("shirt") || kind.equals("stripe") || kind.equals("band")) {
                    s.append("<line x1='300' y1='262' x2='300' y2='650' stroke='").append(line).append("'/>");
                    for (int y = 300; y < 640; y += 62) s.append("<circle cx='308' cy='").append(y).append("' r='5' fill='").append(light ? "#bdb8ad" : "#d9d6cf").append("'/>");
                    s.append(p("M215 300 L265 300 L265 350 L215 350 Z", "none"));
                }
                if (kind.equals("sweat") || kind.equals("knit") || kind.equals("cable")) s.append(p("M248 202 Q300 252 352 202 Q300 222 248 202 Z", "url(#rib)"));
                if (kind.equals("hoodie")) s.append("<path d='M282 236 L276 330 M318 236 L324 330' stroke='#e9e6df' stroke-width='4' fill='none'/>")
                        .append(p("M236 470 L364 470 L380 560 L220 560 Z", shade(fill, light)));
            }
            case "coat", "jacket", "bomber", "vest" -> {
                int hem = kind.equals("coat") ? 720 : kind.equals("vest") ? 600 : 610;
                if (!kind.equals("vest"))
                    s.append(p("M180 230 L130 " + (hem - 120) + " L174 " + (hem - 104) + " L206 340 Z", fill)).append(p("M420 230 L470 " + (hem - 120) + " L426 " + (hem - 104) + " L394 340 Z", fill));
                s.append(p("M180 230 L250 196 Q300 214 350 196 L420 230 L414 " + hem + " L186 " + hem + " Z", fill));
                if (kind.equals("coat") || kind.equals("jacket")) s.append(p("M250 196 L300 330 L262 300 L226 232 Z", shade(fill, light))).append(p("M350 196 L300 330 L338 300 L374 232 Z", shade(fill, light)));
                s.append("<line x1='300' y1='300' x2='300' y2='").append(hem).append("' stroke='").append(line).append("' stroke-width='3'/>");
                if (kind.equals("coat")) for (int y : new int[]{380, 470, 560}) s.append("<circle cx='316' cy='").append(y).append("' r='9' fill='").append(shade(fill, light)).append("'/>");
                if (kind.equals("jacket")) s.append(p("M206 330 L270 330 L270 392 L206 392 Z", "none")).append(p("M330 330 L394 330 L394 392 L330 392 Z", "none"));
                if (kind.equals("bomber")) s.append(p("M188 " + (hem - 34) + " L412 " + (hem - 34) + " L414 " + hem + " L186 " + hem + " Z", "url(#rib)")).append(p("M250 196 Q300 226 350 196 L350 216 Q300 246 250 216 Z", "url(#rib)"))
                        .append("<rect x='400' y='290' width='10' height='54' rx='2' fill='#c9c9c9'/>");
                if (kind.equals("vest")) for (int y = 260; y < hem; y += 46) s.append("<path d='M188 ").append(y).append(" Q300 ").append(y + 12).append(" 412 ").append(y).append("' stroke='").append(line).append("' fill='none' stroke-width='3'/>");
                s.append("<rect x='186' y='").append(hem - 8).append("' width='228' height='8' fill='").append(line).append("'/>");
            }
            case "pants", "wide", "cargo" -> {
                boolean w = kind.equals("wide");
                s.append(p("M202 170 L398 170 L408 220 L" + (w ? 450 : 432) + " 680 L" + (w ? 326 : 338) + " 680 L300 300 L" + (w ? 274 : 262) + " 680 L" + (w ? 150 : 168) + " 680 L192 220 Z", fill))
                 .append(p("M202 170 L398 170 L400 200 L200 200 Z", shade(fill, light)))
                 .append("<path d='M300 200 L300 300' stroke='").append(line).append("' stroke-width='3'/>")
                 .append("<path d='M212 214 Q240 248 262 216 M388 214 Q360 248 338 216' stroke='").append(line).append("' fill='none' stroke-width='3'/>");
                if (kind.equals("cargo")) s.append(p("M176 400 L236 400 L240 480 L180 480 Z", shade(fill, light))).append(p("M424 400 L364 400 L360 480 L420 480 Z", shade(fill, light)))
                        .append(p("M168 650 L262 650 L262 680 L168 680 Z", "url(#rib)")).append(p("M338 650 L432 650 L432 680 L338 680 Z", "url(#rib)"));
                if (fill.equals("#4f72a3") || name.contains("데님")) s.append("<path d='M210 600 L262 640 M392 600 L338 640' stroke='#e7c98f' stroke-width='3' fill='none' stroke-dasharray='6 6'/>");
            }
            case "sneaker", "derby" -> {
                boolean d = kind.equals("derby");
                s.append(p("M110 520 Q120 410 210 400 L300 380 Q360 360 380 420 Q400 470 470 480 Q520 488 520 540 L520 560 L110 560 Z", fill))
                 .append(p("M108 556 L522 556 L522 590 Q300 604 108 590 Z", d ? "#3b2a20" : "#f6f5f1"));
                for (int i = 0; i < 4; i++) s.append("<line x1='").append(270 + i * 24).append("' y1='").append(410 - i * 4).append("' x2='").append(300 + i * 24).append("' y2='").append(430 - i * 4).append("' stroke='").append(light ? "#bbb" : "#ddd").append("' stroke-width='5'/>");
                if (d) s.append(p("M230 400 Q300 380 360 420 L330 470 L240 470 Z", shade(fill, light)));
                else s.append("<path d='M150 520 L480 520' stroke='").append(line).append("' stroke-width='3'/>");
            }
            case "beanie" -> s.append(p("M180 460 Q180 230 300 230 Q420 230 420 460 Z", "url(#rib)")).append(p("M168 440 L432 440 L432 540 L168 540 Z", "url(#rib)"))
                    .append(p("M168 440 L432 440 L432 456 L168 456 Z", shade(fill, light))).append("<rect x='270' y='470' width='60' height='40' rx='2' fill='#f4f1ea'/>");
            case "cap" -> s.append(p("M170 470 Q170 290 300 290 Q430 290 430 470 Z", fill)).append(p("M170 470 Q300 450 430 470 Q470 530 520 520 Q470 560 300 520 Q220 506 170 470 Z", shade(fill, light)))
                    .append("<circle cx='300' cy='292' r='10' fill='").append(shade(fill, light)).append("'/><path d='M300 300 L300 470 M236 305 L256 470 M364 305 L344 470' stroke='").append(line).append("' fill='none'/>");
            case "bag" -> s.append("<path d='M235 320 Q235 200 300 200 Q365 200 365 320' fill='none' stroke='").append(shade(fill, light)).append("' stroke-width='16'/>")
                    .append(p("M170 320 L430 320 L450 650 L150 650 Z", fill)).append("<rect x='262' y='420' width='76' height='30' rx='2' fill='#f4f1ea'/>");
            case "socks" -> {
                for (int i = 0; i < 2; i++) {
                    int x = 190 + i * 130;
                    s.append(p("M" + x + " 200 L" + (x + 90) + " 200 L" + (x + 90) + " 470 Q" + (x + 90) + " 520 " + (x + 140) + " 540 Q" + (x + 175) + " 560 " + (x + 160) + " 610 Q" + (x + 120) + " 640 " + (x + 30) + " 590 Q" + x + " 560 " + x + " 500 Z", fill))
                     .append(p("M" + x + " 200 L" + (x + 90) + " 200 L" + (x + 90) + " 250 L" + x + " 250 Z", "url(#rib)"));
                }
            }
            default -> s.append(p("M170 240 L430 240 L430 640 L170 640 Z", fill));
        }
        s.append("</g>");
        if (view == 1 && !kind.equals("socks") && !kind.equals("sneaker") && !kind.equals("derby"))   // 작은 브랜드 라벨
            s.append("<text x='300' y='770' text-anchor='middle' font-family='Arial,Helvetica,sans-serif' font-size='13' letter-spacing='6' fill='#b4afa5'>PORTFOLIO</text>");
        return s.append("</svg>").toString();
    }

    private static String p(String d, String fill) {
        return "<path d='" + d + "' fill='" + fill + "'/>";
    }

    /** 칼라·포켓 같은 부분은 몸판보다 조금 어둡게(밝은 색) / 밝게(어두운 색) */
    private static String shade(String hex, boolean light) {
        int r = Integer.parseInt(hex.substring(1, 3), 16), g = Integer.parseInt(hex.substring(3, 5), 16), b = Integer.parseInt(hex.substring(5, 7), 16);
        double f = light ? 0.9 : 1.25;
        return String.format("#%02x%02x%02x", Math.min(255, (int) (r * f)), Math.min(255, (int) (g * f)), Math.min(255, (int) (b * f)));
    }

    private static String esc(String s) {
        return s == null ? "" : s.replace("&", "&amp;").replace("'", "&apos;").replace("<", "&lt;");
    }
}
