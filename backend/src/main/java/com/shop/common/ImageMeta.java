package com.shop.common;

import java.io.ByteArrayOutputStream;
import java.nio.charset.StandardCharsets;
import java.util.Set;

/**
 * 올린 사진의 머리 부분만 읽음 (그림 전체를 풀지 않음 → 압축 폭탄에 안전).
 *  - size(): 가로·세로 (JPEG SOF · PNG IHDR · WEBP VP8/VP8L/VP8X). 모양이 깨졌으면 null
 *  - strip(): 위치(GPS)·촬영기기·작성자 같은 메타데이터 덩어리를 뺀 바이트 (그림 데이터는 그대로 → 화질 그대로)
 *      JPEG: APP1(EXIF·XMP)·APP3~APP13·APP15·COM 뺌, APP0(JFIF)·APP2(ICC 색)·APP14(Adobe 색) 남김
 *      PNG : eXIf·tEXt·zTXt·iTXt·tIME 뺌
 *      WEBP: EXIF·XMP 덩어리 뺌 + VP8X 표시 끔
 * 보안 기준서 8.1 (해상도 제한 · 재인코딩 검토 → 메타데이터 제거로 대신) · 7.1 (필요 없는 개인정보 저장 안 함)
 */
public final class ImageMeta {

    public record Size(int width, int height) {}

    private ImageMeta() {}

    public static Size size(byte[] b, String ext) {
        try {
            return switch (ext) {
                case "jpg" -> jpegSize(b);
                case "png" -> pngSize(b);
                case "webp" -> webpSize(b);
                default -> null;
            };
        } catch (RuntimeException e) {   // 길이가 모자라는 등 깨진 파일
            return null;
        }
    }

    public static byte[] strip(byte[] b, String ext) {
        try {
            return switch (ext) {
                case "jpg" -> jpegStrip(b);
                case "png" -> pngStrip(b);
                case "webp" -> webpStrip(b);
                default -> b;
            };
        } catch (RuntimeException e) {
            return null;
        }
    }

    // ── JPEG
    private static boolean standalone(int m) {
        return m == 0x01 || (m >= 0xD0 && m <= 0xD7);
    }

    private static boolean sof(int m) {
        return m >= 0xC0 && m <= 0xCF && m != 0xC4 && m != 0xC8 && m != 0xCC;
    }

    private static Size jpegSize(byte[] b) {
        int i = 2;
        while (i + 3 < b.length) {
            if ((b[i] & 0xff) != 0xFF) return null;
            int m = b[i + 1] & 0xff;
            if (m == 0xFF) { i++; continue; }   // 채움 바이트
            if (standalone(m)) { i += 2; continue; }
            int len = u16be(b, i + 2);
            if (len < 2) return null;
            if (sof(m)) return new Size(u16be(b, i + 7), u16be(b, i + 5));
            if (m == 0xDA) return null;   // 그림 시작인데 크기 정보가 없었음
            i += 2 + len;
        }
        return null;
    }

    private static byte[] jpegStrip(byte[] b) {
        ByteArrayOutputStream out = new ByteArrayOutputStream(b.length);
        out.write(b, 0, 2);   // SOI
        int i = 2;
        while (i + 3 < b.length) {
            if ((b[i] & 0xff) != 0xFF) return null;
            int m = b[i + 1] & 0xff;
            if (m == 0xFF) { i++; continue; }
            if (standalone(m)) { out.write(b, i, 2); i += 2; continue; }
            int len = u16be(b, i + 2);
            if (len < 2 || i + 2 + len > b.length) return null;
            if (m == 0xDA) {   // 그림 데이터부터 끝까지 그대로
                out.write(b, i, b.length - i);
                return out.toByteArray();
            }
            boolean drop = m == 0xFE || (m >= 0xE1 && m <= 0xEF && m != 0xE2 && m != 0xEE);
            if (!drop) out.write(b, i, 2 + len);
            i += 2 + len;
        }
        return null;
    }

    // ── PNG
    private static final Set<String> PNG_DROP = Set.of("eXIf", "tEXt", "zTXt", "iTXt", "tIME");

    private static Size pngSize(byte[] b) {
        if (!"IHDR".equals(new String(b, 12, 4, StandardCharsets.ISO_8859_1))) return null;
        return new Size(u32be(b, 16), u32be(b, 20));
    }

    private static byte[] pngStrip(byte[] b) {
        ByteArrayOutputStream out = new ByteArrayOutputStream(b.length);
        out.write(b, 0, 8);
        int i = 8;
        while (i + 12 <= b.length) {
            int len = u32be(b, i);
            if (len < 0 || i + 12L + len > b.length) return null;
            String type = new String(b, i + 4, 4, StandardCharsets.ISO_8859_1);
            if (!PNG_DROP.contains(type)) out.write(b, i, 12 + len);
            i += 12 + len;
            if (type.equals("IEND")) return out.toByteArray();
        }
        return null;
    }

    // ── WEBP (RIFF, 덩어리 크기는 little-endian, 홀수면 1바이트 채움)
    private static Size webpSize(byte[] b) {
        int i = 12;
        String fourcc = new String(b, i, 4, StandardCharsets.ISO_8859_1);
        int d = i + 8;
        return switch (fourcc) {
            case "VP8X" -> new Size(1 + u24le(b, d + 4), 1 + u24le(b, d + 7));
            case "VP8 " -> (b[d + 3] & 0xff) == 0x9D && (b[d + 4] & 0xff) == 0x01 && (b[d + 5] & 0xff) == 0x2A
                    ? new Size(u16le(b, d + 6) & 0x3FFF, u16le(b, d + 8) & 0x3FFF) : null;
            case "VP8L" -> {
                if ((b[d] & 0xff) != 0x2F) yield null;
                long bits = (b[d + 1] & 0xffL) | (b[d + 2] & 0xffL) << 8 | (b[d + 3] & 0xffL) << 16 | (b[d + 4] & 0xffL) << 24;
                yield new Size((int) (bits & 0x3FFF) + 1, (int) ((bits >> 14) & 0x3FFF) + 1);
            }
            default -> null;
        };
    }

    private static byte[] webpStrip(byte[] b) {
        ByteArrayOutputStream body = new ByteArrayOutputStream(b.length);
        body.write(b, 8, 4);   // "WEBP"
        int i = 12;
        int vp8x = -1;
        while (i + 8 <= b.length) {
            String fourcc = new String(b, i, 4, StandardCharsets.ISO_8859_1);
            int size = u32le(b, i + 4);
            int full = 8 + size + (size & 1);
            if (size < 0 || i + 8L + size > b.length) return null;
            int take = Math.min(full, b.length - i);
            if (!fourcc.equals("EXIF") && !fourcc.equals("XMP ")) {
                if (fourcc.equals("VP8X")) vp8x = body.size() + 8;   // 표시 바이트 위치 (body 기준)
                body.write(b, i, take);
            }
            i += full;
        }
        byte[] out = new byte[8 + body.size()];
        System.arraycopy("RIFF".getBytes(StandardCharsets.ISO_8859_1), 0, out, 0, 4);
        int riff = body.size();
        out[4] = (byte) riff; out[5] = (byte) (riff >> 8); out[6] = (byte) (riff >> 16); out[7] = (byte) (riff >> 24);
        System.arraycopy(body.toByteArray(), 0, out, 8, body.size());
        if (vp8x >= 0) out[8 + vp8x] &= (byte) ~0x0C;   // EXIF(0x08)·XMP(0x04) 있음 표시 끔
        return out;
    }

    // ── 숫자 읽기
    private static int u16be(byte[] b, int i) { return (b[i] & 0xff) << 8 | (b[i + 1] & 0xff); }
    private static int u32be(byte[] b, int i) { return (b[i] & 0xff) << 24 | (b[i + 1] & 0xff) << 16 | (b[i + 2] & 0xff) << 8 | (b[i + 3] & 0xff); }
    private static int u16le(byte[] b, int i) { return (b[i] & 0xff) | (b[i + 1] & 0xff) << 8; }
    private static int u24le(byte[] b, int i) { return (b[i] & 0xff) | (b[i + 1] & 0xff) << 8 | (b[i + 2] & 0xff) << 16; }
    private static int u32le(byte[] b, int i) { return (b[i] & 0xff) | (b[i + 1] & 0xff) << 8 | (b[i + 2] & 0xff) << 16 | (b[i + 3] & 0xff) << 24; }
}
