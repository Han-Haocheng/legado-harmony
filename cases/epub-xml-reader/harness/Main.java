package me.ag2s.epublib.util.commons.io;

import java.io.ByteArrayInputStream;
import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.IOException;
import java.io.InputStream;
import java.io.Reader;
import java.net.MalformedURLException;
import java.net.URL;
import java.net.URLConnection;
import java.net.URLStreamHandler;
import java.nio.charset.Charset;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.util.ArrayList;
import java.util.List;
import java.util.regex.Matcher;

import javax.xml.parsers.DocumentBuilder;
import javax.xml.parsers.DocumentBuilderFactory;

import org.xml.sax.EntityResolver;
import org.xml.sax.InputSource;

import me.ag2s.epublib.epub.EpubProcessorSupport;

/**
 * epub-xml-reader 的 JVM harness：XmlStreamReader + EpubProcessorSupport（闭包另含 BOM/IO 链 7 文件）。
 * 7 个确定性场景（无时间戳/随机/网络；s7 只在 classes 输出目录写 dtd 资源供 classloader 读取）。
 * android.util.Log 由 manual-extractions 平台替身提供（空实现，不参与断言）。
 */
public class Main {

    private static final StringBuilder OUT = new StringBuilder();
    private static final List<String> ROWS = new ArrayList<>();
    private static String current = null;

    private static void page(String label, String value) {
        ROWS.add(label + "=" + value);
    }

    private static void flush() {
        if (current == null) {
            return;
        }
        if (OUT.length() > 0) {
            OUT.append(',');
        }
        OUT.append("{\"scenario\":\"").append(esc(current)).append("\",\"pages\":[");
        for (int i = 0; i < ROWS.size(); i++) {
            if (i > 0) {
                OUT.append(',');
            }
            OUT.append("{\"text\":\"").append(esc(ROWS.get(i))).append("\"}");
        }
        OUT.append("]}");
        ROWS.clear();
    }

    private static void scenario(String name) {
        flush();
        current = name;
    }

    private static String esc(String s) {
        StringBuilder b = new StringBuilder();
        for (int i = 0; i < s.length(); i++) {
            char c = s.charAt(i);
            switch (c) {
                case '"':
                    b.append("\\\"");
                    break;
                case '\\':
                    b.append("\\\\");
                    break;
                case '\n':
                    b.append("\\n");
                    break;
                case '\r':
                    b.append("\\r");
                    break;
                case '\t':
                    b.append("\\t");
                    break;
                default:
                    if (c < 0x20) {
                        b.append(String.format("\\u%04x", (int) c));
                    } else {
                        b.append(c);
                    }
            }
        }
        return b.toString();
    }

    private static String ex(Throwable t) {
        String m = t.getMessage();
        return t.getClass().getSimpleName() + "|" + (m == null ? "<null>" : m);
    }

    private static String xmlEx(Throwable t) {
        if (t instanceof XmlStreamReaderException) {
            XmlStreamReaderException x = (XmlStreamReaderException) t;
            return t.getClass().getSimpleName() + "|" + t.getMessage() + "|" + x.getBomEncoding() + "|"
                    + x.getXmlGuessEncoding() + "|" + x.getXmlEncoding() + "|" + x.getContentTypeMime() + "|"
                    + x.getContentTypeEncoding();
        }
        return ex(t);
    }

    private static byte[] ascii(String s) {
        return s.getBytes(StandardCharsets.US_ASCII);
    }

    private static byte[] utf8(String s) {
        return s.getBytes(StandardCharsets.UTF_8);
    }

    private static byte[] utf16be(String s) {
        return s.getBytes(StandardCharsets.UTF_16BE);
    }

    private static byte[] utf16le(String s) {
        return s.getBytes(StandardCharsets.UTF_16LE);
    }

    private static byte[] utf32be(String s) {
        return s.getBytes(Charset.forName("UTF-32BE"));
    }

    private static byte[] utf32le(String s) {
        return s.getBytes(Charset.forName("UTF-32LE"));
    }

    private static byte[] cat(byte[]... parts) {
        int total = 0;
        for (int i = 0; i < parts.length; i++) {
            total += parts[i].length;
        }
        byte[] out = new byte[total];
        int pos = 0;
        for (int i = 0; i < parts.length; i++) {
            System.arraycopy(parts[i], 0, out, pos, parts[i].length);
            pos += parts[i].length;
        }
        return out;
    }

    private static String readAllChars(Reader r) throws IOException {
        StringBuilder sb = new StringBuilder();
        char[] buf = new char[16];
        int n;
        while ((n = r.read(buf, 0, buf.length)) != -1) {
            sb.append(buf, 0, n);
        }
        return sb.toString();
    }

    private static String probe(byte[] bytes, boolean lenient) throws IOException {
        XmlStreamReader r = new XmlStreamReader(new ByteArrayInputStream(bytes), lenient);
        String enc = r.getEncoding();
        String def = String.valueOf(r.getDefaultEncoding());
        String text = readAllChars(r);
        r.close();
        return enc + "|" + def + "|" + text;
    }

    private static void rawRow(XmlStreamReader inst, String label, String bomEnc, String guess, String xmlEnc) {
        try {
            page(label, inst.calculateRawEncoding(bomEnc, guess, xmlEnc));
        } catch (Exception e) {
            page(label, xmlEx(e));
        }
    }

    private static void httpRow(XmlStreamReader inst, String label, String ct, String bomEnc, String guess,
                                String xmlEnc, boolean lenient) {
        try {
            page(label, inst.calculateHttpEncoding(ct, bomEnc, guess, xmlEnc, lenient));
        } catch (Exception e) {
            page(label, xmlEx(e));
        }
    }

    private static String matchEncoding(String xml) {
        Matcher m = XmlStreamReader.ENCODING_PATTERN.matcher(xml);
        if (!m.find()) {
            return "<none>";
        }
        return m.group(1);
    }

    private static String ctProbe(byte[] bytes, String ct, boolean lenient, String defEnc) throws IOException {
        XmlStreamReader r;
        if (defEnc == null && lenient) {
            r = new XmlStreamReader(new ByteArrayInputStream(bytes), ct);
        } else if (defEnc == null) {
            r = new XmlStreamReader(new ByteArrayInputStream(bytes), ct, lenient);
        } else {
            r = new XmlStreamReader(new ByteArrayInputStream(bytes), ct, lenient, defEnc);
        }
        String enc = r.getEncoding();
        String def = String.valueOf(r.getDefaultEncoding());
        String text = readAllChars(r);
        r.close();
        return enc + "|" + def + "|" + text;
    }

    static class DocConn extends URLConnection {
        private final String contentType;
        private final byte[] bytes;

        DocConn(URL url, String contentType, byte[] bytes) {
            super(url);
            this.contentType = contentType;
            this.bytes = bytes;
        }

        @Override
        public String getContentType() {
            return contentType;
        }

        @Override
        public InputStream getInputStream() {
            return new ByteArrayInputStream(bytes);
        }

        @Override
        public void connect() {
        }
    }

    private static URL docUrl(final String contentType, final byte[] bytes) throws MalformedURLException {
        return new URL(null, "http://example.invalid/doc", new URLStreamHandler() {
            @Override
            protected URLConnection openConnection(URL u) {
                return new DocConn(u, contentType, bytes);
            }
        });
    }

    private static String readInputSource(InputSource is) throws IOException {
        InputStream in = is.getByteStream();
        ByteArrayOutputStream out = new ByteArrayOutputStream();
        byte[] buf = new byte[64];
        int n;
        while ((n = in.read(buf)) != -1) {
            out.write(buf, 0, n);
        }
        in.close();
        return out.toString("UTF-8");
    }

    public static void main(String[] args) throws Exception {
        s1RawStreamEncodings();
        s2RawCalculateMatrix();
        s3HttpCalculateMatrix();
        s4ContentTypeHelpers();
        s5HttpStreamConstructors();
        s6ReadCloseDefaultEncoding();
        s7EpubProcessorSupport();
        flush();
        System.out.println("[" + OUT + "]");
    }

    private static void s1RawStreamEncodings() throws IOException {
        scenario("s1_raw_stream_encodings");
        String docUtf8 = "<?xml version=\"1.0\" encoding=\"UTF-8\"?><root>h\u00e9</root>";
        String docUtf16 = "<?xml version=\"1.0\" encoding=\"UTF-16BE\"?><root>hi</root>";
        String docUtf16le = "<?xml version=\"1.0\" encoding=\"UTF-16LE\"?><root>hi</root>";
        String docUtf32be = "<?xml version=\"1.0\" encoding=\"UTF-32BE\"?><root>hi</root>";
        String docUtf32le = "<?xml version=\"1.0\" encoding=\"UTF-32LE\"?><root>hi</root>";
        page("utf8_no_bom", probe(utf8(docUtf8), true));
        page("utf8_bom", probe(cat(ByteOrderMark.UTF_8.getBytes(), utf8(docUtf8)), true));
        page("utf16be_bom", probe(cat(ByteOrderMark.UTF_16BE.getBytes(), utf16be(docUtf16)), true));
        page("utf16le_bom", probe(cat(ByteOrderMark.UTF_16LE.getBytes(), utf16le(docUtf16le)), true));
        page("utf32be_bom", probe(cat(ByteOrderMark.UTF_32BE.getBytes(), utf32be(docUtf32be)), true));
        page("utf32le_bom", probe(cat(ByteOrderMark.UTF_32LE.getBytes(), utf32le(docUtf32le)), true));
        page("utf16be_no_bom", probe(utf16be(docUtf16), true));
        page("utf16le_no_bom", probe(utf16le(docUtf16le), true));
        page("utf32be_no_bom", probe(utf32be(docUtf32be), true));
        page("utf32le_no_bom", probe(utf32le(docUtf32le), true));
        byte[] conflict = cat(ByteOrderMark.UTF_8.getBytes(), ascii("<?xml version=\"1.0\" encoding=\"ISO-8859-1\"?><root/>"));
        try {
            page("utf8_bom_prolog_iso_nonlenient", probe(conflict, false));
        } catch (Exception e) {
            page("utf8_bom_prolog_iso_nonlenient", xmlEx(e));
        }
        page("utf8_bom_prolog_iso_lenient", probe(conflict, true));
    }

    private static void s2RawCalculateMatrix() throws IOException {
        scenario("s2_raw_calculate_matrix");
        byte[] plain = ascii("<?xml version=\"1.0\"?><r/>");
        XmlStreamReader inst = new XmlStreamReader(new ByteArrayInputStream(plain));
        XmlStreamReader instDef = new XmlStreamReader(new ByteArrayInputStream(plain), true, "ISO-8859-1");
        rawRow(inst, "null_null_null", null, null, null);
        rawRow(inst, "null_utf8_null", null, "UTF-8", null);
        rawRow(inst, "null_utf8_iso", null, "UTF-8", "ISO-8859-1");
        rawRow(inst, "null_utf16be_utf16", null, "UTF-16BE", "UTF-16");
        rawRow(inst, "null_utf16le_utf16", null, "UTF-16LE", "UTF-16");
        rawRow(inst, "null_utf16be_utf16le", null, "UTF-16BE", "UTF-16LE");
        rawRow(inst, "null_utf16be_null", null, "UTF-16BE", null);
        rawRow(inst, "utf8_utf8_utf8", "UTF-8", "UTF-8", "UTF-8");
        rawRow(inst, "utf8_utf16be_utf8", "UTF-8", "UTF-16BE", "UTF-8");
        rawRow(inst, "utf8_utf8_utf16be", "UTF-8", "UTF-8", "UTF-16BE");
        rawRow(inst, "utf8_null_null", "UTF-8", null, null);
        rawRow(inst, "utf16be_utf16be_utf16", "UTF-16BE", "UTF-16BE", "UTF-16");
        rawRow(inst, "utf16be_utf16le_null", "UTF-16BE", "UTF-16LE", null);
        rawRow(inst, "utf16be_utf16be_iso", "UTF-16BE", "UTF-16BE", "ISO-8859-1");
        rawRow(inst, "utf16be_utf16be_utf16le", "UTF-16BE", "UTF-16BE", "UTF-16LE");
        rawRow(inst, "utf16le_utf16le_utf16le", "UTF-16LE", "UTF-16LE", "UTF-16LE");
        rawRow(inst, "utf32be_utf32be_utf32", "UTF-32BE", "UTF-32BE", "UTF-32");
        rawRow(inst, "utf32le_utf32le_null", "UTF-32LE", "UTF-32LE", null);
        rawRow(inst, "utf32le_utf32le_utf16le", "UTF-32LE", "UTF-32LE", "UTF-16LE");
        rawRow(inst, "utf32be_utf32le_utf32be", "UTF-32BE", "UTF-32LE", "UTF-32BE");
        rawRow(inst, "cp1047_null_null", "CP1047", null, null);
        rawRow(inst, "cp1047_utf8_null", "CP1047", "UTF-8", null);
        rawRow(instDef, "def_null_null_null", null, null, null);
        rawRow(instDef, "def_null_utf16be_null", null, "UTF-16BE", null);
        rawRow(instDef, "def_null_null_utf16be", null, null, "UTF-16BE");
    }

    private static void s3HttpCalculateMatrix() throws IOException {
        scenario("s3_http_calculate_matrix");
        byte[] plain = ascii("<?xml version=\"1.0\"?><r/>");
        XmlStreamReader inst = new XmlStreamReader(new ByteArrayInputStream(plain));
        XmlStreamReader instDef = new XmlStreamReader(new ByteArrayInputStream(plain), true, "ISO-8859-1");
        httpRow(inst, "app_xml_guess_utf8_null_xml", "application/xml", null, "UTF-8", null, false);
        httpRow(inst, "app_xml_all_null", "application/xml", null, null, null, false);
        httpRow(inst, "text_xml_all_null", "text/xml", null, null, null, false);
        httpRow(instDef, "text_xml_def_all_null", "text/xml", null, null, null, false);
        httpRow(instDef, "app_xml_def_all_null", "application/xml", null, null, null, false);
        httpRow(inst, "text_xml_charset_iso", "text/xml; charset=ISO-8859-1", null, null, null, false);
        httpRow(inst, "text_xml_charset_utf8_lower", "text/xml; charset=utf-8", null, null, null, false);
        httpRow(inst, "text_xml_charset_quoted_utf16be", "text/xml; charset='UTF-16BE'", null, null, null, false);
        httpRow(inst, "text_xml_charset_utf16be_bom_le", "text/xml; charset=UTF-16BE", "UTF-16LE", null, null, false);
        httpRow(inst, "text_xml_charset_utf16_bom_le", "text/xml; charset=UTF-16", "UTF-16LE", null, null, false);
        httpRow(inst, "text_xml_charset_utf16_nobom", "text/xml; charset=UTF-16", null, null, null, false);
        httpRow(inst, "text_xml_charset_utf32_nobom", "text/xml; charset=UTF-32", null, null, null, false);
        httpRow(inst, "text_xml_charset_utf32be_nobom", "text/xml; charset=UTF-32BE", null, null, null, false);
        httpRow(inst, "text_xml_charset_utf32le_bom_le", "text/xml; charset=UTF-32LE", "UTF-32LE", null, null, false);
        httpRow(inst, "image_png_nonlenient", "image/png", null, null, null, false);
        httpRow(inst, "image_png_lenient_no_xml", "image/png", null, null, null, true);
        httpRow(inst, "image_png_lenient_with_xml", "image/png", null, null, "ISO-8859-1", true);
        httpRow(inst, "app_xhtml_xml", "application/xhtml+xml", null, "UTF-8", null, false);
        httpRow(inst, "text_xml_external", "text/xml-external-parsed-entity", null, null, null, false);
        httpRow(inst, "text_foo_xml", "text/foo+xml", null, null, null, false);
        httpRow(inst, "app_xml_dtd", "application/xml-dtd", null, null, null, false);
        httpRow(inst, "text_xml_lenient_xml_enc", "text/xml", null, null, "UTF-16LE", true);
        httpRow(inst, "text_xml_charset_utf8_bom_utf8", "text/xml; charset=UTF-8", "UTF-8", "UTF-8", "UTF-8", false);
        httpRow(inst, "app_xml_charset_utf8", "application/xml; charset=UTF-8", null, null, null, false);
        httpRow(inst, "no_ct_nonlenient", null, null, null, null, false);
    }

    private static void s4ContentTypeHelpers() {
        scenario("s4_content_type_helpers");
        String[] cts = {null, "text/xml", " text/xml ; charset=UTF-8", "text/xml; charset='utf-8'",
                "text/xml;charset=utf-8;foo=bar", "application/xml;charset=\"ISO-8859-1\"", "text/html", ""};
        for (int i = 0; i < cts.length; i++) {
            page("ct" + i, String.valueOf(XmlStreamReader.getContentTypeMime(cts[i])) + "|"
                    + String.valueOf(XmlStreamReader.getContentTypeEncoding(cts[i])));
        }
        String[] mimes = {null, "application/xml", "application/xml-dtd", "application/xml-external-parsed-entity",
                "application/foo+xml", "text/xml", "text/xml-external-parsed-entity", "text/foo+xml", "image/png", ""};
        for (int i = 0; i < mimes.length; i++) {
            page("mime" + i, XmlStreamReader.isAppXml(mimes[i]) + "|" + XmlStreamReader.isTextXml(mimes[i]));
        }
        page("pat_double", matchEncoding("<?xml version=\"1.0\" encoding=\"UTF-8\"?>"));
        page("pat_single", matchEncoding("<?xml version='1.0' encoding='iso-8859-1'?>"));
        page("pat_spaces", matchEncoding("<?xml encoding = \"X\" ?>"));
        page("pat_none", matchEncoding("<?xml version=\"1.0\"?>"));
        page("pat_multiline", matchEncoding("<?xml version=\"1.0\"\n encoding=\"UTF-16\"?>"));
    }

    private static void s5HttpStreamConstructors() throws IOException {
        scenario("s5_http_stream_constructors");
        byte[] plainDoc = ascii("<?xml version=\"1.0\"?><root>hi</root>");
        byte[] noEncDoc = "<?xml version=\"1.0\"?><root>hi</root>".getBytes(StandardCharsets.UTF_8);
        page("ct_app_xml", ctProbe(plainDoc, "application/xml", true, null));
        page("ct_text_xml", ctProbe(plainDoc, "text/xml", true, null));
        page("ct_text_xml_charset_iso", ctProbe(plainDoc, "text/xml; charset=ISO-8859-1", true, null));
        page("ct_text_html_lenient", ctProbe(plainDoc, "text/html", true, null));
        page("ct_image_png_lenient", ctProbe(plainDoc, "image/png", true, null));
        page("ct_app_xhtml", ctProbe(plainDoc, "application/xhtml+xml", true, null));
        page("ct_app_xml_nonlenient_def", ctProbe(plainDoc, "application/xml", false, "ISO-8859-1"));
        page("ct_app_xml_nonlenient_nodef", ctProbe(plainDoc, "application/xml", false, null));
        page("ct_text_xml_utf16be", ctProbe(utf16be("<?xml version=\"1.0\"?><root>hi</root>"), "text/xml; charset=UTF-16BE", false, null));
        try {
            page("ct_image_png_nonlenient", ctProbe(plainDoc, "image/png", false, null));
        } catch (Exception e) {
            page("ct_image_png_nonlenient", xmlEx(e));
        }
        try {
            page("ct_text_html_nonlenient", ctProbe(plainDoc, "text/html", false, null));
        } catch (Exception e) {
            page("ct_text_html_nonlenient", xmlEx(e));
        }
        try {
            page("ct_text_xml_utf16_nobom_nonlenient", ctProbe(plainDoc, "text/xml; charset=UTF-16", false, null));
        } catch (Exception e) {
            page("ct_text_xml_utf16_nobom_nonlenient", xmlEx(e));
        }
        URL docUrl = new URL("http://example.invalid/doc");
        DocConn c1 = new DocConn(docUrl, null, plainDoc);
        XmlStreamReader r1 = new XmlStreamReader(c1, null);
        page("conn_no_ct", r1.getEncoding() + "|" + String.valueOf(r1.getDefaultEncoding()) + "|" + readAllChars(r1));
        DocConn c2 = new DocConn(docUrl, "text/xml; charset=UTF-8", plainDoc);
        XmlStreamReader r2 = new XmlStreamReader(c2, null);
        page("conn_ct", r2.getEncoding() + "|" + String.valueOf(r2.getDefaultEncoding()) + "|" + readAllChars(r2));
        DocConn c3 = new DocConn(docUrl, null, plainDoc);
        XmlStreamReader r3 = new XmlStreamReader(c3, "ISO-8859-1");
        page("conn_no_ct_def", r3.getEncoding() + "|" + String.valueOf(r3.getDefaultEncoding()) + "|" + readAllChars(r3));
        URL url = docUrl("text/xml; charset=UTF-8", plainDoc);
        XmlStreamReader r4 = new XmlStreamReader(url);
        page("url_ct", r4.getEncoding() + "|" + String.valueOf(r4.getDefaultEncoding()) + "|" + readAllChars(r4));
    }

    private static void s6ReadCloseDefaultEncoding() throws IOException {
        scenario("s6_read_close_default_encoding");
        byte[] docWithEnc = ascii("<?xml version=\"1.0\" encoding=\"UTF-8\"?><root>hi</root>");
        XmlStreamReader r = new XmlStreamReader(new ByteArrayInputStream(docWithEnc), "application/xml", true, "ISO-8859-1");
        page("default_encoding", String.valueOf(r.getDefaultEncoding()));
        page("encoding", r.getEncoding());
        StringBuilder sb = new StringBuilder();
        char[] buf = new char[3];
        int n;
        while ((n = r.read(buf, 1, 2)) != -1) {
            sb.append(buf, 1, n);
        }
        page("read_chunks", sb.toString());
        r.close();
        page("closed", "ok");
        XmlStreamReader r2 = new XmlStreamReader(new ByteArrayInputStream(docWithEnc), false, "ISO-8859-1");
        page("raw_default_encoding", String.valueOf(r2.getDefaultEncoding()) + "|" + r2.getEncoding());
        try {
            page("zero_len_read", String.valueOf(r2.read(new char[4], 0, 0)));
        } catch (Exception e) {
            page("zero_len_read", ex(e));
        }
        page("first_char_read", String.valueOf(r2.read()));
        r2.close();
    }

    private static void s7EpubProcessorSupport() throws Exception {
        scenario("s7_epub_processor_support");
        EpubProcessorSupport sup = new EpubProcessorSupport();
        DocumentBuilderFactory f1 = sup.getDocumentBuilderFactory();
        page("factory", (f1 != null) + "|" + f1.isNamespaceAware() + "|" + f1.isValidating() + "|"
                + (f1 == sup.getDocumentBuilderFactory()));
        File root = new File(Main.class.getProtectionDomain().getCodeSource().getLocation().toURI());
        File dtdDir = new File(root, "dtd/example.invalid/dtd");
        dtdDir.mkdirs();
        Files.write(new File(dtdDir, "foo.dtd").toPath(), "<!ELEMENT root ANY>".getBytes(StandardCharsets.UTF_8));
        Files.write(new File(dtdDir, "bar.dtd").toPath(), "[BAR]".getBytes(StandardCharsets.UTF_8));
        DocumentBuilder db = EpubProcessorSupport.createDocumentBuilder();
        page("builder", (db != null) + "");
        EntityResolver er1 = EpubProcessorSupport.getEntityResolver();
        EntityResolver er2 = EpubProcessorSupport.getEntityResolver();
        page("resolver_new_each", (er1 != er2) + "|" + (er1 != null));
        EntityResolver er = EpubProcessorSupport.getEntityResolver();
        InputSource is1 = er.resolveEntity(null, "http://example.invalid/dtd/foo.dtd");
        page("resolve_http", readInputSource(is1));
        InputSource is2 = er.resolveEntity(null, "sub/bar.dtd");
        page("resolve_relative", readInputSource(is2));
        try {
            er.resolveEntity(null, "sub/missing.dtd");
            page("resolve_missing", "no-exception");
        } catch (Exception e) {
            page("resolve_missing", ex(e));
        }
        try {
            db.parse(new InputSource(new java.io.StringReader("<!DOCTYPE root SYSTEM \"http://example.invalid/dtd/foo.dtd\"><root/>")));
            page("builder_parse", "ok");
        } catch (Exception e) {
            page("builder_parse", ex(e));
        }
    }
}
