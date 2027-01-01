package me.ag2s.epublib.util;

import java.io.ByteArrayInputStream;
import java.io.ByteArrayOutputStream;
import java.io.Closeable;
import java.io.IOException;
import java.io.InputStream;
import java.io.Reader;
import java.io.StringReader;
import java.io.StringWriter;
import java.net.HttpURLConnection;
import java.net.MalformedURLException;
import java.net.URL;
import java.net.URLConnection;
import java.nio.ByteBuffer;
import java.nio.CharBuffer;
import java.nio.channels.Channels;
import java.nio.channels.ReadableByteChannel;
import java.nio.charset.Charset;
import java.util.ArrayList;
import java.util.List;

import me.ag2s.epublib.util.commons.io.IOConsumer;
import me.ag2s.epublib.util.commons.io.XmlStreamReaderException;

/**
 * epub-io-util 的 JVM harness：IOUtil / IOConsumer / XmlStreamReaderException 3 文件读面。
 * 8 个确定性场景（无时间戳/随机/绝对路径/网络），输出 [{scenario, pages:[{text}]}] JSON。
 * Main 放在 me.ag2s.epublib.util 包内，以便直接调用 IOUtil.protected static calcNewNrReadSize。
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

    private static String hex(byte[] values) {
        StringBuilder b = new StringBuilder();
        for (int i = 0; i < values.length; i++) {
            b.append(String.format("%02x", values[i] & 0xFF));
        }
        return b.toString();
    }

    private static String signed(byte[] values) {
        StringBuilder b = new StringBuilder("[");
        for (int i = 0; i < values.length; i++) {
            if (i > 0) {
                b.append(',');
            }
            b.append((int) values[i]);
        }
        return b.append(']').toString();
    }

    private static long sumUnsigned(byte[] values) {
        long sum = 0;
        for (int i = 0; i < values.length; i++) {
            sum += values[i] & 0xFF;
        }
        return sum;
    }

    /** 异常名 | message（null 打印 <null>），message 取 getMessage 避免本地化差异。 */
    private static String ex(Throwable t) {
        String m = t.getMessage();
        return t.getClass().getSimpleName() + "|" + (m == null ? "<null>" : m);
    }

    static class PlainConn extends URLConnection {
        PlainConn() throws MalformedURLException {
            super(new URL("http://example.invalid/plain"));
        }

        @Override
        public void connect() {
        }
    }

    static class ThrowingInputStream extends InputStream {
        @Override
        public int read() {
            return 65;
        }

        @Override
        public int read(byte[] b, int off, int len) throws IOException {
            throw new IOException("boom");
        }
    }

    static class FakeHttp extends HttpURLConnection {
        boolean disconnected;

        FakeHttp() throws MalformedURLException {
            super(new URL("http://example.invalid/http"));
        }

        @Override
        public void disconnect() {
            disconnected = true;
        }

        @Override
        public boolean usingProxy() {
            return false;
        }

        @Override
        public void connect() {
        }
    }

    public static void main(String[] args) throws Exception {
        s1ToByteArray();
        s2CopyStreams();
        s3CopyChars();
        s4SkipLength();
        s5Close();
        s6CalcNewNrReadSize();
        s7IoConsumer();
        s8XmlStreamReaderException();
        s9Stream2String();
        flush();
        System.out.println("[" + OUT + "]");
    }

    private static void s1ToByteArray() throws IOException {
        scenario("s1_to_byte_array");
        page("reader_utf8", hex(IOUtil.toByteArray(new StringReader("h\u00e9llo"), "UTF-8")));
        page("reader_utf16be", hex(IOUtil.toByteArray(new StringReader("A\u4e2d"), "UTF-16BE")));
        page("reader_utf16le", hex(IOUtil.toByteArray(new StringReader("AB"), "UTF-16LE")));
        page("reader_ascii", hex(IOUtil.toByteArray(new StringReader("AB"), "US-ASCII")));
        page("reader_ascii_nonascii", hex(IOUtil.toByteArray(new StringReader("\u00e9"), "US-ASCII")));
        byte[] body = {0, 1, -1, 127, -128, 65};
        page("stream", signed(IOUtil.toByteArray(new ByteArrayInputStream(body))));
        page("stream_size0", signed(IOUtil.toByteArray(new ByteArrayInputStream(body), 0)));
        page("stream_size16", signed(IOUtil.toByteArray(new ByteArrayInputStream(body), 16)));
        page("stream_size_neg5", signed(IOUtil.toByteArray(new ByteArrayInputStream(body), -5)));
        page("stream_empty", signed(IOUtil.toByteArray(new ByteArrayInputStream(new byte[0]))));
    }

    private static void s2CopyStreams() throws IOException {
        scenario("s2_copy_streams");
        byte[] body = new byte[10000];
        for (int i = 0; i < body.length; i++) {
            body[i] = (byte) (i % 251);
        }
        ByteArrayOutputStream out = new ByteArrayOutputStream();
        IOUtil.copy(new ByteArrayInputStream(body), out);
        page("copy_default", out.size() + "|" + sumUnsigned(out.toByteArray()));
        out = new ByteArrayOutputStream();
        long n = IOUtil.copy(new ByteArrayInputStream(body), out, 4);
        page("copy_buf4", n + "|" + out.size() + "|" + sumUnsigned(out.toByteArray()));
        out = new ByteArrayOutputStream();
        n = IOUtil.copy(new ByteArrayInputStream(new byte[0]), out, 0);
        page("copy_buf0_empty", n + "|" + out.size());
        out = new ByteArrayOutputStream();
        n = IOUtil.copyLarge(new ByteArrayInputStream(body), out);
        page("copyLarge_default", n + "|" + out.size());
        out = new ByteArrayOutputStream();
        n = IOUtil.copyLarge(new ByteArrayInputStream(body), out, new byte[7]);
        page("copyLarge_buf7", n + "|" + out.size());
        out = new ByteArrayOutputStream();
        n = IOUtil.copyLarge(new ByteArrayInputStream(body), out, 3, 5);
        page("copyLarge_off3_len5", n + "|" + out.size() + "|" + hex(out.toByteArray()));
        out = new ByteArrayOutputStream();
        n = IOUtil.copyLarge(new ByteArrayInputStream(body), out, 3, -1);
        page("copyLarge_off3_lenAll", n + "|" + out.size());
        out = new ByteArrayOutputStream();
        n = IOUtil.copyLarge(new ByteArrayInputStream(body), out, 0, 0);
        page("copyLarge_len0", n + "|" + out.size());
        out = new ByteArrayOutputStream();
        n = IOUtil.copyLarge(new ByteArrayInputStream(body), out, 5, 5, new byte[3]);
        page("copyLarge_buf3_len5", n + "|" + out.size());
        out = new ByteArrayOutputStream();
        n = IOUtil.copyLarge(null, out, new byte[8]);
        page("copyLarge_nullInput", n + "|" + out.size());
        out = new ByteArrayOutputStream();
        try {
            IOUtil.copyLarge(new ByteArrayInputStream(body), out, 10001, 5);
            page("copyLarge_skipPastEof", "no-exception");
        } catch (Exception e) {
            page("copyLarge_skipPastEof", ex(e));
        }
        out = new ByteArrayOutputStream();
        n = IOUtil.copyLarge(new ByteArrayInputStream(body), out, 9995, 100);
        page("copyLarge_skip9995_len100", n + "|" + out.size());
    }

    private static void s3CopyChars() throws IOException {
        scenario("s3_copy_chars");
        StringWriter sw = new StringWriter();
        int n = IOUtil.copy(new StringReader("hello world"), sw);
        page("copy_reader_writer", n + "|" + sw.toString());
        StringBuilder sb = new StringBuilder();
        long cn = IOUtil.copy(new StringReader("h\u00e9llo \u4e2d\u6587"), sb);
        page("copy_reader_appendable", cn + "|" + sb.toString());
        sb = new StringBuilder();
        cn = IOUtil.copy(new StringReader("abcdefghij"), sb, CharBuffer.allocate(4));
        page("copy_reader_appendable_buf4", cn + "|" + sb.toString());
        ByteArrayOutputStream out = new ByteArrayOutputStream();
        IOUtil.copy(new StringReader("h\u00e9llo"), out, Charset.forName("UTF-8"));
        page("copy_reader_ostream_utf8", hex(out.toByteArray()));
        out = new ByteArrayOutputStream();
        IOUtil.copy(new StringReader("AB"), out, "UTF-16LE");
        page("copy_reader_ostream_utf16le", hex(out.toByteArray()));
        out = new ByteArrayOutputStream();
        IOUtil.copy(new StringReader("h\u00e9llo"), out);
        page("copy_reader_ostream_default", hex(out.toByteArray()));
        sw = new StringWriter();
        cn = IOUtil.copyLarge(new StringReader("abcdefg"), sw, new char[3]);
        page("copyLarge_reader_writer_buf3", cn + "|" + sw.toString());
        sw = new StringWriter();
        cn = IOUtil.copyLarge(new StringReader("abcdefg"), sw, 2, 3);
        page("copyLarge_reader_off2_len3", cn + "|" + sw.toString());
        sw = new StringWriter();
        try {
            IOUtil.copyLarge(new StringReader("abc"), sw, 10, 2);
            page("copyLarge_reader_skipPastEof", "no-exception");
        } catch (Exception e) {
            page("copyLarge_reader_skipPastEof", ex(e));
        }
        sw = new StringWriter();
        cn = IOUtil.copyLarge(new StringReader("abc"), sw, 1, -1);
        page("copyLarge_reader_off1_lenAll", cn + "|" + sw.toString());
        sw = new StringWriter();
        cn = IOUtil.copyLarge(new StringReader("abc"), sw, 0, 0);
        page("copyLarge_reader_len0", cn + "|" + sw.toString());
        sw = new StringWriter();
        cn = IOUtil.copyLarge(new StringReader("abcdefg"), sw, 1, 4, new char[2]);
        page("copyLarge_reader_buf2_off1_len4", cn + "|" + sw.toString());
        sw = new StringWriter();
        int rn = IOUtil.copy(new StringReader("xyz"), sw);
        page("copy_reader_int", rn + "|" + sw.toString());
    }

    private static void s4SkipLength() throws IOException {
        scenario("s4_skip_length");
        byte[] ten = {0, 10, 20, 30, 40, 50, 60, 70, 80, 90};
        InputStream in = new ByteArrayInputStream(ten);
        page("skip_in_0", String.valueOf(IOUtil.skip(in, 0)));
        page("skip_in_3", String.valueOf(IOUtil.skip(in, 3)));
        page("after_skip_read", String.valueOf(in.read()));
        page("skip_in_100", String.valueOf(IOUtil.skip(new ByteArrayInputStream(ten), 100)));
        try {
            IOUtil.skip(new ByteArrayInputStream(ten), -1);
            page("skip_in_neg", "no-exception");
        } catch (Exception e) {
            page("skip_in_neg", ex(e));
        }
        try {
            IOUtil.skipFully(new ByteArrayInputStream(ten), -2);
            page("skipFully_in_neg", "no-exception");
        } catch (Exception e) {
            page("skipFully_in_neg", ex(e));
        }
        in = new ByteArrayInputStream(ten);
        IOUtil.skipFully(in, 5);
        page("skipFully_in_5_next", String.valueOf(in.read()));
        try {
            IOUtil.skipFully(new ByteArrayInputStream(ten), 100);
            page("skipFully_in_100", "no-exception");
        } catch (Exception e) {
            page("skipFully_in_100", ex(e));
        }
        Reader r = new StringReader("abcdefghij");
        page("skip_reader_3", String.valueOf(IOUtil.skip(r, 3)));
        page("after_reader_skip_read", String.valueOf((char) r.read()));
        page("skip_reader_100", String.valueOf(IOUtil.skip(new StringReader("abc"), 100)));
        try {
            IOUtil.skip(new StringReader("abc"), -1);
            page("skip_reader_neg", "no-exception");
        } catch (Exception e) {
            page("skip_reader_neg", ex(e));
        }
        try {
            IOUtil.skipFully(new StringReader("abc"), -1);
            page("skipFully_reader_neg", "no-exception");
        } catch (Exception e) {
            page("skipFully_reader_neg", ex(e));
        }
        try {
            IOUtil.skipFully(new StringReader("abc"), 10);
            page("skipFully_reader_10", "no-exception");
        } catch (Exception e) {
            page("skipFully_reader_10", ex(e));
        }
        ReadableByteChannel ch = Channels.newChannel(new ByteArrayInputStream(ten));
        page("skip_channel_4", String.valueOf(IOUtil.skip(ch, 4)));
        byte[] one = new byte[1];
        page("channel_after_skip", ch.read(ByteBuffer.wrap(one)) + ":" + (one[0] & 0xFF));
        try {
            IOUtil.skip(Channels.newChannel(new ByteArrayInputStream(ten)), -1);
            page("skip_channel_neg", "no-exception");
        } catch (Exception e) {
            page("skip_channel_neg", ex(e));
        }
        try {
            IOUtil.skipFully(Channels.newChannel(new ByteArrayInputStream(ten)), 50);
            page("skipFully_channel_50", "no-exception");
        } catch (Exception e) {
            page("skipFully_channel_50", ex(e));
        }
        ReadableByteChannel ch2 = Channels.newChannel(new ByteArrayInputStream(ten));
        IOUtil.skipFully(ch2, 6);
        byte[] two = new byte[4];
        int cn = ch2.read(ByteBuffer.wrap(two));
        page("skipFully_channel_6_next", cn + ":" + (two[0] & 0xFF) + "," + (two[1] & 0xFF) + "," + (two[2] & 0xFF) + "," + (two[3] & 0xFF));
        page("length_byte_null", String.valueOf(IOUtil.length((byte[]) null)));
        page("length_byte_3", String.valueOf(IOUtil.length(new byte[3])));
        page("length_char_null", String.valueOf(IOUtil.length((char[]) null)));
        page("length_char_4", String.valueOf(IOUtil.length(new char[4])));
        page("length_csq_null", String.valueOf(IOUtil.length((CharSequence) null)));
        page("length_csq_str", String.valueOf(IOUtil.length("abc")));
        page("length_csq_sb", String.valueOf(IOUtil.length(new StringBuilder("xy"))));
        page("length_obj_null", String.valueOf(IOUtil.length((Object[]) null)));
        page("length_obj_2", String.valueOf(IOUtil.length(new Object[2])));
    }

    private static void s5Close() throws IOException {
        scenario("s5_close");
        IOUtil.close((Closeable) null);
        page("close_null", "ok");
        final boolean[] closed = {false};
        Closeable c = () -> {
            closed[0] = true;
        };
        IOUtil.close(c);
        page("close_one", String.valueOf(closed[0]));
        final StringBuilder log = new StringBuilder();
        Closeable c1 = () -> log.append("c1;");
        Closeable c2 = () -> log.append("c2;");
        IOUtil.close((Closeable[]) null);
        page("close_array_null", "ok|" + log);
        IOUtil.close(new Closeable[]{null, c1, c2});
        page("close_array", log.toString());
        final StringBuilder log2 = new StringBuilder();
        Closeable throwing = () -> {
            log2.append("throw;");
            throw new IOException("close-boom");
        };
        Closeable after = () -> log2.append("after;");
        try {
            IOUtil.close(new Closeable[]{throwing, after});
            page("close_array_throw", "no-exception|" + log2);
        } catch (Exception e) {
            page("close_array_throw", ex(e) + "|" + log2);
        }
        final StringBuilder seen = new StringBuilder();
        Closeable bad = () -> {
            throw new IOException("boom");
        };
        IOUtil.close(bad, e -> seen.append("consumer:" + e.getMessage()));
        page("close_consumer", seen.toString());
        IOUtil.close(bad, null);
        page("close_consumer_null", "ok");
        final StringBuilder seen3 = new StringBuilder();
        IOUtil.close(null, e -> seen3.append("x"));
        page("close_consumer_closeable_null", "ok|" + seen3);
        final StringBuilder seen4 = new StringBuilder();
        IOUtil.close(() -> seen4.append("closed"), e -> seen4.append("err"));
        page("close_consumer_ok", seen4.toString());
        URLConnection plain = new PlainConn();
        IOUtil.close(plain);
        page("close_plain_conn", "ok");
        IOUtil.close((URLConnection) null);
        page("close_null_conn", "ok");
        FakeHttp http = new FakeHttp();
        IOUtil.close(http);
        page("close_http_conn", String.valueOf(http.disconnected));
    }

    private static void s6CalcNewNrReadSize() {
        scenario("s6_calc_new_nr_read_size");
        page("5,-1", String.valueOf(IOUtil.calcNewNrReadSize(5, -1)));
        page("5,0", String.valueOf(IOUtil.calcNewNrReadSize(5, 0)));
        page("0,7", String.valueOf(IOUtil.calcNewNrReadSize(0, 7)));
        page("7,3", String.valueOf(IOUtil.calcNewNrReadSize(7, 3)));
        page("1,2147483647", String.valueOf(IOUtil.calcNewNrReadSize(1, Integer.MAX_VALUE)));
        page("2147483647,0", String.valueOf(IOUtil.calcNewNrReadSize(Integer.MAX_VALUE, 0)));
        page("2147483647,1", String.valueOf(IOUtil.calcNewNrReadSize(Integer.MAX_VALUE, 1)));
        page("1,2147483646", String.valueOf(IOUtil.calcNewNrReadSize(1, Integer.MAX_VALUE - 1)));
        page("0,2147483647", String.valueOf(IOUtil.calcNewNrReadSize(0, Integer.MAX_VALUE)));
    }

    private static void s7IoConsumer() throws IOException {
        scenario("s7_ioconsumer");
        final StringBuilder log = new StringBuilder();
        IOConsumer<String> first = s -> log.append("first:").append(s).append(";");
        IOConsumer<String> second = s -> log.append("second:").append(s).append(";");
        IOConsumer<String> third = s -> log.append("third:").append(s).append(";");
        IOConsumer<String> composed = first.andThen(second);
        composed.accept("a");
        page("andThen2", log.toString());
        composed.accept("b");
        page("andThen2_reuse", log.toString());
        log.setLength(0);
        IOConsumer<String> chain = first.andThen(second).andThen(third);
        chain.accept("c");
        page("andThen3", log.toString());
        log.setLength(0);
        IOConsumer<String> thrower = s -> {
            log.append("thrower:").append(s).append(";");
            throw new IOException("stop-" + s);
        };
        IOConsumer<String> tail = s -> log.append("tail:").append(s).append(";");
        try {
            thrower.andThen(tail).accept("x");
            page("first_throws", "no-exception|" + log);
        } catch (Exception e) {
            page("first_throws", ex(e) + "|" + log);
        }
        log.setLength(0);
        try {
            first.andThen(thrower).accept("y");
            page("second_throws", "no-exception|" + log);
        } catch (Exception e) {
            page("second_throws", ex(e) + "|" + log);
        }
        try {
            first.andThen(null);
            page("andThen_null", "no-exception");
        } catch (Exception e) {
            page("andThen_null", ex(e));
        }
        final StringBuilder nums = new StringBuilder();
        IOConsumer<Integer> ints = n -> nums.append(n * 2).append(",");
        ints.andThen(n -> nums.append(n + 1)).accept(5);
        page("integer", nums.toString());
    }

    private static void s8XmlStreamReaderException() throws IOException {
        scenario("s8_xml_stream_reader_exception");
        XmlStreamReaderException e4 = new XmlStreamReaderException("bad bom", "UTF-8", "UTF-16LE", "UTF-16BE");
        page("e4.message", String.valueOf(e4.getMessage()));
        page("e4.isIOException", String.valueOf(e4 instanceof IOException));
        page("e4.bom", String.valueOf(e4.getBomEncoding()));
        page("e4.guess", String.valueOf(e4.getXmlGuessEncoding()));
        page("e4.xml", String.valueOf(e4.getXmlEncoding()));
        page("e4.mime", String.valueOf(e4.getContentTypeMime()));
        page("e4.ctEnc", String.valueOf(e4.getContentTypeEncoding()));
        XmlStreamReaderException e6 = new XmlStreamReaderException("m6", "text/xml", "utf-8", "BOM", "G", "X");
        page("e6.message", String.valueOf(e6.getMessage()));
        page("e6.bom", String.valueOf(e6.getBomEncoding()));
        page("e6.guess", String.valueOf(e6.getXmlGuessEncoding()));
        page("e6.xml", String.valueOf(e6.getXmlEncoding()));
        page("e6.mime", String.valueOf(e6.getContentTypeMime()));
        page("e6.ctEnc", String.valueOf(e6.getContentTypeEncoding()));
        XmlStreamReaderException eN = new XmlStreamReaderException(null, null, null, null);
        page("eN.message", String.valueOf(eN.getMessage()));
        page("eN.bom", String.valueOf(eN.getBomEncoding()));
        XmlStreamReaderException eN6 = new XmlStreamReaderException(null, null, null, null, null, null);
        page("eN6.message", String.valueOf(eN6.getMessage()));
        page("eN6.mime", String.valueOf(eN6.getContentTypeMime()));
        try {
            throw e4;
        } catch (IOException caught) {
            page("caughtAsIOException", String.valueOf(caught.getMessage()));
        }
    }

    private static void s9Stream2String() {
        scenario("s9_stream2string");
        page("utf8", String.valueOf(IOUtil.Stream2String(new ByteArrayInputStream(new byte[]{104, -61, -87, 108, 108, 111}))));
        page("empty", String.valueOf(IOUtil.Stream2String(new ByteArrayInputStream(new byte[0]))));
        page("throws", String.valueOf(IOUtil.Stream2String(new ThrowingInputStream())));
    }
}
