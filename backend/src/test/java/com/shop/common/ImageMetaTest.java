package com.shop.common;

import org.junit.jupiter.api.Test;

import javax.imageio.ImageIO;
import java.awt.image.BufferedImage;
import java.io.ByteArrayInputStream;
import java.io.ByteArrayOutputStream;
import java.nio.charset.StandardCharsets;
import java.util.zip.CRC32;

import static org.assertj.core.api.Assertions.assertThat;

/** 사진 머리 읽기: 크기 · 메타데이터(위치정보) 빼기. 뺀 뒤에도 그림으로 읽혀야 함 */
class ImageMetaTest {

    private static final byte[] SECRET = "GPS-SECRET-37.5665".getBytes(StandardCharsets.ISO_8859_1);

    private static byte[] encode(String format, int w, int h) throws Exception {
        BufferedImage img = new BufferedImage(w, h, BufferedImage.TYPE_INT_RGB);
        img.setRGB(0, 0, 0xff0000);
        ByteArrayOutputStream out = new ByteArrayOutputStream();
        ImageIO.write(img, format, out);
        return out.toByteArray();
    }

    private static byte[] concat(byte[]... parts) {
        ByteArrayOutputStream out = new ByteArrayOutputStream();
        for (byte[] p : parts) out.writeBytes(p);
        return out.toByteArray();
    }

    private static boolean contains(byte[] hay, byte[] needle) {
        outer:
        for (int i = 0; i + needle.length <= hay.length; i++) {
            for (int j = 0; j < needle.length; j++) if (hay[i + j] != needle[j]) continue outer;
            return true;
        }
        return false;
    }

    private static BufferedImage read(byte[] b) throws Exception {
        return ImageIO.read(new ByteArrayInputStream(b));
    }

    @Test
    void jpegSizeAndExifRemoved() throws Exception {
        byte[] jpg = encode("jpg", 40, 30);
        byte[] payload = concat("Exif\0\0".getBytes(StandardCharsets.ISO_8859_1), SECRET);
        byte[] app1 = concat(new byte[]{(byte) 0xFF, (byte) 0xE1, 0, (byte) (payload.length + 2)}, payload);
        byte[] com = concat(new byte[]{(byte) 0xFF, (byte) 0xFE, 0, (byte) (SECRET.length + 2)}, SECRET);
        byte[] withMeta = concat(new byte[]{jpg[0], jpg[1]}, app1, com, java.util.Arrays.copyOfRange(jpg, 2, jpg.length));

        assertThat(ImageMeta.size(withMeta, "jpg")).isEqualTo(new ImageMeta.Size(40, 30));
        byte[] clean = ImageMeta.strip(withMeta, "jpg");
        assertThat(contains(clean, SECRET)).isFalse();
        assertThat(clean).isEqualTo(jpg);   // 그림 데이터는 그대로 (넣은 덩어리만 빠짐)
        assertThat(read(clean).getWidth()).isEqualTo(40);
    }

    @Test
    void jpegWithoutFrameIsBroken() {
        byte[] headerOnly = {(byte) 0xFF, (byte) 0xD8, (byte) 0xFF, (byte) 0xE0, 0, 16, 'J', 'F', 'I', 'F', 0, 1, 1, 0, 0, 1, 0, 1, 0, 0};
        assertThat(ImageMeta.size(headerOnly, "jpg")).isNull();
    }

    private static byte[] pngChunk(String type, byte[] data) {
        byte[] t = type.getBytes(StandardCharsets.ISO_8859_1);
        CRC32 crc = new CRC32();
        crc.update(t);
        crc.update(data);
        int len = data.length;
        long c = crc.getValue();
        return concat(new byte[]{(byte) (len >> 24), (byte) (len >> 16), (byte) (len >> 8), (byte) len}, t, data,
                new byte[]{(byte) (c >> 24), (byte) (c >> 16), (byte) (c >> 8), (byte) c});
    }

    @Test
    void pngSizeAndTextRemoved() throws Exception {
        byte[] png = encode("png", 12, 7);
        int afterIhdr = 8 + 25;   // 서명 8 + IHDR(4+4+13+4)
        byte[] withMeta = concat(java.util.Arrays.copyOfRange(png, 0, afterIhdr),
                pngChunk("tEXt", concat("Comment\0".getBytes(StandardCharsets.ISO_8859_1), SECRET)),
                pngChunk("eXIf", SECRET),
                java.util.Arrays.copyOfRange(png, afterIhdr, png.length));

        assertThat(ImageMeta.size(withMeta, "png")).isEqualTo(new ImageMeta.Size(12, 7));
        byte[] clean = ImageMeta.strip(withMeta, "png");
        assertThat(contains(clean, SECRET)).isFalse();
        assertThat(clean).isEqualTo(png);
        assertThat(read(clean).getHeight()).isEqualTo(7);
    }

    @Test
    void pngHugeHeader() {
        byte[] ihdr = {0, 0, 0x23, 0x28, 0, 0, 0x23, 0x28, 8, 6, 0, 0, 0};   // 9000 × 9000
        byte[] fake = concat(new byte[]{(byte) 0x89, 'P', 'N', 'G', 0x0D, 0x0A, 0x1A, 0x0A}, pngChunk("IHDR", ihdr), pngChunk("IEND", new byte[0]));
        assertThat(ImageMeta.size(fake, "png")).isEqualTo(new ImageMeta.Size(9000, 9000));
    }

    private static byte[] riffChunk(String fourcc, byte[] data) {
        int n = data.length;
        byte[] pad = (n & 1) == 1 ? new byte[1] : new byte[0];
        return concat(fourcc.getBytes(StandardCharsets.ISO_8859_1), new byte[]{(byte) n, (byte) (n >> 8), (byte) (n >> 16), (byte) (n >> 24)}, data, pad);
    }

    private static byte[] riff(byte[]... chunks) {
        byte[] body = concat(concat("WEBP".getBytes(StandardCharsets.ISO_8859_1)), concat(chunks));
        int n = body.length;
        return concat("RIFF".getBytes(StandardCharsets.ISO_8859_1), new byte[]{(byte) n, (byte) (n >> 8), (byte) (n >> 16), (byte) (n >> 24)}, body);
    }

    @Test
    void webpVp8xExifRemoved() {
        // VP8X: 표시(EXIF 0x08) + 가로-1, 세로-1 (24비트) → 300 × 200
        byte[] vp8x = {0x08, 0, 0, 0, (byte) 299, 1, 0, (byte) 199, 0, 0};
        byte[] vp8l = {0x2F, 0, 0, 0, 0};   // 그림 덩어리 자리 (크기는 VP8X를 씀)
        byte[] withMeta = riff(riffChunk("VP8X", vp8x), riffChunk("VP8L", vp8l), riffChunk("EXIF", SECRET));

        assertThat(ImageMeta.size(withMeta, "webp")).isEqualTo(new ImageMeta.Size(300, 200));
        byte[] clean = ImageMeta.strip(withMeta, "webp");
        assertThat(contains(clean, SECRET)).isFalse();
        assertThat(clean[20] & 0x08).isZero();   // EXIF 있음 표시 꺼짐
        byte[] expected = riff(riffChunk("VP8X", new byte[]{0, 0, 0, 0, (byte) 299, 1, 0, (byte) 199, 0, 0}), riffChunk("VP8L", vp8l));
        assertThat(clean).isEqualTo(expected);   // RIFF 길이도 다시 계산
    }

    @Test
    void webpLossySize() {
        // VP8: 프레임 태그 3바이트 + 9D 01 2A + 가로·세로 14비트
        byte[] vp8 = {0, 0, 0, (byte) 0x9D, 0x01, 0x2A, (byte) 640, (byte) (640 >> 8), (byte) 480, (byte) (480 >> 8)};
        assertThat(ImageMeta.size(riff(riffChunk("VP8 ", vp8)), "webp")).isEqualTo(new ImageMeta.Size(640, 480));
    }
}
