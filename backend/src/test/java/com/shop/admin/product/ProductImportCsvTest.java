package com.shop.admin.product;

import org.junit.jupiter.api.Test;

import java.nio.charset.Charset;
import java.nio.charset.StandardCharsets;
import java.util.List;

import static org.junit.jupiter.api.Assertions.assertEquals;

class ProductImportCsvTest {

    @Test
    void quotedCommasNewlinesAndDoubledQuotes() {
        var rows = ProductImportService.Csv.parse("a,b,c\r\n1,\"x, y\",\"say \"\"hi\"\"\nnext\"\n,,\n");
        assertEquals(List.of("a", "b", "c"), rows.get(0));
        assertEquals(List.of("1", "x, y", "say \"hi\"\nnext"), rows.get(1));
        assertEquals(List.of("", "", ""), rows.get(2));
        assertEquals(3, rows.size());
    }

    @Test
    void lastLineWithoutNewline() {
        assertEquals(List.of(List.of("a", "b")), ProductImportService.Csv.parse("a,b"));
    }

    @Test
    void decodesUtf8WithBomAndExcelKorean() {
        byte[] bom = {(byte) 0xEF, (byte) 0xBB, (byte) 0xBF};
        byte[] body = "상품코드,색상".getBytes(StandardCharsets.UTF_8);
        byte[] withBom = new byte[bom.length + body.length];
        System.arraycopy(bom, 0, withBom, 0, 3);
        System.arraycopy(body, 0, withBom, 3, body.length);
        assertEquals("상품코드,색상", ProductImportService.decode(withBom));
        assertEquals("상품코드,색상", ProductImportService.decode("상품코드,색상".getBytes(Charset.forName("MS949"))));
    }
}
