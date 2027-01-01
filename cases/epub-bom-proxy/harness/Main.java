package me.ag2s.epublib.util.commons.io;

import android.os.Build;

import java.io.ByteArrayInputStream;
import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.List;

/**
 * epub-bom-proxy 的 JVM harness：BOMInputStream + ProxyInputStream（闭包另含 ByteOrderMark/IOUtil/IOConsumer）。
 * 7 个确定性场景（无时间戳/随机/绝对路径/网络）；android.os.Build 由 manual-extractions 平台替身提供
 * （VERSION.SDK_INT 可写，用于同时取证 SDK<24 与 >=24 两条排序分支）。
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

    private static String ex(Throwable t) {
        String m = t.getMessage();
        return t.getClass().getSimpleName() + "|" + (m == null ? "<null>" : m);
    }

    private static byte[] withBom(ByteOrderMark bom, String content) {
        byte[] bomBytes = bom.getBytes();
        byte[] text = content.getBytes(StandardCharsets.UTF_8);
        byte[] out = new byte[bomBytes.length + text.length];
        System.arraycopy(bomBytes, 0, out, 0, bomBytes.length);
        System.arraycopy(text, 0, out, bomBytes.length, text.length);
        return out;
    }

    private static byte[] readAll(InputStream in) throws IOException {
        ByteArrayOutputStream out = new ByteArrayOutputStream();
        int b;
        while ((b = in.read()) != -1) {
            out.write(b);
        }
        return out.toByteArray();
    }

    static class TrackStream extends ByteArrayInputStream {
        boolean closed = false;
        boolean markCalled = false;
        int lastMarkLimit = -1;

        TrackStream(byte[] data) {
            super(data);
        }

        @Override
        public void close() {
            closed = true;
        }

        @Override
        public synchronized void mark(int readlimit) {
            markCalled = true;
            lastMarkLimit = readlimit;
            super.mark(readlimit);
        }
    }

    static class FailingStream extends InputStream {
        private final boolean failRead;
        private final boolean failSkip;
        private final boolean failAvailable;
        private final boolean failReset;
        private final boolean failClose;

        FailingStream(boolean failRead, boolean failSkip, boolean failAvailable, boolean failReset, boolean failClose) {
            this.failRead = failRead;
            this.failSkip = failSkip;
            this.failAvailable = failAvailable;
            this.failReset = failReset;
            this.failClose = failClose;
        }

        private void maybe(boolean flag, String msg) throws IOException {
            if (flag) {
                throw new IOException(msg);
            }
        }

        @Override
        public int read() throws IOException {
            maybe(failRead, "read-fail");
            return -1;
        }

        @Override
        public int read(byte[] b, int off, int len) throws IOException {
            maybe(failRead, "read-fail");
            return -1;
        }

        @Override
        public long skip(long n) throws IOException {
            maybe(failSkip, "skip-fail");
            return 0;
        }

        @Override
        public int available() throws IOException {
            maybe(failAvailable, "available-fail");
            return 0;
        }

        @Override
        public synchronized void reset() throws IOException {
            maybe(failReset, "reset-fail");
        }

        @Override
        public void close() throws IOException {
            maybe(failClose, "close-fail");
        }

        @Override
        public synchronized void mark(int readlimit) {
        }

        @Override
        public boolean markSupported() {
            return false;
        }
    }

    static class PlainProxy extends ProxyInputStream {
        PlainProxy(InputStream in) {
            super(in);
        }
    }

    static class RecordingProxy extends ProxyInputStream {
        final StringBuilder events = new StringBuilder();
        boolean swallow = false;

        RecordingProxy(InputStream in) {
            super(in);
        }

        @Override
        protected void beforeRead(int n) {
            events.append("before(").append(n).append(");");
        }

        @Override
        protected void afterRead(int n) {
            events.append("after(").append(n).append(");");
        }

        @Override
        protected void handleIOException(IOException e) throws IOException {
            events.append("handle(").append(e.getMessage()).append(");");
            if (!swallow) {
                super.handleIOException(e);
            }
        }
    }

    public static void main(String[] args) throws Exception {
        s1BomDetectSingle();
        s2BomMultiCtorValidation();
        s3ReadOverloads();
        s4MarkResetSkipAvailableClose();
        s5ProxyHooks();
        s6ProxyIoExceptions();
        s7SdkSortBranch();
        flush();
        System.out.println("[" + OUT + "]");
    }

    private static void s1BomDetectSingle() throws IOException {
        scenario("s1_bom_detect_single");
        ByteOrderMark[] all = {ByteOrderMark.UTF_8, ByteOrderMark.UTF_16BE, ByteOrderMark.UTF_16LE, ByteOrderMark.UTF_32BE, ByteOrderMark.UTF_32LE};
        String[] names = {"UTF_8", "UTF_16BE", "UTF_16LE", "UTF_32BE", "UTF_32LE"};
        for (int i = 0; i < all.length; i++) {
            BOMInputStream ex = new BOMInputStream(new ByteArrayInputStream(withBom(all[i], "AB")), false, all[i]);
            page(names[i] + ".exclude", ex.hasBOM() + "|" + ex.getBOMCharsetName() + "|" + hex(readAll(ex)));
            BOMInputStream inc = new BOMInputStream(new ByteArrayInputStream(withBom(all[i], "AB")), true, all[i]);
            page(names[i] + ".include", inc.hasBOM() + "|" + inc.getBOMCharsetName() + "|" + hex(readAll(inc)));
        }
        BOMInputStream def = new BOMInputStream(new ByteArrayInputStream(withBom(ByteOrderMark.UTF_8, "AB")));
        page("default", def.hasBOM() + "|" + def.getBOMCharsetName() + "|" + hex(readAll(def)));
        BOMInputStream defInc = new BOMInputStream(new ByteArrayInputStream(withBom(ByteOrderMark.UTF_8, "AB")), true);
        page("default_include", defInc.hasBOM() + "|" + defInc.getBOMCharsetName() + "|" + hex(readAll(defInc)));
        BOMInputStream noBom = new BOMInputStream(new ByteArrayInputStream("AB".getBytes(StandardCharsets.UTF_8)), false);
        page("no_bom", noBom.hasBOM() + "|" + noBom.getBOMCharsetName() + "|" + hex(readAll(noBom)));
        BOMInputStream empty = new BOMInputStream(new ByteArrayInputStream(new byte[0]));
        page("empty", empty.hasBOM() + "|" + empty.getBOMCharsetName() + "|" + empty.read() + "|" + empty.read(new byte[4]));
    }

    private static void s2BomMultiCtorValidation() throws IOException {
        scenario("s2_bom_multi_ctor_validation");
        BOMInputStream multi = new BOMInputStream(new ByteArrayInputStream(withBom(ByteOrderMark.UTF_32BE, "XY")),
                ByteOrderMark.UTF_16LE, ByteOrderMark.UTF_16BE, ByteOrderMark.UTF_32LE, ByteOrderMark.UTF_32BE);
        page("multi_32be", multi.hasBOM() + "|" + multi.getBOMCharsetName() + "|" + hex(readAll(multi)));
        BOMInputStream multi2 = new BOMInputStream(new ByteArrayInputStream(withBom(ByteOrderMark.UTF_16BE, "XY")),
                ByteOrderMark.UTF_16LE, ByteOrderMark.UTF_16BE, ByteOrderMark.UTF_32LE, ByteOrderMark.UTF_32BE);
        page("multi_16be", multi2.hasBOM() + "|" + multi2.getBOMCharsetName() + "|" + hex(readAll(multi2)));
        try {
            new BOMInputStream(new ByteArrayInputStream(new byte[0]), new ByteOrderMark[0]);
            page("empty_boms", "no-exception");
        } catch (Exception e) {
            page("empty_boms", ex(e));
        }
        try {
            new BOMInputStream(new ByteArrayInputStream(new byte[0]), false);
            page("empty_boms_include", "no-exception");
        } catch (Exception e) {
            page("empty_boms_include", ex(e));
        }
        BOMInputStream conf = new BOMInputStream(new ByteArrayInputStream(withBom(ByteOrderMark.UTF_8, "Z")), false, ByteOrderMark.UTF_8, ByteOrderMark.UTF_16LE);
        try {
            new BOMInputStream(new ByteArrayInputStream(new byte[0])).hasBOM(ByteOrderMark.UTF_16LE);
            page("hasBOM_unconfigured", "no-exception");
        } catch (Exception e) {
            page("hasBOM_unconfigured", ex(e));
        }
        page("hasBOM_utf8", String.valueOf(conf.hasBOM(ByteOrderMark.UTF_8)));
        page("hasBOM_utf16le", String.valueOf(conf.hasBOM(ByteOrderMark.UTF_16LE)));
        BOMInputStream idem = new BOMInputStream(new ByteArrayInputStream(withBom(ByteOrderMark.UTF_16LE, "Q")), false, ByteOrderMark.UTF_16LE);
        ByteOrderMark g1 = idem.getBOM();
        ByteOrderMark g2 = idem.getBOM();
        page("getBOM_identity", (g1 == g2) + "|" + (g1 != null ? g1.getCharsetName() : null));
        BOMInputStream mixed = new BOMInputStream(new ByteArrayInputStream(withBom(ByteOrderMark.UTF_8, "ABCDE")), false, ByteOrderMark.UTF_8, ByteOrderMark.UTF_32BE, ByteOrderMark.UTF_16BE);
        page("mixed_utf8", mixed.hasBOM() + "|" + mixed.getBOMCharsetName() + "|" + hex(readAll(mixed)));
        ByteOrderMark sameBytes = new ByteOrderMark("X", 0xEF, 0xBB, 0xBF);
        BOMInputStream alias = new BOMInputStream(new ByteArrayInputStream(withBom(ByteOrderMark.UTF_8, "Z")), false, ByteOrderMark.UTF_8);
        page("hasBOM_alias_equal", String.valueOf(alias.hasBOM(sameBytes)));
    }

    private static void s3ReadOverloads() throws IOException {
        scenario("s3_read_overloads");
        byte[] data = withBom(ByteOrderMark.UTF_8, "ABCDEFGHIJ");
        BOMInputStream r1 = new BOMInputStream(new ByteArrayInputStream(data));
        page("single_reads", hex(readAll(r1)));
        BOMInputStream r2 = new BOMInputStream(new ByteArrayInputStream(data));
        ByteArrayOutputStream o2 = new ByteArrayOutputStream();
        byte[] buf = new byte[4];
        int n;
        while ((n = r2.read(buf)) != -1) {
            o2.write(buf, 0, n);
        }
        page("buf_reads", o2.size() + "|" + hex(o2.toByteArray()));
        BOMInputStream r3 = new BOMInputStream(new ByteArrayInputStream(data));
        ByteArrayOutputStream o3 = new ByteArrayOutputStream();
        byte[] buf3 = new byte[6];
        while ((n = r3.read(buf3, 1, 3)) != -1) {
            o3.write(buf3, 1, n);
        }
        page("range_reads", o3.size() + "|" + hex(o3.toByteArray()));
        BOMInputStream inc = new BOMInputStream(new ByteArrayInputStream(withBom(ByteOrderMark.UTF_8, "AB")), true);
        byte[] small = new byte[2];
        int c1 = inc.read(small);
        page("include_small_1", c1 + "|" + hex(small));
        int c2 = inc.read(small);
        page("include_small_2", c2 + "|" + hex(small));
        int c3 = inc.read();
        page("include_small_3", String.valueOf(c3));
        BOMInputStream z = new BOMInputStream(new ByteArrayInputStream(data));
        byte[] zbuf = new byte[4];
        page("zero_len", z.read(zbuf, 0, 0) + "|" + z.read());
        BOMInputStream onlyBom = new BOMInputStream(new ByteArrayInputStream(ByteOrderMark.UTF_8.getBytes()));
        page("only_bom", onlyBom.read() + "|" + onlyBom.read(new byte[3]));
    }

    private static void s4MarkResetSkipAvailableClose() throws IOException {
        scenario("s4_mark_reset_skip_available_close");
        BOMInputStream m1 = new BOMInputStream(new ByteArrayInputStream(withBom(ByteOrderMark.UTF_8, "ABCDEF")));
        m1.mark(100);
        int a1 = m1.read();
        int a2 = m1.read();
        m1.reset();
        int a3 = m1.read();
        int a4 = m1.read();
        page("mark_reset_exclude", a1 + "," + a2 + "," + a3 + "," + a4 + "|" + hex(readAll(m1)));
        BOMInputStream m2 = new BOMInputStream(new ByteArrayInputStream(withBom(ByteOrderMark.UTF_8, "ABCDE")), true);
        m2.mark(100);
        int b1 = m2.read();
        int b2 = m2.read();
        m2.reset();
        int b3 = m2.read();
        page("mark_reset_include", b1 + "," + b2 + "," + b3 + "|" + hex(readAll(m2)));
        BOMInputStream m3 = new BOMInputStream(new ByteArrayInputStream(withBom(ByteOrderMark.UTF_8, "ABCDE")));
        int d1 = m3.read();
        m3.mark(10);
        int d2 = m3.read();
        int d3 = m3.read();
        m3.reset();
        int d4 = m3.read();
        page("mark_after_read", d1 + "," + d2 + "," + d3 + "," + d4 + "|" + hex(readAll(m3)));
        BOMInputStream s1 = new BOMInputStream(new ByteArrayInputStream(withBom(ByteOrderMark.UTF_8, "ABCDEF")), true);
        page("skip_include_1", s1.skip(1) + "|" + s1.read());
        page("skip_include_2", s1.skip(2) + "|" + s1.read());
        page("skip_include_3", s1.skip(100) + "|" + s1.read());
        BOMInputStream s2 = new BOMInputStream(new ByteArrayInputStream(withBom(ByteOrderMark.UTF_8, "ABC")));
        page("skip_exclude_zero", s2.skip(0) + "|" + s2.read());
        page("skip_exclude_10", s2.skip(10) + "|" + s2.read());
        BOMInputStream av1 = new BOMInputStream(new ByteArrayInputStream(withBom(ByteOrderMark.UTF_8, "ABCDE")));
        page("available_before_bom", String.valueOf(av1.available()));
        av1.hasBOM();
        page("available_after_bom", String.valueOf(av1.available()));
        BOMInputStream av2 = new BOMInputStream(new ByteArrayInputStream(withBom(ByteOrderMark.UTF_8, "ABCDE")), true);
        av2.hasBOM();
        page("available_include_after_bom", av2.available() + "|" + hex(readAll(av2)));
        TrackStream ts = new TrackStream(withBom(ByteOrderMark.UTF_8, "AB"));
        BOMInputStream t = new BOMInputStream(ts);
        page("markSupported", String.valueOf(t.markSupported()));
        t.mark(7);
        page("mark_delegated", ts.markCalled + "|" + ts.lastMarkLimit);
        t.close();
        page("close_delegated", String.valueOf(ts.closed));
        FailingStream fs = new FailingStream(false, false, false, false, true);
        BOMInputStream failClose = new BOMInputStream(fs);
        try {
            failClose.close();
            page("close_throws", "no-exception");
        } catch (Exception e) {
            page("close_throws", ex(e));
        }
    }

    private static void s5ProxyHooks() throws IOException {
        scenario("s5_proxy_hooks");
        RecordingProxy p1 = new RecordingProxy(new ByteArrayInputStream("abc".getBytes(StandardCharsets.UTF_8)));
        page("read1_seq", p1.read() + "," + p1.read() + "," + p1.read() + "," + p1.read());
        page("events_single", p1.events.toString());
        RecordingProxy p2 = new RecordingProxy(new ByteArrayInputStream("abcdef".getBytes(StandardCharsets.UTF_8)));
        byte[] b2 = new byte[2];
        int r21 = p2.read(b2);
        page("read_buf", r21 + "|" + hex(b2));
        byte[] b3 = new byte[4];
        int r22 = p2.read(b3, 1, 2);
        page("read_range", r22 + "|" + hex(b3));
        int r23 = p2.read(b3, 0, 0);
        page("read_zero", String.valueOf(r23));
        page("events_buffer", p2.events.toString());
        TrackStream ts = new TrackStream("wxyz".getBytes(StandardCharsets.UTF_8));
        RecordingProxy p3 = new RecordingProxy(ts);
        page("available", String.valueOf(p3.available()));
        page("skip", String.valueOf(p3.skip(2)));
        p3.mark(5);
        page("mark", "ok");
        page("markSupported", String.valueOf(p3.markSupported()));
        p3.reset();
        page("reset", "ok");
        p3.close();
        page("close_track", ts.closed + "|" + ts.markCalled + "|" + ts.lastMarkLimit);
        page("events_no_hooks", p3.events.toString());
        PlainProxy plain = new PlainProxy(new ByteArrayInputStream("ok".getBytes(StandardCharsets.UTF_8)));
        page("plain_read", plain.read() + "|" + plain.skip(1) + "|" + plain.available());
    }

    private static void s6ProxyIoExceptions() throws IOException {
        scenario("s6_proxy_io_exceptions");
        PlainProxy p = new PlainProxy(new FailingStream(true, true, true, true, true));
        byte[] buf = new byte[2];
        try {
            p.read();
            page("plain.read", "no-exception");
        } catch (Exception e) {
            page("plain.read", ex(e));
        }
        try {
            p.read(buf);
            page("plain.readBuf", "no-exception");
        } catch (Exception e) {
            page("plain.readBuf", ex(e));
        }
        try {
            p.read(buf, 0, 2);
            page("plain.readRange", "no-exception");
        } catch (Exception e) {
            page("plain.readRange", ex(e));
        }
        try {
            p.skip(1);
            page("plain.skip", "no-exception");
        } catch (Exception e) {
            page("plain.skip", ex(e));
        }
        try {
            p.available();
            page("plain.available", "no-exception");
        } catch (Exception e) {
            page("plain.available", ex(e));
        }
        try {
            p.reset();
            page("plain.reset", "no-exception");
        } catch (Exception e) {
            page("plain.reset", ex(e));
        }
        try {
            p.close();
            page("plain.close", "no-exception");
        } catch (Exception e) {
            page("plain.close", ex(e));
        }
        RecordingProxy sw = new RecordingProxy(new FailingStream(true, true, true, true, true));
        sw.swallow = true;
        byte[] sbuf = new byte[2];
        page("swallow.read", sw.read() + "|" + sw.read(sbuf) + "|" + sw.read(sbuf, 0, 2));
        page("swallow.skip", String.valueOf(sw.skip(1)));
        page("swallow.available", String.valueOf(sw.available()));
        sw.reset();
        page("swallow.reset", "ok");
        sw.close();
        page("swallow.close", "ok");
        page("swallow.events", sw.events.toString());
        RecordingProxy rec = new RecordingProxy(new FailingStream(true, false, false, true, false));
        rec.swallow = false;
        try {
            rec.read();
            page("record.read", "no-exception");
        } catch (Exception e) {
            page("record.read", ex(e));
        }
        try {
            rec.reset();
            page("record.reset", "no-exception");
        } catch (Exception e) {
            page("record.reset", ex(e));
        }
        page("record.events", rec.events.toString());
    }

    private static void s7SdkSortBranch() throws IOException {
        scenario("s7_sdk_sort_branch");
        ByteOrderMark[] four = {ByteOrderMark.UTF_16LE, ByteOrderMark.UTF_16BE, ByteOrderMark.UTF_32LE, ByteOrderMark.UTF_32BE};
        byte[] stream32le = withBom(ByteOrderMark.UTF_32LE, "AB");
        Build.VERSION.SDK_INT = 23;
        BOMInputStream p23 = new BOMInputStream(new ByteArrayInputStream(stream32le), false, four);
        page("sdk23_four", p23.hasBOM() + "|" + p23.getBOMCharsetName() + "|" + hex(readAll(p23)));
        BOMInputStream d23 = new BOMInputStream(new ByteArrayInputStream(stream32le));
        page("sdk23_default", d23.hasBOM() + "|" + d23.getBOMCharsetName() + "|" + hex(readAll(d23)));
        Build.VERSION.SDK_INT = 24;
        BOMInputStream p24 = new BOMInputStream(new ByteArrayInputStream(stream32le), false, four);
        page("sdk24_four", p24.hasBOM() + "|" + p24.getBOMCharsetName() + "|" + hex(readAll(p24)));
        BOMInputStream d24 = new BOMInputStream(new ByteArrayInputStream(stream32le));
        page("sdk24_default", d24.hasBOM() + "|" + d24.getBOMCharsetName() + "|" + hex(readAll(d24)));
        BOMInputStream v24 = new BOMInputStream(new ByteArrayInputStream(withBom(ByteOrderMark.UTF_16LE, "CD")), four);
        page("sdk24_varargs", v24.hasBOM() + "|" + v24.getBOMCharsetName() + "|" + hex(readAll(v24)));
    }
}
