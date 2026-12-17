package shop.member;

import java.io.IOException;
import java.io.InputStream;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.List;
import java.util.UUID;
import java.util.regex.Pattern;

import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Component;
import org.springframework.web.multipart.MultipartFile;

import shop.ShopException;

/**
 * 후기 사진 파일. 관리자 화면(React) 백엔드와 같은 폴더(shop.upload-dir/reviews)·같은 이름 규칙(UUID.jpg|png|webp)·같은 주소(/api/files/reviews/이름)
 * → 어느 쪽에서 올려도 양쪽 화면에 보임. 종류는 파일 앞부분(매직 바이트)으로 JPG·PNG·WEBP만, 한 장 5MB까지.
 */
@Component
public class ReviewPhotos {
    public static final String URL_PREFIX = "/api/files/reviews/";
    private static final Pattern NAME = Pattern.compile("[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\\.(jpg|png|webp)");
    private static final long MAX_BYTES = 5L * 1024 * 1024;
    private final Path dir;

    public ReviewPhotos(@Value("${shop.upload-dir}") String uploadDir) throws IOException {
        this.dir = Path.of(uploadDir, "reviews").toAbsolutePath().normalize();
        Files.createDirectories(dir);
    }

    /** 빈 칸은 건너뜀. 하나라도 잘못되면 이번에 저장한 것을 지우고 오류 */
    public List<String> saveAll(List<MultipartFile> files, int max) {
        List<MultipartFile> real = files == null ? List.of() : files.stream().filter(f -> f != null && !f.isEmpty()).toList();
        if (real.size() > Math.max(0, max)) throw new ShopException("사진은 모두 3장까지 붙일 수 있어요");
        List<String> saved = new ArrayList<>();
        try {
            for (MultipartFile f : real) saved.add(URL_PREFIX + save(f));
        } catch (RuntimeException e) {
            removeAll(saved);
            throw e;
        }
        return saved;
    }

    private String save(MultipartFile f) {
        if (f.getSize() > MAX_BYTES) throw new ShopException("사진은 한 장에 5MB까지 올릴 수 있어요");
        String ext;
        try (InputStream in = f.getInputStream()) {
            ext = kind(in.readNBytes(12));
        } catch (IOException e) {
            throw new ShopException("사진을 읽지 못했어요");
        }
        if (ext == null) throw new ShopException("JPG·PNG·WEBP 사진만 올릴 수 있어요");
        String name = UUID.randomUUID() + "." + ext;
        try (InputStream in = f.getInputStream()) {
            Files.copy(in, dir.resolve(name));
        } catch (IOException e) {
            throw new ShopException("사진을 저장하지 못했어요. 다시 올려 주세요");
        }
        return name;
    }

    /** 보여 주기용 파일 (이름 모양이 아니거나 없으면 null) */
    public Path file(String name) {
        if (name == null || !NAME.matcher(name).matches()) return null;
        Path p = dir.resolve(name);
        return Files.isRegularFile(p) ? p : null;
    }

    /** 지우기 (실패해도 넘어감) */
    public void removeAll(List<String> urls) {
        for (String u : urls) {
            if (u == null || !u.startsWith(URL_PREFIX)) continue;
            Path p = file(u.substring(URL_PREFIX.length()));
            try {
                if (p != null) Files.deleteIfExists(p);
            } catch (IOException ignored) {
                // 남은 파일은 나중에 정리
            }
        }
    }

    private static String kind(byte[] b) {
        if (b.length >= 3 && (b[0] & 0xff) == 0xFF && (b[1] & 0xff) == 0xD8 && (b[2] & 0xff) == 0xFF) return "jpg";
        if (b.length >= 8 && Arrays.equals(Arrays.copyOf(b, 8), new byte[]{(byte) 0x89, 'P', 'N', 'G', 0x0D, 0x0A, 0x1A, 0x0A})) return "png";
        if (b.length >= 12 && b[0] == 'R' && b[1] == 'I' && b[2] == 'F' && b[3] == 'F' && b[8] == 'W' && b[9] == 'E' && b[10] == 'B' && b[11] == 'P') return "webp";
        return null;
    }
}
