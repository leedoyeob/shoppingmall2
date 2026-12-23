package com.shop.common;

import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.web.multipart.MultipartFile;

import java.io.IOException;
import java.io.InputStream;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.Arrays;
import java.util.UUID;
import java.util.regex.Pattern;

/**
 * 올린 사진 파일 한 폴더 (후기·상품이 따로 하나씩). 이름은 서버가 정함(UUID) — 올린 파일 이름·경로를 쓰지 않음.
 * 종류는 파일 앞부분(매직 바이트)으로 JPEG·PNG·WEBP만. 해상도 제한·메타데이터(GPS 등) 제거 뒤 저장 (ImageMeta). 주소는 urlPrefix + 이름.
 */
public class ImageStore {

    /** 가로·세로 최대 픽셀 · 전체 최대 화소 (휴대폰 사진 4000×3000 = 12M 넉넉히 들어감) */
    static final int MAX_SIDE = 8000;
    static final long MAX_PIXELS = 40_000_000L;

    private static final Pattern NAME = Pattern.compile("[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\\.(jpg|png|webp)");

    private final Path dir;
    private final long maxBytes;
    private final String urlPrefix;
    private final String errorCode;
    private final VirusScanner scanner;

    public ImageStore(Path dir, long maxBytes, String urlPrefix, String errorCode, VirusScanner scanner) throws IOException {
        this.dir = dir.toAbsolutePath().normalize();
        this.maxBytes = maxBytes;
        this.urlPrefix = urlPrefix;
        this.errorCode = errorCode;
        this.scanner = scanner;
        Files.createDirectories(this.dir);
    }

    public String urlPrefix() {
        return urlPrefix;
    }

    /** 저장하고 파일 이름을 돌려줌 */
    public String save(MultipartFile file) {
        if (file == null || file.isEmpty()) throw bad("사진 파일을 골라 주세요.");
        if (file.getSize() > maxBytes) throw bad("사진은 한 장에 " + (maxBytes / 1024 / 1024) + "MB까지 올릴 수 있습니다.");
        byte[] bytes;
        try (InputStream in = file.getInputStream()) {
            bytes = in.readNBytes((int) maxBytes + 1);
        } catch (IOException e) {
            throw bad("사진을 읽지 못했습니다.");
        }
        if (bytes.length > maxBytes) throw bad("사진은 한 장에 " + (maxBytes / 1024 / 1024) + "MB까지 올릴 수 있습니다.");
        String ext = kind(bytes);
        if (ext == null) throw bad("JPG·PNG·WEBP 사진만 올릴 수 있습니다.");
        // 해상도: 머리만 읽어 확인 (작은 파일이 풀면 수억 화소인 압축 폭탄 막기)
        ImageMeta.Size size = ImageMeta.size(bytes, ext);
        if (size == null || size.width() < 1 || size.height() < 1) throw bad("사진 파일이 깨졌습니다. 다른 사진을 올려 주세요.");
        if (size.width() > MAX_SIDE || size.height() > MAX_SIDE || (long) size.width() * size.height() > MAX_PIXELS)
            throw bad("사진이 너무 큽니다. 가로·세로 " + MAX_SIDE + "픽셀 이하로 줄여 올려 주세요.");
        scanner.check(bytes);   // 악성코드 (검사기를 켠 서버만)
        // 위치(GPS)·기기 정보 같은 메타데이터를 빼고 저장 (그림은 그대로)
        byte[] clean = ImageMeta.strip(bytes, ext);
        if (clean == null) throw bad("사진 파일이 깨졌습니다. 다른 사진을 올려 주세요.");
        String name = UUID.randomUUID() + "." + ext;
        try {
            Files.write(dir.resolve(name), clean, java.nio.file.StandardOpenOption.CREATE_NEW);
        } catch (IOException e) {
            throw new AppException(HttpStatus.INTERNAL_SERVER_ERROR, "UPLOAD_FAILED", "사진을 저장하지 못했습니다. 다시 올려 주세요.");
        }
        return name;
    }

    /** 이 폴더에 있는 파일의 주소인지 (이름 모양 + 파일 있음) → 이름, 아니면 null */
    public String nameOf(String url) {
        if (url == null || !url.startsWith(urlPrefix)) return null;
        String name = url.substring(urlPrefix.length());
        return file(name) == null ? null : name;
    }

    /** 파일 경로 (보여 주기용). 이름 모양이 아니거나 없으면 null */
    public Path file(String name) {
        if (name == null || !NAME.matcher(name).matches()) return null;
        Path p = dir.resolve(name);
        return Files.isRegularFile(p) ? p : null;
    }

    /** 주소의 파일을 지움 (이 폴더 파일이 아니거나 실패해도 넘어감) */
    public void remove(String url) {
        Path p = file(nameOf(url));
        if (p == null) return;
        try {
            Files.deleteIfExists(p);
        } catch (IOException ignored) {
            // 남은 파일은 나중에 정리
        }
    }

    public static MediaType mediaType(String name) {
        return name.endsWith(".png") ? MediaType.IMAGE_PNG : name.endsWith(".webp") ? MediaType.parseMediaType("image/webp") : MediaType.IMAGE_JPEG;
    }

    private static String kind(byte[] b) {
        if (b.length >= 3 && (b[0] & 0xff) == 0xFF && (b[1] & 0xff) == 0xD8 && (b[2] & 0xff) == 0xFF) return "jpg";
        if (b.length >= 8 && Arrays.equals(Arrays.copyOf(b, 8), new byte[]{(byte) 0x89, 'P', 'N', 'G', 0x0D, 0x0A, 0x1A, 0x0A})) return "png";
        if (b.length >= 12 && b[0] == 'R' && b[1] == 'I' && b[2] == 'F' && b[3] == 'F' && b[8] == 'W' && b[9] == 'E' && b[10] == 'B' && b[11] == 'P') return "webp";
        return null;
    }

    private AppException bad(String msg) {
        return new AppException(HttpStatus.BAD_REQUEST, errorCode, msg);
    }
}
