package me.ag2s.epublib.epub;

import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.InputStream;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.util.ArrayList;
import java.util.Collections;
import java.util.Enumeration;
import java.util.List;

import android.os.ParcelFileDescriptor;

import me.ag2s.base.PfdHelper;
import me.ag2s.epublib.util.zip.AndroidZipEntry;
import me.ag2s.epublib.util.zip.AndroidZipFile;
import me.ag2s.epublib.util.zip.ZipEntryWrapper;
import me.ag2s.epublib.util.zip.ZipFileWrapper;

/**
 * epub-zip-surface 的 JVM harness：AndroidZipFile/AndroidZipEntry 族 6 文件 + PfdHelper 读面。
 * 6 场景；fixture 为固定 633 字节 zip（hex 内嵌，Java 与 replay 逐字节同源）；
 * android.os.ParcelFileDescriptor/android.system.Os 走 manual-extractions 平台替身。
 */
public class Main {

    private static final String FIXTURE_HEX = "504b030414000000000083182250000000000000000000000000090000004d4554412d494e462f504b03041400000000008318225054995f930c0000000c000000160000004d4554412d494e462f636f6e7461696e65722e786d6c3c636f6e7461696e65722f3e504b030414000000080083182250db0706bd1f00000017010000110000004f454250532f636f6e74656e742e6f7066b329484cce4e4c4fb54bcacfcfd64dcecf2b49cd2bd11da11c1b7d58680000504b0304140000000000831822505528799a0800000008000000140000004f454250532f696d616765732f7069632e62696e000102fffe0a0d00504b030414000008080083182250192395230c0000000a000000100000006e6f7465732fe8afbbe688912e7478747bb277c1d3a57b15aa320b00504b0102140314000000000083182250000000000000000000000000090000000000000000000000ed41000000004d4554412d494e462f504b010214031400000000008318225054995f930c0000000c0000001600000000000000000000008001270000004d4554412d494e462f636f6e7461696e65722e786d6c504b0102140314000000080083182250db0706bd1f000000170100001100000000000000000000008001670000004f454250532f636f6e74656e742e6f7066504b01021403140000000000831822505528799a08000000080000001400000000000000000000008001b50000004f454250532f696d616765732f7069632e62696e504b0102140314000008080083182250192395230c0000000a0000001000000000000000000000008001ef0000006e6f7465732fe8afbbe688912e747874504b050600000000050005003a010000290100000000";

    private static final StringBuilder OUT = new StringBuilder();
    private static final List<String> ROWS = new ArrayList<>();
    private static String current = null;

    private static void page(String label, String value) {
        ROWS.add(label + "=" + (value == null ? "<null>" : value));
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
                case '"': b.append("\\\""); break;
                case '\\': b.append("\\\\"); break;
                case '\n': b.append("\\n"); break;
                case '\r': b.append("\\r"); break;
                case '\t': b.append("\\t"); break;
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

    private static byte[] hexToBytes(String hex) {
        int n = hex.length() / 2;
        byte[] out = new byte[n];
        for (int i = 0; i < n; i++) {
            out[i] = (byte) Integer.parseInt(hex.substring(i * 2, i * 2 + 2), 16);
        }
        return out;
    }

    private static String toHex(byte[] bytes) {
        StringBuilder b = new StringBuilder();
        for (byte x : bytes) {
            b.append(String.format("%02x", x & 0xff));
        }
        return b.toString();
    }

    private static File writeTemp(byte[] bytes) throws Exception {
        File f = File.createTempFile("epubzip", ".zip");
        Files.write(f.toPath(), bytes);
        f.deleteOnExit();
        return f;
    }

    private static byte[] readAll(InputStream in) throws Exception {
        ByteArrayOutputStream bos = new ByteArrayOutputStream();
        byte[] buf = new byte[4096];
        int n;
        while ((n = in.read(buf)) >= 0) {
            bos.write(buf, 0, n);
        }
        in.close();
        return bos.toByteArray();
    }

    private static String entryDesc(AndroidZipEntry e) {
        return e.getName() + "|" + e.getMethod() + "|" + e.getSize() + "|" + e.getCompressedSize()
                + "|" + e.getCrc() + "|dir=" + e.isDirectory() + "|nameLen=" + e.getNameLen()
                + "|comment=" + e.getComment();
    }

    private static String entryList(Enumeration<?> en) {
        List<String> rows = new ArrayList<>();
        while (en.hasMoreElements()) {
            AndroidZipEntry e = (AndroidZipEntry) en.nextElement();
            rows.add(entryDesc(e));
        }
        Collections.sort(rows);
        return String.join(";", rows);
    }

    public static void main(String[] args) throws Exception {
        File fixture = writeTemp(hexToBytes(FIXTURE_HEX));

        // s1: 打开、entries/getEntry/size、clone 独立性、close 后 IllegalStateException
        scenario("s1_entries_and_close");
        AndroidZipFile zf = new AndroidZipFile(fixture);
        page("size", String.valueOf(zf.size()));
        page("entries", entryList(zf.entries()));
        AndroidZipEntry c1 = zf.getEntry("META-INF/container.xml");
        page("get.container", entryDesc(c1));
        AndroidZipEntry dir = zf.getEntry("META-INF/");
        page("get.dir", entryDesc(dir));
        page("get.missing.isNull", String.valueOf(zf.getEntry("missing") == null));
        AndroidZipEntry u = zf.getEntry("notes/读我.txt");
        page("get.utf8Name", u.getName() + "|" + u.getSize() + "|" + u.getMethod());
        AndroidZipEntry p1 = zf.getEntry("OEBPS/images/pic.bin");
        p1.setSize(999);
        AndroidZipEntry p2 = zf.getEntry("OEBPS/images/pic.bin");
        page("clone.originalSize", String.valueOf(p2.getSize()));
        zf.close();
        try {
            zf.size();
            page("closed.size", "no-exception");
        } catch (Throwable t) {
            page("closed.size", t.getClass().getSimpleName());
        }
        try {
            zf.getEntry("META-INF/container.xml");
            page("closed.getEntry", "no-exception");
        } catch (Throwable t) {
            page("closed.getEntry", t.getClass().getSimpleName());
        }
        try {
            zf.entries();
            page("closed.entries", "no-exception");
        } catch (Throwable t) {
            page("closed.entries", t.getClass().getSimpleName());
        }

        // s2: 流读取（STORED/DEFLATED/UTF-8 名/单字节 read 路径）
        scenario("s2_streams");
        AndroidZipFile zf2 = new AndroidZipFile(fixture);
        page("stored.container", toHex(readAll(zf2.getInputStream(zf2.getEntry("META-INF/container.xml")))));
        page("deflated.opf", toHex(readAll(zf2.getInputStream(zf2.getEntry("OEBPS/content.opf")))));
        page("deflated.utf8", toHex(readAll(zf2.getInputStream(zf2.getEntry("notes/读我.txt")))));
        page("stored.bin", toHex(readAll(zf2.getInputStream(zf2.getEntry("OEBPS/images/pic.bin")))));
        InputStream single = zf2.getInputStream(zf2.getEntry("OEBPS/images/pic.bin"));
        ByteArrayOutputStream one = new ByteArrayOutputStream();
        int b;
        while ((b = single.read()) >= 0) {
            one.write(b);
        }
        single.close();
        page("stored.bin.singleByte", toHex(one.toByteArray()));
        page("dir.streamLen", String.valueOf(readAll(zf2.getInputStream(zf2.getEntry("META-INF/"))).length));
        try {
            zf2.getInputStream(new AndroidZipEntry("nope", 4));
            page("missing.stream", "no-exception");
        } catch (Throwable t) {
            page("missing.stream", t.getClass().getSimpleName());
        }
        zf2.close();

        // s3: 错误分支（非 zip / 坏本地头 / 未知条目 / close 后流）
        scenario("s3_errors");
        File notZip = writeTemp("hello".getBytes(StandardCharsets.UTF_8));
        AndroidZipFile bad = new AndroidZipFile(notZip);
        page("notZip.size", String.valueOf(bad.size()));
        page("notZip.entriesNull", String.valueOf(bad.entries() == null));
        page("notZip.getEntryNull", String.valueOf(bad.getEntry("x") == null));
        byte[] corrupt = hexToBytes(FIXTURE_HEX);
        corrupt[39] = (byte) 0x58;
        File corruptFile = writeTemp(corrupt);
        AndroidZipFile zf3 = new AndroidZipFile(corruptFile);
        try {
            zf3.getInputStream(zf3.getEntry("META-INF/container.xml"));
            page("badLocalSig", "no-exception");
        } catch (Throwable t) {
            page("badLocalSig", t.getClass().getSimpleName());
        }
        AndroidZipFile zf3b = new AndroidZipFile(fixture);
        try {
            zf3b.getInputStream(new AndroidZipEntry("nope", 4));
            page("unknownEntry", "no-exception");
        } catch (Throwable t) {
            page("unknownEntry", t.getClass().getSimpleName());
        }
        zf3b.close();
        try {
            zf3b.getInputStream(new AndroidZipEntry("x", 1));
            page("closedStream", "no-exception");
        } catch (Throwable t) {
            page("closedStream", t.getClass().getSimpleName());
        }

        // s4: PfdHelper 直接面（经 Android PFD/Os 规范替身）
        scenario("s4_pfd_helper");
        File pfdFile = writeTemp("ABCDEFGHIJ".getBytes(StandardCharsets.UTF_8));
        ParcelFileDescriptor pfd = ParcelFileDescriptor.open(pfdFile, ParcelFileDescriptor.MODE_READ_ONLY);
        page("length", String.valueOf(PfdHelper.length(pfd)));
        page("read1", String.valueOf(PfdHelper.read(pfd)));
        byte[] buf3 = new byte[3];
        page("read3.count", String.valueOf(PfdHelper.read(pfd, buf3, 0, 3)));
        page("read3.hex", toHex(buf3));
        page("pointer.afterRead3", String.valueOf(PfdHelper.getFilePointer(pfd)));
        page("skip2", String.valueOf(PfdHelper.skipBytes(pfd, 2)));
        page("pointer.afterSkip", String.valueOf(PfdHelper.getFilePointer(pfd)));
        byte[] buf4 = new byte[4];
        PfdHelper.readFully(pfd, buf4, 0, 4);
        page("readFully4.hex", toHex(buf4));
        PfdHelper.seek(pfd, 3);
        page("pointer.afterSeek", String.valueOf(PfdHelper.getFilePointer(pfd)));
        byte[] buf2 = new byte[2];
        page("read2.count", String.valueOf(PfdHelper.read(pfd, buf2)));
        page("read2.hex", toHex(buf2));
        PfdHelper.seek(pfd, 8);
        try {
            PfdHelper.readFully(pfd, new byte[4], 0, 4);
            page("readFully.eof", "no-exception");
        } catch (Throwable t) {
            page("readFully.eof", t.getClass().getSimpleName());
        }
        pfd.close();

        // s5: ZipFileWrapper / ZipEntryWrapper（AndroidZipFile 与 JDK ZipFile 两分支）
        scenario("s5_wrappers");
        AndroidZipFile zw = new AndroidZipFile(fixture);
        ZipFileWrapper wA = new ZipFileWrapper(zw);
        page("android.nameMatches", String.valueOf(wA.getName().equals(zw.getName())));
        page("android.commentIsName", String.valueOf(wA.getComment().equals(wA.getName())));
        List<String> wEntries = new ArrayList<>();
        Enumeration<?> enA = wA.entries();
        while (enA.hasMoreElements()) {
            AndroidZipEntry ae = (AndroidZipEntry) enA.nextElement();
            wEntries.add(ae.getName() + "|" + ae.getSize() + "|" + ae.isDirectory());
        }
        Collections.sort(wEntries);
        page("android.entries", String.join(";", wEntries));
        ZipEntryWrapper got = wA.getEntry("OEBPS/images/pic.bin");
        page("android.getEntry", got.getName() + "|" + got.getSize() + "|" + (got.getAndroidZipEntry() != null));
        page("android.stream", toHex(readAll(wA.getInputStream(got))));
        page("android.missingNull", String.valueOf(wA.getEntry("missing") == null));
        wA.close();
        try {
            wA.getEntry("META-INF/");
            page("android.closed", "no-exception");
        } catch (Throwable t) {
            page("android.closed", t.getClass().getSimpleName());
        }
        try {
            new ZipEntryWrapper(new Object());
            page("entryWrapper.badType", "no-exception");
        } catch (Throwable t) {
            page("entryWrapper.badType", t.getClass().getSimpleName() + ":" + t.getMessage());
        }
        try {
            new ZipFileWrapper((AndroidZipFile) null);
            page("fileWrapper.nullArg", "no-exception");
        } catch (Throwable t) {
            page("fileWrapper.nullArg", t.getClass().getSimpleName() + ":" + t.getMessage());
        }
        java.util.zip.ZipFile jzf = new java.util.zip.ZipFile(fixture);
        ZipFileWrapper wJ = new ZipFileWrapper(jzf);
        page("jdk.nameMatches", String.valueOf(wJ.getName().equals(jzf.getName())));
        page("jdk.commentNull", String.valueOf(wJ.getComment() == null));
        List<String> wEntriesJ = new ArrayList<>();
        Enumeration<?> enJ = wJ.entries();
        while (enJ.hasMoreElements()) {
            java.util.zip.ZipEntry je = (java.util.zip.ZipEntry) enJ.nextElement();
            wEntriesJ.add(je.getName() + "|" + je.getSize() + "|" + je.isDirectory());
        }
        Collections.sort(wEntriesJ);
        page("jdk.entries", String.join(";", wEntriesJ));
        ZipEntryWrapper gotJ = wJ.getEntry("notes/读我.txt");
        page("jdk.getEntry", gotJ.getName() + "|" + gotJ.getSize() + "|" + (gotJ.getZipEntry() != null));
        page("jdk.stream", toHex(readAll(wJ.getInputStream(gotJ))));
        wJ.close();
        jzf.close();

        // s6: AndroidZipEntry 单元面（默认值/设值/校验/clone）
        scenario("s6_entry_unit");
        AndroidZipEntry e = new AndroidZipEntry("abc.txt", 7);
        page("defaults", e.getName() + "|" + e.getNameLen() + "|" + e.getSize() + "|" + e.getCompressedSize() + "|" + e.getCrc() + "|" + e.getMethod() + "|" + e.getComment() + "|" + e.getExtra() + "|" + e.isDirectory());
        page("toString", e.toString());
        page("hashCode", String.valueOf(e.hashCode()));
        e.setSize(5);
        e.setCompressedSize(3);
        e.setCrc(123);
        e.setMethod(8);
        e.setComment("cmt");
        e.setExtra(new byte[]{1, 2, 3});
        page("afterSet", e.getSize() + "|" + e.getCompressedSize() + "|" + e.getCrc() + "|" + e.getMethod() + "|" + e.getComment() + "|" + toHex(e.getExtra()));
        e.setExtra(null);
        page("extraNull", String.valueOf(e.getExtra() == null));
        AndroidZipEntry e2 = new AndroidZipEntry("dir/", 4);
        page("dir", String.valueOf(e2.isDirectory()));
        AndroidZipEntry e3 = (AndroidZipEntry) e.clone();
        e3.setSize(77);
        page("cloneIndependent", String.valueOf(e.getSize()) + "|" + String.valueOf(e3.getSize()));
        try {
            e.setMethod(5);
            page("badMethod", "no-exception");
        } catch (Throwable t) {
            page("badMethod", t.getClass().getSimpleName());
        }
        try {
            e.setSize(-1);
            page("negSize", "no-exception");
        } catch (Throwable t) {
            page("negSize", t.getClass().getSimpleName());
        }
        try {
            e.setSize(0x100000000L);
            page("bigSize", "no-exception");
        } catch (Throwable t) {
            page("bigSize", t.getClass().getSimpleName());
        }
        try {
            e.setCrc(0x100000000L);
            page("bigCrc", "no-exception");
        } catch (Throwable t) {
            page("bigCrc", t.getClass().getSimpleName());
        }
        try {
            e.setExtra(new byte[65536]);
            page("bigExtra", "no-exception");
        } catch (Throwable t) {
            page("bigExtra", t.getClass().getSimpleName());
        }
        try {
            new AndroidZipEntry("x", 65536);
            page("bigNameLen", "no-exception");
        } catch (Throwable t) {
            page("bigNameLen", t.getClass().getSimpleName() + ":" + t.getMessage());
        }

        flush();
        System.out.println("[" + OUT + "]");
    }
}
