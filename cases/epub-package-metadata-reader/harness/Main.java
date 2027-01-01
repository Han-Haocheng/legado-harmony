package me.ag2s.epublib.epub;

import java.io.StringReader;
import java.util.ArrayList;
import java.util.List;

import javax.xml.namespace.QName;
import javax.xml.parsers.DocumentBuilderFactory;

import org.w3c.dom.Document;
import org.xml.sax.InputSource;

import me.ag2s.epublib.domain.Author;
import me.ag2s.epublib.domain.Date;
import me.ag2s.epublib.domain.Identifier;
import me.ag2s.epublib.domain.Metadata;

/**
 * epub-package-metadata-reader 的 JVM harness：OPF metadata → Metadata 的 12 个字段全量读取面。
 * 6 场景；JDK DOM 命名空间感知解析；无随机/无时钟（不含默认 UUID 值断言）。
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

    private static Document parse(String xml) throws Exception {
        DocumentBuilderFactory f = DocumentBuilderFactory.newInstance();
        f.setNamespaceAware(true);
        f.setValidating(false);
        return f.newDocumentBuilder().parse(new InputSource(new StringReader(xml)));
    }

    private static String list(List<String> values) {
        if (values == null) {
            return "<null>";
        }
        StringBuilder b = new StringBuilder();
        b.append("n=").append(values.size()).append(';');
        for (int i = 0; i < values.size(); i++) {
            if (i > 0) {
                b.append('|');
            }
            b.append(values.get(i));
        }
        return b.toString();
    }

    private static String identifierList(Metadata m) {
        List<String> out = new ArrayList<>();
        for (Identifier id : m.getIdentifiers()) {
            out.add(id.getScheme() + "/" + id.getValue() + "/bookId=" + id.isBookId() + "/str=" + id.toString());
        }
        return list(out);
    }

    private static String authorList(List<Author> authors) {
        List<String> out = new ArrayList<>();
        for (Author a : authors) {
            out.add(a.getFirstname() + "/" + a.getLastname() + "/" + a.getRelator().getCode() + "/" + a.toString());
        }
        return list(out);
    }

    private static String dateList(List<Date> dates) {
        List<String> out = new ArrayList<>();
        for (Date d : dates) {
            out.add(d.getValue() + "/event=" + (d.getEvent() == null ? "<null>" : d.getEvent().toString()) + "/str=" + d.toString());
        }
        return list(out);
    }

    public static void main(String[] args) throws Exception {
        // s1: 全字段 metadata 读取
        scenario("s1_full_metadata");
        Document d1 = parse("""
<package xmlns="http://www.idpf.org/2007/opf" xmlns:opf="http://www.idpf.org/2007/opf" xmlns:dc="http://purl.org/dc/elements/1.1/" unique-identifier="bookid"><metadata><dc:title>Title One</dc:title><dc:title>  </dc:title><dc:publisher>Pub A</dc:publisher><dc:description>Desc &amp; more</dc:description><dc:rights>CC-BY</dc:rights><dc:type>Text</dc:type><dc:subject>Fiction</dc:subject><dc:language>zh-CN</dc:language><dc:identifier id="bookid" opf:scheme="UUID">urn:uuid:123</dc:identifier><dc:identifier opf:scheme="ISBN">978-7</dc:identifier><dc:identifier opf:scheme="ISBN">   </dc:identifier><dc:creator opf:role="aut">J. K. Rowling</dc:creator><dc:creator opf:role="edt">张三</dc:creator><dc:creator opf:role="zzz">  </dc:creator><dc:contributor opf:role="ill">Li Si</dc:contributor><dc:date opf:event="publication">2020-01-02</dc:date><dc:date>2021</dc:date><dc:date opf:event="modification">2022-03-04</dc:date><meta property="rendition:layout">pre-paginated</meta><meta property="dcterms:modified">2020-01-01T00:00:00Z</meta><meta name="cover" content="cover-id"/><meta name="generator" content="calibre"/></metadata></package>
""");
        Metadata m1 = PackageDocumentMetadataReader.readMetadata(d1);
        page("titles", list(m1.getTitles()));
        page("publishers", list(m1.getPublishers()));
        page("descriptions", list(m1.getDescriptions()));
        page("rights", list(m1.getRights()));
        page("types", list(m1.getTypes()));
        page("subjects", list(m1.getSubjects()));
        page("language", m1.getLanguage());
        page("format", m1.getFormat());
        page("autoGeneratedId", String.valueOf(m1.isAutoGeneratedId()));
        page("identifiers", identifierList(m1));
        page("authors", authorList(m1.getAuthors()));
        page("contributors", authorList(m1.getContributors()));
        page("dates", dateList(m1.getDates()));
        page("otherProps.size", String.valueOf(m1.getOtherProperties().size()));
        page("other.rendition.layout", m1.getOtherProperties().get(new QName("rendition:layout")));
        page("other.dcterms.modified", m1.getOtherProperties().get(new QName("dcterms:modified")));
        page("other.missing", m1.getOtherProperties().get(new QName("missing")));
        page("meta.cover", m1.getMetaAttribute("cover"));
        page("meta.generator", m1.getMetaAttribute("generator"));
        page("meta.missing", m1.getMetaAttribute("missing"));
        page("meta.blankKey", "[" + m1.getMetaAttribute("") + "]");

        // s2: creator 拆名与 role 回退
        scenario("s2_author_parsing");
        Document d2 = parse("""
<package xmlns="http://www.idpf.org/2007/opf" xmlns:opf="http://www.idpf.org/2007/opf" xmlns:dc="http://purl.org/dc/elements/1.1/"><metadata><dc:creator>SingleName</dc:creator><dc:creator>First Last</dc:creator><dc:creator>J. K. Rowling</dc:creator><dc:creator>Trailing </dc:creator><dc:creator>  </dc:creator><dc:creator opf:role="EDT">Ed Itor</dc:creator></metadata></package>
""");
        Metadata m2 = PackageDocumentMetadataReader.readMetadata(d2);
        page("authors", authorList(m2.getAuthors()));
        page("contributors", authorList(m2.getContributors()));

        // s3: identifier/date/meta 覆盖写边界
        scenario("s3_identifier_dates_edge");
        Document d3 = parse("""
<package xmlns="http://www.idpf.org/2007/opf" xmlns:opf="http://www.idpf.org/2007/opf" xmlns:dc="http://purl.org/dc/elements/1.1/"><metadata><dc:identifier id="bid">urn:1</dc:identifier><dc:identifier opf:scheme="URI" id="second">urn:2</dc:identifier><dc:identifier opf:scheme="ISBN">  </dc:identifier><dc:date opf:event="modification">2020-05-06</dc:date><dc:date opf:event="bogus">2021-01-01</dc:date><dc:date></dc:date><meta property="k">v1</meta><meta property="k">v2</meta><meta name="n" content="a"/><meta name="n" content="b"/></metadata></package>
""");
        Metadata m3 = PackageDocumentMetadataReader.readMetadata(d3);
        page("identifiers", identifierList(m3));
        page("dates", dateList(m3.getDates()));
        page("otherProps.size", String.valueOf(m3.getOtherProperties().size()));
        page("other.k", m3.getOtherProperties().get(new QName("k")));
        page("meta.n", m3.getMetaAttribute("n"));

        // s4: bookId 判定路径（getBookIdId 只查 documentElement 后代 → 嵌套 package 命中）
        scenario("s4_book_id_nested_package");
        Document d4 = parse("""
<package xmlns="http://www.idpf.org/2007/opf" xmlns:opf="http://www.idpf.org/2007/opf" xmlns:dc="http://purl.org/dc/elements/1.1/"><metadata><package unique-identifier="id2"/><dc:identifier id="id2">urn:x</dc:identifier><dc:identifier id="other" opf:scheme="ISBN">978</dc:identifier></metadata></package>
""");
        Metadata m4 = PackageDocumentMetadataReader.readMetadata(d4);
        page("identifiers", identifierList(m4));

        // s5: 缺失 metadata 元素 → 默认 Metadata
        scenario("s5_no_metadata_element");
        Document d5 = parse("""
<package xmlns="http://www.idpf.org/2007/opf"/>
""");
        Metadata m5 = PackageDocumentMetadataReader.readMetadata(d5);
        page("titles.size", String.valueOf(m5.getTitles().size()));
        page("language", m5.getLanguage());
        page("format", m5.getFormat());
        page("autoGeneratedId", String.valueOf(m5.isAutoGeneratedId()));
        page("identifiers.size", String.valueOf(m5.getIdentifiers().size()));
        page("otherProps.size", String.valueOf(m5.getOtherProperties().size()));
        page("meta.missing", m5.getMetaAttribute("x"));
        page("authors.size", String.valueOf(m5.getAuthors().size()));
        page("dates.size", String.valueOf(m5.getDates().size()));

        // s6: 无 dc:identifier → 空 identifiers 列表（不再保留默认 UUID）
        scenario("s6_no_identifier");
        Document d6 = parse("""
<package xmlns="http://www.idpf.org/2007/opf" xmlns:dc="http://purl.org/dc/elements/1.1/"><metadata><dc:title>OnlyTitle</dc:title></metadata></package>
""");
        Metadata m6 = PackageDocumentMetadataReader.readMetadata(d6);
        page("titles", list(m6.getTitles()));
        page("identifiers.size", String.valueOf(m6.getIdentifiers().size()));
        page("autoGeneratedId", String.valueOf(m6.isAutoGeneratedId()));

        flush();
        System.out.println("[" + OUT + "]");
    }
}
