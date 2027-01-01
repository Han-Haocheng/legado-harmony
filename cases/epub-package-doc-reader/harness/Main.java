package me.ag2s.epublib.epub;

import java.io.StringReader;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.Collections;
import java.util.List;
import java.util.Set;
import java.util.TreeSet;

import javax.xml.parsers.DocumentBuilderFactory;

import org.w3c.dom.Document;
import org.xml.sax.InputSource;

import me.ag2s.epublib.domain.Author;
import me.ag2s.epublib.domain.EpubBook;
import me.ag2s.epublib.domain.GuideReference;
import me.ag2s.epublib.domain.Identifier;
import me.ag2s.epublib.domain.Resource;
import me.ag2s.epublib.domain.Resources;
import me.ag2s.epublib.domain.SpineReference;

/**
 * epub-package-doc-reader 的 JVM harness：PackageDocumentReader 508 行读包链（manifest/guide/spine/cover/TOC 解析）。
 * 6 场景；上游闭包内 Resource 走真实字节数组 + XmlStreamReader；输出全为确定性文本。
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

    private static Resource res(Resources resources, String href) {
        Resource r = new Resource("<html><body>x</body></html>".getBytes(StandardCharsets.UTF_8), href);
        return resources.add(r);
    }

    private static Resources baseResources() {
        Resources resources = new Resources();
        res(resources, "OEBPS/text/chapter1.xhtml");
        res(resources, "OEBPS/text/chapter2.xhtml");
        res(resources, "OEBPS/toc.ncx");
        res(resources, "OEBPS/images/cover.jpg");
        res(resources, "OEBPS/styles/style.css");
        res(resources, "OEBPS/images/extra.png");
        return resources;
    }

    private static String mt(Resource r) {
        return r.getMediaType() == null ? "<null>" : r.getMediaType().getName();
    }

    private static String sortedHrefs(Resources resources) {
        List<String> hrefs = new ArrayList<>();
        for (String href : resources.getAllHrefs()) {
            hrefs.add(href);
        }
        Collections.sort(hrefs);
        return String.join(",", hrefs);
    }

    private static String resourceRows(EpubBook book) {
        List<String> rows = new ArrayList<>();
        for (Resource r : book.getResources().getAll()) {
            rows.add(r.getHref() + "|" + r.getId() + "|" + mt(r) + "|" + r.getProperties());
        }
        Collections.sort(rows);
        return String.join(";", rows);
    }

    private static String spineRows(EpubBook book) {
        List<String> rows = new ArrayList<>();
        for (SpineReference sr : book.getSpine().getSpineReferences()) {
            rows.add(sr.getResource().getHref() + "|linear=" + sr.isLinear());
        }
        return String.join(";", rows);
    }

    private static String guideRows(EpubBook book) {
        List<String> rows = new ArrayList<>();
        for (GuideReference gr : book.getGuide().getReferences()) {
            Resource r = gr.getResource();
            rows.add(gr.getType() + "|" + gr.getTitle() + "|frag=" + gr.getFragmentId() + "|complete=" + gr.getCompleteHref() + "|res=" + (r == null ? "<null>" : r.getHref()));
        }
        return String.join(";", rows);
    }

    private static String metaRows(EpubBook book) {
        List<String> rows = new ArrayList<>();
        for (Author a : book.getMetadata().getAuthors()) {
            rows.add(a.getFirstname() + "," + a.getLastname() + "," + a.getRelator().getCode());
        }
        return String.join(";", rows);
    }

    private static String identifierRows(EpubBook book) {
        List<String> rows = new ArrayList<>();
        for (Identifier id : book.getMetadata().getIdentifiers()) {
            rows.add(id.getScheme() + ":" + id.getValue() + ":" + id.isBookId());
        }
        return String.join(";", rows);
    }

    private static String sortedSet(Set<String> values) {
        TreeSet<String> sorted = new TreeSet<>(values);
        return String.join(",", sorted);
    }

    private static void dumpBook(String prefix, EpubBook book) {
        page(prefix + "version", book.getVersion());
        page(prefix + "isEpub3", String.valueOf(book.isEpub3()));
        page(prefix + "resourceCount", String.valueOf(book.getResources().size()));
        page(prefix + "resources", resourceRows(book));
        page(prefix + "spine", spineRows(book));
        Resource toc = book.getSpine().getTocResource();
        page(prefix + "tocResource", toc == null ? "<null>" : toc.getHref());
        page(prefix + "guide", guideRows(book));
        Resource cover = book.getCoverPage();
        page(prefix + "coverPage", cover == null ? "<null>" : cover.getHref());
        Resource coverImg = book.getCoverImage();
        page(prefix + "coverImage", coverImg == null ? "<null>" : coverImg.getHref());
        page(prefix + "title", book.getTitle());
        page(prefix + "language", book.getMetadata().getLanguage());
        page(prefix + "authors", metaRows(book));
        page(prefix + "identifiers", book.getMetadata().isAutoGeneratedId() ? "<auto-generated>" : identifierRows(book));
    }

    private static EpubBook runBook(String opf, Resources resources) throws Exception {
        EpubBook book = new EpubBook();
        Resource packageResource = new Resource(opf.getBytes(StandardCharsets.UTF_8), "OEBPS/content.opf");
        PackageDocumentReader.read(packageResource, null, book, resources);
        return book;
    }

    public static void main(String[] args) throws Exception {
        // s1: 全量正常路径（manifest/guide/spine/cover/meta + 额外图片补 manifest）
        scenario("s1_full_opf");
        String opf1 = """
<package xmlns="http://www.idpf.org/2007/opf" xmlns:opf="http://www.idpf.org/2007/opf" version="3.0" unique-identifier="uid"><metadata xmlns:dc="http://purl.org/dc/elements/1.1/"><dc:title>Book Title</dc:title><dc:creator opf:role="aut">A B</dc:creator><dc:identifier id="uid">urn:isbn:1</dc:identifier><dc:language>en</dc:language></metadata><manifest><item id="ch1" href="text/chapter1.xhtml" media-type="application/xhtml+xml"/><item id="ch2" href="text/chapter2.xhtml" media-type="application/xhtml+xml"/><item id="ncx" href="toc.ncx" media-type="application/x-dtbncx+xml"/><item id="cov" href="images/cover.jpg" media-type="image/jpeg"/><item id="css" href="styles/style.css" media-type="text/css"/></manifest><spine toc="ncx"><itemref idref="ch1"/><itemref idref="ch2" linear="no"/></spine><guide><reference type="cover" title="Cover" href="text/chapter1.xhtml"/><reference type="toc" title="TOC" href="text/chapter1.xhtml#sec1"/><reference type="text" title="Begin" href="text/chapter2.xhtml"/><reference type="copyright-page" title=" " href="text/chapter2.xhtml"/><reference type="glossary" title="Bad" href="missing.xhtml"/><reference type="" title="NoType" href="text/chapter2.xhtml"/></guide></package>
""";
        dumpBook("s1.", runBook(opf1, baseResources()));

        // s2: 无 spine 元素 → generateSpineFromResources（href 大小写不敏感排序）
        scenario("s2_spine_fallback");
        String opf2 = """
<package xmlns="http://www.idpf.org/2007/opf" version="2.0"><manifest><item id="b" href="text/chapter2.xhtml" media-type="application/xhtml+xml"/><item id="a" href="text/chapter1.xhtml" media-type="application/xhtml+xml"/><item id="n" href="toc.ncx" media-type="application/x-dtbncx+xml"/></manifest></package>
""";
        dumpBook("s2.", runBook(opf2, baseResources()));

        // s3: toc 资源解析优先级（nav properties → toc attr → NCX media-type → 常见 id → null）
        scenario("s3_toc_resolution");
        Resources r3a = baseResources();
        r3a.add(new Resource("<html><body>nav</body></html>".getBytes(StandardCharsets.UTF_8), "OEBPS/nav.xhtml"));
        String opf3a = """
<package xmlns="http://www.idpf.org/2007/opf" version="3.0"><manifest><item id="ch1" href="text/chapter1.xhtml" media-type="application/xhtml+xml"/><item id="navdoc" href="nav.xhtml" media-type="application/xhtml+xml" properties="nav"/><item id="ncx" href="toc.ncx" media-type="application/x-dtbncx+xml"/></manifest><spine toc="missing-id"><itemref idref="ch1"/></spine></package>
""";
        EpubBook b3a = runBook(opf3a, r3a);
        Resource t3a = b3a.getSpine().getTocResource();
        page("s3a.navWins", t3a == null ? "<null>" : t3a.getHref());
        String opf3b = """
<package xmlns="http://www.idpf.org/2007/opf" version="2.0"><manifest><item id="ch1" href="text/chapter1.xhtml" media-type="application/xhtml+xml"/><item id="tocid" href="toc.ncx" media-type="application/x-dtbncx+xml"/></manifest><spine toc="tocid"><itemref idref="ch1"/></spine></package>
""";
        EpubBook b3b = runBook(opf3b, baseResources());
        Resource t3b = b3b.getSpine().getTocResource();
        page("s3b.tocAttr", t3b == null ? "<null>" : t3b.getHref());
        String opf3c = """
<package xmlns="http://www.idpf.org/2007/opf" version="2.0"><manifest><item id="ch1" href="text/chapter1.xhtml" media-type="application/xhtml+xml"/><item id="myncx" href="toc.ncx" media-type="application/x-dtbncx+xml"/></manifest><spine><itemref idref="ch1"/></spine></package>
""";
        EpubBook b3c = runBook(opf3c, baseResources());
        Resource t3c = b3c.getSpine().getTocResource();
        page("s3c.mediaTypeNcx", t3c == null ? "<null>" : t3c.getHref());
        String opf3d = """
<package xmlns="http://www.idpf.org/2007/opf" version="2.0"><manifest><item id="ch1" href="text/chapter1.xhtml" media-type="application/xhtml+xml"/><item id="htmltoc" href="toc.ncx" media-type="text/html"/></manifest><spine><itemref idref="ch1"/></spine></package>
""";
        EpubBook b3d = runBook(opf3d, baseResources());
        Resource t3d = b3d.getSpine().getTocResource();
        page("s3d.possibleId", t3d == null ? "<null>" : t3d.getHref());
        String opf3e = """
<package xmlns="http://www.idpf.org/2007/opf" version="2.0"><manifest><item id="ch1" href="text/chapter1.xhtml" media-type="application/xhtml+xml"/></manifest><spine><itemref idref="ch1"/></spine></package>
""";
        EpubBook b3e = runBook(opf3e, baseResources());
        Resource t3e = b3e.getSpine().getTocResource();
        page("s3e.none", t3e == null ? "<null>" : t3e.getHref());
        Resources r3f = baseResources();
        Resource upper = new Resource("<html><body>u</body></html>".getBytes(StandardCharsets.UTF_8), "OEBPS/upper.html");
        upper.setId("NCX");
        r3f.add(upper);
        Resource t3f = PackageDocumentReader.findTableOfContentsResource("", r3f);
        page("s3f.upperId", t3f == null ? "<null>" : t3f.getHref());

        // s4: manifest/图片补全/URL 编码边界
        scenario("s4_manifest_edges");
        String opf4 = """
<package xmlns="http://www.idpf.org/2007/opf" version="2.0"><manifest><item id="ch1" href="text/my%20chapter.xhtml" media-type="text/unknown"/><item id="ghost" href="missing.xhtml" media-type="application/xhtml+xml"/><item id="prop" href="text/chapter2.xhtml" media-type="application/xhtml+xml" properties="nav2"/></manifest><spine><itemref idref="ch1"/><itemref idref="ghost"/><itemref idref="prop"/><itemref idref=""/><itemref idref="unknown-id"/></spine></package>
""";
        Resources r4 = baseResources();
        r4.add(new Resource("<html><body>space</body></html>".getBytes(StandardCharsets.UTF_8), "OEBPS/text/my chapter.xhtml"));
        r4.add(new Resource("img".getBytes(StandardCharsets.UTF_8), "OEBPS/images/my cover.png"));
        EpubBook b4 = runBook(opf4, r4);
        dumpBook("s4.", b4);
        String opf4b = """
<package xmlns="http://www.idpf.org/2007/opf" version="2.0"></package>
""";
        EpubBook b4b = runBook(opf4b, baseResources());
        page("s4b.noManifest.resourceCount", String.valueOf(b4b.getResources().size()));
        page("s4b.noManifest.spineSize", String.valueOf(b4b.getSpine().size()));
        page("s4b.noManifest.coverPage", b4b.getCoverPage() == null ? "<null>" : b4b.getCoverPage().getHref());
        page("s4b.noManifest.title", b4b.getTitle());

        // s5: 包内静态方法（fixHrefs / findCoverHrefs / findTableOfContentsResource）
        scenario("s5_static_methods");
        Resources fixIn = new Resources();
        fixIn.add(new Resource("a".getBytes(StandardCharsets.UTF_8), "OEBPS/a.xhtml"));
        fixIn.add(new Resource("b".getBytes(StandardCharsets.UTF_8), "B"));
        Resources fixed = PackageDocumentReader.fixHrefs("OEBPS/content.opf", fixIn);
        page("fixHrefs.sortedHrefs", sortedHrefs(fixed));
        Resources noSlashIn = new Resources();
        noSlashIn.add(new Resource("c".getBytes(StandardCharsets.UTF_8), "C.xhtml"));
        Resources fixedNoSlash = PackageDocumentReader.fixHrefs("content.opf", noSlashIn);
        page("fixHrefs.noSlash", sortedHrefs(fixedNoSlash));
        DocumentBuilderFactory f = DocumentBuilderFactory.newInstance();
        f.setNamespaceAware(true);
        f.setValidating(false);
        String coverXml = """
<package xmlns="http://www.idpf.org/2007/opf"><meta name="cover" content="cover-img"/><item id="cover-img" href="images/cover.jpg"/><reference type="cover" href="text/chapter1.xhtml"/><meta name="cover" content="images/fallback.jpg"/></package>
""";
        Document coverDoc = f.newDocumentBuilder().parse(new InputSource(new StringReader(coverXml)));
        Set<String> coverHrefs = PackageDocumentReader.findCoverHrefs(coverDoc, new java.net.URI("OEBPS/content.opf"));
        page("findCoverHrefs.count", String.valueOf(coverHrefs.size()));
        page("findCoverHrefs.sorted", sortedSet(coverHrefs));
        String coverXml2 = """
<package xmlns="http://www.idpf.org/2007/opf"><meta name="cover" content="images/only-cover.jpg"/></package>
""";
        Document coverDoc2 = f.newDocumentBuilder().parse(new InputSource(new StringReader(coverXml2)));
        Set<String> coverHrefs2 = PackageDocumentReader.findCoverHrefs(coverDoc2, new java.net.URI("OEBPS/content.opf"));
        page("findCoverHrefs.onlyId.sorted", sortedSet(coverHrefs2));

        // s6: namespace 修复（smlns="..." 被 repair 成 xmlns="..."）
        scenario("s6_namespace_repair");
        String opf6 = """
<package smlns="http://www.idpf.org/2007/opf" version="2.0"><manifest><item id="c1" href="text/chapter1.xhtml" media-type="application/xhtml+xml"/></manifest><spine><itemref idref="c1"/></spine></package>
""";
        EpubBook b6 = runBook(opf6, baseResources());
        dumpBook("s6.", b6);

        // s7: 无目录前缀的包（guide href 与 resources href 同基准 → readGuide 追加路径）
        scenario("s7_guide_no_dir");
        Resources r7 = new Resources();
        res(r7, "text/ch1.xhtml");
        res(r7, "text/ch2.xhtml");
        String opf7 = """
<package xmlns="http://www.idpf.org/2007/opf" version="2.0"><manifest><item id="ch1" href="text/ch1.xhtml" media-type="application/xhtml+xml"/><item id="ch2" href="text/ch2.xhtml" media-type="application/xhtml+xml"/></manifest><spine><itemref idref="ch1"/><itemref idref="ch2"/></spine><guide><reference type="toc" title="TOC" href="text/ch1.xhtml#sec1"/><reference type="text" title="Start" href="text/ch2.xhtml"/><reference type="glossary" title=" Glossary " href="text/ch2.xhtml"/><reference type="cover" title="Cover" href="text/ch1.xhtml"/><reference type="toc" title="Bad" href="missing.xhtml"/><reference type="" title="Blank" href="text/ch2.xhtml"/></guide></package>
""";
        EpubBook b7 = new EpubBook();
        Resource packageResource7 = new Resource(opf7.getBytes(StandardCharsets.UTF_8), "content.opf");
        PackageDocumentReader.read(packageResource7, null, b7, r7);
        dumpBook("s7.", b7);

        flush();
        System.out.println("[" + OUT + "]");
    }
}
