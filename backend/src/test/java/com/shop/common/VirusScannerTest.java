package com.shop.common;

import org.junit.jupiter.api.Test;

import java.io.ByteArrayOutputStream;
import java.io.DataInputStream;
import java.net.ServerSocket;
import java.net.Socket;
import java.nio.charset.StandardCharsets;
import java.util.concurrent.CompletableFuture;

import static org.junit.jupiter.api.Assertions.*;

/** clamd 흉내 서버로: 보낸 바이트가 그대로 가는지, 답에 따라 통과·거절·막음 */
class VirusScannerTest {

    private static byte[] scan(byte[] data, String answer) throws Exception {
        try (ServerSocket server = new ServerSocket(0)) {
            CompletableFuture<byte[]> got = CompletableFuture.supplyAsync(() -> {
                try (Socket s = server.accept()) {
                    DataInputStream in = new DataInputStream(s.getInputStream());
                    assertEquals("zINSTREAM\0", new String(in.readNBytes(10), StandardCharsets.US_ASCII));
                    ByteArrayOutputStream all = new ByteArrayOutputStream();
                    for (int n = in.readInt(); n > 0; n = in.readInt()) all.write(in.readNBytes(n));
                    s.getOutputStream().write((answer + "\0").getBytes(StandardCharsets.UTF_8));
                    return all.toByteArray();
                } catch (java.io.IOException e) {
                    throw new java.io.UncheckedIOException(e);
                }
            });
            new VirusScanner("localhost", server.getLocalPort(), 3000).check(data);
            return got.get();
        }
    }

    @Test
    void cleanPassesWithSameBytes() throws Exception {
        byte[] data = new byte[150_000];
        new java.util.Random(1).nextBytes(data);
        assertArrayEquals(data, scan(data, "stream: OK"));
    }

    @Test
    void infectedAndUnknownAnswersStop() {
        assertEquals("UPLOAD_INFECTED", assertThrows(AppException.class, () -> scan(new byte[10], "stream: Eicar-Test-Signature FOUND")).code());
        assertEquals("UPLOAD_SCAN_UNAVAILABLE", assertThrows(AppException.class, () -> scan(new byte[10], "INSTREAM size limit exceeded. ERROR")).code());
        assertEquals("UPLOAD_SCAN_UNAVAILABLE", assertThrows(AppException.class, () -> scan(new byte[10], "")).code());
    }

    @Test
    void scannerDownStopsUploadButOffSkips() throws Exception {
        int port;
        try (ServerSocket s = new ServerSocket(0)) {
            port = s.getLocalPort();
        }
        assertEquals("UPLOAD_SCAN_UNAVAILABLE", assertThrows(AppException.class, () -> new VirusScanner("localhost", port, 1000).check(new byte[1])).code());
        new VirusScanner("", port, 1000).check(new byte[1]);
    }
}
