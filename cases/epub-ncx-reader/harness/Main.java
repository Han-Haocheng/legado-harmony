package me.ag2s.epublib.epub;

import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.List;

import me.ag2s.epublib.domain.EpubBook;
import me.ag2s.epublib.domain.Resource;
import me.ag2s.epublib.domain.Resources;
import me.ag2s.epublib.domain.Spine;
import me.ag2s.epublib.domain.TableOfContents;
import me.ag2s.epublib.domain.TOCReference;

/**
 * epub-ncx-reader 的 JVM harness：NCXDocumentV2 / NCXDocumentV3 读面全公开路径。
 * 5 场景（V2 树 / V2 缺口 / V2 路径与编码 / V3 nav 树 / V3 回退 V2）。
 */
public class Main {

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

    private static void res(Resources resources, String href) {
        resources.add(new Resource("<html><body>x</body></html>".getBytes(StandardCharsets.UTF_8), href));
    }

    private static EpubBook makeBook(String version, String tocHref, String tocXml, Resources resources) {
        EpubBook book = new EpubBook();
        book.setVersion(version);
        Resource toc = new Resource(tocXml.getBytes(StandardCharsets.UTF_8), tocHref);
        resources.add(toc);
        book.setResources(resources);
        Spine spine = new Spine();
        spine.setTocResource(toc);
        book.setSpine(spine);
        return book;
    }

    private static String tocRows(TableOfContents toc) {
        List<String> rows = new ArrayList<>();
        collectToc(toc.getTocReferences(), 0, rows);
        return String.join(";", rows);
    }

    private static void collectToc(List<TOCReference> refs, int depth, List<String> rows) {
        for (TOCReference r : refs) {
            Resource res = r.getResource();
            rows.add(depth + "|" + r.getTitle() + "|frag=" + r.getFragmentId() + "|href=" + (res == null ? "<null>" : res.getHref()) + "|children=" + r.getChildren().size());
            collectToc(r.getChildren(), depth + 1, rows);
        }
    }

    private static void dumpToc(String prefix, EpubBook book, Resource returned) {
        page(prefix + "result", returned == null ? "<null>" : returned.getHref());
        page(prefix + "toc.size", String.valueOf(book.getTableOfContents().size()));
        page(prefix + "toc.depth", String.valueOf(book.getTableOfContents().calculateDepth()));
        page(prefix + "toc", tocRows(book.getTableOfContents()));
    }

    public static void main(String[] args) throws Exception {
        // s1: V2 基本树（嵌套 navPoint / fragment / 缺失资源）
        scenario("s1_v2_tree");
        Resources r1 = new Resources();
        res(r1, "OEBPS/text/ch1.xhtml");
        res(r1, "OEBPS/text/ch2.xhtml");
        res(r1, "OEBPS/text/ch3.xhtml");
        String ncx1 = """
<ncx xmlns="http://www.daisy.org/z3986/2005/ncx/" version="2005-1"><head><meta name="dtb:uid" content="x"/></head><docTitle><text>Book</text></docTitle><navMap><navPoint id="np1"><navLabel><text>Chapter 1</text></navLabel><content src="text/ch1.xhtml"/></navPoint><navPoint id="np2"><navLabel><text>Chapter 2</text></navLabel><content src="text/ch2.xhtml#sec1"/><navPoint id="np2-1"><navLabel><text>Section 2.1</text></navLabel><content src="text/ch3.xhtml"/></navPoint></navPoint><navPoint id="np3"><navLabel><text>Missing</text></navLabel><content src="text/nope.xhtml"/></navPoint></navMap></ncx>
""";
        EpubBook b1 = makeBook("2.0", "OEBPS/toc.ncx", ncx1, r1);
        Resource ret1 = NCXDocumentV2.read(b1, null);
        dumpToc("s1.", b1, ret1);

        // s2: V2 缺口分支（无 tocResource / 无 navMap / 空 navMap）
        scenario("s2_v2_missing_cases");
        EpubBook b2a = new EpubBook();
        b2a.setVersion("2.0");
        b2a.setResources(new Resources());
        b2a.setSpine(new Spine());
        Resource ret2a = NCXDocumentV2.read(b2a, null);
        dumpToc("s2a.", b2a, ret2a);
        EpubBook b2b = makeBook("2.0", "OEBPS/toc.ncx", "<ncx xmlns=\"http://www.daisy.org/z3986/2005/ncx/\"><head/></ncx>", new Resources());
        Resource ret2b = NCXDocumentV2.read(b2b, null);
        dumpToc("s2b.", b2b, ret2b);
        EpubBook b2c = makeBook("2.0", "OEBPS/toc.ncx", "<ncx xmlns=\"http://www.daisy.org/z3986/2005/ncx/\"><navMap></navMap></ncx>", new Resources());
        Resource ret2c = NCXDocumentV2.read(b2c, null);
        dumpToc("s2c.", b2c, ret2c);

        // s3: V2 路径根 / collapsePathDots / URLDecoder UTF-8
        scenario("s3_v2_root_and_dots");
        Resources r3a = new Resources();
        res(r3a, "ch1.xhtml");
        String ncx3a = """
<ncx xmlns="http://www.daisy.org/z3986/2005/ncx/"><navMap><navPoint><navLabel><text>RootOne</text></navLabel><content src="ch1.xhtml#a"/></navPoint></navMap></ncx>
""";
        EpubBook b3a = makeBook("2.0", "toc.ncx", ncx3a, r3a);
        Resource ret3a = NCXDocumentV2.read(b3a, null);
        dumpToc("s3a.", b3a, ret3a);
        Resources r3b = new Resources();
        res(r3b, "OEBPS/text/ch1.xhtml");
        String ncx3b = """
<ncx xmlns="http://www.daisy.org/z3986/2005/ncx/"><navMap><navPoint><navLabel><text>DotDot</text></navLabel><content src="../text/ch1.xhtml"/></navPoint><navPoint><navLabel><text>DotSelf</text></navLabel><content src="./text/./ch1.xhtml"/></navPoint></navMap></ncx>
""";
        EpubBook b3b = makeBook("2.0", "OEBPS/nav/toc.ncx", ncx3b, r3b);
        Resource ret3b = NCXDocumentV2.read(b3b, null);
        dumpToc("s3b.", b3b, ret3b);
        Resources r3c = new Resources();
        res(r3c, "OEBPS/text/ch 中.xhtml");
        String ncx3c = """
<ncx xmlns="http://www.daisy.org/z3986/2005/ncx/"><navMap><navPoint><navLabel><text>Encoded</text></navLabel><content src="text/ch%20%E4%B8%AD.xhtml#frag%201"/></navPoint></navMap></ncx>
""";
        EpubBook b3c = makeBook("2.0", "OEBPS/toc.ncx", ncx3c, r3c);
        Resource ret3c = NCXDocumentV2.read(b3c, null);
        dumpToc("s3c.", b3c, ret3c);

        // s4: V3 nav 树（嵌套 ol / a 空白回落 span / fragment / 缺失资源）
        scenario("s4_v3_nav_tree");
        Resources r4 = new Resources();
        res(r4, "OEBPS/text/ch1.xhtml");
        res(r4, "OEBPS/text/ch2.xhtml");
        res(r4, "OEBPS/text/ch3.xhtml");
        String nav4 = """
<html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops"><head><title>Nav</title></head><body><nav epub:type="toc"><h1>Contents</h1><ol><li><a href="text/ch1.xhtml">Chapter One</a></li><li><a href="text/ch2.xhtml#p1">Chapter Two</a><ol><li><a href="text/ch3.xhtml">Nested Three</a></li></ol></li><li><a href="text/ch3.xhtml">   </a><span>Span Label</span><ol><li><a href="text/ch2.xhtml">Child B</a></li></ol></li><li><a href="text/nope.xhtml">Missing</a></li></ol></nav></body></html>
""";
        EpubBook b4 = makeBook("3.0", "OEBPS/nav.xhtml", nav4, r4);
        Resource ret4 = NCXDocumentV3.read(b4, null);
        dumpToc("s4.", b4, ret4);

        // s5: V3 回退 V2（.ncx / nav 缺失 / 无 tocResource / nav 无 ol 抛错吞掉）
        scenario("s5_v3_fallbacks");
        String ncx5 = """
<ncx xmlns="http://www.daisy.org/z3986/2005/ncx/"><navMap><navPoint><navLabel><text>V2Title</text></navLabel><content src="text/ch1.xhtml"/></navPoint></navMap></ncx>
""";
        Resources r5a = new Resources();
        res(r5a, "OEBPS/text/ch1.xhtml");
        EpubBook b5a = makeBook("3.0", "OEBPS/toc.ncx", ncx5, r5a);
        Resource ret5a = NCXDocumentV3.read(b5a, null);
        dumpToc("s5a.", b5a, ret5a);
        Resources r5b = new Resources();
        res(r5b, "OEBPS/text/ch1.xhtml");
        EpubBook b5b = makeBook("3.0", "OEBPS/toc.xhtml", ncx5, r5b);
        Resource ret5b = NCXDocumentV3.read(b5b, null);
        dumpToc("s5b.", b5b, ret5b);
        EpubBook b5c = new EpubBook();
        b5c.setVersion("3.0");
        b5c.setResources(new Resources());
        b5c.setSpine(new Spine());
        Resource ret5c = NCXDocumentV3.read(b5c, null);
        dumpToc("s5c.", b5c, ret5c);
        String noOl = """
<html xmlns="http://www.w3.org/1999/xhtml"><head><title>NoOl</title></head><body><nav><h1>No list</h1></nav></body></html>
""";
        EpubBook b5d = makeBook("3.0", "OEBPS/nav.xhtml", noOl, new Resources());
        Resource ret5d = NCXDocumentV3.read(b5d, null);
        dumpToc("s5d.", b5d, ret5d);

        flush();
        System.out.println("[" + OUT + "]");
    }
}
